import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../main.dart';
import '../models.dart';
import '../services/api.dart';
import '../services/events.dart';
import '../services/format.dart';
import '../services/location.dart';
import '../services/notifications.dart';
import '../services/storage.dart';
import '../services/version.dart';
import '../state/auth_state.dart';
import '../state/live_state.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import '../widgets/update.dart';
import 'history_screen.dart';
import 'profile_screen.dart';
import 'route_plan_screen.dart';
import 'stats_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with RouteAware, WidgetsBindingObserver {
  late final StreamSubscription<Json> _events;
  late final Timer _clock;
  Future<void>? _loading;
  bool _loadAgain = false;

  List<Order> _orders = const [];
  StatsPeriod? _today;
  String? _loadError, _dutyError;
  bool _dutyBusy = false, _closedHidden = false, _gpsOff = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _events = appEvents.where(isOrderEvent).listen((_) => _load());
    // closing time and the location switch are looked at every minute
    _clock = Timer.periodic(const Duration(minutes: 1), (_) => _checkGps());
    _load();
    _checkGps();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null) routeObserver.subscribe(this, route);
  }

  @override
  void didPopNext() {
    _load();
    _checkGps();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) didPopNext();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    routeObserver.unsubscribe(this);
    _events.cancel();
    _clock.cancel();
    super.dispose();
  }

  /// Shares one request between callers. A change during a request loads once more afterwards.
  Future<void> _load() {
    if (_loading != null) {
      _loadAgain = true;
      return _loading!;
    }
    return _loading = () async {
      do {
        _loadAgain = false;
        await _loadOnce();
      } while (_loadAgain && mounted);
      _loading = null;
    }();
  }

  Future<void> _loadOnce() async {
    final stats = api.stats().then<Stats?>((s) => s).catchError((_) => null);
    try {
      final orders = await api.activeOrders();
      final s = await stats;
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _today = s?.today ?? _today;
        _loadError = null;
      });
    } catch (e) {
      if (mounted) setState(() => _loadError = errorMessage(e));
    }
  }

  Future<void> _checkGps() async {
    final off = context.read<AuthState>().online && !await Location.switchedOn;
    if (mounted) setState(() => _gpsOff = off);
  }

  Future<void> _refresh() async {
    final auth = context.read<AuthState>(), live = context.read<LiveState>();
    await Future.wait([_load(), auth.refreshProfile(), if (auth.online) live.checkOffer()]);
  }

  Future<void> _setDuty(bool online) async {
    if (_dutyBusy) return;
    final auth = context.read<AuthState>(), live = context.read<LiveState>();
    setState(() {
      _dutyError = null;
      _dutyBusy = true;
    });
    try {
      if (!(online ? await _readyToGoOnline() : await _readyToGoOffline())) return;
      final p = await api.setDuty(online);
      auth.setProfile(p);
      if (p.isOnline) {
        unawaited(live.checkOffer());
        await _askAlwaysOnce();
      }
      unawaited(_checkGps());
    } catch (e) {
      if (mounted) setState(() => _dutyError = errorMessage(e));
    } finally {
      if (mounted) setState(() => _dutyBusy = false);
    }
  }

  Future<bool> _readyToGoOnline() async {
    // 1. The phone's location switch
    if (!await Location.switchedOn) {
      if (!mounted) return false;
      final turnOn = await ask(
        context,
        title: 'Turn on location',
        text:
            'Location is switched off on this phone. Turn it on to go online: the store uses it to send '
            'you nearby orders.',
        yes: 'Turn on location',
      );
      if (!turnOn || !await Location.turnOn()) return false;
    }
    // 2. The app's permission: Android only asks if it was never granted
    if (!await Location.ask()) {
      if (!mounted) return false;
      final open = await ask(
        context,
        title: 'Location needed',
        text: 'You must allow location to go online. The store uses it to send you nearby orders.',
        yes: 'Open settings',
      );
      if (open) await openAppSettings();
      return false;
    }
    await askNotificationPermission();
    return true;
  }

  /// "Allow all the time" opens Android's settings, and phones with little memory then close the app. So the
  /// rider goes online first: the running location service protects the app. Asked once per install;
  /// Profile > App settings changes it later.
  Future<void> _askAlwaysOnce() async {
    if (await Location.allowedAlways || await Storage.backgroundAsked() || !mounted) return;
    final go = await ask(
      context,
      title: 'Allow location all the time',
      text:
          'To keep getting orders with the screen off, the next screen asks for location access. '
          'Choose "Allow all the time".',
      yes: 'Continue',
      no: 'Later',
    );
    go ? await Location.askAlways() : await Storage.markBackgroundAsked();
  }

  Future<bool> _readyToGoOffline() async =>
      !_orders.any((o) => !o.finished) ||
      await ask(
        context,
        title: 'Go offline?',
        text: 'You still have active orders. You will not get new offers while offline.',
        yes: 'Go offline',
        no: 'Stay online',
        danger: true,
      );

  void _open(Widget screen) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final p = context.watch<AuthState>().profile;
    final online = p?.isOnline ?? false;
    final outlet = p?.outlet;
    final closesAt = outlet?.closesAt;
    final closed =
        online &&
        !_closedHidden &&
        outlet != null &&
        (!outlet.isOpen || (closesAt != null && DateTime.now().isAfter(closesAt)));
    final store = outlet == null || outlet.name.isEmpty ? 'Your store' : outlet.name;

    return Scaffold(
      appBar: AppBar(title: const Text('Fresh & Safe Rider')),
      body: RefreshableList(
        onRefresh: _refresh,
        children: [
          if (p != null && updateStateOf(p) == UpdateState.optional) const UpdateBanner(),
          _DutyCard(online: online, busy: _dutyBusy, error: _dutyError, onChanged: _setDuty),
          if (online && _gpsOff)
            AppBanner(
              'Location is switched off on this phone. The store cannot see you or send you nearby orders.',
              tone: BannerTone.danger,
              action: 'Turn on',
              onAction: () => Location.turnOn().then((_) => _checkGps()),
            ),
          if (closed)
            AppBanner(
              outlet.isOpen
                  ? '$store closed at ${timeOfDay(closesAt)}. Go offline?'
                  : '$store is closed now. No new orders will come. Go offline?',
              action: 'Go offline',
              onAction: () => _setDuty(false),
              onClose: () => setState(() => _closedHidden = true),
            ),
          for (final d in p?.documents ?? const <RiderDocument>[])
            if (d.needsAttention)
              AppBanner(
                d.expired
                    ? '${d.document} expired on ${d.expiry}. Renew it and inform your admin.'
                    : '${d.document} expires in ${d.daysLeft} day${d.daysLeft == 1 ? '' : 's'} (${d.expiry}).',
                tone: d.expired ? BannerTone.danger : BannerTone.warning,
              ),
          Row(
            spacing: Space.sm,
            children: [
              _Stat('Deliveries', _today == null ? '–' : '${_today!.deliveries}'),
              _Stat('Delivery km', km(_today?.deliveryKm).replaceFirst(' km', '')),
              _Stat('Avg time', minutes(_today?.avgMinutes)),
            ],
          ),
          Row(
            spacing: Space.sm,
            children: [
              for (final (title, screen) in [
                ('History', const HistoryScreen()),
                ('Stats', const StatsScreen()),
                ('Profile', const ProfileScreen()),
              ])
                Expanded(
                  child: AppButton(
                    title,
                    look: ButtonLook.outline,
                    size: ButtonSize.small,
                    onPressed: () => _open(screen),
                  ),
                ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Active orders (${_orders.length})',
                  style: textStyle(FontSize.xl, weight: FontWeight.w800),
                ),
              ),
              if (_orders.length >= 2)
                AppButton(
                  'Route plan',
                  size: ButtonSize.small,
                  onPressed: () => _open(const RoutePlanScreen()),
                ),
            ],
          ),
          if (_loadError != null) ErrorText(_loadError),
          if (_orders.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Space.lg),
              child: Text(
                online ? 'No active orders. New offers will ring here.' : 'Go online to receive orders.',
                textAlign: TextAlign.center,
                style: textStyle(FontSize.md, color: AppColors.textMuted),
              ),
            ),
          for (final o in _orders) _OrderCard(o, onTap: () => context.read<LiveState>().openOrder(o.id)),
        ],
      ),
    );
  }
}

class _DutyCard extends StatelessWidget {
  const _DutyCard({required this.online, required this.busy, required this.error, required this.onChanged});
  final bool online, busy;
  final String? error;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Material(
    color: online ? AppColors.successLight : AppColors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Corner.lg),
      side: BorderSide(width: 2, color: online ? AppColors.success : AppColors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: busy ? null : () => onChanged(!online),
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        online ? 'ONLINE' : 'OFFLINE',
                        style: textStyle(30, weight: FontWeight.w900).copyWith(letterSpacing: 1),
                      ),
                      Text(
                        busy
                            ? 'Updating…'
                            : online
                            ? 'You will get new orders'
                            : 'Tap to start your shift',
                        style: textStyle(FontSize.md, weight: FontWeight.w600, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 84,
                  child: FittedBox(
                    child: Switch(
                      value: online,
                      onChanged: busy ? null : onChanged,
                      activeThumbColor: AppColors.white,
                      activeTrackColor: AppColors.success,
                    ),
                  ),
                ),
              ],
            ),
            if (error != null) ErrorText(error),
          ],
        ),
      ),
    ),
  );
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: Space.md, horizontal: Space.xs),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(Corner.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          FittedBox(
            child: Text(value, style: textStyle(FontSize.xl, weight: FontWeight.w900)),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textStyle(13, weight: FontWeight.w600, color: AppColors.textMuted),
          ),
        ],
      ),
    ),
  );
}

class _OrderCard extends StatelessWidget {
  const _OrderCard(this.order, {required this.onTap});
  final Order order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = statusLook(order);
    final c = order.customer;
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Corner.lg),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(Space.lg),
          decoration: const BoxDecoration(
            border: Border(left: BorderSide(color: AppColors.brand, width: 6)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.xs,
            children: [
              Row(
                spacing: Space.sm,
                children: [
                  Expanded(
                    child: Text(
                      '#${order.orderNumber}',
                      style: textStyle(FontSize.xl, weight: FontWeight.w900),
                    ),
                  ),
                  StatusChip(look.label, color: look.color, background: look.background),
                ],
              ),
              Text(
                'Store: ${order.outlet.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textStyle(FontSize.md),
              ),
              Text(
                'To: ${c.name} – ${[c.line1, c.city].where((s) => s.isNotEmpty).join(', ')}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textStyle(FontSize.md),
              ),
              Text(
                '${order.itemCount} ${order.itemCount == 1 ? 'item' : 'items'} · ${rupees(order.totalAmount)} · ${km(order.routeKm ?? order.deliveryKm)}',
                style: textStyle(FontSize.md, weight: FontWeight.w600, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
