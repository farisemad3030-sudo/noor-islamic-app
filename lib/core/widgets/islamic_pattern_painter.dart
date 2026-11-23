import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

/// Paints a subtle 8-point Islamic geometric star lattice on hero cards.
class IslamicPatternPainter extends CustomPainter {
  const IslamicPatternPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;

    const tile = 56.0;
    final cols = (size.width / tile).ceil() + 1;
    final rows = (size.height / tile).ceil() + 1;

    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final cx = c * tile;
        final cy = r * tile;
        _drawOctagram(canvas, Offset(cx, cy), tile * 0.36, paint);
      }
    }
  }

  void _drawOctagram(Canvas canvas, Offset center, double radius, Paint paint) {
    final rect = Rect.fromCenter(
      center: center,
      width: radius * 1.4,
      height: radius * 1.4,
    );
    canvas.drawRect(rect, paint);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(math.pi / 4);
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset.zero,
        width: radius * 1.4,
        height: radius * 1.4,
      ),
      paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant IslamicPatternPainter oldDelegate) =>
      oldDelegate.color != color;
}
