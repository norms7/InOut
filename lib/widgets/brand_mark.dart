import 'package:flutter/material.dart';

class BrandMark extends StatelessWidget {
  final double size;
  final Color color;

  const BrandMark({
    super.key,
    this.size = 24,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BrandMarkPainter(color: color),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  final Color color;

  const _BrandMarkPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Left upward arrow (7,17 -> 7,7 with chevron)
    final leftPath = Path()
      ..moveTo(7 * scale, 17 * scale)
      ..lineTo(7 * scale, 7 * scale)
      ..moveTo(3.5 * scale, 10.5 * scale)
      ..lineTo(7 * scale, 7 * scale)
      ..lineTo(10.5 * scale, 10.5 * scale);
    canvas.drawPath(leftPath, paint);

    // Right downward arrow (17,7 -> 17,17 with chevron)
    final rightPath = Path()
      ..moveTo(17 * scale, 7 * scale)
      ..lineTo(17 * scale, 17 * scale)
      ..moveTo(13.5 * scale, 13.5 * scale)
      ..lineTo(17 * scale, 17 * scale)
      ..lineTo(20.5 * scale, 13.5 * scale);
    canvas.drawPath(rightPath, paint);
  }

  @override
  bool shouldRepaint(covariant _BrandMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}
