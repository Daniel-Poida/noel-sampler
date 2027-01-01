import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../core/pattern_store.dart';
import '../core/sample_catalog.dart';
import '../core/sampler_backend.dart';
import '../widgets/segment_display.dart' show LedDot;
import '../core/starter_kit.dart';
import '../core/tracker_data.dart';
import '../widgets/hardware_panel.dart'
    show kHardwareAspect, kHardwareCanvasHeight;
import '../widgets/shell_texture.dart';
import '../widgets/xmas_decor.dart';

// Hardware-key styling shared by the tracker controls: same cream/dark/red
// keycaps, dark pad faces and square edges as the physical EP-1320 panel.
BoxDecoration _hwDarkKeyDecoration({bool active = false}) => BoxDecoration(
      borderRadius: BorderRadius.circular(8),
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF355D4E), Color(0xFF214038), Color(0xFF142A23)],
        stops: [0.0, 0.55, 1.0],
      ),
      boxShadow: [
        BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 4,
            offset: const Offset(0, 3)),
        if (active)
          BoxShadow(
              color: SamplerColors.accent.withValues(alpha: 0.5),
              blurRadius: 10,
              spreadRadius: 1),
      ],
    );

BoxDecoration _hwPadDecoration({bool active = false}) => BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: active
            ? const [Color(0xFFD04829), Color(0xFF8F2914)]
            : const [Color(0xFF3A2A23), Color(0xFF261A15), Color(0xFF1D1410)],
        stops: active ? const [0.0, 1.0] : const [0.0, 0.6, 1.0],
      ),
      boxShadow: [
        BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 4,
            offset: const Offset(0, 3)),
        if (active)
          BoxShadow(
              color: const Color(0xFFD44A2B).withValues(alpha: 0.45),
              blurRadius: 12,
              spreadRadius: 1),
      ],
    );

/// Studio keycap — identical to the main sampler hardware keys (`_HwKey`):
/// dark socket with radius 10, 4 px recess, cap with radius 7, 1.2 px rim,
/// top-down gradient, cast shadow and a press animation that sinks and darkens
/// the cap. Used by every Studio button: header pills, dice, dock, group
/// chips, steppers, nudge arrows and the bottom navigation.
class _StudioKey extends StatefulWidget {
  const _StudioKey({
    super.key,
    required this.color,
    required this.child,
    required this.onTap,
    this.borderColor,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    this.selected = false,
    this.onLongPress,
    this.semanticLabel,
    this.width,
    this.height,
  });

  final Color color;
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? borderColor;
  final EdgeInsets padding;
  final bool selected;
  final String? semanticLabel;
  final double? width;
  final double? height;

  @override
  State<_StudioKey> createState() => _StudioKeyState();
}

class _StudioKeyState extends State<_StudioKey> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (widget.onTap == null && widget.onLongPress == null) return;
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    final pressed = _pressed && enabled;
    final capColor = enabled
        ? (pressed
            ? Color.lerp(widget.color, Colors.black, 0.16)!
            : widget.color)
        : const Color(0xFF18211B);
    final socket = Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        color: const Color(0xFF08130F),
        borderRadius: BorderRadius.circular(6),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: enabled ? 0.30 : 0.18),
            blurRadius: 2.5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 55),
        curve: Curves.easeOut,
        padding: EdgeInsets.fromLTRB(
          2.2,
          pressed ? 3.7 : 2.2,
          2.2,
          pressed ? 0.7 : 2.2,
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 55),
          curve: Curves.easeOut,
          alignment: Alignment.center,
          padding: widget.padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4.5),
            color: enabled ? null : capColor,
            gradient: enabled
                ? LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color.lerp(
                          capColor, Colors.white, pressed ? 0.05 : 0.16)!,
                      capColor,
                      Color.lerp(capColor, Colors.black, 0.22)!,
                    ],
                    stops: const [0.0, 0.5, 1.0],
                  )
                : null,
            border: Border.all(
              color: enabled
                  ? (widget.borderColor ??
                      Color.lerp(widget.color, Colors.black, 0.48)!)
                  : const Color(0xFF0B1712),
              width: 0.7,
            ),
            boxShadow: enabled
                ? [
                    BoxShadow(
                      color:
                          Colors.black.withValues(alpha: pressed ? 0.20 : 0.38),
                      blurRadius: pressed ? 1.5 : 3,
                      offset: Offset(0, pressed ? 1 : 2),
                    ),
                  ]
                : null,
          ),
          child: widget.child,
        ),
      ),
    );
    if (!enabled) return socket;
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.semanticLabel,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _setPressed(true),
          onTapUp: (_) => _setPressed(false),
          onTapCancel: () => _setPressed(false),
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          child: socket,
        ),
      ),
    );
  }
}

/// Midnight-pine Noel "Studio" surface. Phase 0 ships the Scenes tracker plus a real
/// list of the 48 pad-assigned samples, bundled library cards and a Chords
/// placeholder. Pads tab closes Studio and returns to the hardware panel.
class StudioScreen extends StatefulWidget {
  const StudioScreen({
    super.key,
    required this.telemetry,
    required this.backend,
    required this.patterns,
    required this.padNames,
    required this.padSampleIds,
    required this.sampleCatalog,
    required this.activeGroup,
    required this.selectedPad,
    required this.onAssignSample,
    required this.onSelectTarget,
    required this.onGroupSelected,
    required this.onRandomize,
    required this.initialTab,
    required this.onClose,
    this.docked = false,
    this.onToggleDock,
    this.chromeScale = 1.0,
    this.exportDir,
    this.onRenamePad,
    this.onUserBankChanged,
  });

  final String? exportDir;
  final void Function(int group, int pad, String name)? onRenamePad;
  final VoidCallback? onUserBankChanged;
  final SamplerTelemetry telemetry;
  final SamplerBackend backend;
  final PatternStore patterns;
  final List<List<String>> padNames;
  final List<List<int>> padSampleIds;
  final List<SampleEntry> sampleCatalog;
  final int activeGroup;
  final int selectedPad;
  final void Function(int group, int pad, int sampleId) onAssignSample;
  final void Function(int group, int pad) onSelectTarget;
  final ValueChanged<int> onGroupSelected;
  final void Function(int? group) onRandomize;
  final int initialTab;
  final VoidCallback onClose;
  final bool docked;
  final VoidCallback? onToggleDock;

  /// Scale of the shared docked window chrome (1.0 standalone). In docked mode
  /// the top candy-cane stripe uses the same scaled height as the hardware
  /// panel canvas.
  final double chromeScale;

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
  static const _tabScenes = 2;
  late int _tab = widget.initialTab.clamp(1, 4);
  late int _group = widget.telemetry.activeGroup.clamp(0, 3);
  final Set<int> _previewing = {};
  int _viewBar = 0;
  int _editPad = 0;
  int? _editStep;
  int _samplesView = 0; // 0 = assigned 48 pads, 1 = full library 225
  String _libraryBank = 'all';

  @override
  void initState() {
    super.initState();
    widget.patterns.addListener(_onPatternsChanged);
  }

  @override
  void didUpdateWidget(covariant StudioScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.activeGroup.clamp(0, 3);
    if (next != _group) {
      _group = next;
      final maxBar = widget.patterns.bars(_group) - 1;
      if (_viewBar > maxBar) _viewBar = maxBar;
    }
  }

  @override
  void dispose() {
    widget.patterns.removeListener(_onPatternsChanged);
    super.dispose();
  }


  Future<void> _showProjectSheet() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: SamplerColors.studioSurface,
        title: const Text('Projects & Scenes', style: PanelText.studioTitle),
        content: SizedBox(
          width: 560,
          child: AnimatedBuilder(
            animation: widget.patterns,
            builder: (ctx, _) {
              final p = widget.patterns;
              Widget chip({
                required Key key,
                required String label,
                required bool active,
                required VoidCallback onTap,
              }) {
                return GestureDetector(
                  key: key,
                  onTap: onTap,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                    decoration: BoxDecoration(
                      color: active
                          ? SamplerColors.accentMuted
                          : SamplerColors.studioRaised,
                      border: Border.all(
                          color: active
                              ? SamplerColors.accent
                              : SamplerColors.studioLine),
                    ),
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontFamily: 'BarlowCondensed',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: SamplerColors.textPrimary,
                      ),
                    ),
                  ),
                );
              }

              return SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('PROJECTS · ${p.projectIndex + 1}/9',
                        style: PanelText.studioCaption),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var i = 0; i < PatternStore.projectCount; i++)
                          chip(
                            key: ValueKey('project-slot-${i + 1}'),
                            label: '${i + 1} · ${p.projectNameAt(i)}',
                            active: !p.inDemo && p.projectIndex == i,
                            onTap: () => p.switchProject(i),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Text('SCENES · ${p.sceneCount}/99',
                            style: PanelText.studioCaption),
                        const Spacer(),
                        TextButton(
                          key: const ValueKey('scene-commit-btn'),
                          onPressed: p.sceneCount < PatternStore.maxScenes
                              ? () => p.commit()
                              : null,
                          child: const Text('+ SCENE',
                              style: PanelText.studioBody),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var i = 0; i < p.sceneCount; i++)
                          chip(
                            key: ValueKey('scene-slot-${i + 1}'),
                            label: '${i + 1}',
                            active: !p.inDemo && p.sceneIndex == i,
                            onTap: () => p.switchScene(i),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text('PATTERN PER GROUP · 1..99',
                        style: PanelText.studioCaption),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        for (var g = 0; g < 4; g++)
                          Expanded(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text('${groupKeys[g]} ',
                                    style: const TextStyle(
                                      fontFamily: 'BarlowCondensed',
                                      fontWeight: FontWeight.w600,
                                      fontSize: 17,
                                      color: SamplerColors.accentBright,
                                    )),
                                IconButton(
                                  key: ValueKey('pattern-${groupKeys[g]}-prev'),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => p.nextPattern(g, -1),
                                  icon: const Icon(Icons.chevron_left_rounded,
                                      color: SamplerColors.textPrimary),
                                ),
                                Text('${p.patternNumber(g)}',
                                    key: ValueKey(
                                        'pattern-${groupKeys[g]}-label'),
                                    style: PanelText.studioBody),
                                IconButton(
                                  key: ValueKey('pattern-${groupKeys[g]}-next'),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => p.nextPattern(g, 1),
                                  icon: const Icon(Icons.chevron_right_rounded,
                                      color: SamplerColors.textPrimary),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        TextButton(
                          key: const ValueKey('scene-clear-btn'),
                          onPressed: p.clearScene,
                          child: const Text('CLEAR SCENE',
                              style: PanelText.studioSecondary),
                        ),
                        TextButton(
                          key: const ValueKey('project-clear-btn'),
                          onPressed: p.clearProject,
                          child: const Text('CLEAR PROJECT',
                              style: PanelText.studioSecondary),
                        ),
                      ],
                    ),
                    const Text('Auto-saved to projects.json',
                        style: PanelText.studioCaption),
                  ],
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            key: const ValueKey('project-close-btn'),
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('CLOSE', style: PanelText.studioBody),
          ),
        ],
      ),
    );
  }

  Future<void> _showBounceDialog() async {
    var bars = 4;
    final dir = widget.exportDir ??
        '${Directory.systemTemp.path}${Platform.pathSeparator}noel_bounce';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: SamplerColors.studioSurface,
          title: const Text('Bounce · Export', style: PanelText.studioTitle),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Length', style: PanelText.studioSecondary),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final b in [1, 2, 4, 8])
                      GestureDetector(
                        key: ValueKey('bounce-bars-$b'),
                        onTap: () => setDialogState(() => bars = b),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: bars == b
                                ? SamplerColors.accentMuted
                                : SamplerColors.studioRaised,
                            border: Border.all(
                                color: bars == b
                                    ? SamplerColors.accent
                                    : SamplerColors.studioLine),
                          ),
                          child: Text('$b ${b == 1 ? 'bar' : 'bars'}',
                              style: PanelText.studioBody),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text('Mix + 4 group stems → $dir',
                    style: PanelText.studioCaption),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('CANCEL', style: PanelText.studioBody),
            ),
            TextButton(
              key: const ValueKey('bounce-export-btn'),
              onPressed: () async {
                Navigator.of(ctx).pop();
                _notify('Bouncing $bars ${bars == 1 ? 'bar' : 'bars'}…');
                final ok = await widget.backend
                    .bounceNow(bars: bars, directory: dir, stems: true);
                if (!mounted) return;
                _notify(ok
                    ? 'Bounce saved: $dir/bounce_mix.wav + stems/'
                    : 'Bounce failed');
              },
              child: const Text('EXPORT WAV', style: PanelText.studioBody),
            ),
          ],
        ),
      ),
    );
  }

  void _onPatternsChanged() {
    if (!mounted) return;
    final maxBar = widget.patterns.bars(_group) - 1;
    setState(() {
      if (_viewBar > maxBar) _viewBar = maxBar;
    });
  }

  void _selectTab(int index) {
    if (index == 0) {
      widget.onClose();
      return;
    }
    if (_tab == index) return;
    setState(() => _tab = index);
  }

  void _selectGroup(int group) {
    if (_group == group) return;
    setState(() {
      _group = group;
      _editStep = null;
      _viewBar = _viewBar.clamp(0, widget.patterns.bars(group) - 1);
    });
    widget.onGroupSelected(group);
    widget.backend.setActiveGroup(group);
  }

  void _setBars(int group, int bars) {
    final next = bars.clamp(1, trackerMaxBars);
    if (widget.patterns.bars(group) == next) return;
    HapticFeedback.selectionClick();
    widget.patterns.setBars(group, next);
    setState(() {
      if (_viewBar >= next) _viewBar = next - 1;
    });
  }

  void _setViewBar(int bar) {
    final next = bar.clamp(0, widget.patterns.bars(_group) - 1);
    if (next == _viewBar) return;
    setState(() => _viewBar = next);
  }

  void _notify(String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Text(message),
      duration: const Duration(seconds: 2),
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 84),
    ));
  }

  void _diceActiveGroup() {
    final g = _group.clamp(0, 3);
    widget.patterns.randomizeGroup(g);
    _notify('Random: pattern ${groupKeys[g]} changed');
  }

  void _previewPad(int group, int pad) {
    widget.backend.padDown(group, pad, velocity: 112);
    Future<void>.delayed(const Duration(milliseconds: 220), () {
      widget.backend.padUp(group, pad);
      if (mounted) setState(() => _previewing.remove(group * 100 + pad));
    });
    setState(() => _previewing.add(group * 100 + pad));
  }

  /// Toggles one tracker cell and atomically swaps the group's pattern in the
  /// engine so edits are audible immediately (also while transport plays).
  void _toggleStep(int group, int pad, int step) {
    final added = widget.patterns.toggleStep(group, pad, step, velocity: 112);
    HapticFeedback.selectionClick();
    setState(() {
      _editPad = pad;
      if (added) {
        _editStep = step;
      } else if (_editStep == step) {
        _editStep = null;
      }
    });
    if (added) _previewPad(group, pad);
  }

  Future<void> _showWaveformEditor() async {
    final group = widget.activeGroup.clamp(0, 3);
    final pad = widget.selectedPad.clamp(0, 11);
    final id = widget.padSampleIds[group][pad];
    final name = widget.padNames[group][pad];
    await showDialog<void>(
      context: context,
      builder: (ctx) => _WaveformEditor(
        backend: widget.backend,
        group: group,
        pad: pad,
        sampleId: id,
        initialName: name,
        onRename: (value) {
          widget.onRenamePad?.call(group, pad, value);
          _notify('Renamed → $value');
        },
        onAssigned: widget.onAssignSample,
        onBankChanged: widget.onUserBankChanged,
        onNotify: _notify,
      ),
    );
  }

  Future<void> _showSamplingDialog() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => _SamplingDialog(
        backend: widget.backend,
        activeGroup: widget.activeGroup.clamp(0, 3),
        selectedPad: widget.selectedPad.clamp(0, 11),
        padSampleIds: widget.padSampleIds[widget.activeGroup.clamp(0, 3)],
        onDone: _notify,
        onAssigned: widget.onAssignSample,
      ),
    );
  }

  void _nudgeSelectedPad(int delta) {
    widget.patterns.nudgePad(_group, _editPad, delta);
  }

  void _velocityDelta(int delta) {
    final step = _editStep;
    if (step == null) return;
    final row = widget.patterns.steps(_group)[_editPad];
    final cur = row[step];
    if (cur == null) return;
    widget.patterns.setVelocity(_group, _editPad, step, cur + delta);
  }

  void _durationDelta(int deltaSteps) {
    final step = _editStep;
    if (step == null) return;
    final cur = widget.patterns.durationFor(_group, _editPad, step);
    widget.patterns.setDuration(
        _group, _editPad, step, cur + deltaSteps * trackerStepTicks);
  }

  /// In the standalone desktop Studio window the hardware panel would be
  /// drawn at `min(windowHeight, windowWidth / aspect, 996) / 1659` scale, so
  /// the top candy-cane stripe, grain and snow must use that same factor to
  /// stay identical to the main sampler screen. On mobile full-screen Studio
  /// keeps the native 1.0 scale (matching the compact deck's 7 px stripe).
  double _effectiveChromeScale(BuildContext context) {
    if (widget.docked) return widget.chromeScale;
    final platform = defaultTargetPlatform;
    final desktop = platform == TargetPlatform.macOS ||
        platform == TargetPlatform.windows ||
        platform == TargetPlatform.linux;
    if (!desktop) return 1.0;
    final view = MediaQuery.sizeOf(context);
    final panelH =
        math.min(math.min(view.height, view.width / kHardwareAspect), 996.0);
    return panelH / kHardwareCanvasHeight;
  }

  @override
  Widget build(BuildContext context) {
    final scale = _effectiveChromeScale(context);
    return Scaffold(
      backgroundColor: SamplerColors.shell,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Exact same pine flocked shell, grain, snow dust and frosted
          // snowflakes as on the main sampler screen. In the docked split the
          // gradient continues the hardware panel's right-edge tone so the
          // two panes meet without a colour step.
          if (widget.docked)
            ScaledShellBackdrop(
              scale: scale,
              colors: const [
                Color(0xFF2A6B52),
                Color(0xFF2A6B52),
                Color(0xFF174535),
              ],
              stops: const [0.0, 0.48, 1.0],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            )
          else
            ScaledShellBackdrop(scale: scale),
          SafeArea(
            child: Column(
              children: [
                CandyCaneBand(
                  height: 7 * scale,
                  stripe: 11 * scale,
                ),
                Expanded(child: _buildTabBody()),
                _StudioBottomNav(activeIndex: _tab, onSelect: _selectTab),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBody() {
    switch (_tab) {
      case 1:
        return _SamplesTab(
          docked: widget.docked,
          onToggleDock: widget.onToggleDock,
          onDice: _diceActiveGroup,
          onDiceLongPress: _diceActiveGroup,
          previewing: _previewing,
          padNames: widget.padNames,
          padSampleIds: widget.padSampleIds,
          sampleCatalog: widget.sampleCatalog,
          view: _samplesView,
          onViewChanged: (v) => setState(() => _samplesView = v),
          libraryBank: _libraryBank,
          onBankChanged: (bank) => setState(() => _libraryBank = bank),
          onTargetChanged: widget.onSelectTarget,
          targetGroup: widget.activeGroup.clamp(0, 3),
          targetPad: widget.selectedPad.clamp(0, 11),
          onPreview: _previewPad,
          onAssignSample: (group, pad, entry) {
            widget.onAssignSample(group, pad, entry.id);
            _previewPad(group, pad);
            _notify(
                'Assigned ${entry.name} → ${groupKeys[group]} · ${trackerPadLabels[pad]}');
          },
          onRandomize: (group) {
            widget.onRandomize(group);
            _notify(group == null
                ? 'Random: all 48 pads redistributed'
                : 'Random: group ${groupKeys[group]} redistributed');
          },
          onInfo: _showSamplingDialog,
          onWaveEdit: _showWaveformEditor,
        );
      case 3:
        return _LibraryTab(
          docked: widget.docked,
          onToggleDock: widget.onToggleDock,
          onDice: _diceActiveGroup,
          onDiceLongPress: _diceActiveGroup,
          onAction: (title) {
            if (title.toLowerCase().contains('bounce')) {
              _showBounceDialog();
            } else {
              _notify('$title: backups and snapshots — projects auto-save');
            }
          },
        );
      case 4:
        return _ChordsTab(
          docked: widget.docked,
          onToggleDock: widget.onToggleDock,
          onDice: _diceActiveGroup,
          onDiceLongPress: _diceActiveGroup,
        );
      case _tabScenes:
      default:
        final selectedRow = widget.patterns.steps(_group)[_editPad];
        final selStep = _editStep;
        return _ScenesTab(
          docked: widget.docked,
          onToggleDock: widget.onToggleDock,
          onDice: _diceActiveGroup,
          onDiceLongPress: _diceActiveGroup,
          sceneNumber: widget.patterns.sceneIndex + 1,
          onOpenProjects: _showProjectSheet,
          telemetry: widget.telemetry,
          group: _group,
          steps: widget.patterns.steps(_group),
          bars: widget.patterns.bars(_group),
          viewBar: _viewBar,
          editPad: _editPad,
          editStep: selStep,
          editVelocity: selStep == null ? null : selectedRow[selStep],
          editDuration: selStep == null
              ? null
              : widget.patterns.durationFor(_group, _editPad, selStep),
          onGroup: _selectGroup,
          onToggleStep: _toggleStep,
          onSelectNote: (pad, step) => setState(() {
            _editPad = pad;
            _editStep = step;
          }),
          onNudgePad: _nudgeSelectedPad,
          onVelocityDelta: _velocityDelta,
          onDurationDelta: _durationDelta,
          onBarsChanged: (bars) => _setBars(_group, bars),
          onViewBarChanged: _setViewBar,
          onBounce: _showBounceDialog,
        );
    }
  }
}

// ---------------------------------------------------------------------------
// Scenes / Tracker
// ---------------------------------------------------------------------------

class _ScenesTab extends StatelessWidget {
  const _ScenesTab({
    required this.docked,
    required this.onToggleDock,
    required this.onDice,
    required this.onDiceLongPress,
    required this.sceneNumber,
    required this.onOpenProjects,
    required this.telemetry,
    required this.group,
    required this.steps,
    required this.bars,
    required this.viewBar,
    required this.editPad,
    required this.editStep,
    required this.editVelocity,
    required this.editDuration,
    required this.onGroup,
    required this.onToggleStep,
    required this.onSelectNote,
    required this.onNudgePad,
    required this.onVelocityDelta,
    required this.onDurationDelta,
    required this.onBarsChanged,
    required this.onViewBarChanged,
    required this.onBounce,
  });

  final bool docked;
  final VoidCallback? onToggleDock;
  final VoidCallback onDice;
  final VoidCallback onDiceLongPress;
  final int sceneNumber;
  final VoidCallback onOpenProjects;
  final SamplerTelemetry telemetry;
  final int group;
  final List<Map<int, int>> steps;
  final int bars;
  final int viewBar;
  final int editPad;
  final int? editStep;
  final int? editVelocity;
  final int? editDuration;
  final ValueChanged<int> onGroup;
  final void Function(int group, int pad, int step) onToggleStep;
  final void Function(int pad, int step) onSelectNote;
  final ValueChanged<int> onNudgePad;
  final ValueChanged<int> onVelocityDelta;
  final ValueChanged<int> onDurationDelta;
  final ValueChanged<int> onBarsChanged;
  final ValueChanged<int> onViewBarChanged;
  final VoidCallback onBounce;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Column(
        children: [
          _StudioHeader(
            title: 'Scenes',
            leftLabel:
                'Scene ${sceneNumber.clamp(1, 99).toString().padLeft(2, '0')}',
            rightLabel: 'Bounce',
            rightAccent: true,
            onLeft: onOpenProjects,
            onRight: onBounce,
            docked: docked,
            onDock: onToggleDock,
            onDice: onDice,
            onDiceLongPress: onDiceLongPress,
          ),
          const SizedBox(height: 6),
          _ScenesTransportStrip(
            telemetry: telemetry,
            group: group,
            bars: bars,
          ),
          const SizedBox(height: 6),
          _GroupChips(group: group, onGroup: onGroup),
          const SizedBox(height: 8),
          _PatternBarsBar(
            bars: bars,
            viewBar: viewBar,
            onBarsChanged: onBarsChanged,
            onViewBarChanged: onViewBarChanged,
          ),
          const SizedBox(height: 6),
          _NoteEditStrip(
            padLabel: trackerPadLabels[editPad],
            velocity: editVelocity,
            durationTicks: editDuration,
            onNudge: onNudgePad,
            onVelocity: onVelocityDelta,
            onDuration: onDurationDelta,
          ),
          const SizedBox(height: 6),
          Expanded(
            child: _TrackerGrid(
              telemetry: telemetry,
              group: group,
              steps: steps,
              bars: bars,
              viewBar: viewBar,
              editPad: editPad,
              editStep: editStep,
              onSelectNote: onSelectNote,
              onToggleStep: onToggleStep,
            ),
          ),
        ],
      ),
    );
  }
}

/// Pattern length (1..99 bars) + bar page selector, mirroring the original's
/// codex + plus/minus pattern-length control.
class _PatternBarsBar extends StatelessWidget {
  const _PatternBarsBar({
    required this.bars,
    required this.viewBar,
    required this.onBarsChanged,
    required this.onViewBarChanged,
  });

  final int bars;
  final int viewBar;
  final ValueChanged<int> onBarsChanged;
  final ValueChanged<int> onViewBarChanged;

  @override
  Widget build(BuildContext context) {
    Widget stepperButton({
      required Key key,
      required IconData icon,
      required VoidCallback? onTap,
      required String semanticsLabel,
    }) {
      final enabled = onTap != null;
      return _StudioKey(
        key: key,
        width: 28,
        height: 28,
        color: const Color(0xFFF5EEDB),
        borderColor: const Color(0xFF786E48),
        padding: EdgeInsets.zero,
        onTap: onTap,
        semanticLabel: semanticsLabel,
        child: Icon(
          icon,
          size: 17,
          color: enabled
              ? SamplerColors.ink
              : SamplerColors.textTertiary.withValues(alpha: 0.45),
        ),
      );
    }

    Widget group({
      required String caption,
      required Widget minus,
      required Widget value,
      required Widget plus,
    }) {
      return Expanded(
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 7),
          decoration: _hwDarkKeyDecoration(),
          child: Row(
            children: [
              Text(
                caption,
                style: const TextStyle(
                  fontFamily: 'BarlowCondensed',
                  fontFamilyFallback: kUiFallback,
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                  height: 1.0,
                  color: SamplerColors.accentBright,
                ),
              ),
              const SizedBox(width: 5),
              minus,
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: value,
                  ),
                ),
              ),
              plus,
            ],
          ),
        ),
      );
    }

    return Row(
      children: [
        group(
          caption: 'LEN',
          minus: stepperButton(
            key: const ValueKey('tracker-bars-minus'),
            icon: Icons.remove_rounded,
            onTap: bars > 1 ? () => onBarsChanged(bars - 1) : null,
            semanticsLabel: 'Decrease pattern length',
          ),
          value: Text(
            '$bars ${bars == 1 ? 'bar' : 'bars'}',
            key: const ValueKey('tracker-bars-label'),
            style: const TextStyle(
              fontFamily: 'BarlowCondensed',
              fontWeight: FontWeight.w600,
              fontSize: 19,
              height: 1.0,
              color: SamplerColors.bone,
            ),
          ),
          plus: stepperButton(
            key: const ValueKey('tracker-bars-plus'),
            icon: Icons.add_rounded,
            onTap: bars < trackerMaxBars ? () => onBarsChanged(bars + 1) : null,
            semanticsLabel: 'Increase pattern length',
          ),
        ),
        const SizedBox(width: 8),
        group(
          caption: 'BAR',
          minus: stepperButton(
            key: const ValueKey('tracker-bar-prev'),
            icon: Icons.chevron_left_rounded,
            onTap: viewBar > 0 ? () => onViewBarChanged(viewBar - 1) : null,
            semanticsLabel: 'Previous bar',
          ),
          value: Text(
            '${viewBar + 1} / $bars',
            key: const ValueKey('tracker-bar-label'),
            style: const TextStyle(
              fontFamily: 'BarlowCondensed',
              fontWeight: FontWeight.w600,
              fontSize: 19,
              height: 1.0,
              color: SamplerColors.bone,
            ),
          ),
          plus: stepperButton(
            key: const ValueKey('tracker-bar-next'),
            icon: Icons.chevron_right_rounded,
            onTap:
                viewBar < bars - 1 ? () => onViewBarChanged(viewBar + 1) : null,
            semanticsLabel: 'Next bar',
          ),
        ),
      ],
    );
  }
}

class _GroupChips extends StatelessWidget {
  const _GroupChips({required this.group, required this.onGroup});

  final int group;
  final ValueChanged<int> onGroup;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < 4; i++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: i == 3 ? 0 : 6),
              child: _StudioKey(
                key: ValueKey('tracker-group-${groupKeys[i]}'),
                color: group == i
                    ? const Color(0xFFD64238)
                    : const Color(0xFFF6EDDD),
                borderColor: group == i
                    ? const Color(0xFF701C0E)
                    : const Color(0xFF786E48),
                selected: group == i,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                onTap: () => onGroup(i),
                semanticLabel: 'Group ${groupKeys[i]}, ${groupTitles[i]}',
                child: SizedBox(
                  height: 20,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: groupKeys[i],
                            style: TextStyle(
                              fontFamily: 'BarlowCondensed',
                              fontFamilyFallback: kUiFallback,
                              fontWeight: FontWeight.w600,
                              fontSize: 21,
                              height: 1.0,
                              color: group == i
                                  ? SamplerColors.bone
                                  : const Color(0xFFB22E17),
                            ),
                          ),
                          TextSpan(
                            text: ' · ${groupTitles[i]}',
                            style: TextStyle(
                              fontFamily: 'BarlowCondensed',
                              fontFamilyFallback: kUiFallback,
                              fontWeight: FontWeight.w600,
                              fontSize: 17,
                              height: 1.0,
                              color: group == i
                                  ? SamplerColors.bone
                                  : const Color(0xFF241C12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _NoteEditStrip extends StatelessWidget {
  const _NoteEditStrip({
    required this.padLabel,
    required this.velocity,
    required this.durationTicks,
    required this.onNudge,
    required this.onVelocity,
    required this.onDuration,
  });

  final String padLabel;
  final int? velocity;
  final int? durationTicks;
  final ValueChanged<int> onNudge;
  final ValueChanged<int> onVelocity;
  final ValueChanged<int> onDuration;

  Widget _btn(Key key, IconData icon, VoidCallback onTap, String tip) {
    return _StudioKey(
      key: key,
      width: 27,
      height: 27,
      color: const Color(0xFFF5EEDB),
      borderColor: const Color(0xFF786E48),
      padding: EdgeInsets.zero,
      onTap: onTap,
      semanticLabel: tip,
      child: Icon(icon, size: 17, color: SamplerColors.ink),
    );
  }

  Widget _label(String text) => Text(
        text,
        style: const TextStyle(
          fontFamily: 'BarlowCondensed',
          fontFamilyFallback: kUiFallback,
          fontWeight: FontWeight.w600,
          fontSize: 14.5,
          height: 1.0,
          color: SamplerColors.textSecondary,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final durSteps = durationTicks == null
        ? null
        : (durationTicks! / trackerStepTicks).round();
    return SizedBox(
      height: 32,
      width: double.infinity,
      child: Align(
        alignment: Alignment.centerLeft,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _label('NUDGE PAD $padLabel'),
              const SizedBox(width: 6),
              _btn(
                  const ValueKey('tracker-nudge-left'),
                  Icons.chevron_left_rounded,
                  () => onNudge(-1),
                  'Nudge notes left'),
              const SizedBox(width: 4),
              _btn(
                  const ValueKey('tracker-nudge-right'),
                  Icons.chevron_right_rounded,
                  () => onNudge(1),
                  'Nudge notes right'),
              const SizedBox(width: 18),
              if (velocity != null) ...[
                _label('VEL $velocity'),
                const SizedBox(width: 4),
                _btn(const ValueKey('tracker-vel-down'), Icons.remove_rounded,
                    () => onVelocity(-8), 'Decrease velocity'),
                const SizedBox(width: 4),
                _btn(const ValueKey('tracker-vel-up'), Icons.add_rounded,
                    () => onVelocity(8), 'Increase velocity'),
                const SizedBox(width: 10),
                _label('DUR ${durSteps ?? 1}'),
                const SizedBox(width: 4),
                _btn(const ValueKey('tracker-dur-down'), Icons.remove_rounded,
                    () => onDuration(-1), 'Decrease duration'),
                const SizedBox(width: 4),
                _btn(const ValueKey('tracker-dur-up'), Icons.add_rounded,
                    () => onDuration(1), 'Increase duration'),
              ] else
                _label('Long-press a note to edit'),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrackerGrid extends StatelessWidget {
  const _TrackerGrid({
    required this.telemetry,
    required this.group,
    required this.steps,
    required this.bars,
    required this.viewBar,
    required this.editPad,
    required this.editStep,
    required this.onSelectNote,
    required this.onToggleStep,
  });

  final SamplerTelemetry telemetry;
  final int group;
  final List<Map<int, int>> steps;
  final int bars;
  final int viewBar;
  final int editPad;
  final int? editStep;
  final void Function(int pad, int step) onSelectNote;
  final void Function(int group, int pad, int step) onToggleStep;

  static const _rulerH = 22.0;
  static const _labelW = 48.0;
  static const _minColW = 30.0;

  @override
  Widget build(BuildContext context) {
    final pads = starterKit[group];
    final rows = trackerRowsFor(group, pads.map((p) => p.name).toList(), steps);
    final patternBars = bars.clamp(1, trackerMaxBars);
    final inPatternTick =
        telemetry.playheadTick % patternTicksForBars(patternBars);
    final activeBar = inPatternTick ~/ trackerBarTicks;
    final activeStep =
        ((inPatternTick % trackerBarTicks) ~/ trackerStepTicks).clamp(0, 15);
    final showPlayhead = viewBar == activeBar;

    return LayoutBuilder(
      builder: (context, constraints) {
        final rowH = ((constraints.maxHeight - _rulerH) / 12).clamp(24.0, 64.0);
        final totalHeight = _rulerH + rowH * 12;
        final neededWidth = _labelW + _minColW * 16;
        final gridW = math.max(neededWidth, constraints.maxWidth);
        final colW = (gridW - _labelW) / 16;

        final grid = Container(
          width: gridW,
          height: totalHeight,
          decoration: BoxDecoration(
            color: const Color(0xFF0B100D),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.5),
                  blurRadius: 10,
                  offset: const Offset(0, 4)),
            ],
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Ruler + row separators + beat grid.
              Positioned.fill(
                child: CustomPaint(
                  painter: _TrackerGridPainter(
                    labelW: _labelW,
                    rulerH: _rulerH,
                    rowH: rowH,
                    colW: colW,
                    accent: SamplerColors.accent,
                    line: SamplerColors.studioLine,
                  ),
                ),
              ),
              // Step numbers.
              Positioned(
                left: _labelW,
                top: 0,
                height: _rulerH,
                width: colW * 16,
                child: Row(
                  children: [
                    for (var s = 0; s < 16; s++)
                      SizedBox(
                        width: colW,
                        child: Center(
                          child: Text(
                            '${s + 1}',
                            style: TextStyle(
                              fontFamily: 'BarlowCondensed',
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                              height: 1.0,
                              color: s % 4 == 0
                                  ? SamplerColors.accentBright
                                  : SamplerColors.textTertiary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // Row labels.
              Positioned(
                left: 0,
                top: _rulerH,
                width: _labelW - 6,
                height: rowH * 12,
                child: Column(
                  children: [
                    for (final row in rows)
                      SizedBox(
                        height: rowH,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            width: 42,
                            height: math.min(32, rowH - 8),
                            alignment: Alignment.center,
                            decoration: _hwPadDecoration(active: row.hasEvents),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                row.label,
                                style: TextStyle(
                                  fontFamily: 'BarlowCondensed',
                                  fontWeight: FontWeight.w600,
                                  fontSize: 22,
                                  height: 1.0,
                                  color: row.hasEvents
                                      ? SamplerColors.bone
                                      : SamplerColors.bone
                                          .withValues(alpha: 0.92),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // Cells with note blocks.
              Positioned(
                left: _labelW,
                top: _rulerH,
                width: colW * 16,
                height: rowH * 12,
                child: Column(
                  children: [
                    for (final row in rows)
                      SizedBox(
                        height: rowH,
                        child: Row(
                          children: [
                            for (var s = 0; s < 16; s++)
                              SizedBox(
                                width: colW,
                                child: _TrackerCell(
                                  group: group,
                                  row: row,
                                  step: viewBar * trackerStepsPerBar + s,
                                  colW: colW,
                                  rowH: rowH,
                                  selected: editPad == row.pad &&
                                      editStep ==
                                          viewBar * trackerStepsPerBar + s,
                                  onSelect: () => onSelectNote(row.pad,
                                      viewBar * trackerStepsPerBar + s),
                                  onToggle: () => onToggleStep(group, row.pad,
                                      viewBar * trackerStepsPerBar + s),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              // Playhead (only on the bar currently being viewed).
              if (showPlayhead)
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 45),
                  curve: Curves.linear,
                  left: _labelW + activeStep * colW - 1,
                  top: 0,
                  width: 2,
                  height: totalHeight,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: telemetry.playing
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.28),
                        boxShadow: telemetry.playing
                            ? [
                                BoxShadow(
                                  color: Colors.white.withValues(alpha: 0.45),
                                  blurRadius: 5,
                                ),
                              ]
                            : null,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );

        if (gridW <= constraints.maxWidth + 0.5) {
          return Align(alignment: Alignment.topLeft, child: grid);
        }
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: grid,
        );
      },
    );
  }
}

/// One clickable tracker step. Every cell (even empty) is hit-testable across
/// its full rectangle so the grid can be edited with a mouse or finger.
class _TrackerCell extends StatefulWidget {
  const _TrackerCell({
    required this.group,
    required this.row,
    required this.step,
    required this.colW,
    required this.rowH,
    required this.selected,
    required this.onSelect,
    required this.onToggle,
  });

  final int group;
  final TrackerRow row;
  final int step;
  final double colW;
  final double rowH;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onToggle;

  @override
  State<_TrackerCell> createState() => _TrackerCellState();
}

class _TrackerCellState extends State<_TrackerCell> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    TrackerStep? event;
    for (final e in widget.row.steps) {
      if (e.step == widget.step) {
        event = e;
        break;
      }
    }
    final colW = widget.colW;
    final rowH = widget.rowH;
    final blockW = math.min(42.0, math.max(12.0, colW - 4));
    final blockH = math.min(34.0, math.max(12.0, rowH - 12));
    final globalStep = widget.step;
    final barNumber = globalStep ~/ trackerStepsPerBar + 1;
    final stepNumber = globalStep % trackerStepsPerBar + 1;
    final label =
        '${groupKeys[widget.group]} ${widget.row.label} bar $barNumber step $stepNumber';
    return Semantics(
      button: true,
      label: event == null ? 'Add note at $label' : 'Remove note at $label',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          key: ValueKey(
              'tracker-cell-${groupKeys[widget.group]}-${widget.row.pad}-${widget.step}'),
          behavior: HitTestBehavior.opaque,
          onTap: widget.onToggle,
          onLongPress: widget.onSelect,
          child: Container(
            decoration: BoxDecoration(
              color: widget.selected
                  ? SamplerColors.accent.withValues(alpha: 0.34)
                  : _hovered
                      ? SamplerColors.bone.withValues(alpha: 0.07)
                      : Colors.transparent,
            ),
            alignment: Alignment.center,
            child: event == null
                ? (_hovered
                    ? Icon(Icons.add_rounded,
                        size: 16,
                        color: SamplerColors.accent.withValues(alpha: 0.65))
                    : const SizedBox.expand())
                : Container(
                    width: blockW,
                    height: blockH,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: event.velocity >= 110
                            ? const [Color(0xFFE04A2B), Color(0xFFA9331A)]
                            : event.velocity >= 90
                                ? const [Color(0xFFD9CE8A), Color(0xFFA89B58)]
                                : const [Color(0xFFF2EBD8), Color(0xFFCFC4A8)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.45),
                          blurRadius: 3,
                          offset: const Offset(0, 2),
                        ),
                        BoxShadow(
                          color: Colors.white.withValues(alpha: 0.12),
                          blurRadius: 1,
                          offset: const Offset(0, -1),
                        ),
                        if (_hovered)
                          BoxShadow(
                            color: SamplerColors.accentBright
                                .withValues(alpha: 0.75),
                            blurRadius: 8,
                            spreadRadius: 1,
                          ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _TrackerGridPainter extends CustomPainter {
  _TrackerGridPainter({
    required this.labelW,
    required this.rulerH,
    required this.rowH,
    required this.colW,
    required this.accent,
    required this.line,
  });

  final double labelW;
  final double rulerH;
  final double rowH;
  final double colW;
  final Color accent;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final thin = Paint()
      ..color = line.withValues(alpha: 0.45)
      ..strokeWidth = 1;
    final beat = Paint()
      ..color = line.withValues(alpha: 0.9)
      ..strokeWidth = 1.2;
    final top = rulerH;

    // Horizontal row lines.
    for (var r = 0; r <= 12; r++) {
      final y = top + r * rowH;
      canvas.drawLine(Offset(labelW, y), Offset(size.width, y), thin);
    }
    // Ruler baseline.
    canvas.drawLine(Offset(labelW, rulerH), Offset(size.width, rulerH), beat);
    // Vertical step lines, stronger every 4 steps (beat).
    for (var s = 0; s <= 16; s++) {
      final x = labelW + s * colW;
      canvas.drawLine(
          Offset(x, top), Offset(x, size.height), s % 4 == 0 ? beat : thin);
    }
  }

  @override
  bool shouldRepaint(covariant _TrackerGridPainter oldDelegate) {
    return oldDelegate.colW != colW ||
        oldDelegate.rowH != rowH ||
        oldDelegate.labelW != labelW;
  }
}

class _ScenesTransportStrip extends StatelessWidget {
  const _ScenesTransportStrip({
    required this.telemetry,
    required this.group,
    required this.bars,
  });

  final SamplerTelemetry telemetry;
  final int group;
  final int bars;

  @override
  Widget build(BuildContext context) {
    final bpm = telemetry.bpm
        .toStringAsFixed(telemetry.tempoCentiBpm % 100 == 0 ? 0 : 1);
    final patternBars = bars.clamp(1, trackerMaxBars);
    final inPattern = telemetry.playheadTick % patternTicksForBars(patternBars);
    final localBar = inPattern ~/ trackerBarTicks + 1;
    final playing = telemetry.playing;
    final text =
        '${playing ? 'PLAYING' : 'STOPPED'} · ${localBar.toString().padLeft(2, '0')}.${telemetry.beat} · $bpm BPM · 4/4 · $patternBars ${patternBars == 1 ? 'bar' : 'bars'} · GRP ${groupKeys[group]}';
    return Container(
      key: const ValueKey('scenes-transport-strip'),
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0B100D),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.4),
              blurRadius: 4,
              offset: const Offset(0, 2)),
        ],
      ),
      child: Row(
        children: [
          LedDot(
            on: playing,
            size: 7,
            color: SamplerColors.segment,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                text,
                key: const ValueKey('scenes-transport-text'),
                style: TextStyle(
                  fontFamily: 'BarlowCondensed',
                  fontWeight: FontWeight.w500,
                  fontSize: 15,
                  height: 1.0,
                  letterSpacing: 0.3,
                  color: playing
                      ? const Color(0xFFF1D7A6)
                      : SamplerColors.textSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Samples tab
// ---------------------------------------------------------------------------

const _sampleCategoryKeys = [
  'drums',
  'phrases',
  'instruments',
  'one_shots',
  'sfx_foley',
  'kits',
];
const _sampleCategoryLabels = [
  'DRUMS',
  'PHRASES',
  'INSTRUMENTS',
  'ONE-SHOTS',
  'SFX / FOLEY',
  'KITS',
];

class _SamplesTab extends StatelessWidget {
  const _SamplesTab({
    required this.docked,
    required this.onToggleDock,
    required this.onDice,
    required this.onDiceLongPress,
    required this.previewing,
    required this.padNames,
    required this.padSampleIds,
    required this.sampleCatalog,
    required this.view,
    required this.onViewChanged,
    required this.libraryBank,
    required this.onBankChanged,
    required this.onTargetChanged,
    required this.targetGroup,
    required this.targetPad,
    required this.onPreview,
    required this.onAssignSample,
    required this.onRandomize,
    required this.onInfo,
    required this.onWaveEdit,
  });

  final bool docked;
  final VoidCallback? onToggleDock;
  final VoidCallback onDice;
  final VoidCallback onDiceLongPress;
  final Set<int> previewing;
  final List<List<String>> padNames;
  final List<List<int>> padSampleIds;
  final List<SampleEntry> sampleCatalog;
  final int view;
  final ValueChanged<int> onViewChanged;
  final String libraryBank;
  final ValueChanged<String> onBankChanged;
  final void Function(int group, int pad) onTargetChanged;
  final int targetGroup;
  final int targetPad;
  final void Function(int group, int pad) onPreview;
  final void Function(int group, int pad, SampleEntry entry) onAssignSample;
  final void Function(int? group) onRandomize;
  final VoidCallback onInfo;
  final VoidCallback onWaveEdit;

  @override
  Widget build(BuildContext context) {
    final targetName = targetPad < padNames[targetGroup].length
        ? padNames[targetGroup][targetPad]
        : starterKit[targetGroup][targetPad].name;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Column(
        children: [
          _StudioHeader(
            title: 'Samples',
            leftLabel: '48 pads',
            rightLabel: 'RANDOM',
            rightKey: const ValueKey('samples-random-all'),
            onLeft: onInfo,
            onRight: () => onRandomize(null),
            docked: docked,
            onDock: onToggleDock,
            onDice: onDice,
            onDiceLongPress: onDiceLongPress,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _SamplesViewTab(
                  key: const ValueKey('samples-view-assigned'),
                  label: 'ASSIGNED · 48',
                  selected: view == 0,
                  onTap: () => onViewChanged(0),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SamplesViewTab(
                  key: const ValueKey('samples-view-library'),
                  label: 'LIBRARY · ${sampleCatalog.length}',
                  selected: view == 1,
                  onTap: () => onViewChanged(1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: SamplerColors.studioSurface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                  color: SamplerColors.studioLine.withValues(alpha: 0.75)),
            ),
            child: Row(
              children: [
                const Icon(Icons.ads_click_rounded,
                    size: 15, color: SamplerColors.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'TARGET  ${groupKeys[targetGroup]} · ${trackerPadLabels[targetPad]} · $targetName',
                    key: const ValueKey('samples-target'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'BarlowCondensed',
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                      color: SamplerColors.textSecondary,
                    ),
                  ),
                ),
                GestureDetector(
                  key: const ValueKey('samples-wave-btn'),
                  behavior: HitTestBehavior.opaque,
                  onTap: onWaveEdit,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: SamplerColors.accentMuted,
                      border: Border.all(color: SamplerColors.accent),
                    ),
                    child: const Text(
                      'WAVE',
                      style: TextStyle(
                        fontFamily: 'BarlowCondensed',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                        color: SamplerColors.accentBright,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (view == 1) ...[
            const SizedBox(height: 6),
            _TargetSelectorRow(
              targetGroup: targetGroup,
              targetPad: targetPad,
              onTargetChanged: onTargetChanged,
            ),
            const SizedBox(height: 6),
            _SampleBankBar(
              key: const ValueKey('samples-bank-bar'),
              catalog: sampleCatalog,
              selectedBank: libraryBank,
              onBankChanged: onBankChanged,
            ),
          ],
          const SizedBox(height: 8),
          Expanded(
            child: view == 0 ? _buildAssignedList() : _buildLibraryList(),
          ),
        ],
      ),
    );
  }

  Widget _buildAssignedList() {
    return ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: 4 + 48,
      itemBuilder: (context, index) {
        // Interleave 4 group headers with 12 sample rows each.
        final group = (index ~/ 13).clamp(0, 3);
        final inGroup = index % 13;
        if (inGroup == 0) {
          return Padding(
            padding: EdgeInsets.only(top: group == 0 ? 0 : 14, bottom: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'GROUP ${groupKeys[group]} · ${groupTitles[group]}',
                    style: const TextStyle(
                      fontFamily: 'BarlowCondensed',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.6,
                      color: SamplerColors.textTertiary,
                    ),
                  ),
                ),
                GestureDetector(
                  key: ValueKey('samples-random-group-$group'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onRandomize(group),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: SamplerColors.studioRaised,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: SamplerColors.studioLine),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.casino_rounded,
                            size: 13, color: SamplerColors.accent),
                        SizedBox(width: 4),
                        Text(
                          'RANDOM',
                          style: TextStyle(
                            fontFamily: 'BarlowCondensed',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1.1,
                            color: SamplerColors.accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        final pad = inGroup - 1;
        final base = starterKit[group][pad];
        final name =
            pad < padNames[group].length ? padNames[group][pad] : base.name;
        final sampleId = pad < padSampleIds[group].length
            ? padSampleIds[group][pad]
            : base.sampleId;
        final playing = previewing.contains(group * 100 + pad);
        return _SampleRow(
          sampleId: sampleId,
          name: name,
          group: group,
          pad: pad,
          label: trackerPadLabels[pad],
          playing: playing,
          onTap: () => onPreview(group, pad),
        );
      },
    );
  }

  Widget _buildLibraryList() {
    final items = <Object>[];
    final known = <String>{};
    final keys = libraryBank == 'all'
        ? _sampleCategoryKeys
        : [
            _sampleCategoryKeys.firstWhere((k) => k == libraryBank,
                orElse: () => 'other')
          ];
    for (final key in keys) {
      if (key == 'other') continue;
      known.add(key);
      final list = sampleCatalog.where((e) => e.category == key).toList()
        ..sort((a, b) => a.id.compareTo(b.id));
      if (list.isEmpty) continue;
      final idx = _sampleCategoryKeys.indexOf(key);
      final label = idx >= 0 ? _sampleCategoryLabels[idx] : key.toUpperCase();
      items.add('$label · ${list.length}');
      items.addAll(list);
    }
    if (libraryBank == 'all') {
      final other = sampleCatalog
          .where((e) => !known.contains(e.category))
          .toList()
        ..sort((a, b) => a.id.compareTo(b.id));
      if (other.isNotEmpty) {
        items.add('OTHER · ${other.length}');
        items.addAll(other);
      }
    }
    final assignedId = targetPad < padSampleIds[targetGroup].length
        ? padSampleIds[targetGroup][targetPad]
        : -1;
    return ListView.builder(
      key: ValueKey('library-list-$libraryBank'),
      padding: EdgeInsets.zero,
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        if (item is String) {
          return Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 5),
            child: Text(
              item,
              style: const TextStyle(
                fontFamily: 'BarlowCondensed',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.6,
                color: SamplerColors.textTertiary,
              ),
            ),
          );
        }
        final entry = item as SampleEntry;
        return _LibrarySampleRow(
          entry: entry,
          assigned: entry.id == assignedId,
          onTap: () => onAssignSample(targetGroup, targetPad, entry),
        );
      },
    );
  }
}

class _SampleBankBar extends StatelessWidget {
  const _SampleBankBar({
    super.key,
    required this.catalog,
    required this.selectedBank,
    required this.onBankChanged,
  });

  final List<SampleEntry> catalog;
  final String selectedBank;
  final ValueChanged<String> onBankChanged;

  @override
  Widget build(BuildContext context) {
    int count(String key) => catalog.where((e) => e.category == key).length;
    Widget chip(String key, String label) {
      final selected = selectedBank == key;
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Semantics(
          button: true,
          selected: selected,
          label: 'Банк $label',
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              key: ValueKey('samples-bank-$key'),
              behavior: HitTestBehavior.opaque,
              onTap: () => onBankChanged(key),
              child: Container(
                height: 28,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected
                      ? SamplerColors.accentMuted
                      : SamplerColors.studioSurface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: selected
                        ? SamplerColors.accent
                        : SamplerColors.studioLine,
                  ),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'BarlowCondensed',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.8,
                    color: selected
                        ? SamplerColors.accentBright
                        : SamplerColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 28,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.zero,
        children: [
          chip('all', 'ALL · ${catalog.length}'),
          for (var i = 0; i < _sampleCategoryKeys.length; i++)
            if (count(_sampleCategoryKeys[i]) > 0)
              chip(
                _sampleCategoryKeys[i],
                '${_sampleCategoryLabels[i]} · ${count(_sampleCategoryKeys[i])}',
              ),
        ],
      ),
    );
  }
}

class _TargetSelectorRow extends StatelessWidget {
  const _TargetSelectorRow({
    required this.targetGroup,
    required this.targetPad,
    required this.onTargetChanged,
  });

  final int targetGroup;
  final int targetPad;
  final void Function(int group, int pad) onTargetChanged;

  @override
  Widget build(BuildContext context) {
    Widget square({
      required Key key,
      required String label,
      required bool selected,
      required VoidCallback onTap,
      bool gothic = false,
    }) {
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected
                  ? SamplerColors.accentMuted
                  : SamplerColors.studioRaised,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color:
                    selected ? SamplerColors.accent : SamplerColors.studioLine,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'BarlowCondensed',
                fontSize: gothic ? 15.5 : 13.5,
                height: 1.0,
                fontWeight: FontWeight.w600,
                color: selected
                    ? SamplerColors.accentBright
                    : SamplerColors.textSecondary,
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        const Text(
          'TARGET PAD',
          style: TextStyle(
            fontFamily: 'BarlowCondensed',
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.1,
            color: SamplerColors.textTertiary,
          ),
        ),
        const SizedBox(width: 7),
        for (var g = 0; g < 4; g++) ...[
          square(
            key: ValueKey('samples-target-group-${groupKeys[g]}'),
            label: groupKeys[g],
            selected: g == targetGroup,
            onTap: () => onTargetChanged(g, targetPad),
          ),
          const SizedBox(width: 4),
        ],
        const Spacer(),
        square(
          key: const ValueKey('samples-target-pad-prev'),
          label: '‹',
          selected: false,
          onTap: targetPad > 0
              ? () => onTargetChanged(targetGroup, targetPad - 1)
              : () {},
        ),
        SizedBox(
          width: 34,
          child: Center(
            child: Text(
              trackerPadLabels[targetPad],
              key: const ValueKey('samples-target-pad'),
              style: const TextStyle(
                fontFamily: 'BarlowCondensed',
                fontWeight: FontWeight.w600,
                fontSize: 18,
                height: 1.0,
                color: SamplerColors.textPrimary,
              ),
            ),
          ),
        ),
        square(
          key: const ValueKey('samples-target-pad-next'),
          label: '›',
          selected: false,
          onTap: targetPad < 11
              ? () => onTargetChanged(targetGroup, targetPad + 1)
              : () {},
        ),
      ],
    );
  }
}

class _SamplesViewTab extends StatelessWidget {
  const _SamplesViewTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected
                  ? SamplerColors.accentMuted
                  : SamplerColors.studioSurface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color:
                    selected ? SamplerColors.accent : SamplerColors.studioLine,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: 'BarlowCondensed',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.0,
                  color: selected
                      ? SamplerColors.accentBright
                      : SamplerColors.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LibrarySampleRow extends StatelessWidget {
  const _LibrarySampleRow({
    required this.entry,
    required this.assigned,
    required this.onTap,
  });

  final SampleEntry entry;
  final bool assigned;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Assign ${entry.name} to target pad',
      child: GestureDetector(
        key: ValueKey('library-sample-${entry.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: assigned
                ? SamplerColors.accentMuted.withValues(alpha: 0.32)
                : Colors.transparent,
            border: Border(
              bottom: BorderSide(
                  color: SamplerColors.studioLine.withValues(alpha: 0.45)),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 46,
                child: Text(
                  entry.id.toString().padLeft(3, '0'),
                  style: const TextStyle(
                    fontFamily: 'BarlowCondensed',
                    fontSize: 14.5,
                    letterSpacing: 0.8,
                    color: SamplerColors.textTertiary,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  entry.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'BarlowCondensed',
                    fontSize: 17.5,
                    fontWeight: FontWeight.w500,
                    color: SamplerColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                assigned
                    ? Icons.check_circle_rounded
                    : Icons.add_circle_outline,
                size: 20,
                color: assigned
                    ? SamplerColors.accentBright
                    : SamplerColors.accent.withValues(alpha: 0.7),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SampleRow extends StatelessWidget {
  const _SampleRow({
    required this.sampleId,
    required this.name,
    required this.group,
    required this.pad,
    required this.label,
    required this.playing,
    required this.onTap,
  });

  final int sampleId;
  final String name;
  final int group;
  final int pad;
  final String label;
  final bool playing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Preview $name',
      child: GestureDetector(
        key: ValueKey('sample-row-${groupKeys[group]}-$pad'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: playing
                ? SamplerColors.accentMuted.withValues(alpha: 0.45)
                : Colors.transparent,
            border: Border(
              bottom: BorderSide(
                  color: SamplerColors.studioLine.withValues(alpha: 0.5)),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 42,
                child: Text(
                  sampleId.toString().padLeft(3, '0'),
                  style: const TextStyle(
                    fontFamily: 'BarlowCondensed',
                    fontSize: 15,
                    letterSpacing: 0.8,
                    color: SamplerColors.textTertiary,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'BarlowCondensed',
                    fontSize: 18.5,
                    fontWeight: FontWeight.w500,
                    color: SamplerColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${groupKeys[group]} · $label',
                style: const TextStyle(
                  fontFamily: 'BarlowCondensed',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.8,
                  color: SamplerColors.textTertiary,
                ),
              ),
              const SizedBox(width: 10),
              Icon(Icons.play_arrow_rounded,
                  size: 22,
                  color: SamplerColors.accent
                      .withValues(alpha: playing ? 1 : 0.85)),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Library / Chords placeholders (styled, no fake controls)
// ---------------------------------------------------------------------------

class _LibraryTab extends StatelessWidget {
  const _LibraryTab({
    required this.onAction,
    required this.docked,
    required this.onToggleDock,
    required this.onDice,
    required this.onDiceLongPress,
  });

  final ValueChanged<String> onAction;
  final bool docked;
  final VoidCallback? onToggleDock;
  final VoidCallback onDice;
  final VoidCallback onDiceLongPress;

  @override
  Widget build(BuildContext context) {
    final cards = [
      (
        'Factory Pack',
        '220 ROM samples + 5 KITS · 225 total',
        'ROM',
        SamplerColors.shellShadow,
        Icons.inventory_2_rounded
      ),
      (
        'Starter Kit',
        '48 pads: A Drums, B Low/Stabs, C Instruments, D Kits',
        'LOADED',
        SamplerColors.accentRed,
        Icons.grid_view_rounded
      ),
      (
        'Demo Groove',
        '2 original patterns · Group A drums, Group B low',
        'ACTIVE',
        SamplerColors.shellHighlight,
        Icons.view_timeline_rounded
      ),
      (
        'Stems & Bounce',
        'Offline mix, groups and stems · Phase 1+',
        'SOON',
        const Color(0xFF3D8A6E),
        Icons.multitrack_audio_rounded
      ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StudioHeader(
            title: 'Library',
            leftLabel: 'Bundled',
            rightLabel: 'Info',
            onLeft: () => onAction('Library'),
            onRight: () => onAction('Library'),
            docked: docked,
            onDock: onToggleDock,
            onDice: onDice,
            onDiceLongPress: onDiceLongPress,
          ),
          const SizedBox(height: 12),
          const Text('Bundled Content', style: PanelText.studioTitle),
          const SizedBox(height: 10),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                for (final c in cards)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _LibraryCard(
                      title: c.$1,
                      subtitle: c.$2,
                      badge: c.$3,
                      color: c.$4,
                      icon: c.$5,
                      onTap: () => onAction(c.$1),
                    ),
                  ),
                const SizedBox(height: 6),
                const Text('Button guide', style: PanelText.studioTitle),
                const SizedBox(height: 4),
                const Text('Что делает каждая кнопка (как в оригинале)',
                    style: PanelText.studioSecondary),
                const SizedBox(height: 10),
                const _ButtonGuideCard(),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ButtonGuideCard extends StatelessWidget {
  const _ButtonGuideCard();

  static const _entries = <(String, String)>[
    (
      'fabula',
      'Play / pause (клавиша Space). При записи — запуск и остановка записи/воспроизведения.'
    ),
    (
      'codex',
      'Record arm: в остановке — пошаговая запись пэдов, при playback — live-запись (повторное нажатие выходит из записи, оставляя бит). С altero + plus — удвоить длину паттерна с дублированием нот.'
    ),
    (
      'minus / plus',
      'Центральные контекстные кнопки (клавиши − и + / numpad): шаги вперёд/назад (manus), altero + ± — по тактам; длина паттерна ±1 такт при codex; сэмпл ±1, altero + ± — ±10 (sonus); страницы edito; quantize / free time (quantum); перебор pocus; октава claves; источник входа LR/L/R/C (exemp); BPM ±1 (tempus).'
    ),
    (
      'magnitudo',
      'Белая ручка — мастер-громкость (master out). Нажатие открывает Summa.'
    ),
    (
      'faedr',
      'Фейдер — уровень активной группы (LIVEL). altero + faedr — сброс уровня.'
    ),
    (
      'pulsus (X)',
      'Красная ручка X: темп; amp в sonus; параметр страницы в edito; интервал в quantum; слот pocus.'
    ),
    (
      'metrum (Y)',
      'Коричневая ручка Y: swing; pitch в sonus; pan / trim / release / amp в edito; CAT/ANY в RAND.'
    ),
    (
      'sonus',
      'Режим выбора сэмпла: minus/plus листают текущий банк (DRUMS / PHRASES / INSTRUMENTS / ONE-SHOTS / SFX/FOLEY / KITS; банк и позиция видны на дисплее), altero + ± — ±10; пэд переименовывается, звучит превью.'
    ),
    (
      'edito',
      'Sonus Edito: страницы SND (oneshot/key/legato, pan), TR (trim), EN (attack/release), MUTO (mute group), RAND (рандомное распределение сэмплов).'
    ),
    (
      '🎲 (иконка костей)',
      'В шапке Studio: генерирует новый музыкально осмысленный случайный паттерн только для выбранной группы A / B / C / D (переключается чипами группы в Scenes).'
    ),
    (
      'Samples / Library',
      'ASSIGNED · 48 — назначенные на пэды, LIBRARY · 225 — вся библиотека. Банки переключаются чипами ALL / DRUMS / PHRASES / INSTRUMENTS / ONE-SHOTS / SFX·FOLEY / KITS на лету; TARGET PAD (A–D и ‹ ›) выбирает пэд прямо в Studio; клик по сэмплу назначает его на цель, RANDOM перемешивает.'
    ),
    (
      'claves',
      'Хроматический режим: выбранный пэд становится корневым сэмплом, 12 пэдов играют его по полутонам; minus/plus — октава.'
    ),
    (
      'manus',
      'Главный режим (manus); закрывает Studio, если открыта. С altero — committo.'
    ),
    (
      'committo',
      'Сохраняет снимок сцены (snapshot). Undo — altero + группа B.'
    ),
    (
      'tempus',
      'Режим темпа; повторные нажатия — tap tempo; X-ручка меняет BPM.'
    ),
    (
      'necto',
      'Режим Necto loop (индикатор; захват петли — отдельная research-задача).'
    ),
    (
      'demus',
      'Демо-режим: включает/выключает демо-грув с восстановлением ваших паттернов (9 демо-песен — задача DEMO_PACK).'
    ),
    (
      'exemp',
      'Режим сэмплирования; minus/plus выбирают источник входа LR / L / R / C (захват звука — Phase 1).'
    ),
    (
      'quantum',
      'Интервал и swing; minus = quantize, plus = free time. С altero — correctus.'
    ),
    (
      'correctus',
      'Квантайз нот выбранного пэда по сетке (при остановленном транспорте).'
    ),
    (
      'pocus',
      'Выбор слота punch-in pocus (minus/plus или X-ручка); DSP 12 эффектов — задача PUNCH_FX_COPY.'
    ),
    ('summa', 'Мастер-выход: громкость (magnitudo) и пиковый уровень.'),
    (
      'erado',
      'Режим стирания: нажатие пэда очищает все его ноты в паттерне. С altero — systema.'
    ),
    ('systema', 'Настройки: MIDI-канал / фильтр входа.'),
    (
      'altero',
      'Модификатор-защёлка: alt-действия (sonus→edito, manus→committo, tempus→necto, quantum→correctus, erado→systema, faedr→reset, группа B→undo); при вращении ручек — точная настройка ×0.35.'
    ),
    (
      'A–D',
      'Выбор активной группы (12 пэдов). Нижние половины split-клавиш нажимаются отдельно.'
    ),
    (
      'пэды 7…intra',
      'Игра пэдов; в codex-режиме — запись, в erado — стирание, в sonus/edito — выбор целевого пэда. Клавиатура 1–0, точка и Enter дублируют пэды.'
    ),
    (
      'summa / intus / sync·midi / data / ignito',
      'Выход (громкость) · вход (источник LR/L/R/C) · MIDI-шит · Studio с дорожками справа · standby (стоп + mute).'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('button-guide'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: SamplerColors.studioSurface,
        borderRadius: BorderRadius.circular(16),
        border:
            Border.all(color: SamplerColors.studioLine.withValues(alpha: 0.65)),
      ),
      child: Column(
        children: [
          for (var i = 0; i < _entries.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                border: i == _entries.length - 1
                    ? null
                    : Border(
                        bottom: BorderSide(
                            color: SamplerColors.studioLine
                                .withValues(alpha: 0.45)),
                      ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 98,
                    child: Text(
                      _entries[i].$1,
                      style: const TextStyle(
                        fontFamily: 'BarlowCondensed',
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                        color: SamplerColors.accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _entries[i].$2,
                      style: const TextStyle(
                        fontFamily: 'BarlowCondensed',
                        fontSize: 14.5,
                        height: 1.25,
                        color: SamplerColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _LibraryCard extends StatelessWidget {
  const _LibraryCard({
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.color,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String badge;
  final Color color;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: title,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: SamplerColors.studioSurface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: SamplerColors.studioLine.withValues(alpha: 0.65)),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                    color: color, borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: const Color(0xFFF4EBDD), size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'BarlowCondensed',
                        fontSize: 18.5,
                        fontWeight: FontWeight.w600,
                        color: SamplerColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'BarlowCondensed',
                        fontSize: 13.5,
                        height: 1.2,
                        color: SamplerColors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                badge,
                style: const TextStyle(
                  fontFamily: 'BarlowCondensed',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.8,
                  color: SamplerColors.accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChordsTab extends StatelessWidget {
  const _ChordsTab({
    required this.docked,
    required this.onToggleDock,
    required this.onDice,
    required this.onDiceLongPress,
  });

  final bool docked;
  final VoidCallback? onToggleDock;
  final VoidCallback onDice;
  final VoidCallback onDiceLongPress;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Column(
        children: [
          _StudioHeader(
            title: 'Chords',
            leftLabel: 'Phase 2',
            rightLabel: 'Keys',
            onLeft: () {},
            onRight: () {},
            docked: docked,
            onDock: onToggleDock,
            onDice: onDice,
            onDiceLongPress: onDiceLongPress,
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: SamplerColors.studioSurface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                    color: SamplerColors.studioLine.withValues(alpha: 0.65)),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.piano_rounded,
                      size: 46, color: SamplerColors.accent),
                  const SizedBox(height: 14),
                  const Text(
                    'Chords & Keyboard',
                    style: TextStyle(
                      fontFamily: 'BarlowCondensed',
                      fontSize: 26,
                      fontWeight: FontWeight.w600,
                      color: SamplerColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Velocity keyboard, triads, 6th/7th/9th extensions, three split zones and an arpeggiator synced to the sampler clock arrive in Phase 2.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'BarlowCondensed',
                      fontSize: 16,
                      height: 1.3,
                      color: SamplerColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final c in ['Maj', 'min', 'dim', 'm7', 'M7', '+'])
                        _ChordChip(label: c),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChordChip extends StatelessWidget {
  const _ChordChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: SamplerColors.studioRaised,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: SamplerColors.studioLine),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontFamily: 'BarlowCondensed',
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
          color: SamplerColors.accent,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Chrome: header + bottom pill navigation
// ---------------------------------------------------------------------------

class _StudioHeader extends StatelessWidget {
  const _StudioHeader({
    required this.title,
    required this.leftLabel,
    required this.rightLabel,
    required this.onLeft,
    required this.onRight,
    this.rightKey,
    this.rightAccent = false,
    this.docked = false,
    this.onDock,
    this.onDice,
    this.onDiceLongPress,
  });

  final bool rightAccent;

  final String title;
  final String leftLabel;
  final String rightLabel;
  final VoidCallback onLeft;
  final VoidCallback onRight;
  final Key? rightKey;
  final bool docked;
  final VoidCallback? onDock;
  final VoidCallback? onDice;
  final VoidCallback? onDiceLongPress;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 42,
      child: Row(
        children: [
          SizedBox(
            width: 92,
            child:
                _HeaderPill(label: leftLabel, onTap: onLeft, alignLeft: true),
          ),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SnowflakeMark(
                      size: 20, color: SamplerColors.gold, opacity: 0.9),
                  const SizedBox(width: 7),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'BarlowCondensed',
                      fontFamilyFallback: kUiFallback,
                      fontSize: 28,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.4,
                      color: SamplerColors.accentBright,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 92,
            child: _HeaderPill(
                key: rightKey,
                label: rightLabel,
                onTap: onRight,
                alignLeft: false,
                red: rightAccent),
          ),
          if (onDice != null) ...[
            const SizedBox(width: 6),
            _DiceButton(
              onTap: onDice!,
              onLongPress: onDiceLongPress,
            ),
          ],
          if (onDock != null) ...[
            const SizedBox(width: 6),
            _DockButton(docked: docked, onTap: onDock!),
          ],
        ],
      ),
    );
  }
}

/// Tilted 3D playing die icon (cream face, dark pips, extruded side).
class _DiceIconPainter extends CustomPainter {
  const _DiceIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-0.34); // ~ -19.5 degrees, clearly angled
    const half = 8.2;
    final face = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-half, -half, half * 2, half * 2),
      const Radius.circular(3.0),
    );

    // Extruded side (down-right) gives the die visual depth.
    canvas.drawRRect(
      face.shift(const Offset(1.5, 2.0)),
      Paint()..color = const Color(0xFF9E2A20),
    );
    canvas.drawRRect(
      face.shift(const Offset(0.7, 1.0)),
      Paint()..color = const Color(0xFFD64238),
    );

    // Cream face with soft gradient.
    final facePaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFFFDF7), Color(0xFFF6EDDD), Color(0xFFDCC9A6)],
        stops: [0.0, 0.55, 1.0],
      ).createShader(const Rect.fromLTWH(-half, -half, half * 2, half * 2));
    canvas.drawRRect(face, facePaint);
    canvas.drawRRect(
      face,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = const Color(0xFF2E7A6A),
    );

    // Pips (five) in a classic die pattern.
    final pip = Paint()..color = const Color(0xFF1F6D4C);
    const d = 4.15;
    for (final p in const [
      Offset(-d, -d),
      Offset(d, -d),
      Offset(0, 0),
      Offset(-d, d),
      Offset(d, d),
    ]) {
      canvas.drawCircle(p, 1.45, pip);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _DiceButton extends StatelessWidget {
  const _DiceButton({required this.onTap, this.onLongPress});

  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    const label =
        'Random pattern: новый паттерн выбранной группы A / B / C / D';
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            key: const ValueKey('studio-dice-button'),
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            onLongPress: onLongPress,
            child: _StudioKey(
              width: 36,
              height: 36,
              color: const Color(0xFF1E5A45),
              borderColor: const Color(0xFF0D1F1A),
              padding: const EdgeInsets.all(4),
              onTap: onTap,
              onLongPress: onLongPress,
              semanticLabel: label,
              child: const SizedBox(
                width: 24,
                height: 24,
                child: CustomPaint(painter: _DiceIconPainter()),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockButton extends StatelessWidget {
  const _DockButton({required this.docked, required this.onTap});

  final bool docked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = docked
        ? 'Открыть трек как основное окно'
        : 'Открыть трек сбоку справа от семплера';
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            key: const ValueKey('studio-dock-toggle'),
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: _StudioKey(
              width: 36,
              height: 36,
              color: docked ? const Color(0xFF2F7A5B) : const Color(0xFF1E5A45),
              borderColor:
                  docked ? const Color(0xFFFFC857) : const Color(0xFF0D1F1A),
              selected: docked,
              padding: EdgeInsets.zero,
              onTap: onTap,
              semanticLabel: label,
              child: Icon(
                docked
                    ? Icons.open_in_full_rounded
                    : Icons.view_sidebar_rounded,
                size: 18,
                color: docked ? SamplerColors.accentBright : SamplerColors.bone,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderPill extends StatelessWidget {
  const _HeaderPill(
      {super.key,
      required this.label,
      required this.onTap,
      required this.alignLeft,
      this.red = false});

  final String label;
  final VoidCallback onTap;
  final bool alignLeft;
  final bool red;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignLeft ? Alignment.centerLeft : Alignment.centerRight,
      child: Semantics(
        button: true,
        label: label,
        child: _StudioKey(
          height: 36,
          color: red ? const Color(0xFFD64238) : const Color(0xFFF6EDDD),
          borderColor: red ? const Color(0xFF701C0E) : const Color(0xFF786E48),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          onTap: onTap,
          semanticLabel: label,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'BarlowCondensed',
                fontFamilyFallback: kUiFallback,
                fontWeight: FontWeight.w600,
                fontSize: 19,
                height: 1.0,
                letterSpacing: 0.4,
                color: red ? SamplerColors.bone : SamplerColors.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StudioBottomNav extends StatelessWidget {
  const _StudioBottomNav({required this.activeIndex, required this.onSelect});

  final int activeIndex;
  final ValueChanged<int> onSelect;

  static const _items = [
    (label: 'Pads', icon: Icons.grid_view_rounded, keyName: 'pads'),
    (label: 'Samples', icon: Icons.graphic_eq_rounded, keyName: 'samples'),
    (label: 'Scenes', icon: Icons.view_timeline_rounded, keyName: 'scenes'),
    (label: 'Library', icon: Icons.folder_copy_rounded, keyName: 'library'),
    (label: 'Chords', icon: Icons.piano_rounded, keyName: 'chords'),
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      child: SizedBox(
        height: 60,
        child: Row(
          children: [
            for (var i = 0; i < _items.length; i++)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                      left: i == 0 ? 0 : 3,
                      right: i == _items.length - 1 ? 0 : 3),
                  child: Semantics(
                    button: true,
                    selected: activeIndex == i,
                    label: _items[i].label,
                    child: GestureDetector(
                      key: ValueKey('studio-nav-${_items[i].keyName}'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelect(i),
                      child: _StudioKey(
                        height: 60,
                        color: activeIndex == i
                            ? const Color(0xFFD64238)
                            : const Color(0xFF1E5A45),
                        borderColor: activeIndex == i
                            ? const Color(0xFF701C0E)
                            : const Color(0xFF0D1F1A),
                        selected: activeIndex == i,
                        padding: EdgeInsets.zero,
                        onTap: () => onSelect(i),
                        semanticLabel: _items[i].label,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              _items[i].icon,
                              size: 21,
                              // Same snow-cream ink as the main screen's
                              // green keys (e.g. PLAY) — no tan tint.
                              color: SamplerColors.bone,
                            ),
                            const SizedBox(height: 1),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                _items[i].label,
                                style: const TextStyle(
                                  fontFamily: 'BarlowCondensed',
                                  fontFamilyFallback: kUiFallback,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 17,
                                  height: 1.0,
                                  letterSpacing: 0.2,
                                  color: SamplerColors.bone,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SamplingDialog extends StatefulWidget {
  const _SamplingDialog({
    required this.backend,
    required this.activeGroup,
    required this.selectedPad,
    required this.padSampleIds,
    required this.onDone,
    required this.onAssigned,
  });

  final SamplerBackend backend;
  final int activeGroup;
  final int selectedPad;
  final List<int> padSampleIds;
  final ValueChanged<String> onDone;
  final void Function(int group, int pad, int sampleId) onAssigned;

  @override
  State<_SamplingDialog> createState() => _SamplingDialogState();
}

class _SamplingDialogState extends State<_SamplingDialog> {
  final _pathCtrl = TextEditingController();
  final _idCtrl = TextEditingController(text: '221');
  final _posCtrl = TextEditingController(text: '0.5');
  final _slicesCtrl = TextEditingController(text: '8');
  final _bpmCtrl = TextEditingController(text: '120');

  @override
  void dispose() {
    _pathCtrl.dispose();
    _idCtrl.dispose();
    _posCtrl.dispose();
    _slicesCtrl.dispose();
    _bpmCtrl.dispose();
    super.dispose();
  }

  void _finish(String message) {
    Navigator.of(context).pop();
    widget.onDone(message);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: SamplerColors.studioSurface,
      title:
          const Text('Sample import / auto-chop', style: PanelText.studioTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('sample-import-path'),
              controller: _pathCtrl,
              style: PanelText.studioBody,
              decoration: const InputDecoration(
                labelText: 'Audio path · WAV/AIFF/FLAC/MP3/OGG/M4A',
                labelStyle: PanelText.studioCaption,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('sample-live-pos'),
              controller: _posCtrl,
              style: PanelText.studioBody,
              decoration: const InputDecoration(
                labelText: 'Live chop position 0..1',
                labelStyle: PanelText.studioCaption,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('sample-chop-slices'),
              controller: _slicesCtrl,
              style: PanelText.studioBody,
              decoration: const InputDecoration(
                labelText: 'Auto-chop slices 1..12',
                labelStyle: PanelText.studioCaption,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('sample-chop-bpm'),
              controller: _bpmCtrl,
              style: PanelText.studioBody,
              decoration: const InputDecoration(
                labelText: 'Beat-chop BPM (0 = auto)',
                labelStyle: PanelText.studioCaption,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('sample-import-id'),
              controller: _idCtrl,
              style: PanelText.studioBody,
              decoration: const InputDecoration(
                labelText: 'User slot id (221–720)',
                labelStyle: PanelText.studioCaption,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('sample-import-btn'),
          onPressed: () {
            final id = int.tryParse(_idCtrl.text) ?? 221;
            final code = widget.backend.importUserSample(_pathCtrl.text.trim(),
                id, widget.activeGroup, widget.selectedPad);
            if (code == 0 && id >= 221) {
              widget.onAssigned(widget.activeGroup, widget.selectedPad, id);
            }
            _finish(code == 0
                ? 'Imported audio → user slot $id (group ${groupKeys[widget.activeGroup]})'
                : 'Import failed (code $code): format / slot 221–720 / max 500 · 32 MB');
          },
          child: const Text('IMPORT', style: PanelText.studioBody),
        ),
        TextButton(
          key: const ValueKey('sample-chop-btn'),
          onPressed: () {
            final id = int.tryParse(_idCtrl.text) ?? 221;
            final slices = (int.tryParse(_slicesCtrl.text) ?? 8).clamp(1, 12);
            final n = widget.backend.chopUserSample(
                _pathCtrl.text.trim(), widget.activeGroup, 0, slices, id);
            for (var i = 0; i < n && i < 12; i++) {
              widget.onAssigned(widget.activeGroup, i, id + i);
            }
            _finish(n > 0
                ? 'Auto-chop: $n slices → pads 1…$n (user slots $id…)'
                : 'Chop failed (need 1–12 slices and free slots)');
          },
          child: const Text('AUTO CHOP', style: PanelText.studioBody),
        ),
        TextButton(
          key: const ValueKey('sample-beat-chop-btn'),
          onPressed: () {
            final id = int.tryParse(_idCtrl.text) ?? 221;
            final slices = (int.tryParse(_slicesCtrl.text) ?? 8).clamp(1, 12);
            final bpm = double.tryParse(_bpmCtrl.text) ?? 120.0;
            final n = widget.backend.chopUserSampleBeat(
                _pathCtrl.text.trim(), widget.activeGroup, 0, slices, id, bpm);
            for (var i = 0; i < n && i < 12; i++) {
              widget.onAssigned(widget.activeGroup, i, id + i);
            }
            _finish(n > 0
                ? 'Beat-chop @ ${bpm <= 0 ? 'AUTO' : bpm.round()} BPM: $n slices → pads 1…$n'
                : 'Beat-chop failed');
          },
          child: const Text('BEAT CHOP', style: PanelText.studioBody),
        ),
        TextButton(
          key: const ValueKey('sample-live-chop-btn'),
          onPressed: () {
            final id = int.tryParse(_idCtrl.text) ?? 221;
            final frac = double.tryParse(_posCtrl.text) ?? 0.5;
            final n = widget.backend.chopUserSampleLive(
                _pathCtrl.text.trim(), widget.activeGroup, 0, id, frac);
            for (var i = 0; i < n && i < 12; i++) {
              widget.onAssigned(widget.activeGroup, i, id + i);
            }
            _finish(n > 0
                ? 'Live-chop @ ${frac.toStringAsFixed(2)}: $n parts → pads 1…$n'
                : 'Live-chop failed');
          },
          child: const Text('LIVE CHOP', style: PanelText.studioBody),
        ),
        TextButton(
          key: const ValueKey('sample-export-btn'),
          onPressed: () {
            final id = widget.padSampleIds[widget.selectedPad];
            final out = _pathCtrl.text.trim().isEmpty
                ? '/tmp/sample_$id.wav'
                : _pathCtrl.text.trim();
            final ok = widget.backend.exportUserSample(id, out);
            _finish(ok ? 'Exported sample $id → $out' : 'Export failed');
          },
          child: const Text('EXPORT', style: PanelText.studioBody),
        ),
      ],
    );
  }
}

class _WaveformEditor extends StatefulWidget {
  const _WaveformEditor({
    required this.backend,
    required this.group,
    required this.pad,
    required this.sampleId,
    required this.initialName,
    required this.onRename,
    required this.onAssigned,
    required this.onBankChanged,
    required this.onNotify,
  });

  final SamplerBackend backend;
  final int group;
  final int pad;
  final int sampleId;
  final String initialName;
  final ValueChanged<String> onRename;
  final void Function(int group, int pad, int sampleId) onAssigned;
  final VoidCallback? onBankChanged;
  final ValueChanged<String> onNotify;

  @override
  State<_WaveformEditor> createState() => _WaveformEditorState();
}

class _WaveformEditorState extends State<_WaveformEditor> {
  late final TextEditingController _nameCtrl;
  List<double> _peaks = const [];
  int _frames = 0;
  Timer? _sweepTimer;
  int _sweepTicks = 0;
  double _sweepPos = 0;
  bool _sweeping = false;

  bool get _editable => widget.sampleId >= 221;

  double get _durationSec => _frames > 0 ? _frames / 48000.0 : 2.0;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName);
    _reload();
  }

  void _reload() {
    final peaks = widget.backend.samplePeaks(widget.sampleId, points: 160);
    final frames = widget.backend.sampleFrames(widget.sampleId);
    if (!mounted) return;
    setState(() {
      _peaks = peaks;
      _frames = frames;
    });
  }

  @override
  void dispose() {
    _sweepTimer?.cancel();
    _nameCtrl.dispose();
    super.dispose();
  }

  void _saveName() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    widget.onRename(name);
    Navigator.of(context).pop();
  }

  void _transform(int op) {
    if (!_editable) return;
    final code = widget.backend.transformSample(widget.sampleId, op);
    if (code == 0) {
      widget.onBankChanged?.call();
      _reload();
      widget.onNotify(op == 0 ? 'Normalized' : 'Reversed');
    } else {
      widget.onNotify(op == 0 ? 'Normalize failed' : 'Reverse failed');
    }
  }

  void _startSweep(PointerDownEvent event) {
    if (!_editable) return;
    _sweepTimer?.cancel();
    _sweepTicks = 0;
    setState(() {
      _sweeping = true;
      _sweepPos = 0;
    });
    _sweepTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!mounted) return;
      _sweepTicks++;
      setState(() {
        _sweepPos = (_sweepTicks * 0.016 / _durationSec).clamp(0.0, 0.98);
      });
    });
  }

  void _finishSweep(PointerEvent event) {
    if (!_sweeping) return;
    _sweepTimer?.cancel();
    final fraction = _sweepPos.clamp(0.02, 0.98);
    setState(() => _sweeping = false);
    final newId = widget.backend
        .chopSampleLive(widget.sampleId, widget.group, widget.pad, fraction);
    if (newId > 0) {
      widget.onBankChanged?.call();
      widget.onAssigned(widget.group, widget.pad, widget.sampleId);
      if (widget.pad + 1 < 12) {
        widget.onAssigned(widget.group, widget.pad + 1, newId);
      }
      _reload();
      widget.onNotify('Live-chop @ ${(fraction * 100).round()}% → slot $newId');
    } else {
      widget.onNotify('Live-chop failed');
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = 'WAVEFORM · ${widget.initialName}';
    final duration = _durationSec.toStringAsFixed(2);
    return AlertDialog(
      backgroundColor: SamplerColors.studioSurface,
      title: Text(label, style: PanelText.studioTitle),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const ValueKey('wave-name'),
                controller: _nameCtrl,
                style: PanelText.studioBody,
                decoration: const InputDecoration(
                  labelText: 'Sample name',
                  labelStyle: PanelText.studioCaption,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                height: 120,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: const Color(0xFF0B100D),
                  border: Border.all(color: const Color(0xFF3A4735)),
                ),
                child: CustomPaint(
                  key: const ValueKey('wave-preview'),
                  painter: _WaveformPainter(
                    peaks: _peaks,
                    sweep: _sweepPos,
                    sweeping: _sweeping,
                    color: SamplerColors.accentBright,
                    sweepColor: SamplerColors.accent,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '$_frames frames · $duration s · ${_editable ? 'user slot ${widget.sampleId}' : 'ROM (read-only)'}',
                style: PanelText.studioCaption,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton(
                    key: const ValueKey('wave-normalize'),
                    onPressed: _editable ? () => _transform(0) : null,
                    child: const Text('NORMALIZE', style: PanelText.studioBody),
                  ),
                  TextButton(
                    key: const ValueKey('wave-reverse'),
                    onPressed: _editable ? () => _transform(1) : null,
                    child: const Text('REVERSE', style: PanelText.studioBody),
                  ),
                  Listener(
                    onPointerDown: _startSweep,
                    onPointerUp: _finishSweep,
                    onPointerCancel: _finishSweep,
                    child: Container(
                      key: const ValueKey('wave-live-chop'),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: _editable
                            ? SamplerColors.accentMuted
                            : SamplerColors.studioRaised,
                        border: Border.all(
                            color: _editable
                                ? SamplerColors.accent
                                : SamplerColors.studioLine),
                      ),
                      child: Text(
                        _sweeping
                            ? 'HOLD… RELEASE TO CUT'
                            : 'HOLD TO LIVE-CHOP',
                        style: const TextStyle(
                          fontFamily: 'BarlowCondensed',
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: SamplerColors.accentBright,
                        ),
                      ),
                    ),
                  ),
                  TextButton(
                    key: const ValueKey('wave-save-name'),
                    onPressed: _saveName,
                    child: const Text('SAVE NAME', style: PanelText.studioBody),
                  ),
                  TextButton(
                    key: const ValueKey('wave-close'),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('CLOSE', style: PanelText.studioBody),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  const _WaveformPainter({
    required this.peaks,
    required this.sweep,
    required this.sweeping,
    required this.color,
    required this.sweepColor,
  });

  final List<double> peaks;
  final double sweep;
  final bool sweeping;
  final Color color;
  final Color sweepColor;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    final center = Paint()
      ..color = const Color(0xFF3A4735)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, mid), Offset(size.width, mid), center);
    final buckets = peaks.length ~/ 2;
    if (buckets > 0) {
      final paint = Paint()
        ..color = color
        ..strokeWidth = (size.width / buckets).clamp(1.0, 4.0);
      final gap = size.width / buckets;
      for (var i = 0; i < buckets; i++) {
        final lo = peaks[i * 2].clamp(-1.0, 1.0);
        final hi = peaks[i * 2 + 1].clamp(-1.0, 1.0);
        final x = (i + 0.5) * gap;
        final y1 = mid - hi * (mid - 4);
        final y2 = mid - lo * (mid - 4);
        canvas.drawLine(Offset(x, y1), Offset(x, y2), paint);
      }
    }
    if (sweeping) {
      final x = sweep.clamp(0.0, 1.0) * size.width;
      final line = Paint()
        ..color = sweepColor
        ..strokeWidth = 2;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) {
    return oldDelegate.peaks != peaks ||
        oldDelegate.sweep != sweep ||
        oldDelegate.sweeping != sweeping;
  }
}
