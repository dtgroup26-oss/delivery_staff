import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/api.dart';
import '../services/format.dart';
import '../theme.dart';
import '../widgets/ui.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  Stats? _stats;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _stats = await api.stats();
      _error = null;
    } catch (e) {
      _error = errorMessage(e);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = _stats;
    return Scaffold(
      appBar: AppBar(title: const Text('My stats')),
      body: s == null && _error == null
          ? const Loading()
          : RefreshableList(
              onRefresh: _load,
              children: [
                if (_error != null) ErrorText(_error),
                if (s != null) ...[
                  _Period('Today', s.today),
                  _Period('This week', s.week),
                  _Period('This month', s.month),
                ],
              ],
            ),
    );
  }
}

class _Period extends StatelessWidget {
  const _Period(this.title, this.period);
  final String title;
  final StatsPeriod period;

  @override
  Widget build(BuildContext context) => AppCard(
    children: [
      Text(title, style: textStyle(FontSize.xl, weight: FontWeight.w900)),
      LayoutBuilder(
        builder: (context, box) => Wrap(
          runSpacing: Space.lg,
          children: [
            for (final (label, value) in [
              ('Deliveries', '${period.deliveries}'),
              ('Delivery km', km(period.deliveryKm)),
              ('Total km on duty', km(period.totalKm)),
              ('Avg time', minutes(period.avgMinutes)),
              ('Rejected', '${period.rejected}'),
            ])
              SizedBox(
                width: box.maxWidth / 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(value, style: textStyle(FontSize.xl, weight: FontWeight.w800)),
                    SectionLabel(label),
                  ],
                ),
              ),
          ],
        ),
      ),
    ],
  );
}
