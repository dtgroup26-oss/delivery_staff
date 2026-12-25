import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/alert.dart';
import '../services/api.dart';
import '../services/format.dart';
import '../services/storage.dart';
import '../theme.dart';
import '../widgets/countdown_ring.dart';
import '../widgets/reason_picker.dart';
import '../widgets/ui.dart';

const _rejectReasons = [
  'Too far',
  'Vehicle problem',
  'Carrying other orders',
  'Taking a break',
  'Low fuel / charge',
];

/// A new order, full screen. Rings until the rider answers or the time is up. The order value is left out
/// on purpose: the rider decides on distance and items.
class OfferScreen extends StatefulWidget {
  const OfferScreen({
    super.key,
    required this.offer,
    required this.deadline,
    required this.onAccept,
    required this.onReject,
    required this.onExpire,
    this.tone,
    this.toneUrl,
  });

  final Offer offer;
  final DateTime deadline;
  final String? tone, toneUrl;
  final Future<void> Function() onAccept;
  final Future<void> Function(String reason) onReject;
  final VoidCallback onExpire;

  @override
  State<OfferScreen> createState() => _OfferScreenState();
}

class _OfferScreenState extends State<OfferScreen> {
  late final Timer _timer;
  bool _rejecting = false, _accepting = false, _expired = false;
  String? _error;

  double get _secondsLeft => widget.deadline.difference(DateTime.now()).inMilliseconds / 1000;

  @override
  void initState() {
    super.initState();
    _ring();
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_secondsLeft <= 0 && !_expired && !_accepting) {
        _expired = true;
        offerAlert.stop();
        widget.onExpire();
      } else {
        setState(() {});
      }
    });
  }

  Future<void> _ring() async {
    final path = widget.toneUrl;
    final url = path == null || path.startsWith('http') ? path : '${await Storage.server()}$path';
    if (mounted) await offerAlert.start(tone: widget.tone, url: url);
  }

  @override
  void dispose() {
    _timer.cancel();
    offerAlert.stop();
    super.dispose();
  }

  Future<void> _accept() async {
    offerAlert.stop();
    setState(() {
      _accepting = true;
      _error = null;
    });
    try {
      await widget.onAccept();
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    }
    if (mounted) setState(() => _accepting = false);
  }

  void _startReject() => setState(() => _rejecting = true);

  @override
  Widget build(BuildContext context) {
    final offer = widget.offer;
    final total = offer.timeoutSeconds > 0 ? offer.timeoutSeconds.toDouble() : (offer.secondsLeft ?? 60);
    return PopScope(
      canPop: false, // an offer is never closed by accident: Back asks for a reason instead
      onPopInvokedWithResult: (_, _) => _accepting ? null : _startReject(),
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.md,
              children: [
                _header(offer, total),
                // Only this middle part may scroll (very large text or a tiny screen).
                // The buttons below it always stay on the screen.
                Expanded(child: SingleChildScrollView(child: _rejecting ? _reasonCard() : _details(offer))),
                if (!_rejecting) ...[
                  if (_error != null) ErrorText(_error),
                  AppButton(
                    'Accept',
                    look: ButtonLook.success,
                    size: ButtonSize.big,
                    busy: _accepting,
                    onPressed: _accept,
                  ),
                  AppButton('Reject', look: ButtonLook.danger, onPressed: _accepting ? null : _startReject),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(Offer offer, double total) => Row(
    spacing: Space.lg,
    children: [
      CountdownRing(secondsLeft: _secondsLeft, total: total),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('New order', style: textStyle(FontSize.xxl, weight: FontWeight.w900)),
            Text(
              '#${offer.orderNumber}',
              style: textStyle(FontSize.md, weight: FontWeight.w600, color: AppColors.textMuted),
            ),
            const SizedBox(height: Space.sm),
            StatusChip(
              '${offer.itemCount} ${offer.itemCount == 1 ? 'item' : 'items'}',
              color: AppColors.text,
              background: AppColors.brandLight,
            ),
          ],
        ),
      ),
    ],
  );

  Widget _details(Offer offer) {
    final distance = textStyle(FontSize.lg, weight: FontWeight.w700, color: AppColors.brandDark);
    final place = textStyle(FontSize.xl, weight: FontWeight.w800);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: [
        AppCard(
          spacing: Space.xs,
          children: [
            const SectionLabel('PICK UP FROM'),
            Text(offer.outlet.name, style: place),
            if (offer.outlet.address.isNotEmpty)
              Text(
                offer.outlet.address,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textStyle(FontSize.md, color: AppColors.textMuted),
              ),
            Text('You → store: ${km(offer.riderToOutletKm)}', style: distance),
          ],
        ),
        AppCard(
          spacing: Space.xs,
          children: [
            const SectionLabel('DELIVER TO'),
            Text(offer.customerArea.isEmpty ? '–' : offer.customerArea, style: place),
            Text('Store → customer: ${km(offer.deliveryKm)}', style: distance),
          ],
        ),
      ],
    );
  }

  Widget _reasonCard() => AppCard(
    children: [
      ReasonPicker(
        title: 'Why are you rejecting?',
        reasons: _rejectReasons,
        submitLabel: 'Reject order',
        onSubmit: (reason) {
          offerAlert.stop();
          return widget.onReject(reason);
        },
        onCancel: () => setState(() => _rejecting = false),
      ),
    ],
  );
}
