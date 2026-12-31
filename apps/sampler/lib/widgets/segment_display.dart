import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';

/// Seven-segment display rendered with CustomPainter (original implementation).
class SegmentDisplay extends StatelessWidget {
  const SegmentDisplay({
    super.key,
    required this.text,
    this.height = 58,
    this.color = SamplerColors.segment,
    this.dimColor = SamplerColors.segmentDim,
    this.glow = true,
  });

  final String text;
  final double height;
  final Color color;
  final Color dimColor;
  final bool glow;

  static double widthFor(String text, double height) {
    var width = 0.0;
    for (final ch in text.split('')) {
      if (ch == '.') {
        width += height * 0.22;
      } else if (ch == ':') {
        width += height * 0.28;
      } else if (ch == ' ') {
        width += height * 0.26;
      } else if (RegExp(r'[0-9]').hasMatch(ch)) {
        width += height * 0.62;
      } else if (ch == 'A' ||
          ch == 'b' ||
          ch == 'C' ||
          ch == 'd' ||
          ch == 'E' ||
          ch == 'F') {
        width += height * 0.62;
      } else {
        width += height * 0.62;
      }
    }
    return width;
  }

  @override
  Widget build(BuildContext context) {
    final width = widthFor(text, height) + height * 0.10;
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        height: height,
        child: CustomPaint(
          painter: _SegmentPainter(
            text: text,
            color: color,
            dimColor: dimColor,
            glow: glow,
          ),
        ),
      ),
    );
  }
}

class _SegmentPainter extends CustomPainter {
  _SegmentPainter({
    required this.text,
    required this.color,
    required this.dimColor,
    required this.glow,
  });

  final String text;
  final Color color;
  final Color dimColor;
  final bool glow;

  // Bit index: 0=a, 1=b, 2=c, 3=d, 4=e, 5=f, 6=g.
  static const Map<String, int> _glyphs = {
    '0': 0x3F, // a b c d e f
    '1': 0x06, // b c
    '2': 0x5B, // a b g e d
    '3': 0x4F, // a b c d g
    '4': 0x66, // f g b c
    '5': 0x6D, // a f g c d
    '6': 0x7D, // a f g e c d
    '7': 0x07, // a b c
    '8': 0x7F,
    '9': 0x6F,
    'A': 0x77,
    'b': 0x7C,
    'C': 0x39,
    'd': 0x5E,
    'E': 0x79,
    'F': 0x71,
    '-': 0x40,
    '_': 0x08,
  };

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final gap = h * 0.035;
    var x = h * 0.05;
    for (final ch in text.split('')) {
      if (ch == '.') {
        _drawDot(
            canvas, Offset(x + h * 0.07, h - h * 0.10), h * 0.085, color, glow);
        x += h * 0.22;
        continue;
      }
      if (ch == ':') {
        _drawDot(
            canvas, Offset(x + h * 0.10, h * 0.36), h * 0.075, color, glow);
        _drawDot(
            canvas, Offset(x + h * 0.10, h * 0.70), h * 0.075, color, glow);
        x += h * 0.28;
        continue;
      }
      if (ch == ' ') {
        x += h * 0.26;
        continue;
      }
      final mask = _glyphs[ch] ?? 0;
      final cellW = h * 0.62;
      final left = x;
      final right = x + cellW;
      final top = 0.0;
      final mid = h * 0.5;
      final bottom = h;
      final m = h * 0.08;
      final segs = <int, List<Offset>>{
        0: [
          Offset(left + m + gap, top + gap),
          Offset(right - m - gap, top + gap)
        ],
        1: [
          Offset(right - gap, top + m + gap),
          Offset(right - gap, mid - gap * 0.5)
        ],
        2: [
          Offset(right - gap, mid + gap * 0.5),
          Offset(right - gap, bottom - m - gap)
        ],
        3: [
          Offset(left + m + gap, bottom - gap),
          Offset(right - m - gap, bottom - gap)
        ],
        4: [
          Offset(left + gap, mid + gap * 0.5),
          Offset(left + gap, bottom - m - gap)
        ],
        5: [
          Offset(left + gap, top + m + gap),
          Offset(left + gap, mid - gap * 0.5)
        ],
        6: [Offset(left + m + gap, mid), Offset(right - m - gap, mid)],
      };
      final stroke = h * 0.095;
      _drawSegmentSet(canvas, segs, 0x7F, dimColor, stroke, 0.16, false);
      _drawSegmentSet(canvas, segs, mask, color, stroke, 1.0, glow);
      x += cellW;
    }
  }

  void _drawSegmentSet(
    Canvas canvas,
    Map<int, List<Offset>> segs,
    int mask,
    Color color,
    double stroke,
    double opacity, [
    bool withGlow = false,
  ]) {
    final paint = Paint()
      ..color = color.withValues(alpha: opacity)
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final glowPaint = withGlow
        ? (Paint()
          ..color = color.withValues(alpha: 0.55)
          ..strokeWidth = stroke * 1.15
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5))
        : null;
    for (var bit = 0; bit < 7; bit++) {
      if ((mask & (1 << bit)) == 0) continue;
      final seg = segs[bit]!;
      if (glowPaint != null) canvas.drawLine(seg[0], seg[1], glowPaint);
      canvas.drawLine(seg[0], seg[1], paint);
    }
  }

  void _drawDot(
      Canvas canvas, Offset center, double radius, Color color, bool glow) {
    if (glow) {
      final glowPaint = Paint()
        ..color = color.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
      canvas.drawCircle(center, radius * 1.1, glowPaint);
    }
    canvas.drawCircle(center, radius, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _SegmentPainter oldDelegate) {
    return oldDelegate.text != text ||
        oldDelegate.color != color ||
        oldDelegate.dimColor != dimColor ||
        oldDelegate.glow != glow;
  }
}

/// Compact bar meter used inside the panel display.
class LevelBars extends StatelessWidget {
  const LevelBars(
      {super.key, required this.level, this.bars = 14, this.height = 28});

  final double level;
  final int bars;
  final double height;

  @override
  Widget build(BuildContext context) {
    final normalized = (level.clamp(0.0, 1.0) * bars).round();
    return SizedBox(
      height: height,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(bars, (i) {
          final active = i < normalized;
          final barHeight = height * (0.30 + 0.70 * (i + 1) / bars);
          return Container(
            width: 3,
            height: barHeight,
            margin: const EdgeInsets.only(right: 3),
            decoration: BoxDecoration(
              color: active
                  ? SamplerColors.segment
                  : SamplerColors.segment.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(1),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: SamplerColors.segment.withValues(alpha: 0.5),
                        blurRadius: 4,
                      )
                    ]
                  : null,
            ),
          );
        }),
      ),
    );
  }
}

/// Small LED indicator dot.
class LedDot extends StatelessWidget {
  const LedDot(
      {super.key,
      required this.on,
      this.size = 7,
      this.color = SamplerColors.segment});

  final bool on;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? color : SamplerColors.ink.withValues(alpha: 0.35),
        boxShadow: on
            ? [
                BoxShadow(
                  color: color.withValues(alpha: 0.65),
                  blurRadius: math.max(4, size * 0.9),
                  spreadRadius: size * 0.1,
                )
              ]
            : null,
      ),
    );
  }
}
