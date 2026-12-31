import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Gothic calligraphic numerals that reproduce the look of the reference
/// hardware display: blackletter digits with a bright red bevel, dark
/// extrusion, stencil cuts, diamond separators and dim ghost digits behind.
///
/// The typeface is UnifrakturCook (OFL); all lighting/bevel/stencil work is an
/// original CustomPainter implementation.
class GothicDisplay extends StatelessWidget {
  const GothicDisplay({
    super.key,
    required this.text,
    this.height = 82,
    this.showDiamonds = true,
    this.ghosts = true,
    this.glow = true,
  });

  final String text;
  final double height;
  final bool showDiamonds;
  final bool ghosts;
  final bool glow;

  static const digitWidthFactor = 0.64;
  static const dotWidthFactor = 0.20;
  static const spaceWidthFactor = 0.24;

  static double widthFor(String text, double height,
      {bool showDiamonds = true}) {
    var w = 0.0;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (ch == '.') {
        w += height * dotWidthFactor;
      } else if (ch == ' ') {
        w += height * spaceWidthFactor;
      } else {
        w += height * digitWidthFactor;
      }
    }
    return w + height * 0.06;
  }

  @override
  Widget build(BuildContext context) {
    final width = widthFor(text, height, showDiamonds: showDiamonds);
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        height: height,
        child: CustomPaint(
          painter: _GothicDisplayPainter(
            text: text,
            showDiamonds: showDiamonds,
            ghosts: ghosts,
            glow: glow,
          ),
        ),
      ),
    );
  }
}

class _GothicDisplayPainter extends CustomPainter {
  _GothicDisplayPainter({
    required this.text,
    required this.showDiamonds,
    required this.ghosts,
    required this.glow,
  });

  final String text;
  final bool showDiamonds;
  final bool ghosts;
  final bool glow;

  // Noel edition: warm golden fairy-light digits instead of medieval red.
  static const _redBright = Color(0xFFFFF3C4);
  static const _red = Color(0xFFFFC857);
  static const _redDeep = Color(0xFFD9942B);
  static const _extrudeNear = Color(0xFF5A3410);
  static const _extrudeFar = Color(0xFF2C1908);
  static const _cutColor = Color(0xFF0B0D0A);
  static const _ghost = Color(0xFF251B0E);
  static const _ghostHi = Color(0xFF352713);

  // Normalised stencil cuts per glyph (x0, y0, x1, y1) inside the glyph box.
  static const Map<String, List<List<double>>> _cuts = {
    '0': [
      [0.80, 0.36, 1.02, 0.41],
      [0.00, 0.58, 0.22, 0.63],
    ],
    '1': [
      [0.34, 0.38, 0.74, 0.43],
      [0.38, 0.72, 0.70, 0.77],
    ],
    '2': [
      [0.48, 0.25, 0.86, 0.31],
      [0.18, 0.70, 0.58, 0.76],
    ],
    '3': [
      [0.62, 0.30, 0.92, 0.34],
      [0.10, 0.64, 0.42, 0.69],
    ],
    '4': [
      [0.16, 0.44, 0.42, 0.49],
      [0.64, 0.68, 0.95, 0.72],
    ],
    '5': [
      [0.52, 0.24, 0.86, 0.29],
      [0.16, 0.70, 0.52, 0.75],
    ],
    '6': [
      [0.26, 0.46, 0.52, 0.51],
      [0.66, 0.62, 0.98, 0.67],
    ],
    '7': [
      [0.42, 0.24, 0.78, 0.29],
      [0.34, 0.60, 0.68, 0.65],
    ],
    '8': [
      [0.62, 0.28, 0.94, 0.33],
      [0.06, 0.62, 0.38, 0.67],
    ],
    '9': [
      [0.70, 0.38, 1.00, 0.43],
      [0.12, 0.56, 0.42, 0.61],
    ],
  };

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final u = h / 80.0;
    final fontSize = h * 1.15;
    var x = h * 0.03;

    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (ch == ' ') {
        x += h * GothicDisplay.spaceWidthFactor;
        continue;
      }
      if (ch == '.') {
        final cellW = h * GothicDisplay.dotWidthFactor;
        _drawDiamond(canvas, Offset(x + cellW * 0.5, h * 0.80), h * 0.10, u);
        x += cellW;
        continue;
      }

      final cellW = h * GothicDisplay.digitWidthFactor;
      final tp = _layout(ch, _style(fontSize, const Color(0xFFFFFFFF)));
      final dx = x + (cellW - tp.width) / 2;
      final dy = (h - tp.height) / 2;

      // Unlit ghost digit behind the active glyph (like the dark segments of
      // the hardware display that peek out around the lit numeral).
      if (ghosts) {
        final ghost = _layout('8', _style(fontSize, _ghost));
        final gx = x + (cellW - ghost.width) / 2;
        final gy = (h - ghost.height) / 2;
        ghost.paint(canvas, Offset(gx - 1.0 * u, gy + 1.0 * u));
        final ghostHi = _layout('8', _style(fontSize, _ghostHi));
        ghostHi.paint(canvas, Offset(gx, gy));
      }

      // Dark 3D extrusion.
      final far = _layout(ch, _style(fontSize, _extrudeFar));
      far.paint(canvas, Offset(dx + 2.6 * u, dy + 2.8 * u));
      final near = _layout(ch, _style(fontSize, _extrudeNear));
      near.paint(canvas, Offset(dx + 1.3 * u, dy + 1.4 * u));

      // Lit face with a diagonal red gradient and a soft glow.
      final rect = Rect.fromLTWH(dx, dy, tp.width, tp.height);
      final shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [_redBright, _red, _redDeep],
        stops: [0.0, 0.48, 1.0],
      ).createShader(rect);
      final face = _layout(
        ch,
        _style(fontSize, const Color(0xFFFFFFFF),
            shader: shader, glowBlur: glow ? 5.5 * u : 0),
      );
      face.paint(canvas, Offset(dx, dy));

      // Stencil cuts across the strokes.
      final cuts = _cuts[ch] ?? _cuts['0']!;
      final box = Rect.fromLTRB(dx, dy, dx + tp.width, dy + tp.height);
      final cutPaint = Paint()
        ..color = _cutColor
        ..strokeWidth = math.max(1.6, 2.7 * u)
        ..strokeCap = StrokeCap.butt;
      for (final cut in cuts) {
        final p0 = Offset(
            box.left + cut[0] * box.width, box.top + cut[1] * box.height);
        final p1 = Offset(
            box.left + cut[2] * box.width, box.top + cut[3] * box.height);
        canvas.drawLine(p0, p1, cutPaint);
      }

      x += cellW;
    }
  }

  TextPainter _layout(String ch, TextStyle style) {
    return TextPainter(
      text: TextSpan(text: ch, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
  }

  TextStyle _style(
    double fontSize,
    Color color, {
    Shader? shader,
    double glowBlur = 0,
  }) {
    return TextStyle(
      fontFamily: 'UnifrakturCook',
      fontSize: fontSize,
      height: 1.0,
      color: shader == null ? color : null,
      foreground: shader == null ? null : (Paint()..shader = shader),
      shadows: glowBlur > 0
          ? [
              Shadow(
                color: _red.withValues(alpha: 0.55),
                blurRadius: glowBlur,
              ),
            ]
          : null,
    );
  }

  void _drawDiamond(Canvas canvas, Offset center, double radius, double u) {
    Path diamond(Offset c, double r) {
      return Path()
        ..moveTo(c.dx, c.dy - r)
        ..lineTo(c.dx + r * 0.78, c.dy)
        ..lineTo(c.dx, c.dy + r)
        ..lineTo(c.dx - r * 0.78, c.dy)
        ..close();
    }

    canvas.drawPath(
      diamond(center + Offset(1.6 * u, 1.8 * u), radius),
      Paint()..color = _extrudeNear,
    );
    final rect = Rect.fromCircle(center: center, radius: radius);
    final shader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [_redBright, _red, _redDeep],
    ).createShader(rect);
    canvas.drawPath(diamond(center, radius), Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(covariant _GothicDisplayPainter oldDelegate) {
    return oldDelegate.text != text ||
        oldDelegate.showDiamonds != showDiamonds ||
        oldDelegate.ghosts != ghosts ||
        oldDelegate.glow != glow;
  }
}
