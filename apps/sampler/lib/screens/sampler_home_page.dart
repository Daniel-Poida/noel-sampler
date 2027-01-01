import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';

import '../app/theme.dart';
import '../core/pattern_store.dart';
import '../core/punch_fx.dart';
import '../core/sampler_backend.dart';
import '../core/sample_catalog.dart';
import '../core/starter_kit.dart';
import '../core/tracker_data.dart';
import '../widgets/gothic_display.dart';
import '../widgets/group_key_face.dart';
import '../widgets/hardware_panel.dart';
import '../widgets/math_symbol.dart';
import '../widgets/midi_sheet.dart';
import '../widgets/pad_button.dart';
import '../widgets/segment_display.dart';
import '../widgets/xmas_decor.dart';
import 'studio_screen.dart';

/// Hardware key labels of the 3x4 pad matrix, row-major.
const _padCornerLabels = [
  '7',
  '8',
  '9',
  '4',
  '5',
  '6',
  '1',
  '2',
  '3',
  '.',
  '0',
  'enter'
];

const _quantumLabels = ['1/8', '1/8T', '1/16', '1/16T', '1/32'];
const _editPageLabels = ['SND', 'TRIM', 'ENV', 'MUTE', 'RAND', 'TIME'];
const _randomScopeLabels = ['A', 'B', 'C', 'D', 'ALL'];
const _inputSources = ['LR', 'L', 'R', 'C'];
const _clavesScaleLabels = [
  '12T',
  'MAJ',
  'MIN',
  'DOR',
  'PHR',
  'LYD',
  'MIX',
  'LOC',
  'MA.P',
  'MI.P'
];

enum PanelMode {
  manus,
  sonus,
  sonusEdito,
  tempus,
  necto,
  quantum,
  correctus,
  faedr,
  erado,
  systema,
  demus,
  exemp,
  pocus,
  summa,
  intus,
}

/// UI mirror of the engine's per-pad patch (Sonus / Sonus Edito).
class _PadEdit {
  double amp = 1.0;
  double pitch = 0.0;
  double pan = 0.0;
  int playMode = 0; // 0 oneshot, 1 key, 2 legato
  double trimStart = 0.0;
  double trimLen = 1.0;
  double attack = 0.0;
  double release = 0.03;
  int muteGroup = -1; // -1 = off, 0..3
}

class SamplerHomePage extends StatefulWidget {
  const SamplerHomePage({
    super.key,
    required this.backend,
    required this.packDir,
    this.storageDir,
  });

  final SamplerBackend backend;
  final String packDir;
  final String? storageDir;

  @override
  State<SamplerHomePage> createState() => _SamplerHomePageState();
}

class _SamplerHomePageState extends State<SamplerHomePage>
    with WidgetsBindingObserver {
  final ValueNotifier<SamplerTelemetry> _telemetry =
      ValueNotifier<SamplerTelemetry>(const SamplerTelemetry.empty());
  Timer? _timer;
  SamplerInitResult? _init;
  Object? _fatalError;
  bool _starting = true;
  bool _showAudioWarning = true;
  int _selectedGroup = 0;
  bool _studioOpen = false;
  bool _studioDocked = false;
  int _studioTab = 2;
  final Set<LogicalKeyboardKey> _keysDown = {};
  static const _windowChannel = MethodChannel('noel/window');
  static const _audioChannel = MethodChannel('noel/audio');
  static const _desktopSplitMinWidth = 760.0;

  late final PatternStore _patterns;
  List<SampleEntry> _catalog = [];
  late List<List<int>> _padSampleIds;
  late List<List<String>> _padNames;
  late List<List<_PadEdit>> _padEdits;

  PanelMode _mode = PanelMode.manus;
  bool _alteroArmed = false;
  bool _clavesActive = false;
  int _clavesScale = 0;
  int _clavesOctave = 0;
  int _clavesGroup = 0;
  int _clavesRootPad = 0;
  int _selectedPad = 0;
  int _stepCursor = 0;
  bool _recArmed = false;
  bool _recording = false;
  bool _standby = false;
  double _masterNorm = 0.77;
  double _masterGain = 1.0;
  final List<double> _groupGainNorm = [0.77, 0.77, 0.77, 0.77];
  final List<double> _groupSendNorm = [0.0, 0.0, 0.0, 0.0];
  int _masterFxKind = 0;
  double _masterFxX = 0.5;
  double _masterFxY = 0.5;
  double _masterCompDrive = 0.0;
  double _masterCompSpeed = 0.5;
  double _swing = 0.0;
  int _quantumIndex = 2;
  bool _quantizeOn = true;
  int _sonusEditPage = 0;
  int _randScope = 0; // 0..3 group A-D, 4 = ALL
  bool _randAny = false;
  double _knobYAccum = 0;
  int _pocusSlot = 0;
  int _inputSource = 0;
  bool _demoActive = false;
  bool _fullscreen = false;
  final Set<int> _punchPads = {};
  final Set<int> _soloGroups = {};
  Timer? _noteRepeatTimer;
  int? _noteRepeatPad;
  Timer? _countInTimer;
  int _countInLeft = 0;
  int _metronomeMode = 0;
  double _metronomeVolume = 0.5;
  int _timeSigNum = 4;
  int _timeSigDen = 4;
  bool _capturingSample = false;
  int _capturePad = -1;
  int _captureSlot = 0;
  int _midiClockMode = 0;
  double _nectoLength = 2.0;
  Timer? _midiClockTimer;
  int _arpMode = 0;
  int _arpOctaves = 1;
  final Set<int> _arpHeld = {};
  Timer? _arpTimer;
  int _arpStep = 0;
  final List<int> _padStretchMode = List<int>.filled(48, 0);
  final List<double> _padStretchValue = List<double>.filled(48, 1.0);
  final List<int> _faderAssign = [0, 0, 0, 0];
  final List<double> _faderNorm = [0.77, 0.77, 0.77, 0.77];
  static const _faderAssignmentNames = [
    'LEVEL',
    'MOD',
    'TIME',
    'LPF',
    'HPF',
    'FX SEND',
    'ATTACK',
    'RELEASE',
    'PAN',
    'PITCH',
    'VELOCITY',
    'MOD RATE'
  ];
  DateTime? _lastTempusTap;
  final List<int> _tapIntervalsMs = [];
  double _knobXAccum = 0;

  /// Hardware pad labels -> keyboard keys. Digits 1-0 play the pads printed
  /// with the same digits; '.' plays the dot pad and Enter plays 'intra'.
  static final Map<LogicalKeyboardKey, int> _padKeys = {
    LogicalKeyboardKey.digit7: 0,
    LogicalKeyboardKey.digit8: 1,
    LogicalKeyboardKey.digit9: 2,
    LogicalKeyboardKey.digit4: 3,
    LogicalKeyboardKey.digit5: 4,
    LogicalKeyboardKey.digit6: 5,
    LogicalKeyboardKey.digit1: 6,
    LogicalKeyboardKey.digit2: 7,
    LogicalKeyboardKey.digit3: 8,
    LogicalKeyboardKey.period: 9,
    LogicalKeyboardKey.digit0: 10,
    LogicalKeyboardKey.enter: 11,
    LogicalKeyboardKey.numpadEnter: 11,
    LogicalKeyboardKey.numpad7: 0,
    LogicalKeyboardKey.numpad8: 1,
    LogicalKeyboardKey.numpad9: 2,
    LogicalKeyboardKey.numpad4: 3,
    LogicalKeyboardKey.numpad5: 4,
    LogicalKeyboardKey.numpad6: 5,
    LogicalKeyboardKey.numpad1: 6,
    LogicalKeyboardKey.numpad2: 7,
    LogicalKeyboardKey.numpad3: 8,
    LogicalKeyboardKey.numpadDecimal: 9,
    LogicalKeyboardKey.numpad0: 10,
  };

  @override
  void initState() {
    super.initState();
    _patterns = PatternStore(widget.backend, storageDir: widget.storageDir)
      ..addListener(_onPatternsChanged);
    _catalog = loadSampleCatalog(widget.packDir);
    _padSampleIds = [
      for (var g = 0; g < 4; g++)
        [for (var p = 0; p < 12; p++) starterKit[g][p].sampleId]
    ];
    _padNames = [
      for (var g = 0; g < 4; g++)
        [for (var p = 0; p < 12; p++) starterKit[g][p].name]
    ];
    _padEdits = [
      for (var g = 0; g < 4; g++) [for (var p = 0; p < 12; p++) _PadEdit()]
    ];
    for (var g = 0; g < 4; g++) {
      for (var p = 0; p < 12; p++) {
        final id = _padSampleIds[g][p];
        for (final e in _catalog) {
          if (e.id == id && e.name.isNotEmpty) {
            _padNames[g][p] = e.name;
            break;
          }
        }
      }
    }
    _loadPadMap();
    _timer = Timer.periodic(
        const Duration(milliseconds: 16), (_) => _pollTelemetry());
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
    _windowChannel.setMethodCallHandler(_onWindowMethodCall);
    WidgetsBinding.instance.addObserver(this);
    _audioChannel.setMethodCallHandler(_onAudioMethodCall);
    _start();
  }

  Future<dynamic> _onWindowMethodCall(MethodCall call) async {
    if (call.method == 'fullscreenChanged' && mounted) {
      setState(() => _fullscreen = call.arguments == true);
    }
    return null;
  }

  Future<dynamic> _onAudioMethodCall(MethodCall call) async {
    if (call.method == 'resume') {
      await _resumeAudio();
    }
    return null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _resumeAudio();
    } else if (state == AppLifecycleState.paused) {
      widget.backend.pauseAudio();
    }
  }

  bool _audioResumeBusy = false;
  bool _audioResumeRequested = false;

  /// Restarts the audio stream after the app returns from background or an
  /// iOS AVAudioSession interruption, preserving the whole engine state.
  Future<void> _resumeAudio() async {
    if (_fatalError != null || _starting) return;
    if (_audioResumeBusy) {
      _audioResumeRequested = true;
      return;
    }
    _audioResumeBusy = true;
    try {
      for (var attempt = 0; attempt < 6; attempt++) {
        _audioResumeRequested = false;
        if (!mounted) return;
        final ok = widget.backend.resumeAudio();
        if (ok && !_audioResumeRequested) return;
        // Failed (session may not be active yet) or a newer native
        // notification arrived while resuming — retry shortly.
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
    } finally {
      _audioResumeBusy = false;
    }
  }

  String? get _padsFile {
    final dir = widget.storageDir;
    if (dir == null || dir.isEmpty) return null;
    return '$dir/pads.json';
  }

  String? get _samplesDir {
    final dir = widget.storageDir;
    if (dir == null || dir.isEmpty) return null;
    return '$dir/samples';
  }

  void _persistPadMap() {
    final path = _padsFile;
    if (path == null) return;
    try {
      File(path).parent.createSync(recursive: true);
      File(path).writeAsStringSync(jsonEncode({
        'sampleIds': _padSampleIds,
        'names': _padNames,
      }));
    } catch (_) {}
  }

  void _loadPadMap() {
    final path = _padsFile;
    if (path == null) return;
    try {
      final file = File(path);
      if (!file.existsSync()) return;
      final raw = jsonDecode(file.readAsStringSync());
      if (raw is! Map) return;
      final ids = raw['sampleIds'];
      final names = raw['names'];
      if (ids is List) {
        for (var g = 0; g < 4 && g < ids.length; g++) {
          final row = ids[g];
          if (row is! List) continue;
          for (var p = 0; p < 12 && p < row.length; p++) {
            _padSampleIds[g][p] = (row[p] as num).toInt();
          }
        }
      }
      if (names is List) {
        for (var g = 0; g < 4 && g < names.length; g++) {
          final row = names[g];
          if (row is! List) continue;
          for (var p = 0; p < 12 && p < row.length; p++) {
            _padNames[g][p] = row[p].toString();
          }
        }
      }
    } catch (_) {}
  }

  void _persistUserBank() {
    final dir = _samplesDir;
    if (dir != null) widget.backend.saveUserBank(dir);
  }

  void _onPatternsChanged() {
    if (!mounted) return;
    setState(() {
      final total = _patterns.stepCount(_selectedGroup);
      if (_stepCursor >= total) _stepCursor = total - 1;
      _timeSigNum = _patterns.timeSigNum;
      _timeSigDen = _patterns.timeSigDen;
    });
  }

  Future<void> _start() async {
    try {
      final result = await widget.backend.start(widget.packDir);
      if (!mounted) return;
      if (result.sampleCount > 0 || result.error == null) {
        final samplesDir = _samplesDir;
        if (samplesDir != null) {
          widget.backend.loadUserBank(samplesDir);
          for (var g = 0; g < 4; g++) {
            for (var p = 0; p < 12; p++) {
              widget.backend.assignPad(g, p, _padSampleIds[g][p]);
            }
          }
        }
        widget.backend.setTempo(_patterns.projectBpm);
        widget.backend
            .setTimeSignature(_patterns.timeSigNum, _patterns.timeSigDen);
        _patterns.pushAll();
      }
      setState(() {
        _init = result;
        _starting = false;
        _timeSigNum = _patterns.timeSigNum;
        _timeSigDen = _patterns.timeSigDen;
        if (result.sampleCount == 0 && result.error != null) {
          _fatalError = result.error;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _fatalError = e;
        _starting = false;
      });
    }
  }

  void _pollTelemetry() {
    if (!mounted || _fatalError != null) return;
    final next = widget.backend.readTelemetry();
    final wasPlaying = _telemetry.value.playing;
    if (next != _telemetry.value) {
      _telemetry.value = next;
      if (next.midiOutputConnected) widget.backend.pumpMidiOut();
      if (wasPlaying != next.playing) {
        if (_midiClockMode == 2) {
          widget.backend.sendMidiTransport(next.playing ? 0 : 1);
        }
        if (next.playing && _midiClockMode == 2) {
          _scheduleMidiClock();
        } else if (!next.playing) {
          _midiClockTimer?.cancel();
          _midiClockTimer = null;
        }
      }
    }
  }

  void _scheduleMidiClock() {
    _midiClockTimer?.cancel();
    _midiClockTimer = null;
    if (_midiClockMode != 2 || !_telemetry.value.playing) return;
    final bpm = _telemetry.value.bpm.clamp(40.0, 399.0);
    final ms = (60000.0 / (bpm * 24.0)).round().clamp(2, 200);
    _midiClockTimer = Timer(Duration(milliseconds: ms), () {
      if (!mounted) return;
      if (_midiClockMode == 2 && _telemetry.value.playing) {
        widget.backend.sendMidiClock();
        _scheduleMidiClock();
      }
    });
  }

  @override
  void dispose() {
    _midiClockTimer?.cancel();
    _stopArp();
    _cancelCountIn();
    _stopNoteRepeat();
    _releasePunch();
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    WidgetsBinding.instance.removeObserver(this);
    _windowChannel.setMethodCallHandler(null);
    _audioChannel.setMethodCallHandler(null);
    _timer?.cancel();
    _telemetry.dispose();
    _patterns.removeListener(_onPatternsChanged);
    _patterns.dispose();
    widget.backend.dispose();
    super.dispose();
  }

  void _selectGroup(int group) {
    if (_mode == PanelMode.pocus) {
      HapticFeedback.selectionClick();
      setState(() {
        if (!_soloGroups.add(group.clamp(0, 3))) {
          _soloGroups.remove(group.clamp(0, 3));
        }
      });
      var mask = 0;
      for (final g in _soloGroups) {
        mask |= 1 << g;
      }
      widget.backend.setSoloMask(mask);
      return;
    }
    if (group == _selectedGroup) return;
    HapticFeedback.selectionClick();
    if (_alteroArmed) {
      // altero + GROUP B = undo, like on hardware.
      _alteroArmed = false;
      if (group == 1) {
        _patterns.undo();
        _toast('Undo');
        return;
      }
    }
    if (_clavesActive) {
      _stopArp();
      _arpHeld.clear();
      widget.backend.setClaves(
          enabled: false, group: _clavesGroup, pad: _clavesRootPad, octave: 0);
      _clavesActive = false;
    }
    setState(() {
      _selectedGroup = group;
      _stepCursor = _stepCursor.clamp(0, _patterns.stepCount(group) - 1);
    });
    widget.backend.setActiveGroup(group);
  }

  void _previewPadOnce(int group, int pad) {
    widget.backend.padDown(group, pad, velocity: 112);
    Future<void>.delayed(const Duration(milliseconds: 220), () {
      widget.backend.padUp(group, pad);
    });
  }

  int _currentRecordStep() {
    final group = _selectedGroup;
    final bars = _patterns.bars(group);
    final maxStep = bars * trackerStepsPerBar;
    if (_telemetry.value.playing) {
      final lenTicks = patternTicksForBars(bars);
      final local = _telemetry.value.playheadTick % lenTicks;
      return ((local / trackerStepTicks).round()).clamp(0, maxStep - 1);
    }
    return _stepCursor.clamp(0, maxStep - 1);
  }

  void _padDown(int pad, {double pressure = 1.0}) {
    HapticFeedback.lightImpact();
    if (_demoActive &&
        !_telemetry.value.playing &&
        pad >= 0 &&
        pad < _patterns.demoCount) {
      _selectDemo(pad);
      return;
    }
    if (_mode == PanelMode.pocus) {
      final slot = pad.clamp(0, 11);
      if (_punchPads.add(slot)) {
        widget.backend.punchDown(slot, _punchDepthFromPressure(pressure));
      }
      return;
    }
    if (_clavesActive && _arpMode > 0) {
      if (_arpHeld.add(pad.clamp(0, 11))) _startArp();
      return;
    }
    final group = _selectedGroup;
    if (_mode == PanelMode.faedr) {
      final assign = pad.clamp(0, 11);
      setState(() => _faderAssign[group] = assign);
      widget.backend.setFader(group, assign, _faderNorm[group]);
      return;
    }
    if ((_mode == PanelMode.exemp || _mode == PanelMode.intus) &&
        !_clavesActive) {
      final current = _padSampleIds[group][pad];
      final slot = current >= 221 ? current : 0;
      widget.backend.startSampleCapture(_inputSource, 1.0);
      setState(() {
        _capturingSample = true;
        _capturePad = pad;
        _captureSlot = slot;
        _selectedPad = pad;
      });
      return;
    }
    setState(() => _selectedPad = pad);

    if (_mode == PanelMode.sonusEdito && _sonusEditPage == 4) {
      _randomizeSamples(
        group: _randScope == 4 ? null : _randScope,
        anyCategory: _randAny,
      );
    } else if (_mode == PanelMode.erado) {
      _patterns.clearPad(group, pad);
    } else if (_mode == PanelMode.correctus) {
      final gridSteps = [2, 1, 1, 1, 1][_quantumIndex];
      _patterns.quantizePad(group, pad, gridSteps: gridSteps);
      _toast('CORRECT ${_quantumLabels[_quantumIndex]}');
    }

    final armedStoppedStep = _recArmed && !_telemetry.value.playing;
    if (armedStoppedStep || (_recording && _telemetry.value.playing)) {
      final step = _currentRecordStep();
      _patterns.addNote(group, pad, step, velocity: 112);
      if (armedStoppedStep) {
        final maxStep = _patterns.stepCount(group);
        setState(() => _stepCursor = (step + 1).clamp(0, maxStep - 1));
      }
    }

    widget.backend.padDown(group, pad);
    if (_mode == PanelMode.quantum && !_clavesActive) {
      _startNoteRepeat(pad);
    }
  }

  static const _quantumTicks = [48, 32, 24, 16, 12];

  void _stopNoteRepeat() {
    _noteRepeatTimer?.cancel();
    _noteRepeatTimer = null;
    _noteRepeatPad = null;
  }

  void _startNoteRepeat(int pad) {
    _noteRepeatTimer?.cancel();
    _noteRepeatPad = pad;
    final ticks = _quantumTicks[_quantumIndex.clamp(0, 4)];
    final bpm = _telemetry.value.bpm.clamp(40.0, 399.0);
    final ms = (ticks / (bpm * 96.0) * 60000.0).round().clamp(16, 2000);
    _noteRepeatTimer = Timer.periodic(Duration(milliseconds: ms), (_) {
      if (!mounted) return;
      final g = _selectedGroup;
      widget.backend.padDown(g, pad, velocity: 112);
      Future<void>.delayed(const Duration(milliseconds: 24), () {
        if (mounted) widget.backend.padUp(g, pad);
      });
    });
  }

  String _toastTextForPad(int group, int pad) =>
      '${groupKeys[group]} · ${_padNames[group][pad]}';

  void _padUp(int pad) {
    if (_arpHeld.remove(pad.clamp(0, 11))) {
      if (_arpHeld.isEmpty) _stopArp();
      return;
    }
    if (_capturingSample && _capturePad == pad) {
      final group = _selectedGroup;
      final id = widget.backend.stopSampleCapture(group, pad, _captureSlot);
      setState(() {
        _capturingSample = false;
        _capturePad = -1;
        if (id > 0) {
          _padSampleIds[group][pad] = id;
          _padNames[group][pad] = 'USER $id';
        }
      });
      if (id > 0) {
        _persistUserBank();
        _persistPadMap();
      }
      final label = _toastTextForPad(group, pad);
      _toast(id > 0
          ? 'Sampled → $label · user slot $id'
          : 'Sample capture failed (no audio input / permission)');
      return;
    }
    final slot = pad.clamp(0, 11);
    if (_noteRepeatPad == pad) _stopNoteRepeat();
    if (_punchPads.remove(slot)) {
      widget.backend.punchUp(slot);
    }
    if (_mode == PanelMode.pocus) return;
    widget.backend.padUp(_selectedGroup, pad);
  }

  bool _handleKeyEvent(KeyEvent event) {
    // Number keys 1-0 / . / Enter always play the matching hardware pads,
    // including when the Studio/tracks panel is open (main view or docked).
    if (_starting || _fatalError != null) return false;
    final key = event.logicalKey;
    final isSpace = key == LogicalKeyboardKey.space;
    final isMinus = key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract;
    final isPlus = key == LogicalKeyboardKey.add ||
        key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.numpadAdd;
    if (key == LogicalKeyboardKey.escape && _fullscreen) {
      if (event is KeyDownEvent) _setNativeFullscreen(false);
      return true;
    }
    if (isSpace || isMinus || isPlus) {
      if (event is KeyDownEvent) {
        if (isSpace) {
          _onFabula();
        } else if (isMinus) {
          _handleCommand('minus');
        } else {
          _handleCommand('plus');
        }
      }
      return true;
    }
    final pad = _padKeys[key];
    if (pad == null) return false;
    if (event is KeyDownEvent) {
      if (_keysDown.add(key)) _padDown(pad);
      return true;
    }
    if (event is KeyUpEvent) {
      if (_keysDown.remove(key)) _padUp(pad);
      return true;
    }
    return event is KeyRepeatEvent;
  }

  void _releaseAllKeys() {
    _stopNoteRepeat();
    if (_keysDown.isNotEmpty) {
      for (final key in _keysDown.toList()) {
        final pad = _padKeys[key];
        if (pad != null) _padUp(pad);
      }
      _keysDown.clear();
    }
    _releasePunch();
  }

  void _releasePunch() {
    _stopNoteRepeat();
    if (_punchPads.isNotEmpty) {
      for (final slot in _punchPads) {
        widget.backend.punchUp(slot);
      }
      _punchPads.clear();
    }
    if (_soloGroups.isNotEmpty) {
      _soloGroups.clear();
      widget.backend.setSoloMask(0);
    }
  }

  double _punchDepthFromPressure(double pressure) {
    if (!pressure.isFinite || pressure <= 0.0 || pressure >= 0.98) {
      return 0.8;
    }
    return pressure.clamp(0.2, 1.0);
  }

  void _applyTempo(double next) {
    final t = _telemetry.value;
    final clamped = next.clamp(40.0, 399.0);
    if ((clamped - t.bpm).abs() < 0.0001) return;
    widget.backend.setTempo(clamped);
    _patterns.updateProjectTempo(clamped);
    _telemetry.value = SamplerTelemetry(
      transportState: t.transportState,
      activeGroup: t.activeGroup,
      activeVoices: t.activeVoices,
      tempoCentiBpm: (clamped * 100).round(),
      playheadTick: t.playheadTick,
      bar: t.bar,
      beat: t.beat,
      step: t.step,
      peakLeft: t.peakLeft,
      peakRight: t.peakRight,
      padLedMasks: t.padLedMasks,
      droppedEvents: t.droppedEvents,
      sampleCount: t.sampleCount,
      midiInputConnected: t.midiInputConnected,
      midiOutputConnected: t.midiOutputConnected,
      audioRunning: t.audioRunning,
    );
  }

  void _changeTempo(double delta) {
    HapticFeedback.selectionClick();
    _applyTempo(_telemetry.value.bpm + delta);
  }

  void _toast(String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.removeCurrentSnackBar();
    // Keep panel notifications inside the sampler block when Studio is
    // docked next to it, instead of spanning the whole desktop window.
    final width = MediaQuery.sizeOf(context).width;
    final split = _isDesktopPlatform() &&
        _studioOpen &&
        _studioDocked &&
        width >= _desktopSplitMinWidth;
    final sidebarW =
        split ? math.min(600.0, math.max(340.0, width - 560.0)) : 0.0;
    messenger.showSnackBar(SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      margin: EdgeInsets.fromLTRB(16, 0, sidebarW + 16, 24),
      duration: const Duration(seconds: 2),
    ));
  }

  bool _takeAltero() {
    if (!_alteroArmed) return false;
    setState(() => _alteroArmed = false);
    return true;
  }

  Future<void> _setNativeSidebar(bool open) async {
    if (!_isDesktopPlatform()) return;
    try {
      await _windowChannel.invokeMethod('setSidebar', {'open': open});
    } catch (_) {
      // Native host (tests/other platforms) does not implement the channel.
    }
  }

  Future<void> _setNativeFullscreen(bool value) async {
    if (!_isDesktopPlatform()) return;
    try {
      final result = await _windowChannel.invokeMethod<bool>(
        'setFullscreen',
        {'value': value},
      );
      if (!mounted) return;
      setState(() => _fullscreen = result ?? value);
    } catch (_) {
      // Native host (tests/other platforms) does not implement the channel.
    }
  }

  void _openStudio(int tab) {
    _releaseAllKeys();
    setState(() {
      _mode = PanelMode.manus;
      _studioOpen = true;
      // Default: Studio/tracks open as the main window. The side panel is
      // only used via the explicit dock button inside Studio.
      _studioDocked = false;
      _studioTab = tab;
    });
  }

  void _closeStudio() {
    _releaseAllKeys();
    if (!_studioOpen) return;
    final wasDocked = _studioDocked;
    setState(() {
      _studioOpen = false;
      _studioDocked = false;
    });
    if (wasDocked) _setNativeSidebar(false);
  }

  void _toggleStudioDock() {
    if (!_isDesktopPlatform() || !_studioOpen) return;
    final next = !_studioDocked;
    setState(() => _studioDocked = next);
    _setNativeSidebar(next);
  }

  Future<void> _openMidi() async {
    await showMidiDevicesSheet(context, widget.backend);
  }

  // -------------------------------------------------------------------------
  // Original-style panel commands
  // -------------------------------------------------------------------------

  void _handleCommand(String cmd) {
    if (_mode == PanelMode.necto &&
        cmd != 'necto' &&
        cmd != 'altero' &&
        cmd != 'minus' &&
        cmd != 'plus') {
      widget.backend.setNectoLoop(false);
    }
    if (_mode == PanelMode.quantum && cmd != 'quantum') {
      _stopNoteRepeat();
    }
    if (_mode == PanelMode.pocus &&
        cmd != 'pocus' &&
        cmd != 'minus' &&
        cmd != 'plus') {
      _releasePunch();
    }
    switch (cmd) {
      case 'summa':
        _showMasterSheet();
        break;
      case 'intus':
        _showInputSheet();
        break;
      case 'midi':
        _openMidi();
        break;
      case 'data':
        _openStudio(2);
        break;
      case 'ignito':
        _toggleStandby();
        break;
      case 'claves':
        _toggleClaves();
        break;
      case 'faedr':
        if (_takeAltero()) {
          _resetGroupGain();
        } else {
          setState(() {
            _alteroArmed = false;
            _mode =
                _mode == PanelMode.faedr ? PanelMode.manus : PanelMode.faedr;
          });
        }
        break;
      case 'altero':
        setState(() => _alteroArmed = !_alteroArmed);
        break;
      case 'sonus':
        if (_takeAltero()) {
          _enterSonusEdito();
        } else {
          setState(() {
            _alteroArmed = false;
            _mode = PanelMode.sonus;
          });
        }
        break;
      case 'edito':
        _enterSonusEdito();
        break;
      case 'manus':
        if (_takeAltero()) {
          _commitScene();
        } else {
          _closeStudio();
          setState(() {
            _alteroArmed = false;
            _mode = PanelMode.manus;
          });
        }
        break;
      case 'committo':
        _commitScene();
        break;
      case 'tempus':
        if (_takeAltero()) {
          _enterNecto();
        } else {
          _enterTempus();
        }
        break;
      case 'necto':
        _enterNecto();
        break;
      case 'demus':
        _toggleDemo();
        break;
      case 'exemp':
        setState(() {
          _alteroArmed = false;
          _mode = PanelMode.exemp;
        });
        break;
      case 'quantum':
        if (_takeAltero()) {
          _enterCorrectus();
        } else {
          setState(() {
            _alteroArmed = false;
            _mode = PanelMode.quantum;
          });
        }
        break;
      case 'correctus':
        _enterCorrectus();
        break;
      case 'pocus':
        if (_takeAltero()) {
          _showMasterSheet();
        } else {
          _cyclePocus();
        }
        break;
      case 'erado':
        if (_takeAltero()) {
          _showSystemSheet();
        } else {
          setState(() {
            _alteroArmed = false;
            _mode =
                _mode == PanelMode.erado ? PanelMode.manus : PanelMode.erado;
          });
        }
        break;
      case 'systema':
        _showSystemSheet();
        break;
      case 'minus':
        _stepDelta(-1);
        break;
      case 'plus':
        _stepDelta(1);
        break;
      case 'codex':
        _onCodex();
        break;
      case 'fabula':
        _onFabula();
        break;
    }
  }

  void _stopArp() {
    _arpTimer?.cancel();
    _arpTimer = null;
    _arpStep = 0;
  }

  void _fireArpTick() {
    if (_arpHeld.isEmpty) return;
    final pads = _arpHeld.toList()..sort();
    final octs = _arpOctaves.clamp(1, 3);
    final entries = <(int, int)>[
      for (var oct = 0; oct < octs; oct++)
        for (final p in pads) (p, oct)
    ];
    final n = entries.length;
    int idx;
    if (_arpMode == 2) {
      idx = n - 1 - (_arpStep % n);
    } else if (_arpMode == 3) {
      final cycle = n == 1 ? 1 : (n * 2 - 2);
      final pr = _arpStep % cycle;
      idx = pr < n ? pr : cycle - pr;
    } else {
      idx = _arpStep % n;
    }
    _arpStep++;
    final entry = entries[idx.clamp(0, n - 1)];
    final pad = entry.$1;
    final oct = entry.$2;
    final g = _selectedGroup;
    if (oct != 0 && _clavesActive) {
      widget.backend.setClaves(
          enabled: true,
          group: _clavesGroup,
          pad: _clavesRootPad,
          octave: _clavesOctave + oct);
    }
    widget.backend.padDown(g, pad, velocity: 112);
    if (oct != 0 && _clavesActive) {
      widget.backend.setClaves(
          enabled: true,
          group: _clavesGroup,
          pad: _clavesRootPad,
          octave: _clavesOctave);
    }
    Future<void>.delayed(const Duration(milliseconds: 35), () {
      if (mounted) widget.backend.padUp(g, pad);
    });
  }

  void _startArp() {
    if (_arpTimer != null) return;
    final ticks = _quantumTicks[_quantumIndex.clamp(0, 4)];
    final bpm = _telemetry.value.bpm.clamp(40.0, 399.0);
    final ms = (ticks / (bpm * 96.0) * 60000.0).round().clamp(16, 2000);
    _fireArpTick();
    _arpTimer = Timer.periodic(Duration(milliseconds: ms), (_) {
      if (!mounted) return;
      _fireArpTick();
    });
  }

  void _cancelCountIn() {
    _countInTimer?.cancel();
    _countInTimer = null;
    _countInLeft = 0;
  }

  void _onCodex() {
    final playing = _telemetry.value.playing;
    HapticFeedback.selectionClick();
    setState(() {
      _alteroArmed = false;
      if (!playing) {
        _recArmed = !_recArmed;
        _recording = false;
      } else if (_recording) {
        _recording = false;
        _recArmed = false;
      } else {
        _recording = true;
        _recArmed = true;
      }
      if (!_recArmed) _cancelCountIn();
    });
    widget.backend.setRecording(_recording);
  }

  void _onFabula() {
    HapticFeedback.mediumImpact();
    if (_countInLeft > 0) {
      _cancelCountIn();
      setState(() {});
      return;
    }
    final playing = _telemetry.value.playing;
    if (playing) {
      widget.backend.stop();
      widget.backend.setRecording(false);
      setState(() {
        _recording = false;
        _recArmed = false;
        _stepCursor = 0;
        _cancelCountIn();
      });
    } else if (_recArmed) {
      final beatMs = (60000.0 / _telemetry.value.bpm.clamp(40.0, 399.0))
          .round()
          .clamp(120, 1500);
      setState(() => _countInLeft = 4);
      _countInTimer?.cancel();
      _countInTimer = Timer.periodic(Duration(milliseconds: beatMs), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        if (_countInLeft <= 1) {
          timer.cancel();
          _countInTimer = null;
          widget.backend.play();
          widget.backend.setRecording(true);
          setState(() {
            _countInLeft = 0;
            _recording = true;
          });
        } else {
          setState(() => _countInLeft -= 1);
        }
      });
    } else {
      widget.backend.play();
    }
  }

  void _commitScene() {
    _patterns.commit();
    setState(() {
      _alteroArmed = false;
      _mode = PanelMode.manus;
    });
    _toast('Committed · scene snapshot saved');
  }

  void _toggleClaves() {
    HapticFeedback.selectionClick();
    if (_clavesActive) {
      _stopArp();
      _arpHeld.clear();
      setState(() {
        _clavesActive = false;
        _alteroArmed = false;
      });
      widget.backend.setClaves(
          enabled: false, group: _clavesGroup, pad: _clavesRootPad, octave: 0);
      return;
    }
    final group = _selectedGroup;
    final pad = _selectedPad;
    setState(() {
      _clavesActive = true;
      _clavesOctave = 0;
      _clavesGroup = group;
      _clavesRootPad = pad;
      _alteroArmed = false;
      _mode = PanelMode.manus;
    });
    widget.backend.setClavesScale(_clavesScale);
    widget.backend.setClaves(enabled: true, group: group, pad: pad, octave: 0);
    _previewPadOnce(group, pad);
  }

  void _resetGroupGain() {
    final g = _selectedGroup;
    setState(() {
      _alteroArmed = false;
      _groupGainNorm[g] = 0.77;
      _faderNorm[g] = 0.77;
      _faderAssign[g] = 0;
    });
    widget.backend.setFader(g, 0, 0.77);
    widget.backend.clearFaderAutomation(g);
    _toast('FADER · reset');
  }

  void _enterSonusEdito() {
    setState(() {
      _alteroArmed = false;
      _mode = PanelMode.sonusEdito;
      _sonusEditPage = 0;
      _knobXAccum = 0;
      _knobYAccum = 0;
    });
  }

  void _enterTempus() {
    final now = DateTime.now();
    final last = _lastTempusTap;
    if (last != null) {
      final ms = now.difference(last).inMilliseconds;
      if (ms > 120 && ms < 2000) {
        _tapIntervalsMs.add(ms);
        if (_tapIntervalsMs.length > 4) _tapIntervalsMs.removeAt(0);
        final avg =
            _tapIntervalsMs.reduce((a, b) => a + b) / _tapIntervalsMs.length;
        if (avg > 50) _applyTempo(60000.0 / avg);
      } else if (ms >= 2000) {
        _tapIntervalsMs.clear();
      }
    }
    _lastTempusTap = now;
    setState(() {
      _alteroArmed = false;
      _mode = PanelMode.tempus;
    });
  }

  void _enterNecto() {
    final next = _mode != PanelMode.necto;
    widget.backend.setNectoLoop(next);
    setState(() {
      _alteroArmed = false;
      _mode = next ? PanelMode.necto : PanelMode.manus;
    });
  }

  void _enterCorrectus() {
    setState(() {
      _alteroArmed = false;
      _mode = PanelMode.correctus;
      _knobXAccum = 0;
    });
  }

  void _cyclePocus() {
    if (_mode == PanelMode.pocus) {
      _releasePunch();
      setState(() {
        _alteroArmed = false;
        _mode = PanelMode.manus;
      });
      return;
    }
    _releasePunch();
    setState(() {
      _alteroArmed = false;
      _mode = PanelMode.pocus;
    });
  }

  void _toggleDemo() {
    HapticFeedback.mediumImpact();
    if (_demoActive) {
      widget.backend.stop();
      widget.backend.setRecording(false);
      _patterns.exitDemo();
      setState(() {
        _demoActive = false;
        _recArmed = false;
        _recording = false;
        _mode = PanelMode.manus;
      });
      return;
    }
    _patterns.enterDemo(0);
    widget.backend.play();
    setState(() {
      _demoActive = true;
      _recArmed = false;
      _recording = false;
      _mode = PanelMode.demus;
    });
    _toast('DEMO 1/${_patterns.demoCount} · ${_patterns.demoName}');
  }

  void _selectDemo(int index) {
    final clamped = index.clamp(0, _patterns.demoCount - 1);
    _patterns.enterDemo(clamped);
    if (!_telemetry.value.playing) widget.backend.play();
    setState(() {
      _demoActive = true;
      _mode = PanelMode.demus;
    });
    _toast(
        'DEMO ${clamped + 1}/${_patterns.demoCount} · ${_patterns.demoName}');
  }

  void _toggleStandby() {
    setState(() {
      _standby = !_standby;
      _alteroArmed = false;
    });
    if (_standby) {
      widget.backend.stop();
      widget.backend.setMasterGain(0.0);
    } else {
      widget.backend.setMasterGain(_masterGain);
    }
  }

  void _browseSample(int dir) {
    if (_catalog.isEmpty) return;
    final group = _selectedGroup;
    final pad = _selectedPad;
    final currentId = _padSampleIds[group][pad];
    var idx = _catalog.indexWhere((e) => e.id == currentId);
    if (idx < 0) idx = 0;
    idx = (idx + dir) % _catalog.length;
    if (idx < 0) idx += _catalog.length;
    final entry = _catalog[idx];
    setState(() {
      _padSampleIds[group][pad] = entry.id;
      _padNames[group][pad] = entry.name;
      _padEdits[group][pad] = _PadEdit();
    });
    widget.backend.assignPad(group, pad, entry.id);
    _previewPadOnce(group, pad);
  }

  bool _sampleMatchesGroup(int group, SampleEntry e) {
    switch (group) {
      case 0:
        return e.id >= 1 && e.id <= 69;
      case 1:
        return e.id >= 115 && e.id <= 155;
      case 2:
        return e.id >= 70 && e.id <= 127;
      default:
        return (e.id >= 156 && e.id <= 220) || (e.id >= 1000 && e.id <= 1005);
    }
  }

  /// Random distribution of samples across pads. With [group] null all 48 pads
  /// are redistributed; otherwise one group (A-D). Category matching keeps
  /// drums in A, low/stabs in B, instruments in C and KITS/Foley in D unless
  /// [anyCategory] is set.
  void _randomizeSamples({
    int? group,
    bool anyCategory = false,
    bool announce = true,
  }) {
    if (_catalog.isEmpty) return;
    final rng = math.Random(DateTime.now().microsecondsSinceEpoch);
    final groups = group == null ? [0, 1, 2, 3] : [group.clamp(0, 3)];
    for (final g in groups) {
      final filtered = anyCategory
          ? _catalog
          : _catalog.where((e) => _sampleMatchesGroup(g, e)).toList();
      final pool = filtered.isEmpty ? _catalog : filtered;
      final picked = <SampleEntry>[];
      if (pool.length >= 12) {
        final shuffled = List<SampleEntry>.from(pool)..shuffle(rng);
        picked.addAll(shuffled.take(12));
      } else {
        for (var p = 0; p < 12; p++) {
          picked.add(pool[rng.nextInt(pool.length)]);
        }
      }
      for (var p = 0; p < 12; p++) {
        final entry = picked[p];
        _padSampleIds[g][p] = entry.id;
        _padNames[g][p] = entry.name;
        _padEdits[g][p] = _PadEdit();
        widget.backend.assignPad(g, p, entry.id);
      }
    }
    _persistPadMap();
    setState(() {});
    if (announce) {
      _toast(group == null
          ? 'Random: all 48 pads redistributed'
          : 'Random: group ${groupKeys[group]} redistributed');
    }
  }

  void _selectTarget(int group, int pad) {
    final g = group.clamp(0, 3);
    final p = pad.clamp(0, 11);
    if (g != _selectedGroup) {
      _selectGroup(g);
    }
    setState(() => _selectedPad = p);
  }

  void _renamePad(int group, int pad, String name) {
    final g = group.clamp(0, 3);
    final p = pad.clamp(0, 11);
    final clean = name.trim();
    if (clean.isEmpty) return;
    setState(() {
      _padNames[g][p] = clean;
      _padEdits[g][p] = _PadEdit();
    });
    _persistPadMap();
  }

  void _assignSample(int group, int pad, int sampleId) {
    SampleEntry? entry;
    for (final e in _catalog) {
      if (e.id == sampleId) {
        entry = e;
        break;
      }
    }
    if (entry == null && sampleId < 221) return;
    setState(() {
      _padSampleIds[group][pad] = sampleId;
      _padNames[group][pad] = entry?.name ?? 'USER $sampleId';
      _padEdits[group][pad] = _PadEdit();
    });
    widget.backend.assignPad(group, pad, sampleId);
    _persistPadMap();
    if (sampleId >= 221) _persistUserBank();
  }

  void _stepDelta(int dir) {
    HapticFeedback.selectionClick();
    if (_clavesActive) {
      final next = (_clavesOctave + dir).clamp(-4, 4);
      if (next == _clavesOctave) return;
      setState(() => _clavesOctave = next);
      widget.backend.setClaves(
          enabled: true,
          group: _clavesGroup,
          pad: _clavesRootPad,
          octave: next);
      return;
    }
    if (_recArmed || _recording) {
      if (_alteroArmed && dir > 0) {
        setState(() => _alteroArmed = false);
        _patterns.duplicateLength(_selectedGroup);
      } else {
        if (_alteroArmed) setState(() => _alteroArmed = false);
        _patterns.setBars(_selectedGroup, _patterns.bars(_selectedGroup) + dir);
      }
      setState(() {
        _stepCursor =
            _stepCursor.clamp(0, _patterns.stepCount(_selectedGroup) - 1);
      });
      return;
    }
    switch (_mode) {
      case PanelMode.sonus:
        final jump = _alteroArmed ? 10 : 1;
        if (_alteroArmed) setState(() => _alteroArmed = false);
        _browseSample(dir * jump);
        return;
      case PanelMode.sonusEdito:
        setState(() {
          _sonusEditPage = (_sonusEditPage + dir + _editPageLabels.length) %
              _editPageLabels.length;
          _knobXAccum = 0;
          _knobYAccum = 0;
        });
        return;
      case PanelMode.tempus:
        _changeTempo(dir.toDouble());
        return;
      case PanelMode.quantum:
        setState(() {
          // minus = quantized, plus = free time (original behaviour)
          _quantizeOn = dir < 0;
        });
        return;
      case PanelMode.correctus:
      case PanelMode.pocus:
        setState(() {
          if (_mode == PanelMode.pocus) {
            _pocusSlot = (_pocusSlot + dir + 12) % 12;
          } else {
            _quantumIndex = (_quantumIndex + dir + 5) % 5;
            _knobXAccum = 0;
          }
        });
        return;
      case PanelMode.exemp:
        setState(() {
          _alteroArmed = false;
          _inputSource = (_inputSource + dir + _inputSources.length) %
              _inputSources.length;
        });
        return;
      case PanelMode.erado:
      case PanelMode.demus:
      case PanelMode.faedr:
      case PanelMode.systema:
      case PanelMode.summa:
      case PanelMode.intus:
      case PanelMode.necto:
        return;
      case PanelMode.manus:
        if (_telemetry.value.playing) return;
        final total = _patterns.stepCount(_selectedGroup);
        final jump = _alteroArmed ? trackerStepsPerBar : 1;
        if (_alteroArmed) setState(() => _alteroArmed = false);
        setState(
            () => _stepCursor = (_stepCursor + dir * jump).clamp(0, total - 1));
        return;
    }
  }

  // -------------------------------------------------------------------------
  // Knobs / fader
  // -------------------------------------------------------------------------

  double _knobXNorm() {
    final tempoNorm =
        ((_telemetry.value.bpm - 40.0) / (399.0 - 40.0)).clamp(0.0, 1.0);
    final edit = _padEdits[_selectedGroup][_selectedPad];
    switch (_mode) {
      case PanelMode.sonus:
        return (edit.amp / 2.0).clamp(0.0, 1.0);
      case PanelMode.sonusEdito:
        switch (_sonusEditPage) {
          case 0:
            return edit.playMode / 2.0;
          case 1:
            return (edit.trimStart / 0.99).clamp(0.0, 1.0);
          case 2:
            return edit.attack.clamp(0.0, 1.0);
          case 3:
            return ((edit.muteGroup + 1) / 4.0).clamp(0.0, 1.0);
          default:
            return _randScope / 4.0;
        }
      case PanelMode.quantum:
      case PanelMode.correctus:
        return _quantumIndex / 4.0;
      case PanelMode.pocus:
        return _masterFxX;
      default:
        return tempoNorm;
    }
  }

  double _knobYNorm() {
    final edit = _padEdits[_selectedGroup][_selectedPad];
    switch (_mode) {
      case PanelMode.sonus:
        return ((edit.pitch + 24.0) / 48.0).clamp(0.0, 1.0);
      case PanelMode.pocus:
        return _masterFxY;
      case PanelMode.sonusEdito:
        switch (_sonusEditPage) {
          case 0:
            return ((edit.pan + 1.0) / 2.0).clamp(0.0, 1.0);
          case 1:
            return ((edit.trimLen - 0.05) / 0.95).clamp(0.0, 1.0);
          case 2:
            return edit.release.clamp(0.0, 1.0);
          case 3:
            return (edit.amp / 2.0).clamp(0.0, 1.0);
          default:
            return _randAny ? 1.0 : 0.0;
        }
      default:
        return _swing.clamp(0.0, 1.0);
    }
  }

  void _onKnobXDelta(double rawDelta) {
    final factor = _alteroArmed ? 0.35 : 1.0;
    final delta = rawDelta * factor;
    if (delta == 0) return;
    final group = _selectedGroup;
    final pad = _selectedPad;
    final edit = _padEdits[group][pad];
    switch (_mode) {
      case PanelMode.sonus:
        final next = (edit.amp + delta * 0.02).clamp(0.0, 2.0);
        setState(() => edit.amp = next);
        widget.backend.setPadParam(group, pad, 0, next);
        return;
      case PanelMode.sonusEdito:
        _adjustEditX(delta);
        return;
      case PanelMode.quantum:
      case PanelMode.correctus:
        _knobXAccum += delta;
        final steps = (_knobXAccum / 6.0).truncate();
        if (steps == 0) return;
        _knobXAccum -= steps * 6.0;
        setState(() => _quantumIndex = (_quantumIndex + steps).clamp(0, 4));
        return;
      case PanelMode.pocus:
        final next = (_masterFxX + delta * 0.008).clamp(0.0, 1.0);
        setState(() => _masterFxX = next);
        widget.backend.setMasterFx(_masterFxKind, _masterFxX, _masterFxY);
        return;
      default:
        _applyTempo(_telemetry.value.bpm + delta * 0.45);
        return;
    }
  }

  void _adjustEditX(double delta) {
    final group = _selectedGroup;
    final pad = _selectedPad;
    final edit = _padEdits[group][pad];
    switch (_sonusEditPage) {
      case 0: // SND: play mode
        _knobXAccum += delta;
        final steps = (_knobXAccum / 6.0).truncate();
        if (steps == 0) return;
        _knobXAccum -= steps * 6.0;
        final next = (edit.playMode + steps).clamp(0, 2);
        if (next == edit.playMode) return;
        setState(() => edit.playMode = next);
        widget.backend.setPadParam(group, pad, 3, next.toDouble());
        return;
      case 1: // TR: trim start
        final next = (edit.trimStart + delta * 0.002).clamp(0.0, 0.95);
        setState(() => edit.trimStart = next);
        widget.backend.setPadParam(group, pad, 4, next);
        widget.backend
            .setPadParam(group, pad, 5, edit.trimLen.clamp(0.05, 1.0 - next));
        return;
      case 2: // EN: attack
        final next = (edit.attack + delta * 0.005).clamp(0.0, 1.0);
        setState(() => edit.attack = next);
        widget.backend.setPadParam(group, pad, 6, next);
        return;
      case 3: // MUTO: mute group off / 0..3
        _knobXAccum += delta;
        final steps = (_knobXAccum / 6.0).truncate();
        if (steps == 0) return;
        _knobXAccum -= steps * 6.0;
        final next = (edit.muteGroup + steps).clamp(-1, 3);
        if (next == edit.muteGroup) return;
        setState(() => edit.muteGroup = next);
        widget.backend.setPadParam(group, pad, 8, next.toDouble());
        return;
      case 4: // RAND: scope A..D / ALL
        _knobXAccum += delta;
        final steps = (_knobXAccum / 6.0).truncate();
        if (steps == 0) return;
        _knobXAccum -= steps * 6.0;
        setState(() => _randScope = (_randScope + steps).clamp(0, 4));
        return;
      default: // TEMP: time-stretch / varispeed rate or bars
        final idx = group * 12 + pad;
        final mode = _padStretchMode[idx] == 0 ? 1 : _padStretchMode[idx];
        final next = mode == 2
            ? (_padStretchValue[idx] + delta * 0.012).clamp(0.25, 4.0)
            : (_padStretchValue[idx] + delta * 0.004).clamp(0.5, 2.0);
        setState(() {
          _padStretchMode[idx] = mode;
          _padStretchValue[idx] = next;
        });
        widget.backend.setPadStretch(group, pad, mode, next);
        return;
    }
  }

  void _onKnobYDelta(double rawDelta) {
    if (rawDelta == 0) return;
    final delta = _alteroArmed ? rawDelta * 0.35 : rawDelta;
    final group = _selectedGroup;
    final pad = _selectedPad;
    final edit = _padEdits[group][pad];
    switch (_mode) {
      case PanelMode.sonus:
        final next = (edit.pitch + delta * 0.15).clamp(-24.0, 24.0);
        setState(() => edit.pitch = next);
        widget.backend.setPadParam(group, pad, 1, next);
        return;
      case PanelMode.sonusEdito:
        switch (_sonusEditPage) {
          case 0:
            final next = (edit.pan + delta * 0.008).clamp(-1.0, 1.0);
            setState(() => edit.pan = next);
            widget.backend.setPadParam(group, pad, 2, next);
            return;
          case 1:
            final maxLen = 1.0 - edit.trimStart;
            final next = (edit.trimLen + delta * 0.003).clamp(0.05, maxLen);
            setState(() => edit.trimLen = next);
            widget.backend.setPadParam(group, pad, 5, next);
            return;
          case 2:
            final next = (edit.release + delta * 0.004).clamp(0.001, 1.0);
            setState(() => edit.release = next);
            widget.backend.setPadParam(group, pad, 7, next);
            return;
          case 3:
            final next = (edit.amp + delta * 0.02).clamp(0.0, 2.0);
            setState(() => edit.amp = next);
            widget.backend.setPadParam(group, pad, 0, next);
            return;
          case 4:
            _knobYAccum += delta;
            if (_knobYAccum.abs() >= 6.0) {
              _knobYAccum = 0;
              setState(() => _randAny = !_randAny);
            }
            return;
          default:
            _knobYAccum += delta;
            if (_knobYAccum.abs() >= 6.0) {
              _knobYAccum = 0;
              final idx = group * 12 + pad;
              final mode = _padStretchMode[idx] == 2 ? 1 : 2;
              final value = mode == 2 ? 1.0 : 1.0;
              setState(() {
                _padStretchMode[idx] = mode;
                _padStretchValue[idx] = value;
              });
              widget.backend.setPadStretch(group, pad, mode, value);
            }
            return;
        }
      case PanelMode.pocus:
        final next = (_masterFxY + delta * 0.008).clamp(0.0, 1.0);
        setState(() => _masterFxY = next);
        widget.backend.setMasterFx(_masterFxKind, _masterFxX, _masterFxY);
        return;
      default:
        final next = (_swing + delta * 0.004).clamp(0.0, 1.0);
        setState(() => _swing = next);
        widget.backend.setSwing(next);
        return;
    }
  }

  void _onMasterGainDelta(double delta) {
    final next = (_masterNorm + delta).clamp(0.0, 1.0);
    if ((next - _masterNorm).abs() < 1e-6) return;
    setState(() => _masterNorm = next);
    _masterGain = next * 1.3;
    widget.backend.setMasterGain(_masterGain);
  }

  void _onFaderChanged(double norm) {
    final g = _selectedGroup;
    final clamped = norm.clamp(0.0, 1.0);
    setState(() {
      _faderNorm[g] = clamped;
      if (_faderAssign[g] == 0) _groupGainNorm[g] = clamped;
    });
    widget.backend.setFader(g, _faderAssign[g], clamped);
  }

  static const _bankLabels = <String, String>{
    'drums': 'DRUMS',
    'phrases': 'PHRASES',
    'instruments': 'INSTRUMENTS',
    'one_shots': 'ONE-SHOTS',
    'sfx_foley': 'SFX/FOLEY',
    'kits': 'KITS',
  };

  String _sampleBankLabel(String category) =>
      _bankLabels[category] ?? category.toUpperCase();

  /// MUTO lights when two or more pads share a mute group (or a group is
  /// muted, not implemented separately) - matching the original display.
  bool get _muteActive {
    final counts = <int, int>{};
    for (final e in _padEdits[_selectedGroup]) {
      if (e.muteGroup >= 0) {
        counts[e.muteGroup] = (counts[e.muteGroup] ?? 0) + 1;
      }
    }
    return counts.values.any((n) => n >= 2);
  }

  String get _ribbonLabel {
    switch (_mode) {
      case PanelMode.sonus:
      case PanelMode.sonusEdito:
        return 'sound';
      case PanelMode.tempus:
      case PanelMode.necto:
        return 'tempo';
      default:
        return 'main';
    }
  }

  String get _modeLabel {
    if (_countInLeft > 0) return 'COUNT-IN $_countInLeft';
    if (_recording) return 'REC';
    if (_recArmed) return 'REC READY';
    if (_standby) return 'POWER OFF';
    if (_clavesActive) {
      final oct = _clavesOctave >= 0 ? '+$_clavesOctave' : '$_clavesOctave';
      return _clavesScale == 0
          ? 'KEYS $oct'
          : 'KEYS $oct ${_clavesScaleLabels[_clavesScale]}';
    }
    final g = _selectedGroup;
    final name = _padNames[g][_selectedPad];
    switch (_mode) {
      case PanelMode.manus:
        final step =
            (_stepCursor % trackerStepsPerBar + 1).toString().padLeft(2, '0');
        return _stepCursor > 0 || _patterns.bars(g) > 1
            ? 'GRP ${groupKeys[g]} S$step'
            : 'GRP ${groupKeys[g]}';
      case PanelMode.sonus:
        final id = _padSampleIds[g][_selectedPad];
        final idx = _catalog.indexWhere((e) => e.id == id);
        if (idx < 0) return 'SOUND $name';
        final entry = _catalog[idx];
        final bank = _catalog
            .where((e) => e.category == entry.category)
            .toList()
          ..sort((a, b) => a.id.compareTo(b.id));
        final pos = bank.indexWhere((e) => e.id == id) + 1;
        return 'SOUND ${_sampleBankLabel(entry.category)} $pos/${bank.length} $name';
      case PanelMode.sonusEdito:
        if (_sonusEditPage == 4) {
          return 'EDIT RAND ${_randomScopeLabels[_randScope]} ${_randAny ? 'ANY' : 'CAT'}';
        }
        if (_sonusEditPage == 5) {
          final idx = _selectedGroup * 12 + _selectedPad;
          final mode = _padStretchMode[idx] == 2 ? 'BAR' : 'BPM';
          return 'EDIT TIME $mode ${_padStretchValue[idx].toStringAsFixed(2)}';
        }
        return 'EDIT ${_editPageLabels[_sonusEditPage]} $name';
      case PanelMode.tempus:
        return 'TEMPO ${_telemetry.value.bpm.toStringAsFixed(1)}';
      case PanelMode.necto:
        return 'LOOP';
      case PanelMode.quantum:
        return 'TIMING ${_quantumLabels[_quantumIndex]}${_quantizeOn ? '' : ' FREE'}';
      case PanelMode.correctus:
        return 'CORRECT ${_quantumLabels[_quantumIndex]}';
      case PanelMode.faedr:
        final assign = _faderAssign[g].clamp(0, 11);
        return 'FADER ${_faderAssignmentNames[assign]} ${(_faderNorm[g] * 100).round()}%';
      case PanelMode.erado:
        return 'ERASE';
      case PanelMode.systema:
        return 'SYSTEM';
      case PanelMode.demus:
        return 'DEMO 1';
      case PanelMode.exemp:
        return _capturingSample
            ? 'SAMPLE REC ${_inputSources[_inputSource]}'
            : 'SAMPLE ${_inputSources[_inputSource]} · HOLD PAD';
      case PanelMode.pocus:
        final solo = _soloGroups.isEmpty
            ? ''
            : ' · SOLO ${(_soloGroups.toList()..sort()).map((g) => groupKeys[g]).join(',')}';
        return 'PUNCH FX ${_pocusSlot + 1}/12 ${kPunchFxNames[_pocusSlot.clamp(0, 11)]}$solo';
      case PanelMode.summa:
        return 'MASTER FX';
      case PanelMode.intus:
        return 'INPUT ${_inputSources[_inputSource]}';
    }
  }

  // -------------------------------------------------------------------------
  // Sheets
  // -------------------------------------------------------------------------

  Future<void> _showMasterSheet() async {
    const fxNames = [
      'OFF',
      'JINGLE ECHO',
      'NORTH POLE REVERB',
      'FROST DRIVE',
      'CAROL ENSEMBLE',
      'FROST FILTER',
      'SNOW COMPRESSOR',
      'WINTER WIDTH',
    ];
    final previous = _mode;
    setState(() => _mode = PanelMode.summa);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: SamplerColors.studioSurface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setSheet) {
          Widget sliderRow({
            required String label,
            required double value,
            required ValueChanged<double> onChanged,
            Key? sliderKey,
            String? trailing,
          }) {
            return Row(
              children: [
                SizedBox(
                  width: 92,
                  child: Text(label, style: PanelText.studioCaption),
                ),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(ctx).copyWith(
                      trackHeight: 3,
                      thumbShape:
                          const RoundSliderThumbShape(enabledThumbRadius: 7),
                      overlayShape:
                          const RoundSliderOverlayShape(overlayRadius: 13),
                    ),
                    child: Slider(
                      key: sliderKey,
                      value: value.clamp(0.0, 1.0),
                      activeColor: SamplerColors.accent,
                      inactiveColor: SamplerColors.studioLine,
                      onChanged: onChanged,
                    ),
                  ),
                ),
                SizedBox(
                  width: 42,
                  child: Text(trailing ?? '${(value * 100).round()}%',
                      style: PanelText.studioBody),
                ),
              ],
            );
          }

          return ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.86),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('FX · Master Out', style: PanelText.studioTitle),
                  const SizedBox(height: 4),
                  const Text(
                      'Master volume, master FX send, group sends and master compressor',
                      style: PanelText.studioSecondary),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.volume_up_rounded,
                          color: SamplerColors.accent),
                      Expanded(
                        child: Slider(
                          value: _masterNorm,
                          activeColor: SamplerColors.accent,
                          onChanged: (v) {
                            setState(() => _masterNorm = v);
                            _masterGain = v * 1.3;
                            widget.backend.setMasterGain(_masterGain);
                            setSheet(() {});
                          },
                        ),
                      ),
                      SizedBox(
                        width: 46,
                        child: Text('${(_masterNorm * 100).round()}%',
                            style: PanelText.studioBody),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Divider(height: 18),
                  const Text('Master FX · send FX',
                      style: PanelText.studioCaption),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (var i = 0; i < fxNames.length; i++)
                        GestureDetector(
                          key: ValueKey('master-fx-kind-$i'),
                          onTap: () {
                            setState(() => _masterFxKind = i);
                            widget.backend
                                .setMasterFx(i, _masterFxX, _masterFxY);
                            setSheet(() {});
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: _masterFxKind == i
                                  ? SamplerColors.accentMuted
                                  : SamplerColors.studioRaised,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                  color: _masterFxKind == i
                                      ? SamplerColors.accent
                                      : SamplerColors.studioLine),
                            ),
                            child: Text(
                              fxNames[i],
                              style: TextStyle(
                                fontFamily: 'BarlowCondensed',
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.4,
                                color: _masterFxKind == i
                                    ? SamplerColors.accentBright
                                    : SamplerColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  sliderRow(
                    label: 'FX X',
                    value: _masterFxX,
                    sliderKey: const ValueKey('master-fx-x'),
                    onChanged: (v) {
                      setState(() => _masterFxX = v);
                      widget.backend
                          .setMasterFx(_masterFxKind, _masterFxX, _masterFxY);
                      setSheet(() {});
                    },
                  ),
                  sliderRow(
                    label: 'FX Y',
                    value: _masterFxY,
                    sliderKey: const ValueKey('master-fx-y'),
                    onChanged: (v) {
                      setState(() => _masterFxY = v);
                      widget.backend
                          .setMasterFx(_masterFxKind, _masterFxX, _masterFxY);
                      setSheet(() {});
                    },
                  ),
                  const Divider(height: 18),
                  const Text('Group sends → master FX',
                      style: PanelText.studioCaption),
                  for (var g = 0; g < 4; g++)
                    sliderRow(
                      label: 'SEND ${groupKeys[g]}',
                      value: _groupSendNorm[g],
                      sliderKey: ValueKey('master-send-$g'),
                      onChanged: (v) {
                        setState(() => _groupSendNorm[g] = v);
                        widget.backend.setGroupSend(g, v);
                        setSheet(() {});
                      },
                    ),
                  const Divider(height: 18),
                  const Text('Master compressor',
                      style: PanelText.studioCaption),
                  sliderRow(
                    label: 'DRIVE',
                    value: _masterCompDrive,
                    sliderKey: const ValueKey('master-comp-drive'),
                    onChanged: (v) {
                      setState(() => _masterCompDrive = v);
                      widget.backend.setMasterCompressor(
                          _masterCompDrive, _masterCompSpeed);
                      setSheet(() {});
                    },
                  ),
                  sliderRow(
                    label: 'SPEED',
                    value: _masterCompSpeed,
                    sliderKey: const ValueKey('master-comp-speed'),
                    onChanged: (v) {
                      setState(() => _masterCompSpeed = v);
                      widget.backend.setMasterCompressor(
                          _masterCompDrive, _masterCompSpeed);
                      setSheet(() {});
                    },
                  ),
                  const SizedBox(height: 4),
                  const Text('SHIFT + PUNCH FX opens MASTER FX · 48 kHz stereo',
                      style: PanelText.studioCaption),
                ],
              ),
            ),
          );
        });
      },
    );
    if (!mounted) return;
    if (_mode == PanelMode.summa) {
      setState(() =>
          _mode = previous == PanelMode.summa ? PanelMode.manus : previous);
    }
  }

  Future<void> _showInputSheet() async {
    final previous = _mode;
    setState(() => _mode = PanelMode.intus);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: SamplerColors.studioSurface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setSheet) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Input · Source', style: PanelText.studioTitle),
                const SizedBox(height: 4),
                const Text('Input source for SAMPLE mode',
                    style: PanelText.studioSecondary),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (var i = 0; i < _inputSources.length; i++)
                      GestureDetector(
                        key: ValueKey('input-source-${_inputSources[i]}'),
                        onTap: () {
                          setState(() => _inputSource = i);
                          setSheet(() {});
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: _inputSource == i
                                ? SamplerColors.accentMuted
                                : SamplerColors.studioRaised,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                                color: _inputSource == i
                                    ? SamplerColors.accent
                                    : SamplerColors.studioLine),
                          ),
                          child: Text(_inputSources[i],
                              style: const TextStyle(
                                fontFamily: 'BarlowCondensed',
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: SamplerColors.textPrimary,
                              )),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text('INPUT selects 3.5 mm stereo / USB audio in',
                    style: PanelText.studioCaption),
              ],
            ),
          );
        });
      },
    );
    if (!mounted) return;
    if (_mode == PanelMode.intus) {
      setState(() =>
          _mode = previous == PanelMode.intus ? PanelMode.manus : previous);
    }
  }

  Future<void> _showSystemSheet() async {
    final previous = _mode;
    setState(() => _mode = PanelMode.systema);
    var channel = 0; // 0 = ALL, 1..16 = MIDI channel
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: SamplerColors.studioSurface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setSheet) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('System · Settings', style: PanelText.studioTitle),
                const SizedBox(height: 4),
                const Text('MIDI input channel',
                    style: PanelText.studioSecondary),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var ch = 0; ch <= 16; ch++)
                      GestureDetector(
                        key: ValueKey('system-midi-ch-$ch'),
                        onTap: () {
                          setState(() => channel = ch);
                          widget.backend
                              .setMidiChannel(ch == 0 ? null : ch - 1);
                          setSheet(() {});
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: channel == ch
                                ? SamplerColors.accentMuted
                                : SamplerColors.studioRaised,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: channel == ch
                                    ? SamplerColors.accent
                                    : SamplerColors.studioLine),
                          ),
                          child: Text(
                            ch == 0 ? 'ALL' : 'CH $ch',
                            style: const TextStyle(
                              fontFamily: 'BarlowCondensed',
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: SamplerColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text('Keys scale', style: PanelText.studioSecondary),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var i = 0; i < _clavesScaleLabels.length; i++)
                      GestureDetector(
                        key: ValueKey('system-scale-$i'),
                        onTap: () {
                          setState(() => _clavesScale = i);
                          widget.backend.setClavesScale(i);
                          setSheet(() {});
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 5),
                          decoration: BoxDecoration(
                            color: _clavesScale == i
                                ? SamplerColors.accentMuted
                                : SamplerColors.studioRaised,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: _clavesScale == i
                                    ? SamplerColors.accent
                                    : SamplerColors.studioLine),
                          ),
                          child: Text(
                            _clavesScaleLabels[i],
                            style: const TextStyle(
                              fontFamily: 'BarlowCondensed',
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: SamplerColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text('Arpeggiator (KEYS mode)',
                    style: PanelText.studioSecondary),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (var i = 0; i < 4; i++)
                      GestureDetector(
                        key: ValueKey('system-arp-$i'),
                        onTap: () {
                          setState(() => _arpMode = i);
                          if (i == 0) {
                            _stopArp();
                            _arpHeld.clear();
                          }
                          setSheet(() {});
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: _arpMode == i
                                ? SamplerColors.accentMuted
                                : SamplerColors.studioRaised,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: _arpMode == i
                                    ? SamplerColors.accent
                                    : SamplerColors.studioLine),
                          ),
                          child: Text(
                            const ['OFF', 'UP', 'DOWN', 'UP-DN'][i],
                            style: const TextStyle(
                              fontFamily: 'BarlowCondensed',
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: SamplerColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    const Text('OCTAVES', style: PanelText.studioCaption),
                    for (var o = 1; o <= 3; o++)
                      GestureDetector(
                        key: ValueKey('system-arp-oct-$o'),
                        onTap: () {
                          setState(() => _arpOctaves = o);
                          setSheet(() {});
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: _arpOctaves == o
                                ? SamplerColors.accentMuted
                                : SamplerColors.studioRaised,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: _arpOctaves == o
                                    ? SamplerColors.accent
                                    : SamplerColors.studioLine),
                          ),
                          child: Text(
                            '$o',
                            style: const TextStyle(
                              fontFamily: 'BarlowCondensed',
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: SamplerColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text('MIDI clock', style: PanelText.studioSecondary),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (var i = 0; i < 3; i++)
                      GestureDetector(
                        key: ValueKey('system-midi-clock-$i'),
                        onTap: () {
                          setState(() => _midiClockMode = i);
                          widget.backend.setMidiClockMode(i);
                          if (i == 2 && _telemetry.value.playing) {
                            widget.backend.sendMidiTransport(0);
                            _scheduleMidiClock();
                          } else {
                            _midiClockTimer?.cancel();
                            _midiClockTimer = null;
                          }
                          setSheet(() {});
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: _midiClockMode == i
                                ? SamplerColors.accentMuted
                                : SamplerColors.studioRaised,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: _midiClockMode == i
                                    ? SamplerColors.accent
                                    : SamplerColors.studioLine),
                          ),
                          child: Text(
                            const ['OFF', 'IN', 'OUT'][i],
                            style: const TextStyle(
                              fontFamily: 'BarlowCondensed',
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: SamplerColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text('Time signature', style: PanelText.studioSecondary),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final sig in const [
                      [4, 4],
                      [3, 4],
                      [6, 8],
                      [5, 4],
                      [2, 4],
                      [7, 8],
                      [9, 8],
                      [12, 8]
                    ])
                      GestureDetector(
                        key: ValueKey('system-timesig-${sig[0]}-${sig[1]}'),
                        onTap: () {
                          setState(() {
                            _timeSigNum = sig[0];
                            _timeSigDen = sig[1];
                          });
                          widget.backend
                              .setTimeSignature(_timeSigNum, _timeSigDen);
                          _patterns.updateProjectTimeSignature(
                              _timeSigNum, _timeSigDen);
                          setSheet(() {});
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color:
                                _timeSigNum == sig[0] && _timeSigDen == sig[1]
                                    ? SamplerColors.accentMuted
                                    : SamplerColors.studioRaised,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: _timeSigNum == sig[0] &&
                                        _timeSigDen == sig[1]
                                    ? SamplerColors.accent
                                    : SamplerColors.studioLine),
                          ),
                          child: Text(
                            '${sig[0]}/${sig[1]}',
                            style: const TextStyle(
                              fontFamily: 'BarlowCondensed',
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: SamplerColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text('Necto loop length',
                    style: PanelText.studioSecondary),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final secs in const [1.0, 2.0, 4.0])
                      GestureDetector(
                        key: ValueKey('system-necto-len-${secs.round()}'),
                        onTap: () {
                          setState(() => _nectoLength = secs);
                          widget.backend.setNectoLength(secs);
                          setSheet(() {});
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: _nectoLength == secs
                                ? SamplerColors.accentMuted
                                : SamplerColors.studioRaised,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: _nectoLength == secs
                                    ? SamplerColors.accent
                                    : SamplerColors.studioLine),
                          ),
                          child: Text(
                            '${secs.round()} s',
                            style: const TextStyle(
                              fontFamily: 'BarlowCondensed',
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: SamplerColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text('Metronome', style: PanelText.studioSecondary),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (var i = 0; i < 3; i++)
                      GestureDetector(
                        key: ValueKey('system-metronome-$i'),
                        onTap: () {
                          setState(() => _metronomeMode = i);
                          widget.backend
                              .setMetronome(_metronomeMode, _metronomeVolume);
                          setSheet(() {});
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: _metronomeMode == i
                                ? SamplerColors.accentMuted
                                : SamplerColors.studioRaised,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: _metronomeMode == i
                                    ? SamplerColors.accent
                                    : SamplerColors.studioLine),
                          ),
                          child: Text(
                            const ['OFF', 'REC', 'ALL'][i],
                            style: const TextStyle(
                              fontFamily: 'BarlowCondensed',
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: SamplerColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                Row(
                  children: [
                    const SizedBox(
                      width: 78,
                      child: Text('VOLUME', style: PanelText.studioCaption),
                    ),
                    Expanded(
                      child: Slider(
                        key: const ValueKey('system-metronome-vol'),
                        value: _metronomeVolume,
                        activeColor: SamplerColors.accent,
                        inactiveColor: SamplerColors.studioLine,
                        onChanged: (v) {
                          setState(() => _metronomeVolume = v);
                          widget.backend
                              .setMetronome(_metronomeMode, _metronomeVolume);
                          setSheet(() {});
                        },
                      ),
                    ),
                    SizedBox(
                      width: 42,
                      child: Text('${(_metronomeVolume * 100).round()}%',
                          style: PanelText.studioBody),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const SizedBox(height: 10),
                const Text('SHIFT + ERASE opens SYSTEM on hardware',
                    style: PanelText.studioCaption),
              ],
            ),
          );
        });
      },
    );
    if (!mounted) return;
    if (_mode == PanelMode.systema) {
      setState(() =>
          _mode = previous == PanelMode.systema ? PanelMode.manus : previous);
    }
  }

  bool _isDesktopPlatform() {
    return defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux;
  }

  bool _isTablet(Size view) {
    final mobile = defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android;
    return mobile && view.shortestSide >= 600;
  }

  bool _isTabletPortrait(Size view) =>
      _isTablet(view) && view.height >= view.width;

  bool _useHardwarePanel(BoxConstraints constraints, Size view) {
    if (_isDesktopPlatform()) return true;
    if (_isTablet(view)) return true;
    return constraints.maxWidth >= 1000;
  }

  void _showInfo(String feature) {
    switch (feature) {
      case 'data':
        _openStudio(2);
        break;
      case 'summa':
        _showMasterSheet();
        break;
      case 'intus':
        _showInputSheet();
        break;
      case 'pulsus':
        _enterTempus();
        break;
      default:
        _handleCommand(feature);
    }
  }

  List<List<String>> _visiblePadNames() {
    if (_mode != PanelMode.pocus) return _padNames;
    return [
      for (var g = 0; g < 4; g++) kPunchFxNames,
    ];
  }

  HardwarePanel _hardwarePanel(SamplerTelemetry telemetry) {
    return HardwarePanel(
      telemetry: telemetry,
      activeGroup: _selectedGroup,
      padNames: _visiblePadNames(),
      modeLabel: _modeLabel,
      ribbonLabel: _ribbonLabel,
      knobXNorm: _knobXNorm(),
      knobYNorm: _knobYNorm(),
      masterValue: _masterNorm,
      faderValue: _groupGainNorm[_selectedGroup],
      codexLit: _recArmed || _recording,
      clavesActive: _clavesActive,
      alteroActive: _alteroArmed,
      faedrActive: _mode == PanelMode.faedr,
      muteActive: _muteActive,
      freeTime: !_quantizeOn,
      onGroupSelected: _selectGroup,
      onPadDown: (pad, pressure) => _padDown(pad, pressure: pressure),
      onPadUp: _padUp,
      onKnobXDelta: _onKnobXDelta,
      onKnobYDelta: _onKnobYDelta,
      onMasterGainDelta: _onMasterGainDelta,
      onFaderChanged: _onFaderChanged,
      onCommand: _handleCommand,
    );
  }

  Widget _fixedPanelCanvas(SamplerTelemetry telemetry) {
    return SizedBox(
      width: kHardwareCanvasWidth,
      height: kHardwareCanvasHeight,
      child: _hardwarePanel(telemetry),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_starting) return const _LoadingScreen();
    if (_fatalError != null) return _FatalErrorScreen(error: _fatalError!);
    final view = MediaQuery.sizeOf(context);
    // Only iPad/Android tablets in portrait go edge-to-edge. Desktop windows
    // keep the panel contained at 1:1 proportions on a dark backdrop so it
    // never stretches across a large/full-screen window.
    final fullBleed = _isTabletPortrait(view);
    final content = ValueListenableBuilder<SamplerTelemetry>(
      valueListenable: _telemetry,
      builder: (context, telemetry, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final useHardware = _useHardwarePanel(constraints, view);
            final split = _studioOpen &&
                _studioDocked &&
                useHardware &&
                _isDesktopPlatform() &&
                constraints.maxWidth >= _desktopSplitMinWidth;
            if (_studioOpen && !split) {
              return _buildStudioScreen(telemetry);
            }
            if (!useHardware) {
              return _buildCompactView(telemetry, constraints);
            }
            if (split) {
              return _buildHardwareWithSidebar(
                telemetry,
                constraints,
                fullBleed: fullBleed,
              );
            }
            return _buildHardwareView(
              telemetry,
              constraints,
              fullBleed: fullBleed,
            );
          },
        );
      },
    );
    final scaffold = Scaffold(
      backgroundColor: fullBleed ? Colors.black : SamplerColors.studioBg,
      body: fullBleed || _isDesktopPlatform()
          ? content
          : SafeArea(child: content),
    );
    if (!_fullscreen) return scaffold;
    return Stack(
      children: [
        Positioned.fill(child: scaffold),
        Positioned(
          top: 14,
          right: 16,
          child: _ExitFullscreenButton(
            onTap: () => _setNativeFullscreen(false),
          ),
        ),
      ],
    );
  }

  Widget _buildStudioScreen(SamplerTelemetry telemetry,
      {bool docked = false, double chromeScale = 1.0}) {
    // Scope Studio notifications to the Studio block: when docked it is a
    // sidebar, so snackbars must not stretch across the whole desktop window.
    return ScaffoldMessenger(
      child: StudioScreen(
        telemetry: telemetry,
        backend: widget.backend,
        patterns: _patterns,
        padNames: _padNames,
        padSampleIds: _padSampleIds,
        sampleCatalog: _catalog,
        activeGroup: _selectedGroup,
        selectedPad: _selectedPad,
        onAssignSample: _assignSample,
        onSelectTarget: _selectTarget,
        onGroupSelected: _selectGroup,
        initialTab: _studioTab,
        exportDir:
            widget.storageDir == null ? null : '${widget.storageDir}/bounce',
        docked: docked,
        chromeScale: chromeScale,
        onToggleDock: _isDesktopPlatform() ? _toggleStudioDock : null,
        onRandomize: (group) =>
            _randomizeSamples(group: group, announce: false),
        onRenamePad: _renamePad,
        onUserBankChanged: _persistUserBank,
        onClose: _closeStudio,
      ),
    );
  }

  Widget _buildHardwareWithSidebar(
    SamplerTelemetry telemetry,
    BoxConstraints constraints, {
    required bool fullBleed,
  }) {
    // Seamless split: both panes always have exactly the same height, touch
    // without any gap and share the same pine texture, top strip scale and
    // corner radius. The hardware canvas keeps its 1200:1659 aspect ratio; the
    // Studio gets the remaining width (at least ~570 px when possible). If the
    // window is too narrow, the common stage height shrinks so the panes still
    // match each other.
    const minSidebar = 570.0;
    return ColoredBox(
      color: const Color(0xFF07140F),
      child: LayoutBuilder(
        builder: (context, box) {
          final maxW = box.maxWidth;
          final maxH = box.maxHeight;
          final desiredHwW = maxH * kHardwareAspect;
          final hwW = math.min(desiredHwW, math.max(360.0, maxW - minSidebar));
          final stageH = math.min(maxH, hwW / kHardwareAspect);
          final leftW = stageH * kHardwareAspect;
          final scale = stageH / kHardwareCanvasHeight;
          return Center(
            child: SizedBox(
              height: stageH,
              width: maxW,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    key: const ValueKey('desktop-hardware-panel'),
                    width: leftW,
                    height: stageH,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14 * scale),
                      child: FittedBox(
                        fit: BoxFit.fill,
                        child: _fixedPanelCanvas(telemetry),
                      ),
                    ),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14 * scale),
                      child: _buildStudioScreen(
                        telemetry,
                        docked: true,
                        chromeScale: scale,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // -------------------------------------------------------------------------
  // 1:1 hardware panel (macOS, Windows, iPad, Android tablets, wide surfaces)
  // -------------------------------------------------------------------------

  Widget _buildHardwareView(
    SamplerTelemetry telemetry,
    BoxConstraints constraints, {
    required bool fullBleed,
  }) {
    final audioWarning = _init?.error;

    if (fullBleed) {
      // macOS/Windows: the window is locked to the sampler aspect and the
      // panel fills it edge-to-edge. iPad/tablet portrait: the panel fills the
      // entire screen edge-to-edge, scaled exactly to width and height.
      return Stack(
        children: [
          Positioned.fill(
            child: FittedBox(
              key: const ValueKey('ipad-full-bleed-panel'),
              fit: BoxFit.fill,
              child: _fixedPanelCanvas(telemetry),
            ),
          ),
          if (audioWarning != null && _showAudioWarning)
            Positioned(
              left: 16,
              right: 16,
              top: 12,
              child: _WarningBanner(
                message: audioWarning,
                onDismiss: () => setState(() => _showAudioWarning = false),
              ),
            ),
        ],
      );
    }

    final maxW = constraints.maxWidth;
    final maxH = constraints.maxHeight;
    // Fit the 1200x1659 canvas without distortion, capped at the 720x996
    // logical window maximum so even a maximised window never scales it up
    // across the whole display.
    final panelH = math.min(math.min(maxH, maxW / kHardwareAspect), 996.0);
    final panelW = panelH * kHardwareAspect;

    return Stack(
      children: [
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, -0.25),
                radius: 1.15,
                colors: [
                  Color(0xFF16382B),
                  SamplerColors.studioBg,
                  Color(0xFF06120E)
                ],
                stops: [0.0, 0.55, 1.0],
              ),
            ),
          ),
        ),
        Center(
          child: SizedBox(
            key: const ValueKey('desktop-hardware-panel'),
            width: panelW,
            height: panelH,
            child: FittedBox(
              fit: BoxFit.fill,
              child: _fixedPanelCanvas(telemetry),
            ),
          ),
        ),
        if (audioWarning != null && _showAudioWarning)
          Positioned(
            left: 16,
            right: 16,
            top: 10,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: _WarningBanner(
                  message: audioWarning,
                  onDismiss: () => setState(() => _showAudioWarning = false),
                ),
              ),
            ),
          ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Phones and compact surfaces: maximally hardware-faithful adaptation
  // -------------------------------------------------------------------------

  Widget _buildCompactView(
      SamplerTelemetry telemetry, BoxConstraints constraints) {
    final compact = constraints.maxWidth < 520;
    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 8 : 14),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Container(
            clipBehavior: Clip.antiAlias,
            padding: EdgeInsets.only(
                left: compact ? 10 : 16,
                right: compact ? 10 : 16,
                bottom: compact ? 10 : 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(compact ? 20 : 26),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  SamplerColors.shellHighlight,
                  SamplerColors.shell,
                  SamplerColors.shell,
                  SamplerColors.shellShadow,
                ],
                stops: [0.0, 0.24, 0.74, 1.0],
              ),
              border: Border.all(color: const Color(0xFF0F3528), width: 1.4),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.55),
                  blurRadius: 26,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const CandyCaneBand(height: 7, stripe: 11),
                SizedBox(height: compact ? 6 : 8),
                _CompactTopTabs(
                  telemetry: telemetry,
                  onOpenMidi: _openMidi,
                  onInfo: _showInfo,
                ),
                SizedBox(height: compact ? 6 : 8),
                _CompactBrandBlock(compact: compact),
                SizedBox(height: compact ? 6 : 8),
                _CompactDisplay(telemetry: telemetry, compact: compact),
                if (_init?.error != null && _showAudioWarning) ...[
                  const SizedBox(height: 8),
                  _WarningBanner(
                    message: _init!.error!,
                    onDismiss: () => setState(() => _showAudioWarning = false),
                  ),
                ],
                SizedBox(height: compact ? 8 : 12),
                _CompactGroupRow(
                    selected: _selectedGroup, onSelected: _selectGroup),
                SizedBox(height: compact ? 8 : 12),
                _PadsGrid(
                  group: _selectedGroup,
                  padNames: _padNames[_selectedGroup],
                  telemetry: telemetry,
                  aspectRatio: compact ? 1.14 : 1.3,
                  onDown: _padDown,
                  onUp: _padUp,
                ),
                SizedBox(height: compact ? 8 : 12),
                _CompactTransportBar(
                  telemetry: telemetry,
                  compact: compact,
                  onTogglePlay: _onFabula,
                  onStop: _onCodex,
                  onTempoDown: () => _changeTempo(-1),
                  onTempoUp: () => _changeTempo(1),
                  onTempoInfo: () => _showInfo('pulsus'),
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
// Compact hardware adaptation widgets
// ---------------------------------------------------------------------------

class _CompactTopTabs extends StatelessWidget {
  const _CompactTopTabs({
    required this.telemetry,
    required this.onOpenMidi,
    required this.onInfo,
  });

  final SamplerTelemetry telemetry;
  final VoidCallback onOpenMidi;
  final ValueChanged<String> onInfo;

  @override
  Widget build(BuildContext context) {
    Widget tab({
      required Widget child,
      required Color color,
      Color border = const Color(0x61000000),
      VoidCallback? onTap,
      Key? key,
      String? semanticLabel,
    }) {
      final content = Container(
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(4)),
          border: Border.all(color: border, width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 3,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: child,
      );
      if (onTap == null) return content;
      return Semantics(
        button: true,
        label: semanticLabel,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
              key: key,
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: content),
        ),
      );
    }

    return Row(
      children: [
        Expanded(
          child: tab(
            color: const Color(0xFFFBF5E6),
            onTap: () => onInfo('summa'),
            child: const Text('fx',
                style: TextStyle(
                    fontFamily: 'BarlowCondensed',
                    fontWeight: FontWeight.w600,
                    fontSize: 20,
                    height: 1.0,
                    letterSpacing: 0.5,
                    color: Color(0xFF14251E))),
          ),
        ),
        const SizedBox(width: 5),
        Expanded(
          child: tab(
            color: const Color(0xFFD64238),
            onTap: () => onInfo('intus'),
            child: const Text('input',
                style: TextStyle(
                    fontFamily: 'BarlowCondensed',
                    fontWeight: FontWeight.w600,
                    fontSize: 20,
                    height: 1.0,
                    letterSpacing: 0.5,
                    color: _kBone)),
          ),
        ),
        const SizedBox(width: 5),
        Expanded(
          child: tab(
            key: const ValueKey('midi-devices-button'),
            color: const Color(0xFF174535),
            onTap: onOpenMidi,
            semanticLabel: 'MIDI devices',
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                LedDot(
                    on: telemetry.audioRunning,
                    size: 5,
                    color: const Color(0xFF8CC9A3)),
                const SizedBox(width: 5),
                Text('midi',
                    style: TextStyle(
                        fontFamily: 'BarlowCondensed',
                        fontWeight: FontWeight.w600,
                        fontSize: 19,
                        height: 1.0,
                        letterSpacing: 0.5,
                        color: _kBone.withValues(alpha: 0.94))),
                const SizedBox(width: 5),
                LedDot(
                    on: telemetry.midiInputConnected ||
                        telemetry.midiOutputConnected,
                    size: 5,
                    color: const Color(0xFFFFC857)),
              ],
            ),
          ),
        ),
        const SizedBox(width: 5),
        Expanded(
          child: tab(
            key: const ValueKey('hw-data-tab'),
            color: const Color(0xFFFBF5E6),
            onTap: () => onInfo('data'),
            semanticLabel: 'Engine data',
            child: const Text('studio',
                style: TextStyle(
                    fontFamily: 'BarlowCondensed',
                    fontWeight: FontWeight.w600,
                    fontSize: 20,
                    height: 1.0,
                    letterSpacing: 0.5,
                    color: Color(0xFF14251E))),
          ),
        ),
      ],
    );
  }
}

class _CompactBrandBlock extends StatelessWidget {
  const _CompactBrandBlock({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: compact ? 80 : 96,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(11),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF164535), Color(0xFF0F3327), Color(0xFF0A261D)],
        ),
        border: Border.all(color: const Color(0xFFC9963F), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.32),
            blurRadius: 5,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            left: 16,
            top: compact ? 9 : 13,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RichText(
                  text: TextSpan(
                    children: [
                      const TextSpan(
                        text: 'N',
                        style: TextStyle(
                            fontFamily: 'MountainsOfChristmas',
                            fontWeight: FontWeight.w700,
                            fontSize: 44,
                            height: 1.0,
                            color: Color(0xFFEA5948)),
                      ),
                      TextSpan(
                        text: 'oel',
                        style: TextStyle(
                            fontFamily: 'MountainsOfChristmas',
                            fontWeight: FontWeight.w700,
                            fontSize: 44,
                            height: 1.0,
                            color: _kBone.withValues(alpha: 0.98)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                const Padding(
                  padding: EdgeInsets.only(top: 7),
                  child: HollySprig(width: 44, height: 26),
                ),
              ],
            ),
          ),
          Positioned(
            left: 17,
            bottom: compact ? 10 : 13,
            child: Text(
              'festive sampler',
              style: TextStyle(
                fontFamily: 'BarlowCondensed',
                fontWeight: FontWeight.w500,
                fontSize: compact ? 14.5 : 17,
                height: 1.0,
                letterSpacing: 1.8,
                color: _kBone.withValues(alpha: 0.94),
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: compact ? 92 : 112,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF8A2D2C),
                    Color(0xFF6C1F24),
                    Color(0xFF4C141A)
                  ],
                ),
                border: Border(
                    left: BorderSide(color: Color(0x99000000), width: 1.5)),
              ),
              child: const CustomPaint(painter: _MiniGrillePainter()),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniGrillePainter extends CustomPainter {
  const _MiniGrillePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final hole = Paint()..color = const Color(0xFF2A0A0D);
    final rim = Paint()
      ..color = const Color(0xFFE2B25C).withValues(alpha: 0.42)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    const spacing = 12.0;
    var row = 0;
    for (double y = 9; y < size.height - 4; y += spacing * 0.86) {
      final shift = row.isOdd ? spacing / 2 : 0.0;
      for (double x = 9 + shift; x < size.width - 3; x += spacing) {
        canvas.drawCircle(Offset(x, y), 3.5, hole);
        canvas.drawArc(Rect.fromCircle(center: Offset(x, y), radius: 3.5),
            math.pi * 0.95, math.pi * 1.1, false, rim);
      }
      row++;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CompactDisplay extends StatelessWidget {
  const _CompactDisplay({required this.telemetry, required this.compact});

  final SamplerTelemetry telemetry;
  final bool compact;

  static const _screenText = Color(0xFFE7DFC5);

  @override
  Widget build(BuildContext context) {
    final bpmFraction = (telemetry.bpm * 10).round() % 10;
    final bpm = bpmFraction == 0
        ? telemetry.bpm.toStringAsFixed(0)
        : telemetry.bpm.toStringAsFixed(1);
    final position =
        '${telemetry.bar.toString().padLeft(2, '0')}.${telemetry.beat} · STEP ${(telemetry.step + 1).toString().padLeft(2, '0')}';
    final peak = math.max(telemetry.peakLeft, telemetry.peakRight);
    final groupLetter = groupKeys[telemetry.activeGroup.clamp(0, 3)];

    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF12241D), Color(0xFF07110D), Color(0xFF040B08)],
        ),
        border: Border.all(color: const Color(0xFF020A06), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Container(
        height: compact ? 108 : 126,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          gradient: const RadialGradient(
            center: Alignment(-0.35, -0.2),
            radius: 1.15,
            colors: [Color(0xFF0D1B16), Color(0xFF07110D), Color(0xFF040B08)],
          ),
        ),
        padding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 16, vertical: compact ? 8 : 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'bar',
                    style: TextStyle(
                      fontFamily: 'BarlowCondensed',
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                      height: 1.0,
                      letterSpacing: 0.5,
                      color: _kBone.withValues(alpha: 0.7),
                    ),
                  ),
                  const SizedBox(height: 1),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: GothicDisplay(
                      text: bpm,
                      height: compact ? 42 : 50,
                      showDiamonds: true,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    position,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'BarlowCondensed',
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.2,
                      color: Color(0xDDFFD98A),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              width: 1,
              margin: EdgeInsets.symmetric(horizontal: compact ? 10 : 16),
              color: _screenText.withValues(alpha: 0.12),
            ),
            Expanded(
              flex: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      LedDot(
                          on: telemetry.playing,
                          size: 7,
                          color: SamplerColors.segment),
                      const SizedBox(width: 5),
                      Text(
                        telemetry.playing ? 'PLAYING' : 'STOPPED',
                        style: TextStyle(
                          fontFamily: 'BarlowCondensed',
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.2,
                          color: telemetry.playing
                              ? SamplerColors.segment
                              : _screenText.withValues(alpha: 0.78),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        'GRP $groupLetter',
                        style: TextStyle(
                          fontFamily: 'BarlowCondensed',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.1,
                          color: _screenText.withValues(alpha: 0.82),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      _CompactScreenFlag(
                          label: 'AUD',
                          on: telemetry.audioRunning,
                          color: const Color(0xFF8CC9A3)),
                      const SizedBox(width: 4),
                      _CompactScreenFlag(
                          label: 'IN',
                          on: telemetry.midiInputConnected,
                          color: const Color(0xFFFFC857)),
                      const SizedBox(width: 4),
                      _CompactScreenFlag(
                          label: 'OUT',
                          on: telemetry.midiOutputConnected,
                          color: const Color(0xFFFFC857)),
                    ],
                  ),
                  const Spacer(),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'VOICES ${telemetry.activeVoices}/12',
                              style: TextStyle(
                                fontFamily: 'BarlowCondensed',
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1.2,
                                color: _kBone.withValues(alpha: 0.58),
                              ),
                            ),
                            const SizedBox(height: 3),
                            LevelBars(
                                level: peak,
                                bars: compact ? 11 : 14,
                                height: compact ? 19 : 24),
                          ],
                        ),
                      ),
                      Text(
                        '${(peak * 100).round()}%',
                        style: TextStyle(
                          fontFamily: 'BarlowCondensed',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.6,
                          color: _kBone.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactScreenFlag extends StatelessWidget {
  const _CompactScreenFlag(
      {required this.label, required this.on, required this.color});

  final String label;
  final bool on;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: on
            ? color.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(
          color: on
              ? color.withValues(alpha: 0.55)
              : Colors.white.withValues(alpha: 0.08),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'BarlowCondensed',
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.9,
          color: on ? color : const Color(0x66F7EFDD),
        ),
      ),
    );
  }
}

class _CompactGroupRow extends StatelessWidget {
  const _CompactGroupRow({required this.selected, required this.onSelected});

  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < 4; i++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: i == 3 ? 0 : 6),
              child: _CompactGroupKey(
                  group: i,
                  selected: selected == i,
                  onTap: () => onSelected(i)),
            ),
          ),
      ],
    );
  }
}

class _CompactGroupKey extends StatelessWidget {
  const _CompactGroupKey(
      {required this.group, required this.selected, required this.onTap});

  final int group;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final letter = groupKeys[group];
    final title = groupTitles[group];
    return Semantics(
      button: true,
      selected: selected,
      label: 'Group $letter',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          key: ValueKey('group-$letter'),
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            height: 52,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              gradient: selected
                  ? const LinearGradient(
                      colors: [Color(0xFFFFFDF7), Color(0xFFF4EAD5)])
                  : const LinearGradient(
                      colors: [Color(0xFFF6EDDD), Color(0xFFE3D5B8)]),
              border: Border.all(
                color: selected
                    ? const Color(0xFFFFC857)
                    : const Color(0xFF2E7A58),
                width: selected ? 2.4 : 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.32),
                  blurRadius: 4,
                  offset: const Offset(0, 3),
                ),
                if (selected)
                  BoxShadow(
                    color: const Color(0xFFD64238).withValues(alpha: 0.36),
                    blurRadius: 10,
                  ),
              ],
            ),
            child: Stack(
              children: [
                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        height: 30,
                        width: 40,
                        child: GroupKeyFace(letter: letter, compact: true),
                      ),
                      const SizedBox(height: 1),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            title,
                            style: const TextStyle(
                              fontFamily: 'BarlowCondensed',
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.7,
                              color: SamplerColors.ink,
                            ),
                          ),
                        ),
                      ),
                    ],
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

class _PadsGrid extends StatelessWidget {
  const _PadsGrid({
    required this.group,
    required this.padNames,
    required this.telemetry,
    required this.aspectRatio,
    required this.onDown,
    required this.onUp,
  });

  final int group;
  final List<String> padNames;
  final SamplerTelemetry telemetry;
  final double aspectRatio;
  final ValueChanged<int> onDown;
  final ValueChanged<int> onUp;

  @override
  Widget build(BuildContext context) {
    final base = starterKit[group];
    final pads = [
      for (var i = 0; i < base.length; i++)
        PadInfo(
          base[i].number,
          base[i].sampleId,
          i < padNames.length ? padNames[i] : base[i].name,
        )
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = constraints.maxWidth < 430 ? 7.0 : 10.0;
        return GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: gap,
          crossAxisSpacing: gap,
          childAspectRatio: aspectRatio,
          children: [
            for (var i = 0; i < pads.length; i++)
              PadButton(
                key: ValueKey('pad-${groupKeys[group]}-$i'),
                info: pads[i],
                cornerLabel: _padCornerLabels[i],
                lit: telemetry.isPadLit(group, i),
                onDown: () => onDown(i),
                onUp: () => onUp(i),
              ),
          ],
        );
      },
    );
  }
}

class _CompactTransportBar extends StatelessWidget {
  const _CompactTransportBar({
    required this.telemetry,
    required this.compact,
    required this.onTogglePlay,
    required this.onStop,
    required this.onTempoDown,
    required this.onTempoUp,
    required this.onTempoInfo,
  });

  final SamplerTelemetry telemetry;
  final bool compact;
  final VoidCallback onTogglePlay;
  final VoidCallback onStop;
  final VoidCallback onTempoDown;
  final VoidCallback onTempoUp;
  final VoidCallback onTempoInfo;

  @override
  Widget build(BuildContext context) {
    final norm = ((telemetry.bpm - 40.0) / (399.0 - 40.0)).clamp(0.0, 1.0);
    final angle = (-135.0 + norm * 270.0) * math.pi / 180.0;
    return SizedBox(
      height: 64,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 56,
            child: Semantics(
              button: true,
              label: 'Tempo knob',
              value: '${telemetry.bpm.toStringAsFixed(1)} BPM',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTempoInfo,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _CompactKnob(angle: angle, size: 44),
                    const SizedBox(height: 3),
                    Text(
                      'knob x',
                      style: TextStyle(
                        fontFamily: 'BarlowCondensed',
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        height: 1.0,
                        letterSpacing: 0.5,
                        color: SamplerColors.bone.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _CompactKey(
              key: const ValueKey('compact-fabula'),
              color: telemetry.playing
                  ? const Color(0xFF2F7A5B)
                  : const Color(0xFF1E5A45),
              borderColor: telemetry.playing
                  ? const Color(0xFFFFC857)
                  : const Color(0xFF0C2A20),
              glow: telemetry.playing,
              onTap: onTogglePlay,
              semanticLabel: telemetry.playing ? 'Stop playback' : 'Play',
              label: 'play',
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _CompactKey(
              key: const ValueKey('compact-codex'),
              color: const Color(0xFFD64238),
              borderColor: const Color(0xFF701C0E),
              onTap: onStop,
              semanticLabel: 'Record',
              label: 'rec',
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 62,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFFFFFDF7),
                      Color(0xFFF1E7D2),
                      Color(0xFFDECFB0)
                    ],
                  ),
                  border:
                      Border.all(color: const Color(0xFFB68B3A), width: 1.2),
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
                      child: _RockerButton(
                        key: const ValueKey('compact-tempo-up'),
                        tooltip: 'Tempo +1 BPM',
                        label: '+',
                        borderBottom: true,
                        onTap: onTempoUp,
                      ),
                    ),
                    Expanded(
                      child: _RockerButton(
                        key: const ValueKey('compact-tempo-down'),
                        tooltip: 'Tempo −1 BPM',
                        label: '−',
                        borderBottom: false,
                        onTap: onTempoDown,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactKnob extends StatelessWidget {
  const _CompactKnob({required this.angle, required this.size});

  final double angle;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const RadialGradient(
          center: Alignment(-0.32, -0.38),
          radius: 0.95,
          colors: [Color(0xFFF05A31), Color(0xFFD23D1F), Color(0xFF8C2410)],
          stops: [0.0, 0.6, 1.0],
        ),
        border:
            Border.all(color: Colors.black.withValues(alpha: 0.45), width: 1.3),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.42),
            blurRadius: 5,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Transform.rotate(
        angle: angle,
        child: Align(
          alignment: Alignment.topCenter,
          child: Container(
            margin: EdgeInsets.only(top: size * 0.11),
            width: size * 0.10,
            height: size * 0.30,
            decoration: BoxDecoration(
              color: _kBone,
              borderRadius: BorderRadius.circular(size * 0.06),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactKey extends StatelessWidget {
  const _CompactKey({
    super.key,
    required this.color,
    required this.borderColor,
    required this.label,
    required this.onTap,
    required this.semanticLabel,
    this.glow = false,
  });

  final Color color;
  final Color borderColor;
  final String label;
  final VoidCallback onTap;
  final String semanticLabel;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color.lerp(color, Colors.white, 0.08)!,
                  color,
                  Color.lerp(color, Colors.black, 0.25)!,
                ],
                stops: const [0.0, 0.5, 1.0],
              ),
              border: Border.all(color: borderColor, width: 1.3),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 4,
                  offset: const Offset(0, 3),
                ),
                if (glow)
                  BoxShadow(
                    color: const Color(0xFFFFC857).withValues(alpha: 0.5),
                    blurRadius: 12,
                    spreadRadius: 1,
                  ),
              ],
            ),
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: 'BarlowCondensed',
                fontWeight: FontWeight.w600,
                fontSize: 29,
                height: 1.0,
                letterSpacing: 0.8,
                color: _kBone,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RockerButton extends StatelessWidget {
  const _RockerButton({
    super.key,
    required this.tooltip,
    required this.label,
    required this.borderBottom,
    required this.onTap,
  });

  final String tooltip;
  final String label;
  final bool borderBottom;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: borderBottom
                    ? Border(
                        bottom: BorderSide(
                            color: const Color(0xFFB68B3A), width: 1.1))
                    : null,
              ),
              child: Center(
                child: MathSymbol(
                  plus: label == '+',
                  size: 27,
                  color: const Color(0xFF14251E),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _kBone = Color(0xFFE9E1C9);

// ---------------------------------------------------------------------------
// Shared error, warning and loading states
// ---------------------------------------------------------------------------

class _WarningBanner extends StatelessWidget {
  const _WarningBanner({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: const Color(0xFF1D1513).withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(10),
        border:
            Border.all(color: SamplerColors.warning.withValues(alpha: 0.65)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded,
              size: 18, color: SamplerColors.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'BarlowCondensed',
                fontSize: 14,
                height: 1.2,
                color: SamplerColors.textPrimary,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Dismiss',
            onPressed: onDismiss,
            icon: const Icon(Icons.close_rounded,
                size: 18, color: SamplerColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SamplerColors.studioBg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Noel', style: PanelText.gothic.copyWith(fontSize: 54)),
            const SizedBox(height: 4),
            const Text(
              'FESTIVE SAMPLER',
              style: TextStyle(
                fontFamily: 'BarlowCondensed',
                fontFamilyFallback: kUiFallback,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                letterSpacing: 2.6,
                color: SamplerColors.textSecondary,
              ),
            ),
            const SizedBox(height: 30),
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                  strokeWidth: 2.2, color: SamplerColors.accent),
            ),
            const SizedBox(height: 14),
            const Text('Starting engine…', style: PanelText.studioSecondary),
          ],
        ),
      ),
    );
  }
}

class _ExitFullscreenButton extends StatelessWidget {
  const _ExitFullscreenButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Exit fullscreen (Esc)',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          key: const ValueKey('exit-fullscreen'),
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 7, 12, 7),
            decoration: BoxDecoration(
              color: SamplerColors.studioSurface.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: SamplerColors.studioLine.withValues(alpha: 0.9),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.45),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.fullscreen_exit_rounded,
                  size: 18,
                  color: SamplerColors.accentBright,
                ),
                const SizedBox(width: 6),
                Text(
                  'ESC',
                  style: const TextStyle(
                    fontFamily: 'BarlowCondensed',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.2,
                    color: SamplerColors.textSecondary,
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

class _FatalErrorScreen extends StatelessWidget {
  const _FatalErrorScreen({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SamplerColors.studioBg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Noel', style: PanelText.gothic.copyWith(fontSize: 50)),
                  const SizedBox(height: 4),
                  const Text(
                    'ENGINE OFFLINE',
                    style: TextStyle(
                      fontFamily: 'BarlowCondensed',
                      fontFamilyFallback: kUiFallback,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 2.2,
                      color: SamplerColors.accent,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: SamplerColors.studioSurface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: SamplerColors.studioLine),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$error',
                            style: PanelText.studioBody.copyWith(height: 1.35)),
                        const SizedBox(height: 14),
                        const Text(
                          '1. Соберите нативную библиотеку:\n'
                          '   cargo build --release --manifest-path native/Cargo.toml -p sampler-ffi\n'
                          '2. Соберите factory pack (если ещё нет):\n'
                          '   cargo run --release --manifest-path native/Cargo.toml -p sampler-cli -- pack\n'
                          '3. Укажите пути при сборке/запуске:\n'
                          '   --dart-define=SAMPLER_FFI_LIB=<.../libsampler_ffi.dylib>\n'
                          '   --dart-define=SAMPLER_PACK_DIR=<.../content/factory_pack>',
                          style: PanelText.studioSecondary,
                        ),
                      ],
                    ),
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
