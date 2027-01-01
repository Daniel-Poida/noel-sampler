import 'dart:math' as math;
import 'dart:async';

/// Snapshot of engine/host state read by the UI once per frame.
class SamplerTelemetry {
  const SamplerTelemetry({
    required this.transportState,
    required this.activeGroup,
    required this.activeVoices,
    required this.tempoCentiBpm,
    required this.playheadTick,
    required this.bar,
    required this.beat,
    required this.step,
    required this.peakLeft,
    required this.peakRight,
    required this.padLedMasks,
    required this.droppedEvents,
    required this.sampleCount,
    required this.midiInputConnected,
    required this.midiOutputConnected,
    required this.audioRunning,
  });

  const SamplerTelemetry.empty()
      : transportState = 0,
        activeGroup = 0,
        activeVoices = 0,
        tempoCentiBpm = 12000,
        playheadTick = 0,
        bar = 1,
        beat = 1,
        step = 0,
        peakLeft = 0,
        peakRight = 0,
        padLedMasks = const [0, 0, 0, 0],
        droppedEvents = 0,
        sampleCount = 0,
        midiInputConnected = false,
        midiOutputConnected = false,
        audioRunning = false;

  final int transportState;
  final int activeGroup;
  final int activeVoices;
  final int tempoCentiBpm;
  final int playheadTick;
  final int bar;
  final int beat;
  final int step;
  final double peakLeft;
  final double peakRight;
  final List<int> padLedMasks;
  final int droppedEvents;
  final int sampleCount;
  final bool midiInputConnected;
  final bool midiOutputConnected;
  final bool audioRunning;

  bool get playing => transportState == 1;
  double get bpm => tempoCentiBpm / 100.0;

  bool isPadLit(int group, int pad) {
    if (group < 0 || group >= padLedMasks.length) return false;
    return ((padLedMasks[group] >> pad) & 1) == 1;
  }

  @override
  bool operator ==(Object other) {
    return other is SamplerTelemetry &&
        other.transportState == transportState &&
        other.activeGroup == activeGroup &&
        other.activeVoices == activeVoices &&
        other.tempoCentiBpm == tempoCentiBpm &&
        other.playheadTick == playheadTick &&
        other.bar == bar &&
        other.beat == beat &&
        other.step == step &&
        other.peakLeft == peakLeft &&
        other.peakRight == peakRight &&
        _listEq(other.padLedMasks, padLedMasks) &&
        other.droppedEvents == droppedEvents &&
        other.sampleCount == sampleCount &&
        other.midiInputConnected == midiInputConnected &&
        other.midiOutputConnected == midiOutputConnected &&
        other.audioRunning == audioRunning;
  }

  static bool _listEq(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        transportState,
        activeGroup,
        activeVoices,
        tempoCentiBpm,
        playheadTick,
        peakLeft,
        peakRight,
        midiInputConnected,
        midiOutputConnected,
        audioRunning,
      );
}

/// One note in a pattern sent to the engine (96 PPQN).
class PatternEvent {
  const PatternEvent({
    required this.tick,
    required this.durationTicks,
    required this.pad,
    required this.velocity,
  });

  final int tick;
  final int durationTicks;
  final int pad;
  final int velocity;
}

class MidiStatus {
  const MidiStatus({
    required this.inputs,
    required this.outputs,
    this.connectedInput,
    this.connectedOutput,
  });

  const MidiStatus.empty()
      : inputs = const [],
        outputs = const [],
        connectedInput = null,
        connectedOutput = null;

  final List<String> inputs;
  final List<String> outputs;
  final String? connectedInput;
  final String? connectedOutput;

  bool get hasAnyPorts => inputs.isNotEmpty || outputs.isNotEmpty;
  bool get hasConnections => connectedInput != null || connectedOutput != null;
}

class SamplerInitResult {
  const SamplerInitResult({
    required this.audioRunning,
    required this.sampleCount,
    this.error,
  });

  final bool audioRunning;
  final int sampleCount;
  final String? error;
}

/// Abstraction implemented by the real FFI backend and by the test fake.
abstract class SamplerBackend {
  Future<SamplerInitResult> start(String packDir);
  void dispose();

  /// Pauses audio rendering while keeping the engine state (app backgrounded).
  bool pauseAudio();

  /// Resumes rendering on the existing stream after background/interruption.
  bool resumeAudio();

  SamplerTelemetry readTelemetry();

  void padDown(int group, int pad, {int velocity = 110});
  void padUp(int group, int pad);

  void play();
  void stop();
  void toggleTransport();
  void setTempo(double bpm);
  void setMasterGain(double gain);
  void setActiveGroup(int group);

  /// Replaces one group's sequencer pattern (Studio tracker edits).
  void setPattern(int group, List<PatternEvent> events, {int lenTicks = 384});
  void assignPad(int group, int pad, int sampleId);
  void setPadParam(int group, int pad, int param, double value);
  void setGroupGain(int group, double gain);
  void setClaves(
      {required bool enabled,
      required int group,
      required int pad,
      required int octave});
  void setSwing(double swing);

  /// Punch-in pocus momentary effects (slot 0..11, pressure depth 0..1).
  void punchDown(int slot, double depth);
  void punchMove(int slot, double depth);
  void punchUp(int slot);
  void punchAllUp();

  /// Master pocus send routing, effect selection/params and Summa compressor.
  void setGroupSend(int group, double send);
  void setMasterFx(int kind, double x, double y);
  void setMasterCompressor(double drive, double speed);
  void setClavesScale(int scale);
  void setSoloMask(int mask);
  void setMetronome(int mode, double volume);
  void setRecording(bool recording);
  void setTimeSignature(int num, int den);
  void setNectoLoop(bool enabled);
  void setNectoLength(double seconds);
  void setFader(int group, int assign, double value);
  void clearFaderAutomation(int group);
  int importUserSample(String path, int id, int group, int pad);
  int chopUserSample(
      String path, int group, int startPad, int slices, int baseId);
  int chopUserSampleLive(
      String path, int group, int startPad, int baseId, double fraction);
  bool exportUserSample(int id, String path);
  void setPadStretch(int group, int pad, int mode, double value);

  /// Live audio input capture (microphone / line-in) into a user slot.
  void startSampleCapture(int source, double gain);
  int stopSampleCapture(int group, int pad, int sampleId);
  int saveUserBank(String directory);
  int loadUserBank(String directory);
  void pumpMidiOut();
  void sendMidiCC(int channel, int controller, int value);
  void sendMidiPitchBend(int channel, int value);
  void sendMidiProgram(int channel, int program);
  List<double> samplePeaks(int id, {int points = 160});
  int sampleFrames(int id);
  int transformSample(int id, int op);
  int chopSampleLive(int id, int group, int startPad, double fraction);
  int chopUserSampleBeat(
      String path, int group, int startPad, int slices, int baseId, double bpm);

  /// Bounce current playback to mix WAV + 4 group stems.
  Future<bool> bounceNow({
    required int bars,
    required String directory,
    bool stems = true,
  });

  /// MIDI clock: 0 off, 1 follow incoming clock, 2 send clock/transport out.
  void setMidiClockMode(int mode);
  void sendMidiClock();
  void sendMidiTransport(int kind);

  Future<MidiStatus> midiStatus();
  Future<void> connectMidiInput(int index);
  Future<void> connectMidiOutput(int index);
  Future<void> disconnectMidiInput();
  Future<void> disconnectMidiOutput();
  Future<void> disconnectAllMidi();
  void setMidiChannel(int? channelZeroBased);
}

/// In-memory backend used by widget tests and golden tests. It never touches
/// audio devices, files or MIDI hardware.
class FakeSamplerBackend implements SamplerBackend {
  FakeSamplerBackend({
    this.initialMidi = const MidiStatus(
      inputs: ['SL-88 USB MIDI', 'Bluetooth Keys'],
      outputs: ['SL-88 USB MIDI'],
    ),
    this.startError,
  });

  final MidiStatus initialMidi;
  final String? startError;

  SamplerTelemetry _telemetry = const SamplerTelemetry.empty();
  late MidiStatus _midi = initialMidi;
  int? _channel;
  bool _disposed = false;

  @override
  Future<SamplerInitResult> start(String packDir) async {
    if (startError != null) {
      return SamplerInitResult(
          audioRunning: false, sampleCount: 0, error: startError);
    }
    _telemetry = const SamplerTelemetry(
      transportState: 0,
      activeGroup: 0,
      activeVoices: 0,
      tempoCentiBpm: 12000,
      playheadTick: 0,
      bar: 1,
      beat: 1,
      step: 0,
      peakLeft: 0,
      peakRight: 0,
      padLedMasks: [0, 0, 0, 0],
      droppedEvents: 0,
      sampleCount: 225,
      midiInputConnected: false,
      midiOutputConnected: false,
      audioRunning: true,
    );
    return const SamplerInitResult(audioRunning: true, sampleCount: 225);
  }

  @override
  void dispose() {
    _disposed = true;
  }

  @override
  bool pauseAudio() => true;

  @override
  bool resumeAudio() => true;

  @override
  SamplerTelemetry readTelemetry() {
    if (_disposed) return const SamplerTelemetry.empty();
    return _telemetry;
  }

  void _setPadLit(int group, int pad, bool lit) {
    final masks = List<int>.from(_telemetry.padLedMasks);
    if (lit) {
      masks[group] |= (1 << pad);
    } else {
      masks[group] &= ~(1 << pad);
    }
    _telemetry = _copy(
        masks: masks,
        voices: lit
            ? (_telemetry.activeVoices | 1)
            : (_telemetry.activeVoices & ~1));
  }

  SamplerTelemetry _copy(
      {List<int>? masks,
      int? voices,
      int? transport,
      int? tempo,
      int? group,
      int? tick,
      int? bar,
      int? beat,
      int? step,
      bool? midiIn,
      bool? midiOut,
      int? samples}) {
    return SamplerTelemetry(
      transportState: transport ?? _telemetry.transportState,
      activeGroup: group ?? _telemetry.activeGroup,
      activeVoices: voices ?? _telemetry.activeVoices,
      tempoCentiBpm: tempo ?? _telemetry.tempoCentiBpm,
      playheadTick: tick ?? _telemetry.playheadTick,
      bar: bar ?? _telemetry.bar,
      beat: beat ?? _telemetry.beat,
      step: step ?? _telemetry.step,
      peakLeft: _telemetry.peakLeft,
      peakRight: _telemetry.peakRight,
      padLedMasks: masks ?? _telemetry.padLedMasks,
      droppedEvents: _telemetry.droppedEvents,
      sampleCount: samples ?? _telemetry.sampleCount,
      midiInputConnected: midiIn ?? _telemetry.midiInputConnected,
      midiOutputConnected: midiOut ?? _telemetry.midiOutputConnected,
      audioRunning: _telemetry.audioRunning,
    );
  }

  @override
  void padDown(int group, int pad, {int velocity = 110}) {
    _padDownCalls++;
    _setPadLit(group, pad, true);
  }

  @override
  void padUp(int group, int pad) {
    _setPadLit(group, pad, false);
  }

  @override
  void play() {
    _telemetry = _copy(transport: 1);
  }

  @override
  void stop() {
    _telemetry = _copy(transport: 0, tick: 0, bar: 1, beat: 1, step: 0);
  }

  @override
  void toggleTransport() {
    if (_telemetry.playing) {
      stop();
    } else {
      play();
    }
  }

  @override
  void setTempo(double bpm) {
    final clamped = bpm.clamp(40.0, 399.0);
    _telemetry = _copy(tempo: (clamped * 100).round());
  }

  double _masterGain = 1.0;

  @override
  void setMasterGain(double gain) {
    _masterGain = gain.clamp(0.0, 1.5);
  }

  double get debugMasterGain => _masterGain;

  @override
  void setActiveGroup(int group) {
    _telemetry = _copy(group: group.clamp(0, 3));
  }

  final Map<int, List<PatternEvent>> _patterns = {};
  final Map<int, int> _patternLenTicks = {};

  @override
  void setPattern(int group, List<PatternEvent> events, {int lenTicks = 384}) {
    final g = group.clamp(0, 3);
    _patterns[g] = List<PatternEvent>.unmodifiable(events);
    _patternLenTicks[g] = lenTicks;
  }

  List<PatternEvent> debugPattern(int group) =>
      _patterns[group] ?? const <PatternEvent>[];

  int debugPatternLenTicks(int group) =>
      _patternLenTicks[group] ?? trackerLengthTicksFallback;

  static const int trackerLengthTicksFallback = 384;

  final Map<int, int> _padAssignments = {};
  final Map<int, double> _padParams = {};
  final List<double> _groupGains = [1.0, 1.0, 1.0, 1.0];
  final List<double> _punchDepths = List<double>.filled(12, 0.0);
  int _punchDownCalls = 0;
  int _padDownCalls = 0;
  final List<double> _groupSends = [0.0, 0.0, 0.0, 0.0];
  int _masterFxKind = 0;
  double _masterFxX = 0.5;
  double _masterFxY = 0.5;
  double _masterCompDrive = 0.0;
  double _masterCompSpeed = 0.5;
  int _clavesScale = 0;
  int _soloMask = 0;
  int _metronomeMode = 0;
  double _metronomeVolume = 0.5;
  bool _recordingFlag = false;
  int _timeSigNum = 4;
  int _timeSigDen = 4;
  bool _nectoLoop = false;
  double _nectoLength = 2.0;
  final List<int> _faderAssign = [0, 0, 0, 0];
  final List<double> _faderValue = [0.77, 0.77, 0.77, 0.77];
  final List<int> _stretchMode = List<int>.filled(48, 0);
  final List<double> _stretchValue = List<double>.filled(48, 1.0);
  String? _lastImportPath;
  int _lastChopCount = 0;
  int? _lastCaptureSource;
  double _lastCaptureGain = 1.0;
  int _captureStarts = 0;
  int _stopCaptureCalls = 0;
  int _lastCaptureId = 0;
  int _bounceCalls = 0;
  int _bounceBars = 0;
  String? _bounceDir;
  int _midiClockMode = 0;
  int _midiPumpCalls = 0;
  final List<List<int>> _sentMidiCC = [];
  final List<List<int>> _sentMidiBend = [];
  final List<List<int>> _sentMidiProgram = [];
  final List<List<int>> _transformOps = [];
  int _chopSampleLiveCalls = 0;
  double _lastChopSampleFraction = 0;
  int _chopBeatCalls = 0;
  double _lastChopBeatBpm = 0;
  int _lastChopBeatSlices = 0;
  String? _lastSavedBankDir;
  String? _lastLoadedBankDir;
  int _savedBankCalls = 0;
  int _loadedBankCalls = 0;
  int _midiClockTicks = 0;
  final List<int> _midiTransportSent = [];
  double _lastLiveChop = 0;
  String? _lastExportPath;
  int _nextUserSlot = 221;
  bool _clavesEnabled = false;
  int _clavesGroup = 0;
  int _clavesPad = 0;
  int _clavesOctave = 0;
  double _swing = 0.0;

  @override
  void assignPad(int group, int pad, int sampleId) {
    _padAssignments[group * 100 + pad] = sampleId;
  }

  int? debugAssignedSample(int group, int pad) =>
      _padAssignments[group * 100 + pad];

  @override
  void setPadParam(int group, int pad, int param, double value) {
    _padParams[(group * 100 + pad) * 16 + param] = value;
  }

  double? debugPadParam(int group, int pad, int param) =>
      _padParams[(group * 100 + pad) * 16 + param];

  @override
  void setGroupGain(int group, double gain) {
    _groupGains[group.clamp(0, 3)] = gain.clamp(0.0, 1.5);
  }

  double debugGroupGain(int group) => _groupGains[group.clamp(0, 3)];

  @override
  void setClaves({
    required bool enabled,
    required int group,
    required int pad,
    required int octave,
  }) {
    _clavesEnabled = enabled;
    _clavesGroup = group;
    _clavesPad = pad;
    _clavesOctave = octave;
  }

  bool get debugClavesEnabled => _clavesEnabled;
  int get debugClavesOctave => _clavesOctave;
  int get debugClavesPad => _clavesPad;
  int get debugClavesGroup => _clavesGroup;

  @override
  void setSwing(double swing) {
    _swing = swing.clamp(0.0, 1.0);
  }

  double get debugSwing => _swing;

  @override
  void punchDown(int slot, double depth) {
    if (slot < 0 || slot >= 12) return;
    _punchDepths[slot] = depth.clamp(0.0, 1.0);
    _punchDownCalls++;
  }

  @override
  void punchMove(int slot, double depth) {
    if (slot < 0 || slot >= 12) return;
    _punchDepths[slot] = depth.clamp(0.0, 1.0);
  }

  @override
  void punchUp(int slot) {
    if (slot < 0 || slot >= 12) return;
    _punchDepths[slot] = 0.0;
  }

  @override
  void punchAllUp() {
    for (var i = 0; i < _punchDepths.length; i++) {
      _punchDepths[i] = 0.0;
    }
  }

  double debugPunchDepth(int slot) =>
      slot >= 0 && slot < 12 ? _punchDepths[slot] : 0.0;
  int get debugPunchDownCalls => _punchDownCalls;
  int get debugPadDownCount => _padDownCalls;

  @override
  void setGroupSend(int group, double send) {
    if (group < 0 || group >= 4) return;
    _groupSends[group] = send.clamp(0.0, 1.0);
  }

  @override
  void setMasterFx(int kind, double x, double y) {
    _masterFxKind = kind.clamp(0, 7);
    _masterFxX = x.clamp(0.0, 1.0);
    _masterFxY = y.clamp(0.0, 1.0);
  }

  @override
  void setMasterCompressor(double drive, double speed) {
    _masterCompDrive = drive.clamp(0.0, 1.0);
    _masterCompSpeed = speed.clamp(0.0, 1.0);
  }

  double debugGroupSend(int group) =>
      group >= 0 && group < 4 ? _groupSends[group] : 0.0;
  int get debugMasterFxKind => _masterFxKind;
  double get debugMasterFxX => _masterFxX;
  double get debugMasterFxY => _masterFxY;
  double get debugMasterCompDrive => _masterCompDrive;
  double get debugMasterCompSpeed => _masterCompSpeed;

  @override
  void setClavesScale(int scale) {
    _clavesScale = scale.clamp(0, 9);
  }

  int get debugClavesScale => _clavesScale;

  @override
  void setSoloMask(int mask) {
    _soloMask = mask & 0x0f;
  }

  @override
  void setMetronome(int mode, double volume) {
    _metronomeMode = mode.clamp(0, 2);
    _metronomeVolume = volume.clamp(0.0, 1.0);
  }

  @override
  void setRecording(bool recording) {
    _recordingFlag = recording;
  }

  int get debugSoloMask => _soloMask;
  int get debugMetronomeMode => _metronomeMode;
  double get debugMetronomeVolume => _metronomeVolume;
  bool get debugRecording => _recordingFlag;
  int get debugTimeSigNum => _timeSigNum;
  int get debugTimeSigDen => _timeSigDen;
  bool get debugNectoLoop => _nectoLoop;

  @override
  void setTimeSignature(int num, int den) {
    _timeSigNum = num.clamp(1, 12);
    _timeSigDen = [2, 4, 8, 16].contains(den) ? den : 4;
  }

  @override
  void setNectoLoop(bool enabled) {
    _nectoLoop = enabled;
  }

  @override
  void setNectoLength(double seconds) {
    _nectoLength = seconds.clamp(0.5, 8.0);
  }

  double get debugNectoLength => _nectoLength;

  @override
  void setFader(int group, int assign, double value) {
    if (group < 0 || group >= 4) return;
    _faderAssign[group] = assign.clamp(0, 11);
    _faderValue[group] = value.clamp(0.0, 1.0);
    if (assign == 0) _groupGains[group] = (_faderValue[group] * 1.3);
  }

  @override
  void clearFaderAutomation(int group) {}

  @override
  int importUserSample(String path, int id, int group, int pad) {
    if (id < 221 || id > 720) return -1;
    _lastImportPath = path;
    return 0;
  }

  @override
  int chopUserSample(
      String path, int group, int startPad, int slices, int baseId) {
    _lastChopCount = slices;
    return slices;
  }

  @override
  int chopUserSampleLive(
      String path, int group, int startPad, int baseId, double fraction) {
    _lastLiveChop = fraction.clamp(0.02, 0.98);
    return 2;
  }

  double get debugLastLiveChop => _lastLiveChop;

  @override
  void startSampleCapture(int source, double gain) {
    _captureStarts++;
    _lastCaptureSource = source.clamp(0, 3);
    _lastCaptureGain = gain;
  }

  @override
  int stopSampleCapture(int group, int pad, int sampleId) {
    _stopCaptureCalls++;
    final id = sampleId >= 221 ? sampleId : _nextUserSlot++;
    _lastCaptureId = id;
    _padAssignments[group.clamp(0, 3) * 100 + pad.clamp(0, 11)] = id;
    return id;
  }

  @override
  Future<bool> bounceNow({
    required int bars,
    required String directory,
    bool stems = true,
  }) async {
    _bounceCalls++;
    _bounceBars = bars;
    _bounceDir = directory;
    return true;
  }

  @override
  void setMidiClockMode(int mode) {
    _midiClockMode = mode.clamp(0, 2);
  }

  @override
  void sendMidiClock() {
    _midiClockTicks++;
  }

  @override
  void sendMidiTransport(int kind) {
    _midiTransportSent.add(kind);
  }

  int get debugCaptureStarts => _captureStarts;
  int get debugStopCaptureCalls => _stopCaptureCalls;
  int? get debugLastCaptureSource => _lastCaptureSource;
  double get debugLastCaptureGain => _lastCaptureGain;
  int get debugLastCaptureId => _lastCaptureId;
  int get debugBounceCalls => _bounceCalls;
  int get debugBounceBars => _bounceBars;
  String? get debugBounceDir => _bounceDir;

  @override
  int saveUserBank(String directory) {
    _savedBankCalls++;
    _lastSavedBankDir = directory;
    return 0;
  }

  @override
  int loadUserBank(String directory) {
    _loadedBankCalls++;
    _lastLoadedBankDir = directory;
    return 0;
  }

  int get debugSavedBankCalls => _savedBankCalls;
  int get debugLoadedBankCalls => _loadedBankCalls;
  String? get debugSavedBankDir => _lastSavedBankDir;
  String? get debugLoadedBankDir => _lastLoadedBankDir;

  @override
  void pumpMidiOut() {
    _midiPumpCalls++;
  }

  @override
  void sendMidiCC(int channel, int controller, int value) {
    _sentMidiCC.add([channel, controller, value]);
  }

  @override
  void sendMidiPitchBend(int channel, int value) {
    _sentMidiBend.add([channel, value]);
  }

  @override
  void sendMidiProgram(int channel, int program) {
    _sentMidiProgram.add([channel, program]);
  }

  @override
  List<double> samplePeaks(int id, {int points = 160}) {
    final n = points.clamp(8, 512);
    return [
      for (var i = 0; i < n; i++)
        ...(() {
          final a =
              math.sin(i * 0.37 + id) * 0.75 * (0.5 + 0.5 * math.sin(i * 0.09));
          return [a, a * 0.85];
        })()
    ];
  }

  @override
  int sampleFrames(int id) => id >= 221 ? 24000 : 12000;

  @override
  int transformSample(int id, int op) {
    _transformOps.add([id, op]);
    if (id < 221) return -1;
    return 0;
  }

  @override
  int chopSampleLive(int id, int group, int startPad, double fraction) {
    _chopSampleLiveCalls++;
    _lastChopSampleFraction = fraction;
    if (id < 221) return -1;
    final next = _nextUserSlot++;
    _padAssignments[group.clamp(0, 3) * 100 + startPad.clamp(0, 11)] = id;
    if (startPad + 1 < 12) {
      _padAssignments[group.clamp(0, 3) * 100 + startPad + 1] = next;
    }
    return next;
  }

  @override
  int chopUserSampleBeat(String path, int group, int startPad, int slices,
      int baseId, double bpm) {
    _chopBeatCalls++;
    _lastChopBeatBpm = bpm;
    _lastChopBeatSlices = slices;
    for (var i = 0; i < slices && i < 12; i++) {
      _padAssignments[group.clamp(0, 3) * 100 + i] = baseId + i;
    }
    return slices.clamp(1, 12);
  }

  int get debugMidiPumpCalls => _midiPumpCalls;
  List<List<int>> get debugSentMidiCC => _sentMidiCC;
  List<List<int>> get debugSentMidiBend => _sentMidiBend;
  List<List<int>> get debugSentMidiProgram => _sentMidiProgram;
  List<List<int>> get debugTransformOps => List.unmodifiable(_transformOps);
  int get debugChopSampleLiveCalls => _chopSampleLiveCalls;
  double get debugLastChopSampleFraction => _lastChopSampleFraction;
  int get debugChopBeatCalls => _chopBeatCalls;
  double get debugLastChopBeatBpm => _lastChopBeatBpm;
  int get debugLastChopBeatSlices => _lastChopBeatSlices;
  int get debugMidiClockMode => _midiClockMode;
  int get debugMidiClockTicks => _midiClockTicks;
  List<int> get debugMidiTransportSent => List.unmodifiable(_midiTransportSent);

  @override
  bool exportUserSample(int id, String path) {
    _lastExportPath = path;
    return true;
  }

  @override
  void setPadStretch(int group, int pad, int mode, double value) {
    final idx = group.clamp(0, 3) * 12 + pad.clamp(0, 11);
    _stretchMode[idx] = mode.clamp(0, 2);
    _stretchValue[idx] = value;
  }

  int debugStretchMode(int group, int pad) =>
      _stretchMode[group.clamp(0, 3) * 12 + pad.clamp(0, 11)];
  double debugStretchValue(int group, int pad) =>
      _stretchValue[group.clamp(0, 3) * 12 + pad.clamp(0, 11)];
  String? get debugLastImportPath => _lastImportPath;
  int get debugLastChopCount => _lastChopCount;
  String? get debugLastExportPath => _lastExportPath;

  int debugFaderAssign(int group) =>
      group >= 0 && group < 4 ? _faderAssign[group] : 0;
  double debugFaderValue(int group) =>
      group >= 0 && group < 4 ? _faderValue[group] : 0.0;

  @override
  Future<MidiStatus> midiStatus() async => _midi;

  @override
  Future<void> connectMidiInput(int index) async {
    _midi = MidiStatus(
      inputs: _midi.inputs,
      outputs: _midi.outputs,
      connectedInput: _midi.inputs[index],
      connectedOutput: _midi.connectedOutput,
    );
    _telemetry = _copy(midiIn: true);
  }

  @override
  Future<void> connectMidiOutput(int index) async {
    _midi = MidiStatus(
      inputs: _midi.inputs,
      outputs: _midi.outputs,
      connectedInput: _midi.connectedInput,
      connectedOutput: _midi.outputs[index],
    );
    _telemetry = _copy(midiOut: true);
  }

  @override
  Future<void> disconnectMidiInput() async {
    _midi = MidiStatus(
        inputs: _midi.inputs,
        outputs: _midi.outputs,
        connectedInput: null,
        connectedOutput: _midi.connectedOutput);
    _telemetry = _copy(midiIn: false);
  }

  @override
  Future<void> disconnectMidiOutput() async {
    _midi = MidiStatus(
        inputs: _midi.inputs,
        outputs: _midi.outputs,
        connectedInput: _midi.connectedInput,
        connectedOutput: null);
    _telemetry = _copy(midiOut: false);
  }

  @override
  Future<void> disconnectAllMidi() async {
    _midi = MidiStatus(inputs: _midi.inputs, outputs: _midi.outputs);
    _telemetry = _copy(midiIn: false, midiOut: false);
  }

  @override
  void setMidiChannel(int? channelZeroBased) {
    _channel = channelZeroBased;
  }

  int? get debugChannel => _channel;
}
