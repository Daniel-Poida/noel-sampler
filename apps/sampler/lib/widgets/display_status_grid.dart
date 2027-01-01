import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Original EP-1320 fixed 3x4 status icon block on the left edge of the
/// display (60-icon "super segment" map). It is not a menu: each slot is a
/// fixed indicator that lights up when its hardware condition is true.
///
/// Layout, top to bottom:
///   col 1: BATTERY, MUTO, CLAVES MODE, FAEDR (automation)
///   col 2: FAEDR VALUE highest / high / low / lowest (one lit per level)
///   col 3: GROUP A / B / C / D (active group lit)
class DisplayStatusGrid extends StatelessWidget {
  const DisplayStatusGrid({
    super.key,
    required this.activeGroup,
    required this.clavesActive,
    required this.muteActive,
    required this.faderValue,
  });

  final int activeGroup;
  final bool clavesActive;
  final bool muteActive;
  final double faderValue;

  @override
  Widget build(BuildContext context) {
    // The four fader-value icons read the current fader level in quarters:
    // >=75% highest, >=50% high, >=25% low, below lowest.
    final level = faderValue.clamp(0.0, 1.0);
    final bucket = level >= 0.75
        ? 0
        : level >= 0.5
            ? 1
            : level >= 0.25
                ? 2
                : 3;
    final tiles = <_StatusTile>[
      const _StatusTile(_StatusGlyph.battery, 'battery', 'battery', lit: true),
      _StatusTile(
          _StatusGlyph.faedrHighest, 'faedr-highest', 'fader value highest',
          lit: bucket == 0),
      _StatusTile(_StatusGlyph.groupA, 'group-a', 'group A',
          lit: activeGroup == 0, group: 0),
      _StatusTile(_StatusGlyph.muto, 'muto', 'muto', lit: muteActive),
      _StatusTile(_StatusGlyph.faedrHigh, 'faedr-high', 'fader value high',
          lit: bucket == 1),
      _StatusTile(_StatusGlyph.groupB, 'group-b', 'group B',
          lit: activeGroup == 1, group: 1),
      _StatusTile(_StatusGlyph.clavesMode, 'claves-mode', 'keys mode',
          lit: clavesActive),
      _StatusTile(_StatusGlyph.faedrLow, 'faedr-low', 'fader value low',
          lit: bucket == 2),
      _StatusTile(_StatusGlyph.groupC, 'group-c', 'group C',
          lit: activeGroup == 2, group: 2),
      const _StatusTile(
          _StatusGlyph.faedrAutomation, 'faedr-automation', 'fader automation',
          lit: false),
      _StatusTile(
          _StatusGlyph.faedrLowest, 'faedr-lowest', 'fader value lowest',
          lit: bucket == 3),
      _StatusTile(_StatusGlyph.groupD, 'group-d', 'group D',
          lit: activeGroup == 3, group: 3),
    ];
    return SizedBox(
      width: 144,
      height: 208,
      child: GridView.count(
        crossAxisCount: 3,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
        childAspectRatio: 1.05,
        children: [
          for (final tile in tiles)
            Semantics(
              label: '${tile.semantics}: ${tile.lit ? 'lit' : 'off'}',
              child: CustomPaint(
                key: ValueKey(
                    'hw-status-${tile.keyName}-${tile.lit ? 'on' : 'off'}'),
                painter: _StatusGlyphPainter(tile),
              ),
            ),
        ],
      ),
    );
  }
}

enum _StatusGlyph {
  battery,
  muto,
  clavesMode,
  faedrAutomation,
  faedrHighest,
  faedrHigh,
  faedrLow,
  faedrLowest,
  groupA,
  groupB,
  groupC,
  groupD,
}

class _StatusTile {
  const _StatusTile(this.glyph, this.keyName, this.semantics,
      {required this.lit, this.group = 0});

  final _StatusGlyph glyph;
  final String keyName;
  final String semantics;
  final bool lit;
  final int group;
}

class _StatusGlyphPainter extends CustomPainter {
  _StatusGlyphPainter(this.tile);

  final _StatusTile tile;

  // Noel status palette: warm gold, berry red, fir green, ice blue, snow cream.
  static const _cream = Color(0xFFF7EFDD);
  static const _bone = Color(0xFFFFFAF0);
  static const _tan = Color(0xFFFFC857);
  static const _orange = Color(0xFFFFA94D);
  static const _blue = Color(0xFF7FD4F0);
  static const _red = Color(0xFFE8503F);
  static const _redDeep = Color(0xFFC92F2B);
  static const _olive = Color(0xFF57C58A);
  static const _pine = Color(0xFF3F9471);
  static const _pineDeep = Color(0xFF1F5E47);
  static const _cocoa = Color(0xFF6B3520);
  static const _ink = Color(0xFF0E1B15);

  double get _lit => tile.lit ? 1.0 : 0.17;

  Color _c(Color color) => color.withValues(alpha: _lit);

  Color _ca(Color color, double alpha) =>
      color.withValues(alpha: _lit * alpha.clamp(0.0, 1.0));

  Paint _fill(Color color) => Paint()..color = _c(color);

  Paint _stroke(Color color, double width) => Paint()
    ..color = _c(color)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  Path _starPath(Offset c, double outer, double inner, {int points = 5}) {
    final p = Path();
    for (var i = 0; i < points * 2; i++) {
      final r = i.isEven ? outer : inner;
      final a = -math.pi / 2 + i * math.pi / points;
      final pt = Offset(c.dx + math.cos(a) * r, c.dy + math.sin(a) * r);
      if (i == 0) {
        p.moveTo(pt.dx, pt.dy);
      } else {
        p.lineTo(pt.dx, pt.dy);
      }
    }
    p.close();
    return p;
  }

  void _sparkle(Canvas canvas, Offset c, double r, Color color) {
    canvas.drawPath(
      _starPath(c, r, r * 0.34, points: 4),
      _fill(color),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    switch (tile.glyph) {
      case _StatusGlyph.battery:
        _paintBattery(canvas, w, h);
        break;
      case _StatusGlyph.muto:
        _paintMuto(canvas, w, h);
        break;
      case _StatusGlyph.clavesMode:
        _paintClavesMode(canvas, w, h);
        break;
      case _StatusGlyph.faedrAutomation:
        _paintFaedrAutomation(canvas, w, h);
        break;
      case _StatusGlyph.faedrHighest:
        _paintFaedrTree(canvas, w, h, _tan, 0.42);
        break;
      case _StatusGlyph.faedrHigh:
        _paintFaedrTree(canvas, w, h, _orange, 0.58);
        break;
      case _StatusGlyph.faedrLow:
        _paintFaedrTree(canvas, w, h, _blue, 0.74);
        break;
      case _StatusGlyph.faedrLowest:
        _paintFaedrTree(canvas, w, h, _red, 0.90);
        break;
      case _StatusGlyph.groupA:
      case _StatusGlyph.groupB:
      case _StatusGlyph.groupC:
      case _StatusGlyph.groupD:
        _paintGroup(canvas, w, h, tile.group);
        break;
    }
  }

  /// BATTERY (always lit) — a berry-red Christmas candle with a snow cap,
  /// holly leaves and a glowing golden flame on a small brass saucer.
  void _paintBattery(Canvas canvas, double w, double h) {
    final cx = w * 0.50;
    // Warm halo behind the flame.
    canvas.drawCircle(
        Offset(cx, h * 0.25), w * 0.22, Paint()..color = _ca(_tan, 0.28));
    // Brass saucer with holly sprig.
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.18, h * 0.82, w * 0.64, h * 0.075),
            Radius.circular(w * 0.04)),
        _fill(_tan));
    // Holly leaves.
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(cx + side * w * 0.21, h * 0.78);
      canvas.rotate(side * 0.55);
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset.zero, width: w * 0.25, height: h * 0.10),
          _fill(_pine));
      canvas.restore();
    }
    canvas.drawCircle(Offset(cx - w * 0.10, h * 0.80), w * 0.045, _fill(_red));
    canvas.drawCircle(
        Offset(cx + w * 0.06, h * 0.79), w * 0.04, _fill(_redDeep));
    // Candle body (berry red) + wax drips.
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.36, h * 0.42, w * 0.28, h * 0.39),
            Radius.circular(w * 0.045)),
        _fill(_red));
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.36, h * 0.42, w * 0.28, h * 0.09),
            Radius.circular(w * 0.04)),
        _fill(_bone));
    canvas.drawCircle(Offset(w * 0.41, h * 0.50), w * 0.05, _fill(_bone));
    canvas.drawCircle(Offset(w * 0.59, h * 0.49), w * 0.04, _fill(_bone));
    // Wick.
    canvas.drawLine(
        Offset(cx, h * 0.42), Offset(cx, h * 0.37), _stroke(_cocoa, w * 0.035));
    // Flame (gold outer, snow-white core).
    final flame = Path()
      ..moveTo(cx, h * 0.10)
      ..cubicTo(w * 0.63, h * 0.23, w * 0.61, h * 0.33, cx, h * 0.38)
      ..cubicTo(w * 0.39, h * 0.33, w * 0.37, h * 0.23, cx, h * 0.10)
      ..close();
    canvas.drawPath(flame, _fill(_tan));
    final inner = Path()
      ..moveTo(cx, h * 0.21)
      ..cubicTo(w * 0.55, h * 0.27, w * 0.54, h * 0.32, cx, h * 0.35)
      ..cubicTo(w * 0.46, h * 0.32, w * 0.45, h * 0.27, cx, h * 0.21)
      ..close();
    canvas.drawPath(inner, _fill(_bone));
    _sparkle(canvas, Offset(w * 0.76, h * 0.24), w * 0.055, _tan);
  }

  /// MUTO — a golden Christmas bell crossed by a berry-red mute slash with a
  /// small red bow on top.
  void _paintMuto(Canvas canvas, double w, double h) {
    final cx = w * 0.5;
    // Bow loops.
    final bow = Paint()
      ..color = _c(_red)
      ..style = PaintingStyle.fill;
    for (final side in [-1.0, 1.0]) {
      final loop = Path()
        ..moveTo(cx, h * 0.22)
        ..cubicTo(cx + side * w * 0.10, h * 0.10, cx + side * w * 0.24,
            h * 0.11, cx + side * w * 0.19, h * 0.22)
        ..cubicTo(cx + side * w * 0.16, h * 0.27, cx + side * w * 0.06,
            h * 0.26, cx, h * 0.22)
        ..close();
      canvas.drawPath(loop, bow);
    }
    canvas.drawCircle(Offset(cx, h * 0.22), w * 0.055, _fill(_redDeep));
    // Bell dome.
    final bell = Path()
      ..moveTo(w * 0.22, h * 0.70)
      ..cubicTo(w * 0.28, h * 0.56, w * 0.28, h * 0.30, cx, h * 0.27)
      ..cubicTo(w * 0.72, h * 0.30, w * 0.72, h * 0.56, w * 0.78, h * 0.70)
      ..quadraticBezierTo(w * 0.80, h * 0.75, w * 0.72, h * 0.75)
      ..lineTo(w * 0.28, h * 0.75)
      ..quadraticBezierTo(w * 0.20, h * 0.75, w * 0.22, h * 0.70)
      ..close();
    canvas.drawPath(bell, _fill(_tan));
    canvas.drawPath(bell, _stroke(const Color(0xFFD79B2E), w * 0.035));
    // Bell highlight and clapper.
    canvas.drawArc(
        Rect.fromCircle(
            center: Offset(cx - w * 0.06, h * 0.50), radius: w * 0.16),
        math.pi * 1.05,
        math.pi * 0.55,
        false,
        _stroke(_bone, w * 0.045));
    canvas.drawCircle(Offset(cx, h * 0.80), w * 0.075, _fill(_redDeep));
    canvas.drawCircle(Offset(cx, h * 0.80), w * 0.035, _fill(_cream));
    // Red mute slash (with dark backing so it reads on the gold bell).
    final slash = Offset(w * 0.20, h * 0.24);
    final slashEnd = Offset(w * 0.80, h * 0.84);
    canvas.drawLine(slash, slashEnd, _stroke(_ink, w * 0.13));
    canvas.drawLine(slash, slashEnd, _stroke(_red, w * 0.085));
  }

  /// KEYS mode — three candy-cane keys with red stripes and a gold star.
  void _paintClavesMode(Canvas canvas, double w, double h) {
    const tops = [0.28, 0.20, 0.32];
    for (var i = 0; i < 3; i++) {
      final x = w * (0.27 + i * 0.23);
      final top = h * tops[i];
      final bottom = h * 0.86;
      final barW = w * 0.15;
      final barRect = RRect.fromRectAndRadius(
          Rect.fromLTRB(x - barW / 2, top, x + barW / 2, bottom),
          Radius.circular(barW / 2));
      canvas.drawRRect(barRect, _fill(_bone));
      canvas.save();
      canvas.clipRRect(barRect);
      final stripe = _stroke(_red, barW * 0.42);
      for (double y = top - barW; y < bottom + barW; y += barW * 1.05) {
        canvas.drawLine(
            Offset(x - barW, y), Offset(x + barW, y + barW * 0.95), stripe);
      }
      canvas.restore();
      canvas.drawRRect(barRect, _stroke(_redDeep, w * 0.035));
      // Cane hook curving right at the top.
      canvas.drawArc(
          Rect.fromCircle(
              center: Offset(x + barW * 0.42, top + barW * 0.12),
              radius: barW * 0.62),
          math.pi * 0.92,
          math.pi * 0.95,
          false,
          _stroke(_red, barW * 0.45));
    }
    _sparkle(canvas, Offset(w * 0.50, h * 0.11), w * 0.11, _tan);
  }

  /// FAEDR automation — a golden Christmas star with a sparkling trail
  /// (replaces the medieval crescent moon).
  void _paintFaedrAutomation(Canvas canvas, double w, double h) {
    final starC = Offset(w * 0.62, h * 0.38);
    // Trail of fading sparkles.
    const trail = [
      [0.20, 0.82, 0.055, _tan],
      [0.30, 0.70, 0.075, _tan],
      [0.42, 0.62, 0.06, _orange],
      [0.18, 0.66, 0.035, _blue],
    ];
    for (final t in trail) {
      _sparkle(canvas, Offset(w * (t[0] as double), h * (t[1] as double)),
          w * (t[2] as double), t[3] as Color);
    }
    canvas.drawCircle(starC, w * 0.25, Paint()..color = _ca(_tan, 0.22));
    canvas.drawPath(_starPath(starC, w * 0.22, w * 0.09), _fill(_tan));
    canvas.drawPath(
        _starPath(starC, w * 0.22, w * 0.09), _stroke(_cream, w * 0.03));
    _sparkle(canvas, starC, w * 0.07, _cream);
  }

  /// FAEDR VALUE — a Christmas tree growing inside a light-green grid: the
  /// higher the fader, the larger the tree; the level colour marks the star
  /// and the baubles (gold / amber / ice / berry).
  void _paintFaedrTree(
      Canvas canvas, double w, double h, Color color, double fill) {
    final left = w * 0.11;
    final top = h * 0.10;
    final side = w * 0.78;
    final grid = Paint()
      ..color = _c(_olive)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15;
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(left, top, side, side), Radius.circular(w * 0.05)),
        grid);
    for (var i = 1; i < 4; i++) {
      final x = left + side * i / 4;
      final y = top + side * i / 4;
      canvas.drawLine(Offset(x, top + 2), Offset(x, top + side - 2), grid);
      canvas.drawLine(Offset(left + 2, y), Offset(left + side - 2, y), grid);
    }
    final cx = left + side * 0.5;
    final bottom = top + side * 0.93;
    final treeH = side * (0.24 + 0.62 * fill);
    final maxHalf = side * (0.16 + 0.19 * fill);
    final baseY = bottom - side * 0.07;
    final topY = baseY - treeH;
    // Trunk.
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(
                cx - side * 0.055, baseY - 2, side * 0.11, side * 0.11),
            Radius.circular(side * 0.02)),
        _fill(_cocoa));
    // Three pine tiers from bottom to top.
    for (var t = 0; t < 3; t++) {
      final tierBase = baseY - treeH * 0.24 * t;
      final tierTop = topY + treeH * 0.20 * t;
      final half = maxHalf * (1.0 - t * 0.24);
      final p = Path()
        ..moveTo(cx, tierTop)
        ..quadraticBezierTo(
            cx - half * 0.55, (tierTop + tierBase) * 0.5, cx - half, tierBase)
        ..quadraticBezierTo(cx, tierBase + side * 0.05, cx + half, tierBase)
        ..quadraticBezierTo(
            cx + half * 0.55, (tierTop + tierBase) * 0.5, cx, tierTop)
        ..close();
      canvas.drawPath(p, _fill(t == 1 ? _pineDeep : _pine));
      // Snow on branch tips.
      canvas.drawCircle(Offset(cx - half + side * 0.02, tierBase - side * 0.01),
          side * 0.028, _fill(_bone));
      canvas.drawCircle(Offset(cx + half - side * 0.02, tierBase - side * 0.01),
          side * 0.028, _fill(_bone));
    }
    // Level-coloured star on top and baubles on the branches.
    final starR = side * (0.075 + 0.04 * fill);
    canvas.drawPath(
        _starPath(Offset(cx, topY - starR * 0.25), starR, starR * 0.42),
        _fill(color));
    canvas.drawPath(
        _starPath(Offset(cx, topY - starR * 0.25), starR, starR * 0.42),
        _stroke(_cream, side * 0.022));
    final baubleR = side * (0.035 + 0.025 * fill);
    for (final o in [
      [cx - maxHalf * 0.46, baseY - treeH * 0.26],
      [cx + maxHalf * 0.36, baseY - treeH * 0.34],
      [cx - maxHalf * 0.22, baseY - treeH * 0.56],
      [cx + maxHalf * 0.14, baseY - treeH * 0.74],
    ]) {
      canvas.drawCircle(Offset(o[0], o[1]), baubleR, _fill(color));
      canvas.drawCircle(Offset(o[0] - baubleR * 0.3, o[1] - baubleR * 0.3),
          baubleR * 0.32, _fill(_bone));
    }
  }

  /// GROUP A–D — a Christmas bauble in the group colour with a gold cap,
  /// red ribbon and the group letter in the centre.
  void _paintGroup(Canvas canvas, double w, double h, int group) {
    const accents = [
      Color(0xFFFFC857),
      Color(0xFFE8503F),
      Color(0xFF7FD4F0),
      Color(0xFF3F9471),
    ];
    final accent = accents[group];
    final cx = w * 0.5;
    final cy = h * 0.57;
    final r = w * 0.33;
    // Colored offset shadow.
    canvas.drawCircle(Offset(cx + w * 0.06, cy + h * 0.07), r,
        Paint()..color = _ca(accent, 0.45));
    // Ribbon tails.
    final ribbon = Paint()
      ..color = _c(_red)
      ..style = PaintingStyle.fill;
    for (final side in [-1.0, 1.0]) {
      final tail = Path()
        ..moveTo(cx, h * 0.16)
        ..quadraticBezierTo(
            cx + side * w * 0.20, h * 0.07, cx + side * w * 0.17, h * 0.19)
        ..quadraticBezierTo(cx + side * w * 0.08, h * 0.20, cx, h * 0.17)
        ..close();
      canvas.drawPath(tail, ribbon);
    }
    // Gold cap and hanging loop.
    canvas.drawCircle(
        Offset(cx, h * 0.09), w * 0.065, _stroke(_tan, w * 0.045));
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(cx - w * 0.105, h * 0.14, w * 0.21, h * 0.13),
            Radius.circular(w * 0.035)),
        _fill(_tan));
    canvas.drawRect(Rect.fromLTWH(cx - w * 0.14, h * 0.25, w * 0.28, h * 0.045),
        _fill(const Color(0xFFD79B2E)));
    // Bauble body with gold rim.
    canvas.drawCircle(Offset(cx, cy), r, _fill(accent));
    canvas.drawCircle(Offset(cx, cy), r, _stroke(_tan, w * 0.045));
    // Snow-white highlight and etched snowflake dots.
    canvas.drawArc(Rect.fromCircle(center: Offset(cx, cy), radius: r * 0.72),
        math.pi * 1.06, math.pi * 0.42, false, _stroke(_bone, w * 0.055));
    _sparkle(canvas, Offset(cx + r * 0.48, cy - r * 0.42), w * 0.07, _bone);
    // Group letter.
    final letter = ['A', 'B', 'C', 'D'][group];
    final letterColor = group == 1 ? _bone : _ink;
    final tp = TextPainter(
      text: TextSpan(
        text: letter,
        style: TextStyle(
          fontFamily: 'BarlowCondensed',
          fontWeight: FontWeight.w600,
          fontSize: w * 0.46,
          height: 1.0,
          color: _c(letterColor),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(cx - tp.width / 2, cy - tp.height / 2 - h * 0.02),
    );
  }

  @override
  bool shouldRepaint(covariant _StatusGlyphPainter oldDelegate) {
    return oldDelegate.tile.glyph != tile.glyph ||
        oldDelegate.tile.lit != tile.lit ||
        oldDelegate.tile.group != tile.group;
  }
}
