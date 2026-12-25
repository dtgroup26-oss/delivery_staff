import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/api.dart';
import '../services/format.dart';
import '../state/live_state.dart';
import '../theme.dart';
import '../widgets/ui.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _orders = <int, Order>{}; // by ID: a new delivery moves the pages, so an order can come twice
  int _page = 0, _pages = 1, _total = 0;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(1);
  }

  Future<void> _load(int page) async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final result = await api.history(page);
      if (page == 1) _orders.clear();
      for (final o in result.orders) {
        _orders.putIfAbsent(o.id, () => o);
      }
      _page = page;
      _pages = result.pages;
      _total = result.total;
      _error = null;
    } catch (e) {
      _error = errorMessage(e);
    }
    if (mounted) setState(() => _loading = false);
  }

  bool _onScroll(ScrollNotification n) {
    // after an error only pulling down tries again, not every scroll
    if (n.metrics.extentAfter < 300 && _page > 0 && _page < _pages && _error == null) _load(_page + 1);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final orders = _orders.values.toList();
    return Scaffold(
      appBar: AppBar(title: const Text('History')),
      body: RefreshIndicator(
        onRefresh: () => _load(1),
        color: AppColors.brandDark,
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 48),
            itemCount: orders.length + 2,
            separatorBuilder: (_, _) => const SizedBox(height: Space.sm),
            itemBuilder: (context, i) {
              if (i == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_total > 0)
                      Text(
                        '$_total orders',
                        style: textStyle(FontSize.md, weight: FontWeight.w700, color: AppColors.textMuted),
                      ),
                    if (_error != null) ErrorText(_error),
                  ],
                );
              }
              if (i <= orders.length) return _HistoryCard(orders[i - 1]);
              if (_loading) return const Padding(padding: EdgeInsets.all(Space.lg), child: Loading());
              return orders.isEmpty && _error == null
                  ? Text(
                      'No past orders yet.',
                      textAlign: TextAlign.center,
                      style: textStyle(FontSize.md, color: AppColors.textMuted),
                    )
                  : const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard(this.order);
  final Order order;

  @override
  Widget build(BuildContext context) {
    final look = statusLook(order);
    final muted = textStyle(FontSize.sm, color: AppColors.textMuted);
    return GestureDetector(
      onTap: () => context.read<LiveState>().openOrder(order.id),
      child: AppCard(
        padding: Space.md,
        spacing: 2,
        children: [
          Row(
            spacing: Space.sm,
            children: [
              Expanded(
                child: Text('#${order.orderNumber}', style: textStyle(FontSize.lg, weight: FontWeight.w900)),
              ),
              StatusChip(look.label, color: look.color, background: look.background),
            ],
          ),
          Text(order.deliveredAt ?? order.cancelledAt ?? order.acceptedAt ?? '', style: muted),
          Text(
            [
              km(order.actualKm ?? order.routeKm ?? order.deliveryKm),
              if (order.minutesTaken != null) minutes(order.minutesTaken),
              rupees(order.totalAmount),
            ].join(' · '),
            style: textStyle(FontSize.md, weight: FontWeight.w700),
          ),
          if (order.customer.name.isNotEmpty) Text(order.customer.name, style: muted),
        ],
      ),
    );
  }
}
