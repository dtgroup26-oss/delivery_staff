import 'dart:ui';

import 'package:intl/intl.dart';

import '../models.dart';
import '../theme.dart';

String km(double? v) => v == null ? '–' : '${v.toStringAsFixed(1)} km';

String minutes(double? v) {
  if (v == null) return '–';
  final m = v.round();
  return m < 60 ? '$m min' : '${m ~/ 60} h ${m % 60} min';
}

final _rupees = NumberFormat('#,##,##0.##', 'en_IN');
String rupees(double? v) => v == null ? '–' : '₹${_rupees.format(v)}';

String timeOfDay(DateTime? t) => t == null ? '' : DateFormat('h:mm a').format(t.toLocal());

typedef StatusLook = ({String label, Color color, Color background});

/// What the rider should understand from the order's state.
StatusLook statusLook(Order o) {
  if (o.status == 'cancelled') {
    return (label: 'Cancelled', color: AppColors.danger, background: AppColors.dangerLight);
  }
  if (o.status == 'delivered') {
    return (label: 'Delivered', color: AppColors.success, background: AppColors.successLight);
  }
  if (o.failedReason != null) {
    return (label: 'Could not deliver', color: AppColors.danger, background: AppColors.dangerLight);
  }
  if (o.pickedUp) {
    return (label: 'On the way to customer', color: AppColors.brandDark, background: AppColors.brandLight);
  }
  if (o.outletReady || o.status == 'ready_for_pickup') {
    return (label: 'Ready for pickup', color: AppColors.success, background: AppColors.successLight);
  }
  if (o.arrivedAtStore) {
    return (label: 'At store – waiting', color: AppColors.warning, background: AppColors.warningLight);
  }
  if (o.status == 'preparing') {
    return (label: 'Store preparing', color: AppColors.warning, background: AppColors.warningLight);
  }
  return (label: 'Go to store', color: AppColors.text, background: AppColors.neutral);
}
