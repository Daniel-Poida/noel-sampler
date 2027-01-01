import 'package:material_ui/material_ui.dart';

/// A–D key face: a bold berry-red sans capital (Barlow Condensed SemiBold)
/// over symmetrical holly-green vine scrollwork with red berry dots, clipped
/// inside the snow-cream key frame. Nothing spills past the key.
class GroupKeyFace extends StatelessWidget {
  const GroupKeyFace({super.key, required this.letter, this.compact = false});

  final String letter;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const CustomPaint(painter: _FiligreePainter()),
          Center(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 10 : 13,
                vertical: compact ? 3 : 6,
              ),
              child: FittedBox(
                fit: BoxFit.contain,
                child: Text(
                  letter,
                  style: TextStyle(
                    fontFamily: 'BarlowCondensed',
                    fontWeight: FontWeight.w600,
                    fontSize: compact ? 46 : 60,
                    letterSpacing: 0.5,
                    height: 0.95,
                    color: const Color(0xFFC92F2B),
                    shadows: const [
                      Shadow(
                        color: Color(0x18000000),
                        offset: Offset(0, 1.5),
                        blurRadius: 1,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FiligreePainter extends CustomPainter {
  const _FiligreePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = const Color(0xFF2E7A58).withValues(alpha: 0.92)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final dot = Paint()
      ..color = const Color(0xFFD64238).withValues(alpha: 0.95);
    final leafFill = Paint()
      ..color = const Color(0xFF2E7A58).withValues(alpha: 0.16);

    // Work in a symmetric space centered horizontally; scale relative to the
    // 108x104 logical key so the decor fits both hardware and compact keys.
    final sx = size.width / 108.0;
    final sy = size.height / 104.0;

    void side() {
      // Upper outer scroll.
      canvas.drawPath(
        Path()
          ..moveTo(-19, 34)
          ..cubicTo(-30, 34, -45, 28, -44, 18)
          ..cubicTo(-43, 8, -29, 7, -25, 15)
          ..cubicTo(-22, 22, -31, 26, -36, 21),
        stroke,
      );
      // Lower outer scroll.
      canvas.drawPath(
        Path()
          ..moveTo(-19, 69)
          ..cubicTo(-31, 68, -45, 73, -43, 84)
          ..cubicTo(-41, 94, -27, 92, -24, 84)
          ..cubicTo(-22, 77, -31, 74, -35, 79),
        stroke,
      );
      // Central holly leaf linking the two scrolls.
      final leaf = Path()
        ..moveTo(-45, 52)
        ..cubicTo(-38, 48, -33, 48, -29, 52)
        ..cubicTo(-33, 56, -38, 56, -45, 52)
        ..close();
      canvas.drawPath(leaf, leafFill);
      canvas.drawPath(leaf, stroke);
      // Inner corner flourishes peeking from behind the capital.
      canvas.drawPath(
        Path()
          ..moveTo(-13, 10)
          ..cubicTo(-22, 10, -27, 16, -22, 22)
          ..cubicTo(-18, 26, -12, 24, -13, 19),
        stroke,
      );
      canvas.drawPath(
        Path()
          ..moveTo(-13, 94)
          ..cubicTo(-22, 94, -27, 88, -22, 82)
          ..cubicTo(-18, 78, -12, 80, -13, 85),
        stroke,
      );
      // Accent dots.
      canvas.drawCircle(const Offset(-39, 7), 1.7, dot);
      canvas.drawCircle(const Offset(-39, 97), 1.7, dot);
      canvas.drawCircle(const Offset(-49, 52), 1.4, dot);
    }

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2 - 52 * sy);
    canvas.scale(sx, sy);
    side();
    canvas.save();
    canvas.scale(-1, 1);
    side();
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
