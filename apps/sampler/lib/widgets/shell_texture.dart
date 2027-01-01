import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:material_ui/material_ui.dart';

/// Flocked deep-fir green body colour of the Noel shell.
const List<Color> kShellGradient = [
  Color(0xFF3E8467),
  Color(0xFF2A6B52),
  Color(0xFF2A6B52),
  Color(0xFF174535),
];

/// Full-bleed pine shell backdrop with sandblasted grain, snow dust and
/// frosted snowflakes.
class ShellBackdrop extends StatelessWidget {
  const ShellBackdrop({
    super.key,
    this.colors = kShellGradient,
    this.stops = const [0.0, 0.25, 0.74, 1.0],
    this.begin = Alignment.topLeft,
    this.end = Alignment.bottomRight,
  });

  final List<Color> colors;
  final List<double> stops;
  final Alignment begin;
  final Alignment end;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: begin,
              end: end,
              colors: colors,
              stops: stops,
            ),
          ),
        ),
        const ShellNoiseOverlay(),
      ],
    );
  }
}

/// Scaled copy of the flocked shell texture for the docked Studio pane.
/// Paints the very same grain, snow dust, snowflakes and mottling at the
/// hardware canvas scale so the texture grain size matches the sampler panel
/// pixel-for-pixel, while the custom gradient continues the panel's right-edge
/// tone at the seam.
class ScaledShellBackdrop extends StatelessWidget {
  const ScaledShellBackdrop({
    super.key,
    required this.scale,
    this.colors = kShellGradient,
    this.stops = const [0.0, 0.25, 0.74, 1.0],
    this.begin = Alignment.topLeft,
    this.end = Alignment.bottomRight,
  });

  final double scale;
  final List<Color> colors;
  final List<double> stops;
  final Alignment begin;
  final Alignment end;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final s = scale <= 0 ? 1.0 : scale;
        final logicalW = constraints.maxWidth / s;
        final logicalH = constraints.maxHeight / s;
        return ClipRect(
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: logicalW,
            maxWidth: logicalW,
            minHeight: logicalH,
            maxHeight: logicalH,
            child: Transform.scale(
              scale: s,
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: logicalW,
                height: logicalH,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: begin,
                          end: end,
                          colors: colors,
                          stops: stops,
                        ),
                      ),
                    ),
                    const ShellNoiseOverlay(),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Deterministic pine-sandblast grain, falling-snow dust and snowflakes.
class ShellNoiseOverlay extends StatelessWidget {
  const ShellNoiseOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _ShellNoisePainter());
  }
}

class _Flake {
  const _Flake(
      this.center, this.radius, this.rotation, this.alpha, this.stroke);
  final Offset center;
  final double radius;
  final double rotation;
  final double alpha;
  final double stroke;
}

class _ShellNoisePainter extends CustomPainter {
  static Size? _cachedSize;
  static List<Offset> _dark = const [];
  static List<Offset> _light = const [];
  static List<Offset> _mid = const [];
  static List<Offset> _pores = const [];
  static List<_Flake> _flakes = const [];
  static List<Offset> _snow = const [];
  static List<double> _snowR = const [];

  static void _ensureCache(Size size) {
    if (_cachedSize == size) return;
    _cachedSize = size;
    final rnd = math.Random(1320);
    final dark = <Offset>[];
    final light = <Offset>[];
    final mid = <Offset>[];
    for (var i = 0; i < 24000; i++) {
      final p =
          Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      final t = rnd.nextDouble();
      final delta = 0.9 + rnd.nextDouble() * 1.6;
      if (t < 0.44) {
        light.add(p);
        dark.add(p + Offset(delta, delta));
      } else if (t < 0.84) {
        dark.add(p);
        light.add(p - Offset(delta, delta));
      } else {
        mid.add(p);
        dark.add(p + Offset(delta * 0.8, delta * 0.8));
      }
    }
    final pores = <Offset>[
      for (var i = 0; i < 30000; i++)
        Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height)
    ];
    // Soft snow dust / flocking embedded in the pine surface.
    final snow = <Offset>[];
    final snowR = <double>[];
    for (var i = 0; i < 900; i++) {
      snow.add(Offset(
          rnd.nextDouble() * size.width, rnd.nextDouble() * size.height));
      snowR.add(1.0 + rnd.nextDouble() * rnd.nextDouble() * 3.4);
    }
    // Large frosted snowflakes, deliberately sparse and low-contrast.
    final flakes = <_Flake>[];
    final spots = <Offset>[
      Offset(size.width * 0.08, 820),
      Offset(size.width * 0.92, 700),
      Offset(size.width * 0.10, 1400),
      Offset(size.width * 0.84, 1500),
      Offset(size.width * 0.52, 45),
      Offset(size.width * 0.18, 430),
      Offset(size.width * 0.62, 1590),
      Offset(size.width * 0.34, 1555),
      Offset(size.width * 0.94, 1180),
      Offset(size.width * 0.04, 1100),
      Offset(size.width * 0.47, 760),
      Offset(size.width * 0.73, 760),
    ];
    for (var i = 0; i < 28; i++) {
      final base = i < spots.length
          ? spots[i]
          : Offset(
              rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      final jitter =
          Offset((rnd.nextDouble() - 0.5) * 70, (rnd.nextDouble() - 0.5) * 70);
      final small = i < spots.length ? 1.0 : 0.55;
      flakes.add(_Flake(
        base + jitter,
        (36 + rnd.nextDouble() * 66) * small,
        rnd.nextDouble() * math.pi,
        0.06 + rnd.nextDouble() * 0.07,
        1.6 + rnd.nextDouble() * 1.4,
      ));
    }
    // Small gold stars tucked between the flakes.
    _dark = dark;
    _light = light;
    _mid = mid;
    _pores = pores;
    _flakes = flakes;
    _snow = snow;
    _snowR = snowR;
  }

  void _paintFlake(Canvas canvas, _Flake f) {
    final stroke = Paint()
      ..color = const Color(0xFFF4FBF4).withValues(alpha: f.alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = f.stroke
      ..strokeCap = StrokeCap.round;
    final r = f.radius;
    for (var i = 0; i < 6; i++) {
      final a = f.rotation + i * math.pi / 3;
      final dir = Offset(math.cos(a), math.sin(a));
      final nrm = Offset(-dir.dy, dir.dx);
      final tip = f.center + dir * r;
      canvas.drawLine(f.center, tip, stroke);
      for (final t in const [0.55, 0.82]) {
        final base = f.center + dir * (r * t);
        final len = r * (t < 0.6 ? 0.27 : 0.16);
        canvas.drawLine(base, base + (dir * 0.6 + nrm * 0.8) * len, stroke);
        canvas.drawLine(base, base + (dir * 0.6 - nrm * 0.8) * len, stroke);
      }
    }
    canvas.drawCircle(
        f.center,
        f.stroke * 2.0,
        Paint()
          ..color = const Color(0xFFF4FBF4).withValues(alpha: f.alpha * 1.15));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(1321);

    // Broad, very soft tonal mottling (pressed-fibre shell look).
    for (var i = 0; i < 16; i++) {
      final c =
          Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      final r = 110 + rnd.nextDouble() * 240;
      final light = i.isEven;
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            light
                ? const Color(0xFFB8E4C9).withValues(alpha: 0.065)
                : Colors.black.withValues(alpha: 0.07),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: c, radius: r));
      canvas.drawCircle(c, r, paint);
    }

    _ensureCache(size);
    for (final f in _flakes) {
      _paintFlake(canvas, f);
    }

    Paint speck(Color color, double width) => Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    // Coarse sandblasted pine relief: dipped highlights and shadows.
    canvas.drawPoints(PointMode.points, _dark,
        speck(Colors.black.withValues(alpha: 0.17), 2.3));
    canvas.drawPoints(PointMode.points, _light,
        speck(const Color(0xFFD5F0DD).withValues(alpha: 0.10), 2.1));
    canvas.drawPoints(PointMode.points, _mid,
        speck(const Color(0xFF0F3426).withValues(alpha: 0.18), 2.0));
    // Fine dark pores.
    canvas.drawPoints(PointMode.points, _pores,
        speck(Colors.black.withValues(alpha: 0.11), 1.4));
    // Snow flocking.
    for (var i = 0; i < _snow.length; i++) {
      final warm = i % 5 == 0;
      canvas.drawCircle(
        _snow[i],
        _snowR[i],
        Paint()
          ..color = (warm ? const Color(0xFFFFF0C2) : const Color(0xFFFFFFFF))
              .withValues(alpha: warm ? 0.20 : 0.16),
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
