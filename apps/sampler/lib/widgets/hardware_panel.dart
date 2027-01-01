import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/sampler_backend.dart';
import '../core/starter_kit.dart';
import 'brand_mark.dart';
import 'display_status_grid.dart';
import 'gothic_display.dart';
import 'group_key_face.dart';
import 'math_symbol.dart';
import 'shell_texture.dart';
import 'segment_display.dart';
import 'xmas_decor.dart';

/// Fixed logical canvas of the reference hardware panel (portrait 176 x 240 mm).
const double kHardwareCanvasWidth = 1200;
const double kHardwareCanvasHeight = 1659;
const double kHardwareAspect = kHardwareCanvasWidth / kHardwareCanvasHeight;

// Noel edition palette: deep fir green, snow ivory, berry red and gold.
const _olive = Color(0xFF2A6B52);
const _oliveLight = Color(0xFF3E8467);
const _oliveDark = Color(0xFF174535);
const _red = Color(0xFFD64238);
const _redBright = Color(0xFFEA5948);
const _bone = Color(0xFFF7EFDD);
const _cream = Color(0xFFF6EDDD);
const _ink = Color(0xFF14251E);
const _screenOrange = Color(0xFFE8503F);
const _snow = Color(0xFFFFFAF0);
const _gold = Color(0xFFFFC857);
const _holly = Color(0xFF2E7A58);

/// Clean K.O.-style technical sans for every control name and caption; the
/// brand wordmark keeps Mountains of Christmas (Apache 2.0), and GothicDisplay
/// retains UnifrakturCook for the large golden BPM numerals only.
const _labelFont = 'BarlowCondensed';

class HardwarePanel extends StatefulWidget {
  const HardwarePanel({
    super.key,
    required this.telemetry,
    required this.activeGroup,
    required this.padNames,
    required this.modeLabel,
    required this.ribbonLabel,
    required this.knobXNorm,
    required this.knobYNorm,
    required this.masterValue,
    required this.faderValue,
    required this.codexLit,
    required this.clavesActive,
    required this.alteroActive,
    required this.faedrActive,
    required this.muteActive,
    required this.freeTime,
    required this.onGroupSelected,
    required this.onPadDown,
    required this.onPadUp,
    required this.onKnobXDelta,
    required this.onKnobYDelta,
    required this.onMasterGainDelta,
    required this.onFaderChanged,
    required this.onCommand,
  });

  final SamplerTelemetry telemetry;
  final int activeGroup;
  final List<List<String>> padNames;
  final String modeLabel;
  final String ribbonLabel;
  final double knobXNorm;
  final double knobYNorm;
  final double masterValue;
  final double faderValue;
  final bool codexLit;
  final bool clavesActive;
  final bool alteroActive;
  final bool faedrActive;
  final bool muteActive;
  final bool freeTime;
  final ValueChanged<int> onGroupSelected;
  final void Function(int pad, double pressure) onPadDown;
  final ValueChanged<int> onPadUp;
  final ValueChanged<double> onKnobXDelta;
  final ValueChanged<double> onKnobYDelta;
  final ValueChanged<double> onMasterGainDelta;
  final ValueChanged<double> onFaderChanged;
  final ValueChanged<String> onCommand;

  @override
  State<HardwarePanel> createState() => _HardwarePanelState();
}

class _HardwarePanelState extends State<HardwarePanel> {
  static const _padLabels = [
    ['7', '8', '9'],
    ['4', '5', '6'],
    ['1', '2', '3'],
    ['.', '0', 'enter'],
  ];
  static const _padColumns = [384.0, 544.0, 704.0];
  static const _padRows = [940.0, 1108.0, 1276.0, 1444.0];
  static const _groupKeys = ['A', 'B', 'C', 'D'];

  @override
  Widget build(BuildContext context) {
    final t = widget.telemetry;
    final group = widget.activeGroup.clamp(0, 3);
    final bpmFraction = (t.bpm * 10).round() % 10;
    final bpmText =
        bpmFraction == 0 ? t.bpm.toStringAsFixed(0) : t.bpm.toStringAsFixed(1);
    final knobXAngle =
        (-135.0 + widget.knobXNorm.clamp(0.0, 1.0) * 270.0) * math.pi / 180.0;
    final knobYAngle =
        (-135.0 + widget.knobYNorm.clamp(0.0, 1.0) * 270.0) * math.pi / 180.0;

    return SizedBox(
      width: kHardwareCanvasWidth,
      height: kHardwareCanvasHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.65),
              blurRadius: 38,
              offset: const Offset(0, 18),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Flocked pine-green shell foundation.
              Positioned.fill(
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [_oliveLight, _olive, _olive, _oliveDark],
                      stops: [0.0, 0.25, 0.74, 1.0],
                    ),
                  ),
                ),
              ),
              const Positioned.fill(child: ShellNoiseOverlay()),
              _buildTopStrip(t),
              _buildBrandBlock(),
              _buildSpeakerGrille(),
              _buildDisplay(t, bpmText, group),
              // Soft inner shadow cast by the display onto the controls.
              Positioned(
                left: 0,
                right: 0,
                top: 734,
                height: 16,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.34),
                        Colors.transparent
                      ],
                    ),
                  ),
                ),
              ),
              _buildLeftColumn(),
              _buildKnobs(knobXAngle, knobYAngle),
              _buildModeRow(),
              _buildFunctionColumn(),
              _buildGrid(t, group),
              _buildPrintedLabels(),
              _buildScrews(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tab({
    required double left,
    required double width,
    required Color color,
    required Widget child,
    double top = 18,
    double height = 60,
    VoidCallback? onTap,
    Key? key,
    String? semanticLabel,
  }) {
    final content = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(4)),
        border:
            Border.all(color: Colors.black.withValues(alpha: 0.38), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 5,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: child,
    );
    return Positioned(
      left: left,
      top: top,
      child: onTap == null
          ? content
          : Semantics(
              button: true,
              label: semanticLabel,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: _Pressable(
                  detectorKey: key,
                  onTap: onTap,
                  builder: (context, pressed) => Stack(
                    children: [
                      content,
                      if (pressed)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.18),
                                borderRadius: const BorderRadius.vertical(
                                    bottom: Radius.circular(4)),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildTopStrip(SamplerTelemetry t) {
    return Stack(
      children: [
        // Snow-ivory top connector strip with a candy-cane edge.
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 80,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFFBF5E6), Color(0xFFE9D9B8)],
              ),
            ),
          ),
        ),
        const Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 7,
          child: CandyCaneBand(height: 7, stripe: 11),
        ),
        const Positioned(
          left: 34,
          top: 30,
          child: SnowflakeMark(size: 22, color: _holly, opacity: 0.9),
        ),
        const Positioned(
          right: 34,
          top: 31,
          child: SnowflakeMark(size: 20, color: _holly, opacity: 0.85),
        ),
        _tab(
          key: const ValueKey('hw-summa-tab'),
          left: 112,
          width: 176,
          color: _cream,
          onTap: () => widget.onCommand('summa'),
          semanticLabel: 'FX',
          child: const Text('fx',
              style: TextStyle(
                  fontFamily: _labelFont,
                  fontWeight: FontWeight.w600,
                  fontSize: 33,
                  height: 1.0,
                  color: _ink)),
        ),
        _tab(
          key: const ValueKey('hw-intus-tab'),
          left: 312,
          width: 176,
          color: _red,
          onTap: () => widget.onCommand('intus'),
          semanticLabel: 'Input',
          child: const Text('input',
              style: TextStyle(
                  fontFamily: _labelFont,
                  fontWeight: FontWeight.w600,
                  fontSize: 33,
                  height: 1.0,
                  color: _bone)),
        ),
        _tab(
          key: const ValueKey('midi-devices-button'),
          left: 512,
          width: 176,
          color: _oliveDark,
          onTap: () => widget.onCommand('midi'),
          semanticLabel: 'MIDI devices',
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('sync',
                  style: TextStyle(
                      fontFamily: _labelFont,
                      fontWeight: FontWeight.w600,
                      fontSize: 30,
                      height: 1.0,
                      color: _bone.withValues(alpha: 0.94))),
              const SizedBox(width: 4),
              LedDot(
                  on: t.audioRunning, size: 6, color: const Color(0xFF93A56E)),
              const SizedBox(width: 20),
              Text('midi',
                  style: TextStyle(
                      fontFamily: _labelFont,
                      fontWeight: FontWeight.w600,
                      fontSize: 30,
                      height: 1.0,
                      color: _bone.withValues(alpha: 0.94))),
              const SizedBox(width: 4),
              LedDot(
                  on: t.midiInputConnected || t.midiOutputConnected,
                  size: 6,
                  color: const Color(0xFFF09A73)),
            ],
          ),
        ),
        _tab(
          key: const ValueKey('hw-data-tab'),
          left: 712,
          width: 176,
          color: _cream,
          onTap: () => widget.onCommand('data'),
          semanticLabel: 'Studio',
          child: const Text('studio',
              style: TextStyle(
                  fontFamily: _labelFont,
                  fontWeight: FontWeight.w600,
                  fontSize: 33,
                  height: 1.0,
                  color: _ink)),
        ),
        _tab(
          key: const ValueKey('hw-ignito-tab'),
          left: 912,
          width: 176,
          color: const Color(0xFFE3B04B),
          onTap: () => widget.onCommand('ignito'),
          semanticLabel: 'Power',
          child: Text('power',
              style: TextStyle(
                  fontFamily: _labelFont,
                  fontWeight: FontWeight.w600,
                  fontSize: 33,
                  height: 1.0,
                  color: _ink.withValues(alpha: 0.88))),
        ),
        // Red power slider beside the equal-width tab row (tap = power).
        Positioned(
          left: 1104,
          top: 22,
          child: Semantics(
            button: true,
            label: 'Power standby',
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onCommand('ignito'),
                child: Column(
                  children: [
                    Container(
                        width: 5, height: 9, color: const Color(0xFF2A211B)),
                    Container(
                      width: 23,
                      height: 23,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(3),
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFFEA5733), _red],
                        ),
                        border: Border.all(color: const Color(0xFF6E1B0D)),
                        boxShadow: const [
                          BoxShadow(
                              color: Color(0x66000000),
                              blurRadius: 3,
                              offset: Offset(0, 2))
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBrandBlock() {
    return Positioned(
      left: 0,
      top: 80,
      width: 788,
      height: 362,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF164535), Color(0xFF0F3327), Color(0xFF0A261D)],
          ),
          border:
              Border(bottom: BorderSide(color: Color(0xFFC9963F), width: 2.5)),
        ),
        child: Stack(
          children: [
            // Frosted snowflakes floating behind the wordmark.
            const Positioned(
              left: 610,
              top: 58,
              child: SnowflakeMark(size: 64, color: _snow, opacity: 0.16),
            ),
            const Positioned(
              left: 690,
              top: 210,
              child: SnowflakeMark(size: 34, color: _gold, opacity: 0.28),
            ),
            const Positioned(
              left: 40,
              top: 160,
              child: SnowflakeMark(size: 26, color: _snow, opacity: 0.2),
            ),
            // Screws.
            const Positioned(left: 18, top: 16, child: _Screw()),
            const Positioned(right: 44, top: 16, child: _Screw()),
            const Positioned(left: 18, bottom: 34, child: _Screw()),
            const Positioned(right: 44, bottom: 34, child: _Screw()),
            // Garland of glowing bulbs along the top edge.
            const Positioned(
              left: 0,
              top: 0,
              width: 788,
              height: 28,
              child: FairyLights(
                width: 788,
                height: 28,
                count: 24,
                sag: 9,
                bulbRadius: 4.3,
              ),
            ),
            Positioned(
              left: 52,
              top: 40,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RichText(
                    text: const TextSpan(
                      children: [
                        TextSpan(
                          text: 'N',
                          style: TextStyle(
                            fontFamily: 'MountainsOfChristmas',
                            fontWeight: FontWeight.w700,
                            fontSize: 122,
                            height: 1.0,
                            color: _redBright,
                            shadows: [
                              Shadow(
                                  color: Color(0x77000000),
                                  offset: Offset(0, 3),
                                  blurRadius: 3),
                            ],
                          ),
                        ),
                        TextSpan(
                          text: 'oel',
                          style: TextStyle(
                            fontFamily: 'MountainsOfChristmas',
                            fontWeight: FontWeight.w700,
                            fontSize: 122,
                            height: 1.0,
                            color: _bone,
                            shadows: [
                              Shadow(
                                  color: Color(0x77000000),
                                  offset: Offset(0, 3),
                                  blurRadius: 3),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 22),
                  const Padding(
                    padding: EdgeInsets.only(top: 34),
                    child: HollySprig(width: 134, height: 70),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 54,
              bottom: 52,
              child: Text(
                'festive sampler',
                style: TextStyle(
                  fontFamily: _labelFont,
                  fontWeight: FontWeight.w500,
                  fontSize: 26,
                  height: 1.0,
                  letterSpacing: 2.4,
                  color: const Color(0xFFF4E6C6).withValues(alpha: 0.96),
                ),
              ),
            ),
            const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 34,
              child: SnowDriftTrim(height: 34, opacity: 0.88),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpeakerGrille() {
    return Positioned(
      left: 788,
      top: 80,
      width: 412,
      height: 364,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF8A2D2C), Color(0xFF6C1F24), Color(0xFF4C141A)],
          ),
          border: Border(
            left: BorderSide(
                color: Colors.black.withValues(alpha: 0.5), width: 2),
            bottom: BorderSide(
                color: Colors.black.withValues(alpha: 0.65), width: 2),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 6,
              offset: const Offset(-3, 2),
            ),
          ],
        ),
        child: const CustomPaint(painter: _SpeakerPainter()),
      ),
    );
  }

  Widget _buildDisplay(SamplerTelemetry t, String bpmText, int group) {
    return Positioned(
      left: 0,
      top: 442,
      width: 1200,
      height: 296,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0D1B16), Color(0xFF07110D), Color(0xFF0A1813)],
          ),
          border: Border(
            top: BorderSide(color: Color(0xFF030D09), width: 3),
            bottom: BorderSide(color: Color(0xFF030B08), width: 3),
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-0.4, -0.6),
                    radius: 1.2,
                    colors: [
                      Colors.white.withValues(alpha: 0.045),
                      Colors.transparent
                    ],
                  ),
                ),
              ),
            ),
            // Soft dark-glass backing that matches the neutral background of
            // the reference illustration so its feathered edges blend in.
            Positioned(
              left: 872,
              top: 0,
              right: 0,
              bottom: 0,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Colors.transparent,
                        const Color(0xCC0D1A15),
                        const Color(0xFF0F1D18),
                      ],
                      stops: const [0.0, 0.42, 1.0],
                    ),
                  ),
                ),
              ),
            ),
            // String of Christmas bulbs draped along the top edge of glass.
            const Positioned(
              left: 0,
              top: 0,
              width: 1200,
              height: 34,
              child: FairyLights(
                width: 1200,
                height: 34,
                count: 34,
                sag: 11,
                bulbRadius: 4.6,
              ),
            ),
            // Original 3x4 status icon block (left edge of the display):
            // battery / muto / claves / faedr, faedr value, group A-D.
            Positioned(
              left: 62,
              top: 50,
              child: DisplayStatusGrid(
                activeGroup: group,
                clavesActive: widget.clavesActive,
                muteActive: widget.muteActive,
                faderValue: widget.faderValue,
              ),
            ),
            // Central readout: BAR MODE icon lit on the quantised grid,
            // TIC MODE icon in free time.
            Positioned(
              left: 398,
              top: 32,
              child: Text(
                widget.freeTime ? 'tic' : 'bar',
                style: TextStyle(
                  fontFamily: _labelFont,
                  fontWeight: FontWeight.w600,
                  fontSize: 31,
                  height: 1.0,
                  letterSpacing: 0.6,
                  color: _bone.withValues(alpha: 0.90),
                ),
              ),
            ),
            // Large original-style gothic BPM readout, fitted between `bar`
            // and the balance icon so 4+ glyph values never overlap them.
            Positioned(
              left: 452,
              top: 22,
              width: 198,
              height: 122,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: GothicDisplay(
                    text: bpmText,
                    height: 104,
                    showDiamonds: true,
                  ),
                ),
              ),
            ),
            // Record dot + play triangle (original central transport icons).
            Positioned(
              left: 448,
              top: 139,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    key:
                        ValueKey('hw-record-${widget.codexLit ? 'on' : 'off'}'),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.codexLit
                          ? _screenOrange
                          : const Color(0xFF4A1A12),
                      boxShadow: widget.codexLit
                          ? [
                              BoxShadow(
                                color: _screenOrange.withValues(alpha: 0.55),
                                blurRadius: 14,
                                spreadRadius: 2,
                              )
                            ]
                          : null,
                    ),
                  ),
                  const SizedBox(width: 18),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: CustomPaint(
                      key: ValueKey('hw-play-${t.playing ? 'on' : 'off'}'),
                      size: const Size(36, 34),
                      painter: _TrianglePainter(
                        color:
                            t.playing ? _bone : _bone.withValues(alpha: 0.22),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Low-key contextual readout (mode / page / selected sound),
            // kept small along the bottom edge of the glass.
            Positioned(
              left: 330,
              top: 250,
              width: 540,
              height: 28,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    widget.modeLabel,
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: _labelFont,
                      fontWeight: FontWeight.w600,
                      fontSize: 20,
                      height: 1.0,
                      color: _bone.withValues(alpha: 0.58),
                    ),
                  ),
                ),
              ),
            ),
            // Mode ribbon under the transport icons.
            Positioned(
              left: 391,
              top: 195,
              width: 94,
              height: 31,
              child: _ModeRibbon(label: widget.ribbonLabel),
            ),
            // Christmas candy-cane and gift-box glyphs, at the same glass spots.
            Positioned(
              left: 664,
              top: 78,
              child: CustomPaint(
                  size: const Size(52, 56), painter: _ScalePainter()),
            ),
            Positioned(
              left: 777,
              top: 77,
              child: CustomPaint(
                  size: const Size(44, 50), painter: _ShieldPainter()),
            ),
            // Christmas night-village display miniature (250x270) with three
            // animated light glows following kick / snare / hat pad LEDs.
            Positioned(
              left: 930,
              top: 8,
              width: 250,
              height: 270,
              child: IgnorePointer(
                child: _DisplayMiniature(telemetry: t),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLeftColumn() {
    return Stack(
      children: [
        _labeledKey(
          key: const ValueKey('hw-claves'),
          left: 58,
          top: 952,
          width: 114,
          height: 54,
          color: const Color(0xFF1B4B3A),
          text: 'keys',
          glow: widget.clavesActive,
          onTap: () => widget.onCommand('claves'),
        ),
        // Printed holly sprig between claves and faedr.
        const Positioned(
          left: 74,
          top: 1017,
          child: BrandMark(width: 74, height: 34),
        ),
        _labeledKey(
          key: const ValueKey('hw-faedr'),
          left: 58,
          top: 1060,
          width: 114,
          height: 54,
          color: const Color(0xFF1B4B3A),
          text: 'fader',
          glow: widget.faedrActive,
          onTap: () => widget.onCommand('faedr'),
        ),
        // Group level fader (faedr "LIVEL" default assignment): wide black
        // slot, dark green domed thumb with the original side wings.
        Positioned(
          left: 66,
          top: 1148,
          width: 94,
          height: 296,
          child: Semantics(
            label: 'Group level fader',
            slider: true,
            value: '${(widget.faderValue * 100).round()}%',
            child: GestureDetector(
              key: const ValueKey('hw-master-fader'),
              behavior: HitTestBehavior.opaque,
              onVerticalDragUpdate: (details) {
                final next = (widget.faderValue - details.delta.dy / 250.0)
                    .clamp(0.0, 1.0);
                widget.onFaderChanged(next);
              },
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Fixed centre crossbar on the body; the black slot is drawn
                  // over it so the crossbar never crosses the cutout.
                  Center(
                    child: CustomPaint(
                      size: const Size(94, 16),
                      painter: _FaderWingsPainter(),
                    ),
                  ),
                  Container(
                    width: 14,
                    height: 262,
                    decoration: BoxDecoration(
                      color: const Color(0xFF07120E),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                          color: Colors.black.withValues(alpha: 0.75),
                          width: 1.2),
                      boxShadow: [
                        BoxShadow(
                            color: Colors.black.withValues(alpha: 0.40),
                            blurRadius: 3,
                            offset: const Offset(1.5, 2)),
                        BoxShadow(
                            color: Colors.white.withValues(alpha: 0.10),
                            blurRadius: 1,
                            offset: const Offset(-1, -1)),
                      ],
                    ),
                  ),
                  Positioned(
                    top: 17 + (1 - widget.faderValue.clamp(0.0, 1.0)) * 212,
                    child: CustomPaint(
                      size: const Size(94, 50),
                      painter: _FaderThumbPainter(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        _labeledKey(
          key: const ValueKey('hw-altero'),
          left: 58,
          top: 1476,
          width: 116,
          height: 54,
          color: const Color(0xFFE3B04B),
          foreground: _ink,
          text: 'shift',
          borderColor: const Color(0xFF8A6326),
          glow: widget.alteroActive,
          onTap: () => widget.onCommand('altero'),
        ),
      ],
    );
  }

  Widget _labeledKey({
    required double left,
    required double top,
    required double width,
    required double height,
    required Color color,
    required String text,
    Color foreground = _bone,
    Color? borderColor,
    VoidCallback? onTap,
    Key? key,
    bool glow = false,
    double fontSize = 32,
  }) {
    return Positioned(
      left: left,
      top: top,
      child: _HwKey(
        key: key,
        width: width,
        height: height,
        color: color,
        borderColor: borderColor,
        glow: glow,
        onTap: onTap,
        child: Text(
          text,
          style: TextStyle(
            fontFamily: _labelFont,
            fontWeight: FontWeight.w600,
            fontSize: fontSize,
            height: 1.0,
            color: foreground,
          ),
        ),
      ),
    );
  }

  Widget _buildKnobs(double xAngle, double yAngle) {
    final masterAngle =
        (-135.0 + widget.masterValue.clamp(0.0, 1.0) * 270.0) * math.pi / 180.0;
    return Stack(
      children: [
        // Knob captions.
        const _PrintedCaption(text: 'volume', left: 42, top: 754, width: 140),
        const _PrintedCaption(text: 'knob x', left: 846, top: 736, width: 150),
        const _PrintedCaption(text: 'knob y', left: 1006, top: 736, width: 150),

        // Magnitudo knob — master output volume (drag vertically).
        Positioned(
          left: 48,
          top: 792,
          child: Semantics(
            label: 'Master volume',
            value: '${(widget.masterValue * 100).round()}%',
            child: _HwKnob(
              key: const ValueKey('hw-knob-magnitudo'),
              size: 128,
              colors: const [
                Color(0xFFFFFDF6),
                Color(0xFFEFE6D0),
                Color(0xFFBFB39A)
              ],
              angle: masterAngle,
              onTap: () => widget.onCommand('summa'),
              onPanUpdate: (details) =>
                  widget.onMasterGainDelta(-details.delta.dy / 180.0),
            ),
          ),
        ),
        // X knob — context knob (tempo / amp / interval / play mode ...).
        Positioned(
          left: 868,
          top: 766,
          child: Semantics(
            label: 'X knob',
            child: _HwKnob(
              key: const ValueKey('hw-tempo-knob'),
              size: 108,
              colors: const [
                Color(0xFFF05A31),
                Color(0xFFD23D1F),
                Color(0xFF8C2410)
              ],
              angle: xAngle,
              onPanUpdate: (details) => widget.onKnobXDelta(-details.delta.dy),
            ),
          ),
        ),
        // Y knob — context knob (swing / pitch / pan / envelope ...).
        Positioned(
          left: 1022,
          top: 768,
          child: Semantics(
            label: 'Y knob',
            child: _HwKnob(
              key: const ValueKey('hw-knob-y'),
              size: 104,
              colors: const [
                Color(0xFF4F9D79),
                Color(0xFF2A6B52),
                Color(0xFF133B2C)
              ],
              angle: yAngle,
              onPanUpdate: (details) => widget.onKnobYDelta(-details.delta.dy),
            ),
          ),
        ),
        // Small x/y labels below knobs (as printed on the original panel).
        Positioned(
          left: 912,
          top: 888,
          child: Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration:
                const BoxDecoration(color: _red, shape: BoxShape.circle),
            child: const Text('X',
                style: TextStyle(
                    fontFamily: _labelFont,
                    fontWeight: FontWeight.w600,
                    fontSize: 23,
                    height: 1.0,
                    color: _bone)),
          ),
        ),
        Positioned(
          left: 1064,
          top: 886,
          child: Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
                color: Color(0xFF1B4B3A), shape: BoxShape.circle),
            child: const Text('Y',
                style: TextStyle(
                    fontFamily: _labelFont,
                    fontWeight: FontWeight.w600,
                    fontSize: 23,
                    height: 1.0,
                    color: _bone)),
          ),
        ),
      ],
    );
  }

  Widget _buildModeRow() {
    const top = 792.0;
    const height = 104.0;
    return Stack(
      children: [
        Positioned(
          left: 384,
          top: top,
          child: _HwSplitKey(
            width: 124,
            height: height,
            topLabel: 'sound',
            bottomLabel: 'edit',
            topColor: const Color(0xFF4A1E24),
            bottomColor: _cream,
            bottomForeground: _ink,
            topKey: const ValueKey('hw-sonus'),
            bottomKey: const ValueKey('hw-edito'),
            onTapTop: () => widget.onCommand('sonus'),
            onTapBottom: () => widget.onCommand('edito'),
          ),
        ),
        Positioned(
          left: 544,
          top: top,
          child: _HwSplitKey(
            width: 124,
            height: height,
            topLabel: 'main',
            bottomLabel: 'commit',
            topColor: const Color(0xFF4A1E24),
            bottomColor: _red,
            bottomForeground: _bone,
            topKey: const ValueKey('hw-manus'),
            bottomKey: const ValueKey('hw-committo'),
            onTapTop: () => widget.onCommand('manus'),
            onTapBottom: () => widget.onCommand('committo'),
          ),
        ),
        Positioned(
          left: 704,
          top: top,
          child: _HwSplitKey(
            width: 124,
            height: height,
            topLabel: 'tempo',
            bottomLabel: 'loop',
            topColor: const Color(0xFF4A1E24),
            bottomColor: const Color(0xFF1E5A45),
            bottomForeground: _bone,
            topKey: const ValueKey('hw-tempus'),
            bottomKey: const ValueKey('hw-necto'),
            onTapTop: () => widget.onCommand('tempus'),
            onTapBottom: () => widget.onCommand('necto'),
          ),
        ),
      ],
    );
  }

  Widget _buildFunctionColumn() {
    const x5 = 870.0;
    const x6 = 1032.0;
    const w5 = 120.0;
    const w6 = 122.0;
    return Stack(
      children: [
        Positioned(
          left: x5,
          top: 940,
          child: _HwSplitKey(
            width: w5,
            height: 104,
            topLabel: 'demo',
            bottomLabel: 'sample',
            topColor: _red,
            bottomColor: _cream,
            bottomForeground: _red,
            topKey: const ValueKey('hw-demus'),
            bottomKey: const ValueKey('hw-exemp'),
            onTapTop: () => widget.onCommand('demus'),
            onTapBottom: () => widget.onCommand('exemp'),
          ),
        ),
        Positioned(
          left: x6,
          top: 940,
          child: _HwSplitKey(
            width: w6,
            height: 104,
            topLabel: 'timing',
            bottomLabel: 'correct',
            topColor: const Color(0xFF4A1E24),
            bottomColor: _cream,
            bottomForeground: _ink,
            topKey: const ValueKey('hw-quantum'),
            bottomKey: const ValueKey('hw-correctus'),
            onTapTop: () => widget.onCommand('quantum'),
            onTapBottom: () => widget.onCommand('correctus'),
          ),
        ),
        Positioned(
          left: x5,
          top: 1108,
          child: _HwSplitKey(
            width: w5,
            height: 104,
            topLabel: 'punch fx',
            bottomLabel: 'master fx',
            topColor: const Color(0xFF1B4B3A),
            bottomColor: _cream,
            bottomForeground: _ink,
            topKey: const ValueKey('hw-pocus'),
            bottomKey: const ValueKey('hw-summa'),
            onTapTop: () => widget.onCommand('pocus'),
            onTapBottom: () => widget.onCommand('summa'),
          ),
        ),
        Positioned(
          left: x6,
          top: 1108,
          child: _HwSplitKey(
            width: w6,
            height: 104,
            topLabel: 'erase',
            bottomLabel: 'system',
            topColor: _cream,
            bottomColor: _cream,
            topForeground: _ink,
            bottomForeground: _ink,
            topKey: const ValueKey('hw-erado'),
            bottomKey: const ValueKey('hw-systema'),
            onTapTop: () => widget.onCommand('erado'),
            onTapBottom: () => widget.onCommand('systema'),
          ),
        ),
        // minus / plus keys.
        Positioned(
          left: x5,
          top: 1276,
          child: _HwKey(
            key: const ValueKey('hw-minus'),
            width: w5,
            height: 104,
            color: _cream,
            borderColor: const Color(0xFFB68B3A),
            onTap: () => widget.onCommand('minus'),
            child: const MathSymbol(plus: false, size: 54, color: _ink),
          ),
        ),
        Positioned(
          left: x6,
          top: 1276,
          child: _HwKey(
            key: const ValueKey('hw-plus'),
            width: w6,
            height: 104,
            color: _cream,
            borderColor: const Color(0xFFB68B3A),
            onTap: () => widget.onCommand('plus'),
            child: const MathSymbol(plus: true, size: 50, color: _ink),
          ),
        ),
        // Tiny gold LEDs under minus/plus.
        const Positioned(
            left: 894,
            top: 1396,
            child: LedDot(on: false, size: 8, color: Color(0xFFFFC857))),
        const Positioned(
            left: 1058,
            top: 1396,
            child: LedDot(on: false, size: 8, color: Color(0xFFFFC857))),

        // codex = record arm / record (lights up while armed or recording).
        Positioned(
          left: x5,
          top: 1444,
          child: _HwKey(
            key: const ValueKey('hw-codex'),
            width: w5,
            height: 104,
            color: widget.codexLit ? const Color(0xFFE14A2B) : _red,
            borderColor: const Color(0xFF701C0E),
            glow: widget.codexLit,
            onTap: () => widget.onCommand('codex'),
            semanticLabel: 'Record',
            child: const Text(
              'rec',
              style: TextStyle(
                  fontFamily: _labelFont,
                  fontWeight: FontWeight.w600,
                  fontSize: 36,
                  height: 1.0,
                  letterSpacing: 0.8,
                  color: _bone),
            ),
          ),
        ),
        // fabula = play / pause.
        Positioned(
          left: x6,
          top: 1444,
          child: _HwKey(
            key: const ValueKey('hw-fabula'),
            width: w6,
            height: 104,
            color: widget.telemetry.playing
                ? const Color(0xFF2F7A5B)
                : const Color(0xFF1E5A45),
            borderColor:
                widget.telemetry.playing ? _gold : const Color(0xFF0C2A20),
            glow: widget.telemetry.playing,
            onTap: () => widget.onCommand('fabula'),
            semanticLabel: widget.telemetry.playing ? 'Pause playback' : 'Play',
            child: const Text(
              'play',
              style: TextStyle(
                  fontFamily: _labelFont,
                  fontWeight: FontWeight.w600,
                  fontSize: 36,
                  height: 1.0,
                  letterSpacing: 0.8,
                  color: _bone),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGrid(SamplerTelemetry t, int group) {
    final names = widget.padNames[group];
    final children = <Widget>[];

    // Group keys A-D in the left grid column.
    for (var row = 0; row < 4; row++) {
      children.add(Positioned(
        left: 222,
        top: _padRows[row],
        child: _HwGroupKey(
          key: ValueKey('hw-group-${_groupKeys[row]}'),
          letter: _groupKeys[row],
          active: widget.activeGroup == row,
          onTap: () => widget.onGroupSelected(row),
        ),
      ));
    }

    // 12 pads in the 3 x 4 matrix.
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 3; col++) {
        final index = row * 3 + col;
        final name =
            index < names.length ? names[index] : starterKit[group][index].name;
        children.add(Positioned(
          left: _padColumns[col],
          top: _padRows[row],
          child: _HwPad(
            key: ValueKey('pad-${_groupKeys[group]}-$index'),
            cornerLabel: _padLabels[row][col],
            sampleName: name,
            lit: t.isPadLit(group, index),
            onDown: (pressure) => widget.onPadDown(index, pressure),
            onUp: () => widget.onPadUp(index),
          ),
        ));
      }
    }
    return Stack(children: children);
  }

  Widget _buildPrintedLabels() {
    return Stack(
      children: const [
        _PrintedLabel(
            text: 'level',
            left: 550,
            top: 902,
            width: 112,
            ledOn: false,
            ledColor: _redBright),
        _PrintedLabel(
            text: 'mod',
            left: 710,
            top: 902,
            width: 112,
            ledOn: false,
            ledColor: _redBright),
        _PrintedLabel(
            text: 'time',
            left: 804,
            top: 902,
            width: 112,
            ledOn: true,
            ledColor: _redBright),
        _PrintedLabel(
            text: 'lpf',
            left: 390,
            top: 1052,
            width: 112,
            ledOn: true,
            ledColor: Color(0xFFE3B04B)),
        _PrintedLabel(
            text: 'hpf',
            left: 550,
            top: 1052,
            width: 112,
            ledOn: true,
            ledColor: Color(0xFFE3B04B)),
        _PrintedLabel(
            text: 'fx send',
            left: 710,
            top: 1052,
            width: 112,
            ledOn: false,
            ledColor: Color(0xFFE3B04B)),
        _PrintedLabel(
            text: 'attack',
            left: 390,
            top: 1220,
            width: 112,
            ledOn: false,
            ledColor: Color(0xFFE3B04B)),
        _PrintedLabel(
            text: 'release',
            left: 550,
            top: 1220,
            width: 112,
            ledOn: false,
            ledColor: Color(0xFFE3B04B)),
        _PrintedLabel(
            text: 'pan',
            left: 710,
            top: 1220,
            width: 112,
            ledOn: false,
            ledColor: Color(0xFFE3B04B)),
        _PrintedLabel(
            text: 'pitch',
            left: 390,
            top: 1388,
            width: 112,
            ledOn: false,
            ledColor: Color(0xFFE3B04B)),
        _PrintedLabel(
            text: 'velocity',
            left: 550,
            top: 1388,
            width: 112,
            ledOn: false,
            ledColor: Color(0xFFE3B04B)),
        _PrintedLabel(
            text: 'mod rate',
            left: 710,
            top: 1388,
            width: 112,
            ledOn: true,
            ledColor: Color(0xFFE3B04B)),
      ],
    );
  }

  Widget _buildScrews() {
    return const Stack(
      children: [
        Positioned(left: 22, top: 742, child: _Screw(dark: true)),
        Positioned(right: 22, top: 742, child: _Screw(dark: true)),
        Positioned(left: 22, bottom: 18, child: _Screw(dark: true)),
        Positioned(right: 22, bottom: 18, child: _Screw(dark: true)),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Primitive panel widgets
// ---------------------------------------------------------------------------

class _Screw extends StatelessWidget {
  const _Screw({this.dark = false});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: dark
              ? const [Color(0xFF7A7046), Color(0xFF5F5634)]
              : const [Color(0xFF4C5B51), Color(0xFF2B3830)],
        ),
        border: Border.all(color: Colors.black.withValues(alpha: 0.25)),
      ),
      child: Center(
        child: Transform.rotate(
          angle: 0.6,
          child: Container(
            width: 8,
            height: 1.5,
            color: Colors.black.withValues(alpha: 0.35),
          ),
        ),
      ),
    );
  }
}

class _PrintedCaption extends StatelessWidget {
  const _PrintedCaption(
      {required this.text,
      required this.left,
      required this.top,
      required this.width});

  final String text;
  final double left;
  final double top;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left,
      top: top,
      width: width,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: _labelFont,
          fontWeight: FontWeight.w600,
          fontSize: 32,
          height: 1.0,
          letterSpacing: 0.6,
          color: _cream.withValues(alpha: 0.92),
          shadows: const [
            Shadow(
                color: Color(0x66000000),
                offset: Offset(0, 1.5),
                blurRadius: 1.5),
          ],
        ),
      ),
    );
  }
}

class _PrintedLabel extends StatelessWidget {
  const _PrintedLabel({
    required this.text,
    required this.left,
    required this.top,
    required this.width,
    required this.ledOn,
    required this.ledColor,
  });

  final String text;
  final double left;
  final double top;
  final double width;
  final bool ledOn;
  final Color ledColor;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left,
      top: top,
      width: width,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ledOn ? ledColor : const Color(0xFF3B5E4E),
                boxShadow: ledOn
                    ? [
                        BoxShadow(
                          color: ledColor.withValues(alpha: 0.55),
                          blurRadius: 6,
                          spreadRadius: 1,
                        )
                      ]
                    : null,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              text,
              style: TextStyle(
                fontFamily: _labelFont,
                fontWeight: FontWeight.w600,
                fontSize: 28,
                height: 1.0,
                letterSpacing: 0.5,
                color: _cream.withValues(alpha: 0.9),
                shadows: const [
                  Shadow(
                      color: Color(0x66000000),
                      offset: Offset(0, 1.5),
                      blurRadius: 1.5),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Pressable extends StatefulWidget {
  const _Pressable({
    required this.builder,
    this.onTap,
    this.detectorKey,
  });

  final Widget Function(BuildContext context, bool pressed) builder;
  final VoidCallback? onTap;
  final Key? detectorKey;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final content = widget.builder(context, _pressed);
    final child = widget.onTap == null
        ? content
        : GestureDetector(
            key: widget.detectorKey,
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => _setPressed(true),
            onTapUp: (_) => _setPressed(false),
            onTapCancel: () => _setPressed(false),
            onTap: widget.onTap,
            child: content,
          );
    return AnimatedScale(
      scale: _pressed ? 0.96 : 1.0,
      duration: const Duration(milliseconds: 55),
      curve: Curves.easeOut,
      child: AnimatedSlide(
        offset: _pressed ? const Offset(0, 0.03) : Offset.zero,
        duration: const Duration(milliseconds: 55),
        curve: Curves.easeOut,
        child: child,
      ),
    );
  }
}

class _HwKey extends StatefulWidget {
  const _HwKey({
    super.key,
    required this.width,
    required this.height,
    required this.color,
    required this.child,
    this.onTap,
    this.borderColor,
    this.glow = false,
    this.semanticLabel,
  });

  final double width;
  final double height;
  final Color color;
  final Widget child;
  final VoidCallback? onTap;
  final Color? borderColor;
  final bool glow;
  final String? semanticLabel;

  @override
  State<_HwKey> createState() => _HwKeyState();
}

class _HwKeyState extends State<_HwKey> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final pressed = _pressed && widget.onTap != null;
    final capColor =
        pressed ? Color.lerp(widget.color, Colors.black, 0.16)! : widget.color;
    final socket = Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        color: const Color(0xFF08130F),
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.32),
            blurRadius: 4,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 55),
        curve: Curves.easeOut,
        padding:
            EdgeInsets.fromLTRB(4, pressed ? 6.5 : 4.0, 4, pressed ? 2.0 : 4.0),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 55),
          curve: Curves.easeOut,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color.lerp(capColor, Colors.white, pressed ? 0.05 : 0.16)!,
                capColor,
                Color.lerp(capColor, Colors.black, 0.22)!,
              ],
              stops: const [0.0, 0.5, 1.0],
            ),
            border: Border.all(
              color: widget.borderColor ??
                  Color.lerp(widget.color, const Color(0xFF07120E), 0.55)!,
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: pressed ? 0.22 : 0.42),
                blurRadius: pressed ? 2 : 4,
                offset: Offset(0, pressed ? 1 : 3),
              ),
              if (widget.glow)
                BoxShadow(
                  color: const Color(0xFFFFC857).withValues(alpha: 0.5),
                  blurRadius: 16,
                  spreadRadius: 1,
                ),
            ],
          ),
          child: widget.child,
        ),
      ),
    );
    if (widget.onTap == null) return socket;
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _setPressed(true),
          onTapUp: (_) => _setPressed(false),
          onTapCancel: () => _setPressed(false),
          onTap: widget.onTap,
          child: socket,
        ),
      ),
    );
  }
}

class _HwSplitKey extends StatefulWidget {
  const _HwSplitKey({
    required this.width,
    required this.height,
    required this.topLabel,
    required this.bottomLabel,
    required this.topColor,
    required this.bottomColor,
    this.topForeground = _bone,
    this.bottomForeground = _bone,
    this.onTapTop,
    this.onTapBottom,
    this.topKey,
    this.bottomKey,
  });

  final double width;
  final double height;
  final String topLabel;
  final String bottomLabel;
  final Color topColor;
  final Color bottomColor;
  final Color topForeground;
  final Color bottomForeground;
  final VoidCallback? onTapTop;
  final VoidCallback? onTapBottom;
  final Key? topKey;
  final Key? bottomKey;

  @override
  State<_HwSplitKey> createState() => _HwSplitKeyState();
}

class _HwSplitKeyState extends State<_HwSplitKey> {
  int? _pressed; // 0 = top cap, 1 = bottom cap

  void _setPressed(int? half) {
    if (_pressed != half) setState(() => _pressed = half);
  }

  @override
  Widget build(BuildContext context) {
    Widget half(
      String label,
      Color color,
      Color fg,
      bool top,
      Key? key,
      VoidCallback? onTap,
    ) {
      final pressed = _pressed == (top ? 0 : 1);
      final capColor = pressed ? Color.lerp(color, Colors.black, 0.16)! : color;
      final cap = AnimatedPadding(
        duration: const Duration(milliseconds: 55),
        curve: Curves.easeOut,
        padding: EdgeInsets.fromLTRB(
          4,
          top ? (pressed ? 6.5 : 4.5) : 1.5,
          4,
          top ? 1.5 : (pressed ? 2.0 : 4.5),
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 55),
          curve: Curves.easeOut,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(top ? 7 : 2.5),
              bottom: Radius.circular(top ? 2.5 : 7),
            ),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color.lerp(capColor, Colors.white, pressed ? 0.05 : 0.15)!,
                capColor,
                Color.lerp(capColor, Colors.black, 0.20)!,
              ],
              stops: const [0.0, 0.48, 1.0],
            ),
            border: Border.all(
              color: Color.lerp(color, Colors.black, 0.40)!,
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: pressed ? 0.22 : 0.40),
                blurRadius: pressed ? 2 : 4,
                offset: Offset(0, pressed ? 1 : 3),
              ),
            ],
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: _labelFont,
                fontWeight: FontWeight.w600,
                fontSize: 36,
                height: 1.0,
                letterSpacing: 0.7,
                color: fg,
              ),
            ),
          ),
        ),
      );
      if (onTap == null) return cap;
      return Semantics(
        button: true,
        label: label,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            key: key,
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => _setPressed(top ? 0 : 1),
            onTapUp: (_) => _setPressed(null),
            onTapCancel: () => _setPressed(null),
            onTap: onTap,
            child: cap,
          ),
        ),
      );
    }

    return Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        color: const Color(0xFF08130F),
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.32),
            blurRadius: 4,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Expanded(
            child: half(widget.topLabel, widget.topColor, widget.topForeground,
                true, widget.topKey, widget.onTapTop),
          ),
          Expanded(
            child: half(
                widget.bottomLabel,
                widget.bottomColor,
                widget.bottomForeground,
                false,
                widget.bottomKey,
                widget.onTapBottom),
          ),
        ],
      ),
    );
  }
}

class _HwKnob extends StatelessWidget {
  const _HwKnob({
    super.key,
    required this.size,
    required this.colors,
    required this.angle,
    this.onTap,
    this.onPanUpdate,
  });

  final double size;
  final List<Color> colors;
  final double angle;
  final VoidCallback? onTap;
  final void Function(DragUpdateDetails)? onPanUpdate;

  @override
  Widget build(BuildContext context) {
    final knob = SizedBox(
      width: size + 12,
      height: size + 12,
      child: CustomPaint(
        painter: _KnobFacePainter(
          size: size,
          colors: colors,
          angle: angle,
        ),
      ),
    );

    if (onPanUpdate != null) {
      return MouseRegion(
        cursor: SystemMouseCursors.resizeUpDown,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanUpdate: onPanUpdate,
          onTap: onTap,
          child: knob,
        ),
      );
    }
    if (onTap != null) {
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
            behavior: HitTestBehavior.opaque, onTap: onTap, child: knob),
      );
    }
    return knob;
  }
}

/// Original two-tier knob: a wide dial skirt with a raised centre cap.
class _KnobFacePainter extends CustomPainter {
  _KnobFacePainter({
    required this.size,
    required this.colors,
    required this.angle,
  });

  final double size;
  final List<Color> colors;
  final double angle;

  @override
  void paint(Canvas canvas, Size canvasSize) {
    final c = Offset(canvasSize.width / 2, canvasSize.height / 2);
    final r = size / 2;
    final light = Color.lerp(colors[0], Colors.white, 0.22)!;
    final dark = Color.lerp(colors[2], Colors.black, 0.42)!;

    // Soft cast shadow under the knob body.
    canvas.drawCircle(
      c + Offset(0, size * 0.085),
      r * 0.97,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.44)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, size * 0.085),
    );

    // Rotate the whole knob surface with its angle so the gloss, bevel and
    // specular arcs visibly turn as the knob is adjusted.
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(angle);
    canvas.translate(-c.dx, -c.dy);

    // Dial skirt.
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.36, -0.42),
          radius: 1.05,
          colors: [light, colors[0], colors[1], dark],
          stops: const [0.0, 0.22, 0.62, 1.0],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );

    // Skirt rim: dark outline + soft top-left bevel.
    canvas.drawCircle(
      c,
      r - size * 0.012,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size * 0.028
        ..color = dark.withValues(alpha: 0.72),
    );
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r - size * 0.065),
      math.pi * 1.04,
      math.pi * 0.62,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size * 0.022
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.26),
    );
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r - size * 0.065),
      math.pi * 0.12,
      math.pi * 0.45,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size * 0.028
        ..strokeCap = StrokeCap.round
        ..color = Colors.black.withValues(alpha: 0.20),
    );

    // Recessed groove around the raised centre cap.
    final capR = size * 0.255;
    canvas.drawCircle(
      c + Offset(0, size * 0.018),
      capR + size * 0.035,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.32)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, size * 0.028),
    );

    // Raised centre cap.
    canvas.drawCircle(
      c,
      capR,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.42, -0.5),
          radius: 1.25,
          colors: [
            Color.lerp(colors[0], Colors.white, 0.40)!,
            colors[0],
            colors[1],
            dark,
          ],
          stops: const [0.0, 0.30, 0.72, 1.0],
        ).createShader(Rect.fromCircle(center: c, radius: capR)),
    );
    canvas.drawCircle(
      c,
      capR - size * 0.008,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size * 0.02
        ..color = dark.withValues(alpha: 0.78),
    );
    // Specular arc on the cap top-left.
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: capR * 0.78),
      math.pi * 1.04,
      math.pi * 0.5,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size * 0.022
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.36),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _KnobFacePainter oldDelegate) {
    return oldDelegate.size != size ||
        oldDelegate.angle != angle ||
        oldDelegate.colors != colors;
  }
}

class _ModeRibbon extends StatelessWidget {
  const _ModeRibbon({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipPath(
        clipper: _RibbonClipper(),
        child: Container(
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFFFFD57A), Color(0xFFE3A63D)],
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: _labelFont,
                fontWeight: FontWeight.w600,
                fontSize: 25,
                height: 1.0,
                letterSpacing: 0.5,
                color: Color(0xFF3A1A0C),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RibbonClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final notch = size.height * 0.30;
    return Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width - notch, size.height / 2)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..lineTo(notch, size.height / 2)
      ..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _FaderWingsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final wingPaint = Paint()..color = const Color(0xFF2E7A58);
    final tipPaint = Paint()..color = const Color(0xFF1E5A45);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
            center: Offset(cx, cy + 2.0), width: size.width - 8, height: 6.5),
        const Radius.circular(3),
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.32)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
            center: Offset(cx, cy), width: size.width - 4, height: 5.5),
        const Radius.circular(2.5),
      ),
      wingPaint,
    );
    for (final sx in [-1.0, 1.0]) {
      final tip = Rect.fromCenter(
        center: Offset(cx + sx * (size.width / 2 - 5.5), cy),
        width: 7.5,
        height: 12,
      );
      canvas.drawRRect(
          RRect.fromRectAndRadius(tip, const Radius.circular(2.5)), tipPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _FaderThumbPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.height / 2 - 1;

    // Soft shadow under the domed thumb.
    canvas.drawCircle(
      Offset(cx + 1, cy + 3.5),
      r,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.42)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5),
    );

    // Domed dark-green thumb.
    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: r);
    canvas.drawCircle(
      Offset(cx, cy),
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.36, -0.44),
          radius: 1.05,
          colors: const [
            Color(0xFFF5886C),
            Color(0xFFD64238),
            Color(0xFF9C2A25),
            Color(0xFF5E1715),
          ],
          stops: const [0.0, 0.40, 0.82, 1.0],
        ).createShader(rect),
    );
    canvas.drawCircle(
      Offset(cx, cy),
      r - 1.0,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = const Color(0xFF4A1210).withValues(alpha: 0.85),
    );
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: r - 2.8),
      math.pi * 1.05,
      math.pi * 0.70,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.26),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _HwGroupKey extends StatefulWidget {
  const _HwGroupKey({
    super.key,
    required this.letter,
    required this.active,
    required this.onTap,
  });

  final String letter;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_HwGroupKey> createState() => _HwGroupKeyState();
}

class _HwGroupKeyState extends State<_HwGroupKey> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.active;
    final pressed = _pressed;
    final cap = AnimatedContainer(
      duration: const Duration(milliseconds: 90),
      curve: Curves.easeOut,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(7),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: pressed
              ? const [Color(0xFFF4EDDD), Color(0xFFE6DBC2), Color(0xFFD3C5A5)]
              : const [Color(0xFFFFFDF7), Color(0xFFF6EDDD), Color(0xFFE5D8BC)],
          stops: const [0.0, 0.65, 1.0],
        ),
        border: Border.all(
          color: active ? _gold : const Color(0xFF2E7A58),
          width: active ? 3 : 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: pressed ? 0.22 : 0.4),
            blurRadius: pressed ? 2 : 6,
            offset: Offset(0, pressed ? 1 : 4),
          ),
          if (active)
            BoxShadow(
              color: _red.withValues(alpha: 0.42),
              blurRadius: 16,
              spreadRadius: 1,
            ),
        ],
      ),
      child: GroupKeyFace(letter: widget.letter),
    );

    return Semantics(
      button: true,
      selected: active,
      label: 'Group ${widget.letter}',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: Container(
            width: 108,
            height: 104,
            decoration: BoxDecoration(
              color: const Color(0xFF08130F),
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.32),
                  blurRadius: 4,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: AnimatedPadding(
              duration: const Duration(milliseconds: 55),
              curve: Curves.easeOut,
              padding: EdgeInsets.fromLTRB(
                  3, pressed ? 5.5 : 3, 3, pressed ? 1.5 : 3),
              child: cap,
            ),
          ),
        ),
      ),
    );
  }
}

class _HwPad extends StatefulWidget {
  const _HwPad({
    super.key,
    required this.cornerLabel,
    required this.sampleName,
    required this.lit,
    required this.onDown,
    required this.onUp,
  });

  final String cornerLabel;
  final String sampleName;
  final bool lit;
  final ValueChanged<double> onDown;
  final VoidCallback onUp;

  @override
  State<_HwPad> createState() => _HwPadState();
}

class _HwPadState extends State<_HwPad> {
  final Set<int> _pointers = {};

  bool get _pressed => _pointers.isNotEmpty;

  void _down(PointerDownEvent event) {
    _pointers.add(event.pointer);
    if (_pointers.length == 1) {
      setState(() {});
      widget.onDown(event.pressure);
    }
  }

  void _up(PointerEvent event) {
    if (!_pointers.remove(event.pointer)) return;
    if (_pointers.isEmpty) {
      setState(() {});
      widget.onUp();
    }
  }

  @override
  void dispose() {
    if (_pointers.isNotEmpty) widget.onUp();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = _pressed || widget.lit;
    final corner = widget.cornerLabel;
    final cornerStyle = TextStyle(
      fontFamily: _labelFont,
      fontWeight: FontWeight.w600,
      fontSize: corner == 'enter' ? 24 : 36,
      height: 1.0,
      color:
          active ? _bone.withValues(alpha: 0.96) : _bone.withValues(alpha: 0.9),
    );
    return Semantics(
      button: true,
      label: 'Pad ${widget.cornerLabel}, ${widget.sampleName}',
      value: widget.lit ? 'active' : 'idle',
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: AnimatedScale(
          scale: _pressed ? 0.965 : 1.0,
          duration: const Duration(milliseconds: 55),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 85),
            width: 124,
            height: 104,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: active
                    ? const [Color(0xFF5E2A20), Color(0xFF35140F)]
                    : const [
                        Color(0xFF28493D),
                        Color(0xFF19342B),
                        Color(0xFF10241D)
                      ],
              ),
              border: Border.all(
                color:
                    active ? const Color(0xFFFFC857) : const Color(0xFF07140F),
                width: 1.6,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.5),
                  blurRadius: 5,
                  offset: const Offset(0, 4),
                ),
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.07),
                  blurRadius: 1,
                  offset: const Offset(0, -1),
                ),
                if (active)
                  BoxShadow(
                    color: const Color(0xFFFFB347).withValues(alpha: 0.42),
                    blurRadius: 16,
                    spreadRadius: 1,
                  ),
              ],
            ),
            child: Stack(
              children: [
                Positioned(
                  left: 11,
                  top: 6,
                  child: Text(corner, style: cornerStyle),
                ),
                Positioned(
                  right: 11,
                  top: 11,
                  child: LedDot(
                      on: widget.lit, size: 8, color: const Color(0xFFFFD166)),
                ),
                Positioned(
                  left: 12,
                  right: 10,
                  bottom: 11,
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.bottomLeft,
                      child: Text(
                        widget.sampleName,
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: 'BarlowCondensed',
                          fontSize: 20.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                          color: active ? _bone : _bone.withValues(alpha: 0.86),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Noel night-village display illustration with animated light glows
// ---------------------------------------------------------------------------

/// Vector Christmas card rendered in the 250x270 display miniature slot:
/// Santa and a red-nosed reindeer crossing the night sky, a lit Christmas tree
/// with gifts, a snowy house and snowman, plus three glowing ornaments on the
/// left (bauble, bell, star) whose halos follow the kick / snare / hat LEDs.
class _DisplayMiniature extends StatelessWidget {
  const _DisplayMiniature({required this.telemetry});

  final SamplerTelemetry telemetry;

  bool _anyGroupLit(int pad) {
    for (var g = 0; g < telemetry.padLedMasks.length; g++) {
      if (telemetry.isPadLit(g, pad)) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const Positioned.fill(
          child: CustomPaint(painter: _NoelNightPainter()),
        ),
        Positioned(
          left: 47,
          top: 82,
          width: 42,
          height: 42,
          child: _DrumGlow(
            key: const ValueKey('drum-light-0'),
            lit: _anyGroupLit(0),
          ),
        ),
        Positioned(
          left: 47,
          top: 140,
          width: 42,
          height: 42,
          child: _DrumGlow(
            key: const ValueKey('drum-light-1'),
            lit: _anyGroupLit(4),
          ),
        ),
        Positioned(
          left: 47,
          top: 194,
          width: 42,
          height: 42,
          child: _DrumGlow(
            key: const ValueKey('drum-light-2'),
            lit: _anyGroupLit(9),
          ),
        ),
      ],
    );
  }
}

class _NoelNightPainter extends CustomPainter {
  const _NoelNightPainter();

  static const _cream = Color(0xFFF7EFDD);
  static const _red = Color(0xFFD64238);
  static const _redBright = Color(0xFFF0624F);
  static const _gold = Color(0xFFFFC857);
  static const _goldDeep = Color(0xFFD79B2E);
  static const _pine = Color(0xFF1F5E47);
  static const _pineMid = Color(0xFF2A7358);
  static const _pineLight = Color(0xFF3F9471);
  static const _ice = Color(0xFF7FD4F0);
  static const _cocoa = Color(0xFF5A2B1E);
  static const _deer = Color(0xFFB5703E);
  static const _deerDark = Color(0xFF7E4A27);
  static const _skin = Color(0xFFF2C29C);
  static const _snow = Color(0xFFEAF3EE);

  Paint _fill(Color c) => Paint()..color = c;
  Paint _stroke(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  Path _starPath(Offset c, double outer, double inner,
      {int points = 5, double rot = -math.pi / 2}) {
    final p = Path();
    for (var i = 0; i < points * 2; i++) {
      final r = i.isEven ? outer : inner;
      final a = rot + i * math.pi / points;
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

  void _dot(Canvas c, double x, double y, double r, Color col) {
    c.drawCircle(Offset(x, y), r, _fill(col));
  }

  void _snowflake(Canvas c, Offset o, double r, Color col) {
    final paint = _stroke(col, 1.0);
    for (var i = 0; i < 6; i++) {
      final a = i * math.pi / 3;
      final d = Offset(math.cos(a), math.sin(a));
      final tip = o + d * r;
      c.drawLine(o, tip, paint);
      final base = o + d * r * 0.58;
      final n = Offset(-d.dy, d.dx);
      c.drawLine(base, base + (d * 0.55 + n * 0.75) * r * 0.34, paint);
      c.drawLine(base, base + (d * 0.55 - n * 0.75) * r * 0.34, paint);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    // ---- Night sky sparkles and snowflakes --------------------------------
    const stars = [
      [18.0, 20.0, 2.2, 0],
      [48.0, 44.0, 1.6, 1],
      [86.0, 16.0, 2.0, 0],
      [104.0, 34.0, 1.4, 2],
      [130.0, 14.0, 1.8, 0],
      [228.0, 24.0, 2.0, 1],
      [240.0, 96.0, 1.5, 2],
      [226.0, 132.0, 1.8, 0],
      [14.0, 148.0, 1.6, 2],
      [18.0, 186.0, 1.4, 1],
      [106.0, 172.0, 1.6, 0],
      [232.0, 196.0, 1.5, 1],
    ];
    for (final s in stars) {
      final col = s[3] == 0 ? _gold : (s[3] == 1 ? _cream : _ice);
      _dot(canvas, s[0].toDouble(), s[1].toDouble(), s[2].toDouble(),
          col.withValues(alpha: 0.78));
    }
    _snowflake(
        canvas, const Offset(22, 34), 6.0, _cream.withValues(alpha: 0.55));
    _snowflake(canvas, const Offset(94, 26), 4.5, _ice.withValues(alpha: 0.65));
    _snowflake(
        canvas, const Offset(236, 112), 5.0, _cream.withValues(alpha: 0.5));
    _snowflake(
        canvas, const Offset(26, 166), 4.2, _ice.withValues(alpha: 0.55));
    _snowflake(
        canvas, const Offset(112, 182), 4.0, _cream.withValues(alpha: 0.45));

    // ---- Santa's sleigh and reindeer --------------------------------------
    // Reins / harness line.
    canvas.drawPath(
      Path()
        ..moveTo(166, 72)
        ..quadraticBezierTo(190, 64, 212, 72),
      _stroke(_goldDeep, 1.4),
    );
    // Sleigh runners (gold) and struts.
    final runner = Path()
      ..moveTo(106, 92)
      ..lineTo(170, 92)
      ..quadraticBezierTo(181, 92, 180, 83)
      ..quadraticBezierTo(178, 79, 170, 80);
    canvas.drawPath(runner, _stroke(_gold, 3.0));
    canvas.drawPath(
      Path()
        ..moveTo(108, 91)
        ..quadraticBezierTo(97, 90, 98, 82),
      _stroke(_gold, 2.6),
    );
    canvas.drawLine(
        const Offset(124, 88), const Offset(122, 82), _stroke(_goldDeep, 2.0));
    canvas.drawLine(
        const Offset(154, 88), const Offset(156, 82), _stroke(_goldDeep, 2.0));
    // Sleigh body (berry red with gold trim).
    final body = Path()
      ..moveTo(108, 82)
      ..quadraticBezierTo(102, 74, 110, 70)
      ..lineTo(158, 70)
      ..quadraticBezierTo(166, 70, 162, 82)
      ..lineTo(142, 86)
      ..lineTo(114, 86)
      ..close();
    canvas.drawPath(body, _fill(_red));
    canvas.drawPath(
      Path()
        ..moveTo(108, 82)
        ..quadraticBezierTo(102, 74, 110, 70)
        ..lineTo(158, 70),
      _stroke(_gold, 2.2),
    );
    // Wrapped gifts piled on the back of the sleigh.
    void gift(double x, double y, double w, double h, Color box, Color ribbon) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h), const Radius.circular(1.6)),
        _fill(box),
      );
      canvas.drawRect(
          Rect.fromLTWH(x + w * 0.42, y, w * 0.16, h), _fill(ribbon));
      canvas.drawRect(
          Rect.fromLTWH(x, y + h * 0.42, w, h * 0.16), _fill(ribbon));
      canvas.drawCircle(
          Offset(x + w * 0.5, y + 0.5), 2.4, _stroke(ribbon, 1.6));
    }

    gift(110, 60, 17, 13, _gold, _red);
    gift(123, 63, 15, 10, _ice, _red);
    gift(114, 52, 14, 12, _redBright, _cream);
    gift(130, 55, 13, 12, _cream, _red);
    // Santa: red coat, belt, white trim, beard, hat and waving arm.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(142, 56, 18, 22), const Radius.circular(6)),
      _fill(_red),
    );
    canvas.drawRect(const Rect.fromLTWH(144, 66, 16, 4), _fill(_cocoa));
    canvas.drawRect(const Rect.fromLTWH(150, 65, 4, 6), _fill(_gold));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(143, 73, 18, 4), const Radius.circular(2)),
      _fill(_cream),
    );
    // Head + beard.
    canvas.drawCircle(const Offset(153, 48), 7.2, _fill(_skin));
    final beard = Path()
      ..moveTo(146, 50)
      ..quadraticBezierTo(147, 61, 153, 62)
      ..quadraticBezierTo(160, 61, 160, 50)
      ..quadraticBezierTo(156, 54, 153, 53)
      ..quadraticBezierTo(150, 54, 146, 50)
      ..close();
    canvas.drawPath(beard, _fill(_cream));
    _dot(canvas, 151, 47, 0.9, _cocoa);
    _dot(canvas, 155.5, 47, 0.9, _cocoa);
    _dot(canvas, 153, 50, 1.6, _redBright);
    // Hat.
    final hat = Path()
      ..moveTo(145, 43)
      ..quadraticBezierTo(150, 35, 156, 38)
      ..quadraticBezierTo(161, 40, 162, 42)
      ..lineTo(160, 45)
      ..close();
    canvas.drawPath(hat, _fill(_red));
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(144.5, 42.5, 15.5, 3.4),
          const Radius.circular(2)),
      _fill(_cream),
    );
    _dot(canvas, 162.5, 40.5, 2.4, _cream);
    // Waving arm with mitten.
    canvas.drawPath(
      Path()
        ..moveTo(159, 60)
        ..quadraticBezierTo(170, 54, 173, 46),
      _stroke(_red, 4.6),
    );
    _dot(canvas, 173.5, 44.5, 3.0, _cream);

    // Reindeer (facing right, leaping).
    canvas.drawOval(const Rect.fromLTWH(201, 63, 27, 14), _fill(_deer));
    canvas.drawOval(const Rect.fromLTWH(204, 68, 20, 7), _fill(_deerDark));
    // Legs.
    final leg = _stroke(_deerDark, 2.8);
    canvas.drawLine(const Offset(219, 74), const Offset(231, 86), leg);
    canvas.drawLine(const Offset(207, 75), const Offset(196, 87), leg);
    canvas.drawLine(
        const Offset(224, 74), const Offset(225, 89), _stroke(_deer, 2.8));
    canvas.drawLine(
        const Offset(209, 74), const Offset(187, 84), _stroke(_deer, 2.6));
    // Tail.
    _dot(canvas, 200, 66, 3.2, _cream);
    // Neck + head.
    canvas.drawPath(
      Path()
        ..moveTo(222, 66)
        ..lineTo(233, 54)
        ..lineTo(239, 59)
        ..lineTo(229, 74)
        ..close(),
      _fill(_deer),
    );
    canvas.drawOval(const Rect.fromLTWH(230, 50, 15, 10), _fill(_deer));
    canvas.drawCircle(const Offset(246, 56), 3.4, _fill(_redBright));
    canvas.drawCircle(
        const Offset(246, 56), 6.0, _fill(_redBright.withValues(alpha: 0.25)));
    _dot(canvas, 238, 53.5, 1.1, _cream);
    // Antlers.
    final antler = _stroke(_goldDeep, 1.8);
    canvas.drawPath(
      Path()
        ..moveTo(234, 51)
        ..lineTo(230, 41)
        ..moveTo(232, 46)
        ..lineTo(226, 42)
        ..lineTo(225, 37),
      antler,
    );
    canvas.drawPath(
      Path()
        ..moveTo(238, 50)
        ..lineTo(240, 40)
        ..moveTo(239, 45)
        ..lineTo(245, 41)
        ..lineTo(246, 36),
      antler,
    );
    // Collar.
    canvas.drawLine(
        const Offset(230, 60), const Offset(236, 64), _stroke(_gold, 2.2));

    // ---- Christmas tree ---------------------------------------------------
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(158, 228, 14, 12), const Radius.circular(2)),
      _fill(_cocoa),
    );
    // Three pine tiers (left light, right shaded).
    void tier(Offset apex, double halfW, double baseY, Color col) {
      final p = Path()
        ..moveTo(apex.dx, apex.dy)
        ..quadraticBezierTo(apex.dx - halfW * 0.45,
            apex.dy + (baseY - apex.dy) * 0.55, apex.dx - halfW, baseY)
        ..quadraticBezierTo(apex.dx, baseY + 7, apex.dx + halfW, baseY)
        ..quadraticBezierTo(apex.dx + halfW * 0.45,
            apex.dy + (baseY - apex.dy) * 0.55, apex.dx, apex.dy)
        ..close();
      canvas.drawPath(p, _fill(col));
      // Right-hand shade.
      final shade = Path()
        ..moveTo(apex.dx, apex.dy)
        ..quadraticBezierTo(apex.dx + halfW * 0.45,
            apex.dy + (baseY - apex.dy) * 0.55, apex.dx + halfW, baseY)
        ..quadraticBezierTo(
            apex.dx + halfW * 0.35, baseY + 3.5, apex.dx, baseY + 2)
        ..close();
      canvas.drawPath(shade, _fill(Colors.black.withValues(alpha: 0.16)));
      // Snow dust on the branch tips.
      _dot(canvas, apex.dx - halfW + 3, baseY - 1, 2.6,
          _snow.withValues(alpha: 0.9));
      _dot(canvas, apex.dx + halfW - 3, baseY - 1, 2.6,
          _snow.withValues(alpha: 0.9));
      _dot(canvas, apex.dx, baseY + 1.5, 2.2, _snow.withValues(alpha: 0.75));
    }

    tier(const Offset(165, 94), 20, 132, _pineLight);
    tier(const Offset(165, 114), 33, 176, _pineMid);
    tier(const Offset(165, 142), 47, 232, _pine);
    // Gold garland streams over the tiers.
    canvas.drawPath(
      Path()
        ..moveTo(150, 126)
        ..quadraticBezierTo(165, 134, 180, 124),
      _stroke(_gold.withValues(alpha: 0.8), 1.6),
    );
    canvas.drawPath(
      Path()
        ..moveTo(140, 168)
        ..quadraticBezierTo(165, 180, 191, 166),
      _stroke(_gold.withValues(alpha: 0.75), 1.6),
    );
    canvas.drawPath(
      Path()
        ..moveTo(128, 222)
        ..quadraticBezierTo(165, 236, 203, 220),
      _stroke(_gold.withValues(alpha: 0.7), 1.6),
    );
    // Fairy lights.
    const lights = [
      [157.0, 108.0, 0],
      [174.0, 114.0, 1],
      [150.0, 142.0, 2],
      [166.0, 136.0, 0],
      [182.0, 148.0, 3],
      [140.0, 180.0, 1],
      [156.0, 188.0, 0],
      [176.0, 182.0, 2],
      [192.0, 192.0, 1],
      [132.0, 220.0, 0],
      [148.0, 212.0, 3],
      [168.0, 224.0, 1],
      [188.0, 214.0, 0],
      [202.0, 228.0, 2],
      [120.0, 230.0, 2],
    ];
    for (final l in lights) {
      final col = l[2] == 0
          ? _gold
          : (l[2] == 1 ? _redBright : (l[2] == 2 ? _cream : _ice));
      final lx = l[0].toDouble();
      final ly = l[1].toDouble();
      canvas.drawCircle(
          Offset(lx, ly), 5.0, _fill(col.withValues(alpha: 0.22)));
      _dot(canvas, lx, ly, 2.4, col);
    }
    // Topper star.
    canvas.drawCircle(
        const Offset(165, 78), 15, _fill(_gold.withValues(alpha: 0.28)));
    canvas.drawPath(_starPath(const Offset(165, 78), 12.5, 5.2), _fill(_gold));
    canvas.drawPath(
      _starPath(const Offset(165, 78), 12.5, 5.2),
      _stroke(const Color(0xFFFFF2C0), 1.2),
    );

    // ---- Snowy ground + house + snowman + gifts ---------------------------
    final drift = Path()
      ..moveTo(0, 246)
      ..cubicTo(30, 236, 62, 238, 88, 246)
      ..cubicTo(124, 254, 152, 240, 186, 242)
      ..cubicTo(214, 243, 234, 236, 250, 240)
      ..lineTo(250, 270)
      ..lineTo(0, 270)
      ..close();
    canvas.drawPath(drift, _fill(_snow));
    canvas.drawPath(
      Path()
        ..moveTo(0, 258)
        ..cubicTo(48, 250, 96, 262, 140, 258)
        ..cubicTo(186, 254, 214, 262, 250, 254)
        ..lineTo(250, 270)
        ..lineTo(0, 270)
        ..close(),
      _fill(const Color(0xFFCBDFDC)),
    );
    // Little house on the left.
    canvas.drawRect(const Rect.fromLTWH(10, 247, 30, 19), _fill(_cream));
    final roof = Path()
      ..moveTo(5, 248)
      ..lineTo(25, 235)
      ..lineTo(45, 248)
      ..close();
    canvas.drawPath(roof, _fill(_red));
    canvas.drawPath(
      Path()
        ..moveTo(8, 246.5)
        ..lineTo(25, 236.5)
        ..lineTo(42, 246.5),
      _stroke(_snow, 2.6),
    );
    canvas.drawRect(const Rect.fromLTWH(18, 255, 7, 11), _fill(_cocoa));
    canvas.drawRect(const Rect.fromLTWH(29, 252, 7, 6), _fill(_gold));
    canvas.drawRect(const Rect.fromLTWH(12, 252, 5, 6), _fill(_gold));
    // Snowman (between house and tree, in front of the drift).
    _dot(canvas, 96, 254, 7.0, _snow);
    _dot(canvas, 96, 244, 5.4, _snow);
    _dot(canvas, 96, 235, 4.2, _snow);
    _dot(canvas, 94.5, 234.5, 0.8, _cocoa);
    _dot(canvas, 97.5, 234.5, 0.8, _cocoa);
    final nose = Path()
      ..moveTo(96, 235.5)
      ..lineTo(102, 236.5)
      ..lineTo(96, 237.5)
      ..close();
    canvas.drawPath(nose, _fill(const Color(0xFFFF8A3D)));
    canvas.drawRect(const Rect.fromLTWH(91.5, 239, 9, 2.8), _fill(_red));
    canvas.drawLine(
        const Offset(99, 241), const Offset(103, 246), _stroke(_red, 2.2));
    canvas.drawRect(const Rect.fromLTWH(91.5, 227.5, 9, 2.2), _fill(_cocoa));
    canvas.drawRect(const Rect.fromLTWH(93, 221.5, 6, 6.5), _fill(_cocoa));
    _dot(canvas, 101, 242, 1.2, _cocoa);
    _dot(canvas, 101, 246, 1.2, _cocoa);
    // Gifts under the tree.
    gift(132, 236, 22, 17, _red, _gold);
    gift(188, 241, 20, 15, _ice, _red);
    gift(160, 246, 17, 13, _gold, _red);
    gift(178, 228, 12, 11, _pineLight, _gold);
    // Snow dots on the drift.
    for (final p in const [
      [56.0, 252.0],
      [118.0, 258.0],
      [206.0, 252.0],
      [234.0, 246.0],
      [72.0, 263.0],
      [150.0, 264.0],
    ]) {
      _dot(canvas, p[0], p[1], 1.5, const Color(0xFF9FB8B5));
    }

    // ---- Left column: three glowing ornament indicators -------------------
    // 1. Red bauble with gold cap.
    canvas.drawCircle(
        const Offset(68, 103), 21, _fill(_gold.withValues(alpha: 0.10)));
    canvas.drawCircle(const Offset(68, 103), 14.5, _fill(_red));
    canvas.drawCircle(const Offset(68, 103), 14.5, _stroke(_gold, 2.0));
    canvas.drawRect(const Rect.fromLTWH(64.5, 85.5, 7, 5), _fill(_gold));
    canvas.drawCircle(const Offset(68, 84), 2.4, _stroke(_gold, 1.8));
    // Snowflake etched on the bauble.
    final etched = _stroke(_gold.withValues(alpha: 0.9), 1.3);
    for (var i = 0; i < 3; i++) {
      final a = i * math.pi / 3;
      final d = Offset(math.cos(a), math.sin(a)) * 8.5;
      canvas.drawLine(
          const Offset(68, 103) - d, const Offset(68, 103) + d, etched);
    }
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(68, 103), radius: 10.5),
      math.pi * 1.08,
      math.pi * 0.45,
      false,
      _stroke(_cream.withValues(alpha: 0.7), 1.8),
    );

    // 2. Golden bell with red bow.
    canvas.drawCircle(
        const Offset(68, 161), 21, _fill(_gold.withValues(alpha: 0.10)));
    final bell = Path()
      ..moveTo(58, 171)
      ..quadraticBezierTo(60, 164, 61, 158)
      ..quadraticBezierTo(62, 150, 68, 149)
      ..quadraticBezierTo(74, 150, 75, 158)
      ..quadraticBezierTo(76, 164, 78, 171)
      ..quadraticBezierTo(68, 175, 58, 171)
      ..close();
    canvas.drawPath(bell, _fill(_gold));
    canvas.drawPath(
      bell,
      _stroke(_goldDeep, 1.6),
    );
    canvas.drawPath(
      Path()
        ..moveTo(63, 161)
        ..quadraticBezierTo(61, 166, 60, 169),
      _stroke(_cream.withValues(alpha: 0.75), 1.8),
    );
    canvas.drawRect(const Rect.fromLTWH(64, 172, 8, 3.4), _fill(_goldDeep));
    _dot(canvas, 68, 177, 2.6, _red);
    // Bow on top.
    canvas.drawPath(
      Path()
        ..moveTo(68, 149)
        ..quadraticBezierTo(58, 141, 57, 147)
        ..quadraticBezierTo(57, 151, 68, 150)
        ..quadraticBezierTo(79, 151, 79, 147)
        ..quadraticBezierTo(78, 141, 68, 149)
        ..close(),
      _fill(_red),
    );

    // 3. Gold star ornament with berry centre.
    canvas.drawCircle(
        const Offset(68, 215), 21, _fill(_gold.withValues(alpha: 0.12)));
    canvas.drawPath(_starPath(const Offset(68, 215), 15.5, 6.4), _fill(_gold));
    canvas.drawPath(
      _starPath(const Offset(68, 215), 15.5, 6.4),
      _stroke(const Color(0xFFFFF2C0), 1.4),
    );
    _dot(canvas, 68, 215, 3.6, _red);
    _dot(canvas, 67, 214, 1.2, _cream.withValues(alpha: 0.8));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _DrumGlow extends StatelessWidget {
  const _DrumGlow({super.key, required this.lit});

  final bool lit;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: lit ? 1.0 : 0.0,
      duration: lit
          ? const Duration(milliseconds: 45)
          : const Duration(milliseconds: 280),
      curve: lit ? Curves.easeOut : Curves.easeIn,
      child: const CustomPaint(painter: _DrumGlowPainter()),
    );
  }
}

class _DrumGlowPainter extends CustomPainter {
  const _DrumGlowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final oval = Path()..addOval(rect);
    canvas.save();
    canvas.clipPath(oval);

    // Soft warm halo around the ornament.
    canvas.drawOval(
      rect.inflate(1),
      Paint()
        ..color = const Color(0xFFFFD166).withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );

    // Subtle additive highlight so the ornament brightens without whiting out.
    canvas.drawOval(
      rect,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = const RadialGradient(
          center: Alignment(-0.15, -0.25),
          radius: 0.85,
          colors: [
            Color(0x88FFF4C8),
            Color(0x55FFD166),
            Color(0x00FF9E3A),
          ],
          stops: [0.0, 0.55, 1.0],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SpeakerPainter extends CustomPainter {
  const _SpeakerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final hole = Paint()..color = const Color(0xFF2A0A0D);
    final rim = Paint()
      ..color = const Color(0xFFE2B25C).withValues(alpha: 0.42)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    const spacing = 27.0;
    var row = 0;
    for (double y = 22; y < size.height - 8; y += spacing * 0.86) {
      final shift = (row.isOdd) ? spacing / 2 : 0.0;
      for (double x = 22 + shift; x < size.width - 8; x += spacing) {
        canvas.drawCircle(Offset(x, y), 8.3, hole);
        canvas.drawArc(Rect.fromCircle(center: Offset(x, y), radius: 8.3),
            math.pi * 0.95, math.pi * 1.1, false, rim);
      }
      row++;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TrianglePainter extends CustomPainter {
  const _TrianglePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, size.height / 2)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _TrianglePainter oldDelegate) =>
      oldDelegate.color != color;
}

class _ScalePainter extends CustomPainter {
  Path _sparkle(Offset c, double r) => Path()
    ..moveTo(c.dx, c.dy - r)
    ..quadraticBezierTo(c.dx + r * 0.16, c.dy - r * 0.16, c.dx + r, c.dy)
    ..quadraticBezierTo(c.dx + r * 0.16, c.dy + r * 0.16, c.dx, c.dy + r)
    ..quadraticBezierTo(c.dx - r * 0.16, c.dy + r * 0.16, c.dx - r, c.dy)
    ..quadraticBezierTo(c.dx - r * 0.16, c.dy - r * 0.16, c.dx, c.dy - r)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    // Soft golden halo.
    canvas.drawCircle(
      Offset(w * 0.52, h * 0.46),
      w * 0.55,
      Paint()
        ..color = const Color(0x26FFD166)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    // Candy-cane hook.
    final cane = Path()
      ..moveTo(w * 0.28, h * 0.92)
      ..lineTo(w * 0.28, h * 0.36)
      ..cubicTo(w * 0.28, h * 0.13, w * 0.58, h * 0.05, w * 0.73, h * 0.18)
      ..cubicTo(w * 0.87, h * 0.30, w * 0.82, h * 0.52, w * 0.66, h * 0.49);
    // Subtle drop shadow.
    canvas.save();
    canvas.translate(1.6, 2.2);
    canvas.drawPath(
      cane,
      Paint()
        ..color = const Color(0x99000000)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
    // Snow-cream cane body.
    canvas.drawPath(
      cane,
      Paint()
        ..color = const Color(0xFFF7EFDD)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    // Berry-red candy stripes following the hook.
    final red = Paint()
      ..color = const Color(0xFFD64238)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9.5
      ..strokeCap = StrokeCap.butt;
    for (final metric in cane.computeMetrics()) {
      var d = 4.0;
      while (d < metric.length - 1.5) {
        final end = math.min(metric.length, d + 6.2);
        canvas.drawPath(metric.extractPath(d, end), red);
        d += 13.0;
      }
    }
    // Thin warm rim so the cane reads on the dark glass.
    canvas.drawPath(
      cane,
      Paint()
        ..color = const Color(0x55FFD166)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 11.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..blendMode = BlendMode.softLight,
    );
    // Sparkles.
    canvas.drawPath(_sparkle(Offset(w * 0.80, h * 0.68), w * 0.11),
        Paint()..color = const Color(0xFFFFD166));
    canvas.drawPath(_sparkle(Offset(w * 0.14, h * 0.20), w * 0.075),
        Paint()..color = const Color(0xFFF7EFDD).withValues(alpha: 0.85));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ShieldPainter extends CustomPainter {
  Path _sparkle(Offset c, double r) => Path()
    ..moveTo(c.dx, c.dy - r)
    ..quadraticBezierTo(c.dx + r * 0.16, c.dy - r * 0.16, c.dx + r, c.dy)
    ..quadraticBezierTo(c.dx + r * 0.16, c.dy + r * 0.16, c.dx, c.dy + r)
    ..quadraticBezierTo(c.dx - r * 0.16, c.dy + r * 0.16, c.dx - r, c.dy)
    ..quadraticBezierTo(c.dx - r * 0.16, c.dy - r * 0.16, c.dx, c.dy - r)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    const berry = Color(0xFFD64238);
    const berryBright = Color(0xFFEA5948);
    const gold = Color(0xFFFFC857);
    const goldDeep = Color(0xFFD79B2E);
    const cream = Color(0xFFF7EFDD);

    // Soft shadow under the gift.
    canvas.drawOval(
      Rect.fromLTWH(w * 0.08, h * 0.88, w * 0.84, h * 0.10),
      Paint()
        ..color = const Color(0x66000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );
    // Gift box body (berry red) with a slightly raised lid.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.11, h * 0.40, w * 0.78, h * 0.49),
          Radius.circular(w * 0.06)),
      Paint()..color = berry,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.06, h * 0.31, w * 0.88, h * 0.17),
          Radius.circular(w * 0.05)),
      Paint()..color = berryBright,
    );
    // Gold ribbons: vertical around the box and horizontal around the lid.
    canvas.drawRect(Rect.fromLTWH(w * 0.45, h * 0.455, w * 0.10, h * 0.435),
        Paint()..color = goldDeep);
    canvas.drawRect(Rect.fromLTWH(w * 0.45, h * 0.31, w * 0.10, h * 0.17),
        Paint()..color = gold);
    canvas.drawRect(Rect.fromLTWH(w * 0.06, h * 0.365, w * 0.88, h * 0.065),
        Paint()..color = gold);
    // Gold bow: two loops and a knot.
    final bow = Paint()..color = gold;
    final leftLoop = Path()
      ..moveTo(w * 0.50, h * 0.32)
      ..cubicTo(w * 0.26, h * 0.08, w * 0.08, h * 0.16, w * 0.20, h * 0.28)
      ..cubicTo(w * 0.27, h * 0.34, w * 0.42, h * 0.33, w * 0.50, h * 0.32)
      ..close();
    canvas.drawPath(leftLoop, bow);
    canvas.save();
    canvas.translate(w, 0);
    canvas.scale(-1, 1);
    canvas.drawPath(leftLoop, bow);
    canvas.restore();
    canvas.drawPath(
      leftLoop,
      Paint()
        ..color = cream.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    canvas.save();
    canvas.translate(w, 0);
    canvas.scale(-1, 1);
    canvas.drawPath(
      leftLoop,
      Paint()
        ..color = cream.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    canvas.restore();
    canvas.drawCircle(
        Offset(w * 0.50, h * 0.315), w * 0.085, Paint()..color = goldDeep);
    canvas.drawCircle(
        Offset(w * 0.50, h * 0.315), w * 0.045, Paint()..color = berryBright);
    // Highlight on the box.
    canvas.drawLine(
        Offset(w * 0.16, h * 0.53),
        Offset(w * 0.16, h * 0.82),
        Paint()
          ..color = cream.withValues(alpha: 0.35)
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round);
    // Sparkles.
    canvas.drawPath(
        _sparkle(Offset(w * 0.86, h * 0.62), w * 0.11), Paint()..color = gold);
    canvas.drawPath(_sparkle(Offset(w * 0.13, h * 0.20), w * 0.085),
        Paint()..color = cream.withValues(alpha: 0.85));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
