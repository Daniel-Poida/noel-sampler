import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';

/// Six-armed snowflake drawn as clean vector strokes. Used as a brand ornament
/// and scattered across the pine shell, studio header and compact layouts.
class SnowflakeMark extends StatelessWidget {
  const SnowflakeMark({
    super.key,
    this.size = 32,
    this.color = SamplerColors.snow,
    this.opacity = 1.0,
    this.strokeWidth,
    this.rotationDeg = 0,
    this.arms = 6,
  });

  final double size;
  final Color color;
  final double opacity;
  final double? strokeWidth;
  final double rotationDeg;
  final int arms;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _SnowflakePainter(
            color: color.withValues(alpha: opacity),
            strokeWidth: strokeWidth ?? math.max(1.2, size * 0.075),
            rotation: rotationDeg * math.pi / 180.0,
            arms: arms,
          ),
        ),
      ),
    );
  }
}

class _SnowflakePainter extends CustomPainter {
  _SnowflakePainter({
    required this.color,
    required this.strokeWidth,
    required this.rotation,
    required this.arms,
  });

  final Color color;
  final double strokeWidth;
  final double rotation;
  final int arms;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = math.min(size.width, size.height) * 0.46;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;
    for (var i = 0; i < arms; i++) {
      final a = rotation + i * 2 * math.pi / arms;
      final dir = Offset(math.cos(a), math.sin(a));
      final nrm = Offset(-dir.dy, dir.dx);
      final tip = c + dir * r;
      canvas.drawLine(c, tip, stroke);
      // Two pairs of side branches per arm, plus a tip tick.
      for (final t in const [0.52, 0.78]) {
        final base = c + dir * (r * t);
        final len = r * (t < 0.6 ? 0.32 : 0.22);
        for (final s in const [-1.0, 1.0]) {
          final b = base + (dir * 0.55 + nrm * s * 0.84) * len;
          canvas.drawLine(base, b, stroke);
        }
      }
      canvas.drawCircle(c + dir * (r * 0.30), strokeWidth * 0.65, fill);
    }
    // Bright centre and small diamond tips.
    canvas.drawCircle(c, strokeWidth * 1.45, fill);
    for (var i = 0; i < arms; i++) {
      final a = rotation + i * 2 * math.pi / arms;
      final tip = c + Offset(math.cos(a), math.sin(a)) * (r * 0.97);
      canvas.drawCircle(tip, strokeWidth * 0.8, fill);
    }
  }

  @override
  bool shouldRepaint(covariant _SnowflakePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.rotation != rotation ||
      oldDelegate.arms != arms;
}

/// Vector holly sprig: three serrated dark-green leaves and a cluster of red
/// berries with a tiny highlight, used next to the Noel wordmark and on the
/// title screens.
class HollySprig extends StatelessWidget {
  const HollySprig({super.key, this.width = 84, this.height = 44});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SizedBox(
        width: width,
        height: height,
        child: CustomPaint(painter: _HollyPainter()),
      ),
    );
  }
}

class _HollyPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final leafDark = Paint()..color = const Color(0xFF1F6D4C);
    final leafLight = Paint()..color = const Color(0xFF3F9A6E);
    final vein = Paint()
      ..color = const Color(0xFF9FD3A9).withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, w * 0.012)
      ..strokeCap = StrokeCap.round;

    void leaf(
        Offset origin, double angle, double len, double wid, Paint paint) {
      canvas.save();
      canvas.translate(origin.dx, origin.dy);
      canvas.rotate(angle);
      final p = Path()
        ..moveTo(0, 0)
        ..cubicTo(len * 0.25, -wid * 0.9, len * 0.62, -wid * 0.75, len, 0)
        ..cubicTo(len * 0.62, wid * 0.75, len * 0.25, wid * 0.9, 0, 0)
        ..close();
      canvas.drawPath(p, paint);
      // Midrib and a few side serrations.
      canvas.drawLine(Offset.zero, Offset(len * 0.92, 0), vein);
      for (final t in const [0.3, 0.52, 0.72]) {
        final x = len * t;
        canvas.drawLine(
            Offset(x, 0), Offset(x + len * 0.12, -wid * 0.28), vein);
        canvas.drawLine(Offset(x, 0), Offset(x + len * 0.12, wid * 0.28), vein);
      }
      canvas.restore();
    }

    final base = Offset(w * 0.5, h * 0.62);
    leaf(base, math.pi * 0.94, w * 0.46, h * 0.34, leafDark);
    leaf(base, math.pi * 0.08, w * 0.46, h * 0.34, leafDark);
    leaf(base + Offset(w * 0.01, -h * 0.05), -math.pi * 0.5, w * 0.42, h * 0.34,
        leafLight);

    // Berry cluster.
    final berry = Paint()..color = const Color(0xFFE0453B);
    final berryHi = Paint()
      ..color = const Color(0xFFFFC7B5).withValues(alpha: 0.8);
    final r = h * 0.13;
    final centers = [
      base + Offset(-w * 0.03, h * 0.05),
      base + Offset(w * 0.07, h * 0.14),
      base + Offset(-w * 0.09, h * 0.17),
    ];
    for (final c in centers) {
      canvas.drawCircle(c, r, berry);
      canvas.drawCircle(c + Offset(-r * 0.35, -r * 0.35), r * 0.3, berryHi);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// A sagging string of glowing Christmas bulbs, drawn across the top edge of
/// the display and brand blocks. Colours are the classic warm gold, berry red,
/// fir green, snow white and a cool ice blue.
class FairyLights extends StatelessWidget {
  const FairyLights({
    super.key,
    required this.width,
    this.height = 26,
    this.count = 22,
    this.sag = 9.0,
    this.bulbRadius = 4.4,
    this.glow = true,
  });

  final double width;
  final double height;
  final int count;
  final double sag;
  final double bulbRadius;
  final bool glow;

  static const List<Color> palette = [
    Color(0xFFFFD166), // warm gold
    Color(0xFFE8503F), // berry red
    Color(0xFFFFF6E3), // snow white
    Color(0xFF57C58A), // fir green
    Color(0xFF7FD4F0), // ice blue
  ];

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SizedBox(
        width: width,
        height: height,
        child: CustomPaint(
          painter: _FairyLightsPainter(
            count: count,
            sag: sag,
            bulbRadius: bulbRadius,
            glow: glow,
          ),
        ),
      ),
    );
  }
}

class _FairyLightsPainter extends CustomPainter {
  _FairyLightsPainter({
    required this.count,
    required this.sag,
    required this.bulbRadius,
    required this.glow,
  });

  final int count;
  final double sag;
  final double bulbRadius;
  final bool glow;

  @override
  void paint(Canvas canvas, Size size) {
    final wire = Paint()
      ..color = const Color(0xFF0B241B).withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, size.height * 0.045);
    final path = Path()..moveTo(0, 2);
    final n = math.max(2, count);
    final half = size.width / 2;
    // Two gentle swags meeting in the middle.
    for (var i = 1; i <= 48; i++) {
      final t = i / 48.0;
      final x = t * size.width;
      final s = math.sin(math.pi * t);
      final localSwag = math.sin(math.pi * ((t * 2) % 1.0));
      final y = 2 + sag * localSwag * 0.9 + sag * 0.25 * s;
      path.lineTo(x, y);
    }
    canvas.drawPath(path, wire);
    final step = size.width / (n - 1);
    for (var i = 0; i < n; i++) {
      final t = (i * step) / half;
      final tx = (i * step).clamp(0.0, size.width);
      final u = (tx / size.width * 2) % 1.0;
      final y = 2 +
          sag * math.sin(math.pi * u) * 0.9 +
          sag * 0.25 * math.sin(math.pi * t.clamp(0.0, 1.0));
      final c = Offset(tx, y + bulbRadius * 0.15);
      final color = FairyLights.palette[i % FairyLights.palette.length];
      // Socket.
      canvas.drawRect(
        Rect.fromCenter(
            center: Offset(c.dx, c.dy - bulbRadius * 0.95),
            width: bulbRadius * 0.74,
            height: bulbRadius * 0.62),
        Paint()..color = const Color(0xFF16261F),
      );
      if (glow) {
        canvas.drawCircle(
          c.translate(0, bulbRadius * 0.25),
          bulbRadius * 3.0,
          Paint()
            ..color = color.withValues(alpha: 0.24)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, bulbRadius * 2.1),
        );
      }
      // Teardrop bulb.
      final bulb = Path()
        ..moveTo(c.dx, c.dy - bulbRadius * 0.8)
        ..cubicTo(
            c.dx + bulbRadius * 1.15,
            c.dy - bulbRadius * 0.25,
            c.dx + bulbRadius,
            c.dy + bulbRadius * 1.15,
            c.dx,
            c.dy + bulbRadius * 1.25)
        ..cubicTo(
            c.dx - bulbRadius,
            c.dy + bulbRadius * 1.15,
            c.dx - bulbRadius * 1.15,
            c.dy - bulbRadius * 0.25,
            c.dx,
            c.dy - bulbRadius * 0.8)
        ..close();
      canvas.drawPath(bulb, Paint()..color = color);
      canvas.drawCircle(
        Offset(c.dx - bulbRadius * 0.28, c.dy + bulbRadius * 0.1),
        bulbRadius * 0.3,
        Paint()..color = Colors.white.withValues(alpha: 0.62),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FairyLightsPainter oldDelegate) =>
      oldDelegate.count != count ||
      oldDelegate.sag != sag ||
      oldDelegate.bulbRadius != bulbRadius ||
      oldDelegate.glow != glow;
}

/// Diagonal candy-cane stripes for thin trim bands.
class CandyCaneBand extends StatelessWidget {
  const CandyCaneBand({
    super.key,
    this.height = 8,
    this.stripe = 12,
    this.red = const Color(0xFFD64238),
    this.cream = const Color(0xFFF6EDDD),
  });

  final double height;
  final double stripe;
  final Color red;
  final Color cream;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _CandyCanePainter(stripe: stripe, red: red, cream: cream),
        ),
      ),
    );
  }
}

class _CandyCanePainter extends CustomPainter {
  _CandyCanePainter({
    required this.stripe,
    required this.red,
    required this.cream,
  });

  final double stripe;
  final Color red;
  final Color cream;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = cream);
    final paint = Paint()..color = red;
    final slant = size.height * 0.85;
    for (double x = -slant - stripe; x < size.width + stripe; x += stripe * 2) {
      final p = Path()
        ..moveTo(x, size.height)
        ..lineTo(x + slant, 0)
        ..lineTo(x + slant + stripe, 0)
        ..lineTo(x + stripe, size.height)
        ..close();
      canvas.drawPath(p, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CandyCanePainter oldDelegate) =>
      oldDelegate.stripe != stripe ||
      oldDelegate.red != red ||
      oldDelegate.cream != cream;
}

/// A soft snow-drift trim: layered white curves at the bottom edge of a panel.
class SnowDriftTrim extends StatelessWidget {
  const SnowDriftTrim({super.key, this.height = 26, this.opacity = 0.95});

  final double height;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _SnowDriftPainter(opacity: opacity),
        ),
      ),
    );
  }
}

class _SnowDriftPainter extends CustomPainter {
  _SnowDriftPainter({required this.opacity});

  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final back = Paint()
      ..color = const Color(0xFFDCEFEA).withValues(alpha: 0.30 * opacity);
    final front = Paint()
      ..color = const Color(0xFFFBF8EE).withValues(alpha: 0.92 * opacity);
    final p1 = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.58)
      ..cubicTo(w * 0.12, h * 0.20, w * 0.24, h * 0.30, w * 0.36, h * 0.55)
      ..cubicTo(w * 0.48, h * 0.82, w * 0.58, h * 0.18, w * 0.72, h * 0.36)
      ..cubicTo(w * 0.84, h * 0.52, w * 0.92, h * 0.30, w, h * 0.48)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(p1, back);
    final p2 = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.78)
      ..cubicTo(w * 0.10, h * 0.48, w * 0.20, h * 0.62, w * 0.32, h * 0.78)
      ..cubicTo(w * 0.44, h * 0.95, w * 0.55, h * 0.45, w * 0.68, h * 0.60)
      ..cubicTo(w * 0.80, h * 0.74, w * 0.90, h * 0.62, w, h * 0.72)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(p2, front);
  }

  @override
  bool shouldRepaint(covariant _SnowDriftPainter oldDelegate) =>
      oldDelegate.opacity != opacity;
}
