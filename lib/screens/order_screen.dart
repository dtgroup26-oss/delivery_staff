import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/api.dart';
import '../services/events.dart';
import '../services/format.dart';
import '../services/links.dart';
import '../services/location.dart';
import '../state/auth_state.dart';
import '../state/live_state.dart';
import '../theme.dart';
import '../widgets/reason_picker.dart';
import '../widgets/rider_map.dart';
import '../widgets/ui.dart';

const _failReasons = [
  'Customer not answering',
  'Customer not at address',
  'Wrong / incomplete address',
  'Customer refused order',
  'Vehicle breakdown',
];

const _legs = {
  'to_outlet': 'You → store',
  'to_customer': 'You → customer',
  'outlet_to_customer': 'Store → customer',
};

enum _Action { arrived, pickedUp, delivered, failed }

class OrderScreen extends StatefulWidget {
  const OrderScreen({super.key, required this.orderId});
  final int orderId;

  @override
  State<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends State<OrderScreen> {
  late final StreamSubscription<Json> _events;
  Order? _order;
  RouteInfo? _route;
  Point? _rider;
  bool _loading = true;
  String? _loadError, _actionError;
  _Action? _busy;

  @override
  void initState() {
    super.initState();
    _events = appEvents.where(isOrderEvent).listen(_onEvent);
    _load();
  }

  @override
  void dispose() {
    _events.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final o = await api.order(widget.orderId);
      if (!mounted) return;
      setState(() {
        _order = o;
        _loadError = null;
      });
      unawaited(_loadRoute(o));
    } catch (e) {
      if (mounted) setState(() => _loadError = errorMessage(e));
    }
    if (mounted) setState(() => _loading = false);
    unawaited(
      Location.current().then((p) {
        if (mounted && p != null) setState(() => _rider = p);
      }),
    );
  }

  Future<void> _loadRoute(Order o) async {
    RouteInfo? route;
    if (!o.finished) {
      try {
        route = await api.orderRoute(o.id);
      } catch (_) {
        // the map still shows the store and the customer
      }
    }
    if (mounted) setState(() => _route = route);
  }

  void _onEvent(Json e) {
    final id = asInt(e['order_id'] ?? e['id']);
    if (id != null && id != widget.orderId) return;
    final cancelled = e['type'] == 'order_cancelled';
    if (id == widget.orderId && (cancelled || e['type'] == 'order_removed')) {
      final navigator = Navigator.of(context);
      _close();
      unawaited(
        showDialog<void>(
          context: navigator.context,
          builder: (context) => AlertDialog(
            title: Text(cancelled ? 'Order cancelled' : 'Order removed'),
            content: Text(
              asText(e['message']) ??
                  (cancelled ? 'This order was cancelled.' : 'This order was given to another rider.'),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
          ),
        ),
      );
      return;
    }
    if (_busy == null) _load();
  }

  /// Leaves this order, with anything opened from it, but keeps an offer that is on top.
  void _close() {
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    if (route.isCurrent) {
      Navigator.pop(context);
    } else {
      Navigator.of(context).removeRoute(route);
    }
  }

  /// Runs one step of the order. Throws so that an open sheet can show the message too.
  Future<void> _run(_Action action, Future<Order> Function() step, [void Function(Order o)? done]) async {
    setState(() {
      _busy = action;
      _actionError = null;
    });
    try {
      final o = await step();
      if (!mounted) return;
      setState(() => _order = o);
      emitEvent(ordersChanged);
      done?.call(o);
      if (!o.finished) unawaited(_loadRoute(o));
    } catch (e) {
      if (mounted) setState(() => _actionError = errorMessage(e));
      rethrow;
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  void _tap(_Action action, Future<Order> Function() step, [void Function(Order o)? done]) =>
      unawaited(_run(action, step, done).catchError((_) {})); // the message is already on the screen

  void _navigate(Place to) => navigateTo(to.lat!, to.lng!, context.read<AuthState>().profile?.vehicleType);

  void _deliveredDone(Order o) {
    context.read<LiveState>().showToast('Order #${o.orderNumber} delivered.');
    _close();
  }

  Future<void> _markDelivered(Order order) async {
    if (order.requiresOtp) {
      await showBottomPanel(
        context,
        _OtpPanel(
          onSubmit: (otp) async {
            final sheet = Navigator.of(context);
            await _run(_Action.delivered, () => api.delivered(order.id, otp), (o) {
              sheet.pop(); // the sheet first, then the order
              _deliveredDone(o);
            });
          },
        ),
      );
      return;
    }
    final yes = await ask(
      context,
      title: 'Delivered?',
      text: 'Confirm you handed over order #${order.orderNumber}.',
      yes: 'Yes, delivered',
    );
    if (yes && mounted) _tap(_Action.delivered, () => api.delivered(order.id, null), _deliveredDone);
  }

  Future<void> _couldNotDeliver(Order order) => showBottomPanel(
    context,
    Builder(
      builder: (sheet) => ReasonPicker(
        title: 'Why could you not deliver?',
        reasons: _failReasons,
        submitLabel: 'Report',
        onCancel: () => Navigator.pop(sheet),
        onSubmit: (reason) => _run(_Action.failed, () => api.failed(order.id, reason), (_) {
          Navigator.pop(sheet);
          context.read<LiveState>().showToast('Reported. The admin will contact you.');
        }),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final o = _order;
    return Scaffold(
      appBar: AppBar(title: Text(o == null ? 'Order' : '#${o.orderNumber}')),
      body: _loading && o == null
          ? const Loading()
          : o == null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: Space.lg,
                children: [
                  ErrorText(_loadError ?? 'Order not found.'),
                  AppButton('Try again', onPressed: _load),
                ],
              ),
            )
          : RefreshableList(
              onRefresh: _load,
              children: [
                _header(o),
                if (_loadError != null) ErrorText(_loadError),
                if (o.failedReason != null)
                  AppBanner(
                    'Reported: ${o.failedReason}. The admin will decide the next step.',
                    tone: BannerTone.danger,
                  ),
                if (!o.finished) _mapCard(o),
                if (!o.finished && o.failedReason == null) _actionCard(o),
                _customerCard(o),
                _storeCard(o),
                _itemsCard(o),
                _detailsCard(o),
              ],
            ),
    );
  }

  Widget _header(Order o) {
    final look = statusLook(o);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.topLeft,
            child: StatusChip(look.label, color: look.color, background: look.background),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(rupees(o.totalAmount), style: textStyle(FontSize.xxl, weight: FontWeight.w900)),
            Text(
              o.payment,
              style: textStyle(FontSize.md, weight: FontWeight.w700, color: AppColors.success),
            ),
          ],
        ),
      ],
    );
  }

  Widget _mapCard(Order o) {
    final to = o.pickedUp ? o.customer : o.outlet; // before pickup to the store, then to the customer
    final url = _route?.navigateUrl ?? o.navigateUrl;
    final route = _route;
    return AppCard(
      padding: 0,
      spacing: 0,
      children: [
        RiderMap(
          height: 260,
          rider: _rider,
          line: route?.geometry ?? const [],
          pins: [
            if (o.outlet.hasPosition)
              MapPin(
                position: (lat: o.outlet.lat!, lng: o.outlet.lng!),
                text: 'S',
                color: AppColors.text,
                label: 'Store: ${o.outlet.name}',
              ),
            if (o.customer.hasPosition)
              MapPin(
                position: (lat: o.customer.lat!, lng: o.customer.lng!),
                text: 'C',
                color: AppColors.danger,
                label: 'Customer: ${o.customer.name}',
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.all(Space.md),
          child: Row(
            spacing: Space.md,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _legs[route?.leg] ?? 'Route',
                      style: textStyle(FontSize.sm, weight: FontWeight.w700, color: AppColors.textMuted),
                    ),
                    Text(
                      '${km(route?.distanceKm)} · ${minutes(route?.durationMin)}',
                      style: textStyle(FontSize.xl, weight: FontWeight.w900),
                    ),
                    if (route?.approximate ?? false) const ApproximateNote(),
                  ],
                ),
              ),
              if (to.hasPosition || url != null)
                AppButton('Navigate', onPressed: () => to.hasPosition ? _navigate(to) : openLink(url!)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _actionCard(Order o) {
    final free = _busy == null;
    return AppCard(
      spacing: Space.md,
      children: [
        if (o.pickedUp) ...[
          AppButton(
            'Delivered',
            look: ButtonLook.success,
            size: ButtonSize.big,
            busy: _busy == _Action.delivered,
            onPressed: free ? () => _markDelivered(o) : null,
          ),
          AppButton(
            'Could not deliver',
            look: ButtonLook.outline,
            onPressed: free ? () => _couldNotDeliver(o) : null,
          ),
        ] else ...[
          if (o.arrivedAtStore)
            Text(
              '✓ You are at the store',
              textAlign: TextAlign.center,
              style: textStyle(FontSize.lg, weight: FontWeight.w800, color: AppColors.success),
            )
          else
            AppButton(
              'Arrived at store',
              look: ButtonLook.secondary,
              size: ButtonSize.big,
              busy: _busy == _Action.arrived,
              onPressed: free ? () => _tap(_Action.arrived, () => api.arrived(o.id)) : null,
            ),
          Text(
            o.outletReady ? '✓ Store says the order is ready' : '… Store is still getting the order ready',
            textAlign: TextAlign.center,
            style: textStyle(
              FontSize.md,
              weight: FontWeight.w700,
              color: o.outletReady ? AppColors.success : AppColors.warning,
            ),
          ),
          AppButton(
            'Picked up',
            look: ButtonLook.success,
            size: ButtonSize.big,
            busy: _busy == _Action.pickedUp,
            onPressed: free && o.canPickUp
                ? () => _tap(_Action.pickedUp, () => api.pickedUp(o.id), (updated) {
                    // the delivery starts: open navigation to the customer straight away
                    if (updated.customer.hasPosition) _navigate(updated.customer);
                  })
                : null,
          ),
        ],
        if (_actionError != null) ErrorText(_actionError),
      ],
    );
  }

  Widget _customerCard(Order o) {
    final c = o.customer;
    final cityLine = [c.city, c.zipcode].where((s) => s.isNotEmpty).join(' – ');
    final hasAddress = [c.house, c.line1, c.line2, cityLine].any((s) => s.trim().isNotEmpty);
    return AppCard(
      children: [
        const SectionLabel('CUSTOMER'),
        Text(c.name.isEmpty ? '–' : c.name, style: textStyle(FontSize.xl, weight: FontWeight.w800)),
        if (c.house.isNotEmpty)
          Text('House / flat: ${c.house}', style: textStyle(FontSize.lg, weight: FontWeight.w800)),
        if (c.line1.isNotEmpty) Text(c.line1, style: textStyle(FontSize.md)),
        if (c.line2.isNotEmpty) Text('Landmark / area: ${c.line2}', style: textStyle(FontSize.md)),
        if (cityLine.isNotEmpty || !hasAddress)
          Text(
            hasAddress ? cityLine : 'No address',
            style: textStyle(FontSize.md, color: AppColors.textMuted),
          ),
        if (o.customerNote != null)
          Container(
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(
              color: AppColors.warningLight,
              borderRadius: BorderRadius.circular(Corner.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Customer note',
                  style: textStyle(FontSize.sm, weight: FontWeight.w800, color: AppColors.warning),
                ),
                Text(o.customerNote!, style: textStyle(FontSize.md)),
              ],
            ),
          ),
        if (c.phone.isNotEmpty)
          AppButton('Call customer', look: ButtonLook.secondary, onPressed: () => call(c.phone)),
      ],
    );
  }

  Widget _storeCard(Order o) => AppCard(
    children: [
      const SectionLabel('STORE'),
      Text(o.outlet.name, style: textStyle(FontSize.xl, weight: FontWeight.w800)),
      if (o.outlet.address.isNotEmpty) Text(o.outlet.address, style: textStyle(FontSize.md)),
      if (o.outlet.phone.isNotEmpty)
        AppButton('Call store', look: ButtonLook.outline, onPressed: () => call(o.outlet.phone)),
    ],
  );

  Widget _itemsCard(Order o) => AppCard(
    spacing: Space.md,
    children: [
      SectionLabel('ITEMS (${o.itemCount})'),
      for (final item in o.items)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Space.md,
          children: [
            Text('${item.quantity} ×', style: textStyle(FontSize.lg, weight: FontWeight.w800)),
            Expanded(child: Text(item.name, style: textStyle(FontSize.lg))),
          ],
        ),
    ],
  );

  Widget _detailsCard(Order o) => AppCard(
    children: [
      const SectionLabel('DETAILS'),
      DetailRow('Store → customer', km(o.deliveryKm)),
      DetailRow('Road distance', km(o.routeKm)),
      if (o.actualKm != null) DetailRow('Driven', km(o.actualKm)),
      if (o.acceptedAt != null) DetailRow('Accepted', o.acceptedAt!),
      if (o.pickedUpAt != null) DetailRow('Picked up', o.pickedUpAt!),
      if (o.deliveredAt != null) DetailRow('Delivered', o.deliveredAt!),
      if (o.cancelledAt != null) DetailRow('Cancelled', o.cancelledAt!),
    ],
  );
}

class ApproximateNote extends StatelessWidget {
  const ApproximateNote({super.key});

  @override
  Widget build(BuildContext context) => Text(
    'Approximate (straight line)',
    style: textStyle(FontSize.sm, weight: FontWeight.w700, color: AppColors.warning),
  );
}

class _OtpPanel extends StatefulWidget {
  const _OtpPanel({required this.onSubmit});
  final Future<void> Function(String otp) onSubmit;

  @override
  State<_OtpPanel> createState() => _OtpPanelState();
}

class _OtpPanelState extends State<_OtpPanel> {
  final _otp = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _otp.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || _otp.text.length != 4) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(_otp.text);
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.md,
    children: [
      Text('Delivery code', style: textStyle(FontSize.xl, weight: FontWeight.w800)),
      Text('Ask the customer for the 4-digit code shown in their order.', style: textStyle(FontSize.md)),
      TextField(
        key: const Key('otp'),
        controller: _otp,
        autofocus: true,
        keyboardType: TextInputType.number,
        maxLength: 4,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        textAlign: TextAlign.center,
        style: textStyle(36, weight: FontWeight.w900).copyWith(letterSpacing: 16),
        decoration: const InputDecoration(hintText: '••••', counterText: ''),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _submit(),
      ),
      if (_error != null) ErrorText(_error),
      Row(
        spacing: Space.md,
        children: [
          Expanded(
            flex: 5,
            child: AppButton(
              'Cancel',
              look: ButtonLook.outline,
              onPressed: _busy ? null : () => Navigator.pop(context),
            ),
          ),
          Expanded(
            flex: 7,
            child: AppButton(
              'Confirm',
              look: ButtonLook.success,
              busy: _busy,
              onPressed: _otp.text.length == 4 ? _submit : null,
            ),
          ),
        ],
      ),
    ],
  );
}
