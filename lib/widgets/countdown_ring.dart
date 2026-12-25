import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

class CountdownRing extends StatelessWidget {
  const CountdownRing({super.key, required this.secondsLeft, required this.total});
  final double secondsLeft, total;

  @override
  Widget build(BuildContext context) {
    final color = secondsLeft <= 10 ? AppColors.danger : AppColors.brand;
    return SizedBox.square(
      dimension: 116,
      child: CustomPaint(
        painter: _RingPainter(total > 0 ? (secondsLeft / total).clamp(0, 1).toDouble() : 0, color),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${max(0, secondsLeft.ceil())}',
              style: textStyle(36, weight: FontWeight.w800, color: color).copyWith(height: 1.1),
            ),
            Text(
              'seconds',
              style: textStyle(FontSize.sm, weight: FontWeight.w600, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.fraction, this.color);
  final double fraction;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 10.0;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFE3EAEE);
    canvas.drawArc(rect, 0, 2 * pi, false, paint);
    if (fraction > 0) canvas.drawArc(rect, -pi / 2, 2 * pi * fraction, false, paint..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.fraction != fraction || old.color != color;
}
