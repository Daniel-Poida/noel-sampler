import 'package:material_ui/material_ui.dart';

/// Gothic-styled minus / plus symbols for the hardware keys. The blackletter
/// font has ornamental swash glyphs for '+'/'-', so these keys use a small
/// original vector symbol instead (matching the flared bar / cross look).
class MathSymbol extends StatelessWidget {
  const MathSymbol({
    super.key,
    required this.plus,
    this.size = 40,
    this.color = const Color(0xFF1B1712),
  });

  final bool plus;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _MathSymbolPainter(plus: plus, color: color)),
    );
  }
}

class _MathSymbolPainter extends CustomPainter {
  _MathSymbolPainter({required this.plus, required this.color});

  final bool plus;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final thickness = w * 0.075;
    final paint = Paint()
      ..color = color
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.round;

    void endDiamond(Offset c, double r) {
      final path = Path()
        ..moveTo(c.dx, c.dy - r)
        ..lineTo(c.dx + r * 0.72, c.dy)
        ..lineTo(c.dx, c.dy + r)
        ..lineTo(c.dx - r * 0.72, c.dy)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }

    // Horizontal bar with tapered diamond finials.
    canvas.drawLine(
        Offset(w * 0.22, h * 0.5), Offset(w * 0.78, h * 0.5), paint);
    endDiamond(Offset(w * 0.18, h * 0.5), w * 0.11);
    endDiamond(Offset(w * 0.82, h * 0.5), w * 0.11);

    if (plus) {
      canvas.drawLine(
          Offset(w * 0.5, h * 0.22), Offset(w * 0.5, h * 0.78), paint);
      endDiamond(Offset(w * 0.5, h * 0.18), h * 0.11);
      endDiamond(Offset(w * 0.5, h * 0.82), h * 0.11);
    }
  }

  @override
  bool shouldRepaint(covariant _MathSymbolPainter oldDelegate) {
    return oldDelegate.plus != plus || oldDelegate.color != color;
  }
}
