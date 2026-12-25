import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/api.dart';
import '../services/format.dart';
import '../services/links.dart';
import '../services/location.dart';
import '../state/live_state.dart';
import '../theme.dart';
import '../widgets/rider_map.dart';
import '../widgets/ui.dart';
import 'order_screen.dart';

class RoutePlanScreen extends StatefulWidget {
  const RoutePlanScreen({super.key});

  @override
  State<RoutePlanScreen> createState() => _RoutePlanScreenState();
}

class _RoutePlanScreenState extends State<RoutePlanScreen> {
  RoutePlan? _plan;
  Point? _rider;
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      _plan = await api.routePlan();
      _error = null;
    } catch (e) {
      _error = errorMessage(e);
    }
    if (!mounted) return;
    setState(() => _loading = false);
    final p = await Location.current();
    if (mounted && p != null) setState(() => _rider = p);
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return Scaffold(
      appBar: AppBar(title: const Text('Route plan')),
      body: _loading && plan == null
          ? const Loading()
          : PageList(
              children: [
                if (_error != null) ErrorText(_error),
                if (plan != null) ...[
                  AppCard(
                    padding: 0,
                    spacing: 0,
                    children: [
                      RiderMap(
                        height: 320,
                        rider: _rider,
                        line: plan.geometry,
                        pins: [
                          for (final (i, s) in plan.stops.indexed)
                            if (s.lat != null && s.lng != null)
                              MapPin(
                                position: (lat: s.lat!, lng: s.lng!),
                                text: '${i + 1}',
                                color: AppColors.brandDark,
                                label: s.title,
                              ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.all(Space.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${km(plan.distanceKm)} · ${minutes(plan.durationMin)}',
                              style: textStyle(FontSize.xl, weight: FontWeight.w900),
                            ),
                            Text(
                              '${plan.stops.length} stops in the suggested order',
                              style: textStyle(FontSize.md, color: AppColors.textMuted),
                            ),
                            if (plan.approximate) const ApproximateNote(),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (plan.navigateUrl != null)
                    AppButton(
                      'Navigate all stops',
                      size: ButtonSize.big,
                      onPressed: () => openLink(withNavigateAction(plan.navigateUrl!)),
                    ),
                  for (final (i, s) in plan.stops.indexed) _StopCard(i + 1, s),
                ],
                AppButton('Refresh', look: ButtonLook.outline, busy: _loading, onPressed: _load),
              ],
            ),
    );
  }
}

class _StopCard extends StatelessWidget {
  const _StopCard(this.number, this.stop);
  final int number;
  final RouteStop stop;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: stop.orderId == null ? null : () => context.read<LiveState>().openOrder(stop.orderId!),
    child: AppCard(
      children: [
        Row(
          spacing: Space.md,
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: AppColors.brandDark,
              child: Text(
                '$number',
                style: textStyle(FontSize.lg, weight: FontWeight.w900, color: AppColors.white),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(stop.title, style: textStyle(FontSize.lg, weight: FontWeight.w800)),
                  if (stop.address != null)
                    Text(stop.address!, style: textStyle(FontSize.md, color: AppColors.textMuted)),
                ],
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
