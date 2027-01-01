import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

import 'sampler_backend.dart';

class SamplerBackendException implements Exception {
  SamplerBackendException(this.message);
  final String message;

  @override
  String toString() => message;
}

final class SamplerTelemetryC extends Struct {
  @Uint32()
  external int magic;
  @Uint32()
  external int version;
  @Uint32()
  external int transportState;
  @Uint32()
  external int activeGroup;
  @Uint32()
  external int activeVoices;
  @Uint32()
  external int tempoCentiBpm;
  @Uint32()
  external int playheadTick;
  @Uint32()
  external int bar;
  @Uint32()
  external int beat;
  @Uint32()
  external int step;
  @Float()
  external double peakLeft;
  @Float()
  external double peakRight;
  @Array(4)
  external Array<Uint32> padLedMasks;
  @Uint32()
  external int droppedEvents;
  @Uint32()
  external int sampleCount;
  @Uint32()
  external int midiInputConnected;
  @Uint32()
  external int midiOutputConnected;
  @Uint32()
  external int audioRunning;
  @Uint32()
  external int reserved;
}

typedef _CreateNative = Pointer<Void> Function();
typedef _CreateDart = Pointer<Void> Function();
typedef _HandleOnlyNative = Void Function(Pointer<Void>);
typedef _HandleOnlyDart = void Function(Pointer<Void>);
typedef _IntHandleNative = Int32 Function(Pointer<Void>);
typedef _IntHandleDart = int Function(Pointer<Void>);
typedef _IntHandlePtrNative = Int32 Function(Pointer<Void>, Pointer<Utf8>);
typedef _IntHandlePtrDart = int Function(Pointer<Void>, Pointer<Utf8>);
typedef _LastErrorNative = Pointer<Utf8> Function(Pointer<Void>);
typedef _LastErrorDart = Pointer<Utf8> Function(Pointer<Void>);
typedef _FreeStringNative = Void Function(Pointer<Utf8>);
typedef _FreeStringDart = void Function(Pointer<Utf8>);
typedef _TriggerPadNative = Int32 Function(
    Pointer<Void>, Int32, Int32, Int32, Int32);
typedef _TriggerPadDart = int Function(Pointer<Void>, int, int, int, int);
typedef _SetIntNative = Int32 Function(Pointer<Void>, Int32);
typedef _SetIntDart = int Function(Pointer<Void>, int);
typedef _SetTempoNative = Int32 Function(Pointer<Void>, Float);
typedef _SetTempoDart = int Function(Pointer<Void>, double);
typedef _ReadTelemetryNative = Int32 Function(
    Pointer<Void>, Pointer<SamplerTelemetryC>);
typedef _ReadTelemetryDart = int Function(
    Pointer<Void>, Pointer<SamplerTelemetryC>);
typedef _SetPatternNative = Int32 Function(
    Pointer<Void>, Int32, Pointer<SamplerPatternEventC>, Int32, Uint32);
typedef _SetPatternDart = int Function(
    Pointer<Void>, int, Pointer<SamplerPatternEventC>, int, int);
typedef _AssignPadNative = Int32 Function(Pointer<Void>, Int32, Int32, Int32);
typedef _AssignPadDart = int Function(Pointer<Void>, int, int, int);
typedef _SetPadParamNative = Int32 Function(
    Pointer<Void>, Int32, Int32, Int32, Float);
typedef _SetPadParamDart = int Function(Pointer<Void>, int, int, int, double);
typedef _SetGroupGainNative = Int32 Function(Pointer<Void>, Int32, Float);
typedef _SetGroupGainDart = int Function(Pointer<Void>, int, double);
typedef _SetClavesNative = Int32 Function(
    Pointer<Void>, Int32, Int32, Int32, Int32);
typedef _SetClavesDart = int Function(Pointer<Void>, int, int, int, int);
typedef _PunchDepthNative = Int32 Function(Pointer<Void>, Int32, Float);
typedef _PunchDepthDart = int Function(Pointer<Void>, int, double);
typedef _SetMasterFxNative = Int32 Function(Pointer<Void>, Int32, Float, Float);
typedef _SetMasterFxDart = int Function(Pointer<Void>, int, double, double);
typedef _SetTwoFloatsNative = Int32 Function(Pointer<Void>, Float, Float);
typedef _SetTwoFloatsDart = int Function(Pointer<Void>, double, double);
typedef _SetIntFloatNative = Int32 Function(Pointer<Void>, Int32, Float);
typedef _SetIntFloatDart = int Function(Pointer<Void>, int, double);
typedef _SetTwoIntsNative = Int32 Function(Pointer<Void>, Int32, Int32);
typedef _SetTwoIntsDart = int Function(Pointer<Void>, int, int);
typedef _SetFaderNative = Int32 Function(Pointer<Void>, Int32, Int32, Float);
typedef _SetFaderDart = int Function(Pointer<Void>, int, int, double);
typedef _SetThreeIntsNative = Int32 Function(
    Pointer<Void>, Int32, Int32, Int32);
typedef _SetThreeIntsDart = int Function(Pointer<Void>, int, int, int);
typedef _SamplePeaksNative = Int32 Function(
    Pointer<Void>, Int32, Int32, Pointer<Float>);
typedef _SamplePeaksDart = int Function(
    Pointer<Void>, int, int, Pointer<Float>);
typedef _ChopSampleLiveNative = Int32 Function(
    Pointer<Void>, Int32, Int32, Int32, Float);
typedef _ChopSampleLiveDart = int Function(
    Pointer<Void>, int, int, int, double);
typedef _ChopBeatNative = Int32 Function(
    Pointer<Void>, Pointer<Utf8>, Int32, Int32, Int32, Int32, Float);
typedef _ChopBeatDart = int Function(
    Pointer<Void>, Pointer<Utf8>, int, int, int, int, double);
typedef _ImportWavNative = Int32 Function(
    Pointer<Void>, Pointer<Utf8>, Int32, Int32, Int32);
typedef _ImportWavDart = int Function(
    Pointer<Void>, Pointer<Utf8>, int, int, int);
typedef _ExportWavNative = Int32 Function(Pointer<Void>, Int32, Pointer<Utf8>);
typedef _ExportWavDart = int Function(Pointer<Void>, int, Pointer<Utf8>);
typedef _ChopWavNative = Int32 Function(
    Pointer<Void>, Pointer<Utf8>, Int32, Int32, Int32, Int32);
typedef _ChopWavDart = int Function(
    Pointer<Void>, Pointer<Utf8>, int, int, int, int);
typedef _SetStretchNative = Int32 Function(
    Pointer<Void>, Int32, Int32, Int32, Float);
typedef _SetStretchDart = int Function(Pointer<Void>, int, int, int, double);
typedef _ChopAtNative = Int32 Function(
    Pointer<Void>, Pointer<Utf8>, Int32, Int32, Int32, Float);
typedef _ChopAtDart = int Function(
    Pointer<Void>, Pointer<Utf8>, int, int, int, double);
typedef _SaveBounceNative = Int32 Function(
    Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>);
typedef _SaveBounceDart = int Function(
    Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>);
typedef _CaptureStopNative = Int32 Function(Pointer<Void>, Int32, Int32, Int32);
typedef _CaptureStopDart = int Function(Pointer<Void>, int, int, int);
typedef _PathIntNative = Int32 Function(Pointer<Void>, Pointer<Utf8>);
typedef _PathIntDart = int Function(Pointer<Void>, Pointer<Utf8>);
typedef _CaptureStartNative = Int32 Function(Pointer<Void>, Int32, Float);
typedef _CaptureStartDart = int Function(Pointer<Void>, int, double);

final class SamplerPatternEventC extends Struct {
  @Uint32()
  external int tick;
  @Uint32()
  external int durationTicks;
  @Uint32()
  external int pad;
  @Uint32()
  external int velocity;
}

/// Real backend: loads `libsampler_ffi` and talks to the Rust engine over C ABI.
/// It is split from the UI behind [SamplerBackend] so widget tests never touch
/// audio devices or MIDI hardware.
class NativeSamplerBackend implements SamplerBackend {
  NativeSamplerBackend();

  Pointer<Void> _handle = nullptr;
  Pointer<SamplerTelemetryC> _telemetryBuf = nullptr;
  bool _disposed = false;

  late final _CreateDart _create;
  late final _HandleOnlyDart _destroy;
  late final _FreeStringDart _freeString;
  late final _LastErrorDart _lastError;
  late final _IntHandlePtrDart _loadPack;
  late final _IntHandleDart _setupDemo;
  late final _IntHandleDart _startAudio;
  late final _IntHandleDart _stopAudio;
  late final _IntHandleDart _pauseAudio;
  late final _IntHandleDart _resumeAudio;
  late final _TriggerPadDart _triggerPad;
  late final _SetIntDart _setActiveGroup;
  late final _SetTempoDart _setTempo;
  late final _SetTempoDart _setMasterGain;
  late final _SetIntDart _transport;
  late final _ReadTelemetryDart _readTelemetry;
  late final _SetPatternDart _setPattern;
  late final _AssignPadDart _assignPad;
  late final _SetPadParamDart _setPadParam;
  late final _SetGroupGainDart _setGroupGain;
  late final _SetClavesDart _setClaves;
  late final _SetTempoDart _setSwing;
  late final _PunchDepthDart _punchDown;
  late final _PunchDepthDart _punchMove;
  late final _SetIntDart _punchUp;
  late final _IntHandleDart _punchAllUp;
  late final _SetGroupGainDart _setGroupSend;
  late final _SetMasterFxDart _setMasterFx;
  late final _SetTwoFloatsDart _setMasterComp;
  late final _SetIntDart _setClavesScale;
  late final _SetIntDart _setSoloMask;
  late final _SetIntFloatDart _setMetronome;
  late final _SetIntDart _setRecording;
  late final _SetTwoIntsDart _setTimeSignature;
  late final _SetIntDart _setNectoLoop;
  late final _SetFaderDart _setFader;
  late final _SetFaderDart _setNectoLength;
  late final _SetIntDart _startBounce;
  late final _IntHandleDart _stopBounce;
  late final _SaveBounceDart _saveBounce;
  late final _CaptureStartDart _captureStart;
  late final _CaptureStopDart _captureStop;
  late final _SetIntDart _setMidiClockMode;
  late final _IntHandleDart _sendMidiClock;
  late final _SetIntDart _sendMidiTransport;
  late final _PathIntDart _saveUserBank;
  late final _PathIntDart _loadUserBank;
  late final _IntHandleDart _midiPump;
  late final _SetThreeIntsDart _midiSendCc;
  late final _SetTwoIntsDart _midiSendBend;
  late final _SetTwoIntsDart _midiSendProgram;
  late final _SamplePeaksDart _samplePeaks;
  late final _SetIntDart _sampleFrames;
  late final _SetTwoIntsDart _sampleTransform;
  late final _ChopSampleLiveDart _chopSampleLive;
  late final _ChopBeatDart _chopBeat;
  late final _SetIntDart _clearFaderAuto;
  late final _ImportWavDart _importWav;
  late final _ExportWavDart _exportWav;
  late final _ChopWavDart _chopWav;
  late final _ChopAtDart _chopAt;
  late final _SetStretchDart _setStretch;
  late final _LastErrorDart _midiStatusJson;
  late final _SetIntDart _midiConnectInput;
  late final _SetIntDart _midiConnectOutput;
  late final _IntHandleDart _midiDisconnectInput;
  late final _IntHandleDart _midiDisconnectOutput;
  late final _IntHandleDart _midiDisconnectAll;
  late final _SetIntDart _midiSetChannelFilter;

  static DynamicLibrary _openLibrary() {
    const explicit = String.fromEnvironment('SAMPLER_FFI_LIB');
    final exeDir = p.dirname(Platform.resolvedExecutable);
    final cwd = Directory.current.path;
    final candidates = <String>[
      if (explicit.isNotEmpty) explicit,
      if (Platform.isMacOS) ...[
        p.join(exeDir, '..', 'Frameworks', 'libsampler_ffi.dylib'),
        p.join(cwd, 'native', 'target', 'release', 'libsampler_ffi.dylib'),
        p.join(cwd, 'native', 'target', 'debug', 'libsampler_ffi.dylib'),
        p.join(
            cwd, '..', 'native', 'target', 'release', 'libsampler_ffi.dylib'),
        p.join(cwd, '..', 'native', 'target', 'debug', 'libsampler_ffi.dylib'),
        p.join(cwd, '..', '..', 'native', 'target', 'release',
            'libsampler_ffi.dylib'),
        p.join(cwd, '..', '..', 'native', 'target', 'debug',
            'libsampler_ffi.dylib'),
        'libsampler_ffi.dylib',
      ],
      if (Platform.isWindows) ...[
        p.join(cwd, 'native', 'target', 'release', 'sampler_ffi.dll'),
        p.join(
            cwd, '..', '..', 'native', 'target', 'release', 'sampler_ffi.dll'),
        'sampler_ffi.dll',
      ],
      if (Platform.isLinux) ...[
        p.join(cwd, 'native', 'target', 'release', 'libsampler_ffi.so'),
        'libsampler_ffi.so',
      ],
      if (Platform.isAndroid) 'libsampler_ffi.so',
    ];
    Object? lastError;
    for (final candidate in candidates) {
      try {
        return DynamicLibrary.open(candidate);
      } catch (e) {
        lastError = e;
      }
    }
    if (Platform.isIOS) {
      return DynamicLibrary.process();
    }
    throw StateError(
      'Не найдена библиотека движка (libsampler_ffi). Соберите её командой '
      '`cargo build --release -p sampler-ffi` и при необходимости передайте '
      '--dart-define=SAMPLER_FFI_LIB=<путь>. Последняя ошибка: $lastError',
    );
  }

  void _bind(DynamicLibrary lib) {
    _create =
        lib.lookupFunction<_CreateNative, _CreateDart>('sampler_engine_create');
    _destroy = lib.lookupFunction<_HandleOnlyNative, _HandleOnlyDart>(
        'sampler_engine_destroy');
    _freeString = lib.lookupFunction<_FreeStringNative, _FreeStringDart>(
        'sampler_engine_free_string');
    _lastError = lib.lookupFunction<_LastErrorNative, _LastErrorDart>(
        'sampler_engine_last_error');
    _loadPack = lib.lookupFunction<_IntHandlePtrNative, _IntHandlePtrDart>(
        'sampler_engine_load_pack');
    _setupDemo = lib.lookupFunction<_IntHandleNative, _IntHandleDart>(
        'sampler_engine_setup_demo');
    _startAudio = lib.lookupFunction<_IntHandleNative, _IntHandleDart>(
        'sampler_engine_start_audio');
    _stopAudio = lib.lookupFunction<_IntHandleNative, _IntHandleDart>(
        'sampler_engine_stop_audio');
    _pauseAudio = lib.lookupFunction<_IntHandleNative, _IntHandleDart>(
        'sampler_engine_pause_audio');
    _resumeAudio = lib.lookupFunction<_IntHandleNative, _IntHandleDart>(
        'sampler_engine_resume_audio');
    _triggerPad = lib.lookupFunction<_TriggerPadNative, _TriggerPadDart>(
        'sampler_engine_trigger_pad');
    _setActiveGroup = lib.lookupFunction<_SetIntNative, _SetIntDart>(
        'sampler_engine_set_active_group');
    _setTempo = lib.lookupFunction<_SetTempoNative, _SetTempoDart>(
        'sampler_engine_set_tempo');
    _setMasterGain = lib.lookupFunction<_SetTempoNative, _SetTempoDart>(
        'sampler_engine_set_master_gain');
    _transport = lib
        .lookupFunction<_SetIntNative, _SetIntDart>('sampler_engine_transport');
    _readTelemetry =
        lib.lookupFunction<_ReadTelemetryNative, _ReadTelemetryDart>(
            'sampler_engine_read_telemetry');
    _setPattern = lib.lookupFunction<_SetPatternNative, _SetPatternDart>(
        'sampler_engine_set_pattern');
    _assignPad = lib.lookupFunction<_AssignPadNative, _AssignPadDart>(
        'sampler_engine_assign_pad');
    _setPadParam = lib.lookupFunction<_SetPadParamNative, _SetPadParamDart>(
        'sampler_engine_set_pad_param');
    _setGroupGain = lib.lookupFunction<_SetGroupGainNative, _SetGroupGainDart>(
        'sampler_engine_set_group_gain');
    _setClaves = lib.lookupFunction<_SetClavesNative, _SetClavesDart>(
        'sampler_engine_set_claves');
    _setSwing = lib.lookupFunction<_SetTempoNative, _SetTempoDart>(
        'sampler_engine_set_swing');
    _punchDown = lib.lookupFunction<_PunchDepthNative, _PunchDepthDart>(
        'sampler_engine_punch_down');
    _punchMove = lib.lookupFunction<_PunchDepthNative, _PunchDepthDart>(
        'sampler_engine_punch_move');
    _punchUp = lib
        .lookupFunction<_SetIntNative, _SetIntDart>('sampler_engine_punch_up');
    _punchAllUp = lib.lookupFunction<_IntHandleNative, _IntHandleDart>(
        'sampler_engine_punch_all_up');
    _setGroupSend = lib.lookupFunction<_SetGroupGainNative, _SetGroupGainDart>(
        'sampler_engine_set_group_send');
    _setMasterFx = lib.lookupFunction<_SetMasterFxNative, _SetMasterFxDart>(
        'sampler_engine_set_master_fx');
    _setMasterComp = lib.lookupFunction<_SetTwoFloatsNative, _SetTwoFloatsDart>(
        'sampler_engine_set_master_compressor');
    _setClavesScale = lib.lookupFunction<_SetIntNative, _SetIntDart>(
        'sampler_engine_set_claves_scale');
    _setSoloMask = lib.lookupFunction<_SetIntNative, _SetIntDart>(
        'sampler_engine_set_solo_mask');
    _setMetronome = lib.lookupFunction<_SetIntFloatNative, _SetIntFloatDart>(
        'sampler_engine_set_metronome');
    _setRecording = lib.lookupFunction<_SetIntNative, _SetIntDart>(
        'sampler_engine_set_recording');
    _setTimeSignature = lib.lookupFunction<_SetTwoIntsNative, _SetTwoIntsDart>(
        'sampler_engine_set_time_signature');
    _setNectoLoop = lib.lookupFunction<_SetIntNative, _SetIntDart>(
        'sampler_engine_set_necto_loop');
    _setFader = lib.lookupFunction<_SetFaderNative, _SetFaderDart>(
        'sampler_engine_set_fader');
    _setNectoLength = lib.lookupFunction<_SetFaderNative, _SetFaderDart>(
        'sampler_engine_set_necto_length');
    _startBounce = lib.lookupFunction<_SetIntNative, _SetIntDart>(
        'sampler_engine_start_bounce');
    _stopBounce = lib.lookupFunction<_IntHandleNative, _IntHandleDart>(
        'sampler_engine_stop_bounce');
    _saveBounce = lib.lookupFunction<_SaveBounceNative, _SaveBounceDart>(
        'sampler_engine_save_bounce');
    _captureStart = lib.lookupFunction<_CaptureStartNative, _CaptureStartDart>(
        'sampler_engine_capture_start');
    _captureStop = lib.lookupFunction<_CaptureStopNative, _CaptureStopDart>(
        'sampler_engine_capture_stop');
    _setMidiClockMode = lib.lookupFunction<_SetIntNative, _SetIntDart>(
        'sampler_engine_set_midi_clock_mode');
    _sendMidiClock = lib.lookupFunction<_IntHandleNative, _IntHandleDart>(
        'sampler_engine_midi_send_clock');
    _sendMidiTransport = lib.lookupFunction<_SetIntNative, _SetIntDart>(
        'sampler_engine_midi_send_transport');
    _saveUserBank = lib.lookupFunction<_PathIntNative, _PathIntDart>(
        'sampler_engine_save_user_bank');
    _loadUserBank = lib.lookupFunction<_PathIntNative, _PathIntDart>(
        'sampler_engine_load_user_bank');
    _midiPump = lib.lookupFunction<_IntHandleNative, _IntHandleDart>(
        'sampler_engine_midi_pump');
    _midiSendCc = lib.lookupFunction<_SetThreeIntsNative, _SetThreeIntsDart>(
        'sampler_engine_midi_send_cc');
    _midiSendBend = lib.lookupFunction<_SetTwoIntsNative, _SetTwoIntsDart>(
        'sampler_engine_midi_send_pitch_bend');
    _midiSendProgram = lib.lookupFunction<_SetTwoIntsNative, _SetTwoIntsDart>(
        'sampler_engine_midi_send_program');
    _samplePeaks = lib.lookupFunction<_SamplePeaksNative, _SamplePeaksDart>(
        'sampler_engine_sample_peaks');
    _sampleFrames = lib.lookupFunction<_SetIntNative, _SetIntDart>(
        'sampler_engine_sample_frames');
    _sampleTransform = lib.lookupFunction<_SetTwoIntsNative, _SetTwoIntsDart>(
        'sampler_engine_sample_transform');
    _chopSampleLive =
        lib.lookupFunction<_ChopSampleLiveNative, _ChopSampleLiveDart>(
            'sampler_engine_chop_sample_live');
    _chopBeat = lib.lookupFunction<_ChopBeatNative, _ChopBeatDart>(
        'sampler_engine_chop_wav_beat');
    _clearFaderAuto = lib.lookupFunction<_SetIntNative, _SetIntDart>(
        'sampler_engine_clear_fader_automation');
    _importWav = lib.lookupFunction<_ImportWavNative, _ImportWavDart>(
        'sampler_engine_import_wav');
    _exportWav = lib.lookupFunction<_ExportWavNative, _ExportWavDart>(
        'sampler_engine_export_wav');
    _chopWav = lib.lookupFunction<_ChopWavNative, _ChopWavDart>(
        'sampler_engine_chop_wav');
    _chopAt = lib.lookupFunction<_ChopAtNative, _ChopAtDart>(
        'sampler_engine_chop_wav_at');
    _setStretch = lib.lookupFunction<_SetStretchNative, _SetStretchDart>(
        'sampler_engine_set_pad_stretch');
    _midiStatusJson = lib.lookupFunction<_LastErrorNative, _LastErrorDart>(
        'sampler_engine_midi_status_json');
    _midiConnectInput = lib.lookupFunction<_SetIntNative, _SetIntDart>(
        'sampler_engine_midi_connect_input');
    _midiConnectOutput = lib.lookupFunction<_SetIntNative, _SetIntDart>(
        'sampler_engine_midi_connect_output');
    _midiDisconnectInput = lib.lookupFunction<_IntHandleNative, _IntHandleDart>(
        'sampler_engine_midi_disconnect_input');
    _midiDisconnectOutput =
        lib.lookupFunction<_IntHandleNative, _IntHandleDart>(
            'sampler_engine_midi_disconnect_output');
    _midiDisconnectAll = lib.lookupFunction<_IntHandleNative, _IntHandleDart>(
        'sampler_engine_midi_disconnect_all');
    _midiSetChannelFilter = lib.lookupFunction<_SetIntNative, _SetIntDart>(
        'sampler_engine_midi_set_channel_filter');
  }

  String _takeLastError() {
    final ptr = _lastError(_handle);
    if (ptr == nullptr) return 'unknown engine error';
    final msg = ptr.toDartString();
    _freeString(ptr);
    return msg;
  }

  @override
  Future<SamplerInitResult> start(String packDir,
      {bool enableAudio = true}) async {
    final manifest = File(p.join(packDir, 'manifest.json'));
    if (!manifest.existsSync()) {
      return SamplerInitResult(
        audioRunning: false,
        sampleCount: 0,
        error: 'Не найден factory pack: ${manifest.path}. '
            'Соберите его командой `sampler-cli pack` или укажите --dart-define=SAMPLER_PACK_DIR=<путь>.',
      );
    }
    final lib = _openLibrary();
    _bind(lib);
    _handle = _create();
    if (_handle == nullptr) {
      return const SamplerInitResult(
          audioRunning: false, sampleCount: 0, error: 'engine_create failed');
    }
    _telemetryBuf = calloc<SamplerTelemetryC>();

    final packPtr = packDir.toNativeUtf8();
    final int sampleCount;
    try {
      sampleCount = _loadPack(_handle, packPtr);
    } finally {
      calloc.free(packPtr);
    }
    if (sampleCount < 0) {
      return SamplerInitResult(
        audioRunning: false,
        sampleCount: 0,
        error: 'Не удалось загрузить factory pack: ${_takeLastError()}',
      );
    }
    if (_setupDemo(_handle) != 0) {
      return SamplerInitResult(
        audioRunning: false,
        sampleCount: sampleCount,
        error: 'Не удалось подготовить стартовый набор: ${_takeLastError()}',
      );
    }
    if (!enableAudio) {
      return SamplerInitResult(
        audioRunning: false,
        sampleCount: sampleCount,
        error: null,
      );
    }
    final audioCode = _startAudio(_handle);
    if (audioCode != 0) {
      return SamplerInitResult(
        audioRunning: false,
        sampleCount: sampleCount,
        error: 'Звук не запущен: ${_takeLastError()}',
      );
    }
    return SamplerInitResult(audioRunning: true, sampleCount: sampleCount);
  }

  @override
  bool pauseAudio() {
    if (_disposed || _handle == nullptr) return false;
    return _pauseAudio(_handle) == 0;
  }

  @override
  bool resumeAudio() {
    if (_disposed || _handle == nullptr) return false;
    return _resumeAudio(_handle) == 0;
  }

  @override
  SamplerTelemetry readTelemetry() {
    if (_disposed || _handle == nullptr || _telemetryBuf == nullptr) {
      return const SamplerTelemetry.empty();
    }
    if (_readTelemetry(_handle, _telemetryBuf) != 0) {
      return const SamplerTelemetry.empty();
    }
    final b = _telemetryBuf.ref;
    return SamplerTelemetry(
      transportState: b.transportState,
      activeGroup: b.activeGroup,
      activeVoices: b.activeVoices,
      tempoCentiBpm: b.tempoCentiBpm,
      playheadTick: b.playheadTick,
      bar: b.bar,
      beat: b.beat,
      step: b.step,
      peakLeft: b.peakLeft,
      peakRight: b.peakRight,
      padLedMasks: [
        b.padLedMasks[0],
        b.padLedMasks[1],
        b.padLedMasks[2],
        b.padLedMasks[3]
      ],
      droppedEvents: b.droppedEvents,
      sampleCount: b.sampleCount,
      midiInputConnected: b.midiInputConnected != 0,
      midiOutputConnected: b.midiOutputConnected != 0,
      audioRunning: b.audioRunning != 0,
    );
  }

  @override
  void padDown(int group, int pad, {int velocity = 110}) {
    if (_disposed || _handle == nullptr) return;
    _triggerPad(_handle, group, pad, velocity.clamp(1, 127), 1);
  }

  @override
  void padUp(int group, int pad) {
    if (_disposed || _handle == nullptr) return;
    _triggerPad(_handle, group, pad, 0, 0);
  }

  @override
  void play() {
    if (_disposed || _handle == nullptr) return;
    _transport(_handle, 1);
  }

  @override
  void stop() {
    if (_disposed || _handle == nullptr) return;
    _transport(_handle, 0);
  }

  @override
  void toggleTransport() {
    if (_disposed || _handle == nullptr) return;
    _transport(_handle, 2);
  }

  @override
  void setTempo(double bpm) {
    if (_disposed || _handle == nullptr) return;
    _setTempo(_handle, bpm.clamp(40.0, 399.0));
  }

  @override
  void setMasterGain(double gain) {
    if (_disposed || _handle == nullptr) return;
    _setMasterGain(_handle, gain.clamp(0.0, 1.5));
  }

  @override
  void setActiveGroup(int group) {
    if (_disposed || _handle == nullptr) return;
    _setActiveGroup(_handle, group.clamp(0, 3));
  }

  @override
  void setPattern(int group, List<PatternEvent> events, {int lenTicks = 384}) {
    if (_disposed || _handle == nullptr) return;
    final count = events.length;
    final ptr = count == 0 ? nullptr : calloc<SamplerPatternEventC>(count);
    try {
      for (var i = 0; i < count; i++) {
        final e = events[i];
        ptr[i]
          ..tick = e.tick
          ..durationTicks = e.durationTicks
          ..pad = e.pad
          ..velocity = e.velocity;
      }
      _setPattern(_handle, group, ptr, count, lenTicks);
    } finally {
      if (ptr != nullptr) calloc.free(ptr);
    }
  }

  @override
  void assignPad(int group, int pad, int sampleId) {
    if (_disposed || _handle == nullptr) return;
    _assignPad(_handle, group, pad, sampleId);
  }

  @override
  void setPadParam(int group, int pad, int param, double value) {
    if (_disposed || _handle == nullptr) return;
    _setPadParam(_handle, group, pad, param, value);
  }

  @override
  void setGroupGain(int group, double gain) {
    if (_disposed || _handle == nullptr) return;
    _setGroupGain(_handle, group, gain);
  }

  @override
  void setClaves({
    required bool enabled,
    required int group,
    required int pad,
    required int octave,
  }) {
    if (_disposed || _handle == nullptr) return;
    _setClaves(_handle, enabled ? 1 : 0, group, pad, octave);
  }

  @override
  void setSwing(double swing) {
    if (_disposed || _handle == nullptr) return;
    _setSwing(_handle, swing);
  }

  @override
  void punchDown(int slot, double depth) {
    if (_disposed || _handle == nullptr) return;
    if (slot < 0 || slot >= 12) return;
    _punchDown(_handle, slot, depth.clamp(0.0, 1.0));
  }

  @override
  void punchMove(int slot, double depth) {
    if (_disposed || _handle == nullptr) return;
    if (slot < 0 || slot >= 12) return;
    _punchMove(_handle, slot, depth.clamp(0.0, 1.0));
  }

  @override
  void punchUp(int slot) {
    if (_disposed || _handle == nullptr) return;
    if (slot < 0 || slot >= 12) return;
    _punchUp(_handle, slot);
  }

  @override
  void punchAllUp() {
    if (_disposed || _handle == nullptr) return;
    _punchAllUp(_handle);
  }

  @override
  void setGroupSend(int group, double send) {
    if (_disposed || _handle == nullptr) return;
    if (group < 0 || group >= 4) return;
    _setGroupSend(_handle, group, send.clamp(0.0, 1.0));
  }

  @override
  void setMasterFx(int kind, double x, double y) {
    if (_disposed || _handle == nullptr) return;
    _setMasterFx(
        _handle, kind.clamp(0, 7), x.clamp(0.0, 1.0), y.clamp(0.0, 1.0));
  }

  @override
  void setMasterCompressor(double drive, double speed) {
    if (_disposed || _handle == nullptr) return;
    _setMasterComp(_handle, drive.clamp(0.0, 1.0), speed.clamp(0.0, 1.0));
  }

  @override
  void setClavesScale(int scale) {
    if (_disposed || _handle == nullptr) return;
    _setClavesScale(_handle, scale.clamp(0, 9));
  }

  @override
  void setSoloMask(int mask) {
    if (_disposed || _handle == nullptr) return;
    _setSoloMask(_handle, mask & 0x0f);
  }

  @override
  void setMetronome(int mode, double volume) {
    if (_disposed || _handle == nullptr) return;
    _setMetronome(_handle, mode.clamp(0, 2), volume.clamp(0.0, 1.0));
  }

  @override
  void setRecording(bool recording) {
    if (_disposed || _handle == nullptr) return;
    _setRecording(_handle, recording ? 1 : 0);
  }

  @override
  void setTimeSignature(int num, int den) {
    if (_disposed || _handle == nullptr) return;
    _setTimeSignature(_handle, num.clamp(1, 12), den);
  }

  @override
  void setNectoLoop(bool enabled) {
    if (_disposed || _handle == nullptr) return;
    _setNectoLoop(_handle, enabled ? 1 : 0);
  }

  @override
  void setNectoLength(double seconds) {
    if (_disposed || _handle == nullptr) return;
    _setNectoLength(_handle, 0, 7, seconds.clamp(0.5, 8.0));
  }

  @override
  void setFader(int group, int assign, double value) {
    if (_disposed || _handle == nullptr) return;
    if (group < 0 || group >= 4) return;
    _setFader(_handle, group, assign.clamp(0, 11), value.clamp(0.0, 1.0));
  }

  @override
  void clearFaderAutomation(int group) {
    if (_disposed || _handle == nullptr) return;
    if (group < 0 || group >= 4) return;
    _clearFaderAuto(_handle, group);
  }

  @override
  int importUserSample(String path, int id, int group, int pad) {
    if (_disposed || _handle == nullptr) return -1;
    final ptr = path.toNativeUtf8();
    try {
      return _importWav(_handle, ptr, id, group, pad);
    } finally {
      calloc.free(ptr);
    }
  }

  @override
  int chopUserSample(
      String path, int group, int startPad, int slices, int baseId) {
    if (_disposed || _handle == nullptr) return -1;
    final ptr = path.toNativeUtf8();
    try {
      return _chopWav(_handle, ptr, group, startPad, slices, baseId);
    } finally {
      calloc.free(ptr);
    }
  }

  @override
  int chopUserSampleLive(
      String path, int group, int startPad, int baseId, double fraction) {
    if (_disposed || _handle == nullptr) return -1;
    final ptr = path.toNativeUtf8();
    try {
      return _chopAt(_handle, ptr, group, startPad, baseId, fraction);
    } finally {
      calloc.free(ptr);
    }
  }

  @override
  bool exportUserSample(int id, String path) {
    if (_disposed || _handle == nullptr) return false;
    final ptr = path.toNativeUtf8();
    try {
      return _exportWav(_handle, id, ptr) == 0;
    } finally {
      calloc.free(ptr);
    }
  }

  @override
  void setPadStretch(int group, int pad, int mode, double value) {
    if (_disposed || _handle == nullptr) return;
    _setStretch(
        _handle, group.clamp(0, 3), pad.clamp(0, 11), mode.clamp(0, 2), value);
  }

  @override
  void startSampleCapture(int source, double gain) {
    if (_disposed || _handle == nullptr) return;
    _captureStart(_handle, source.clamp(0, 3), gain.clamp(0.0, 4.0));
  }

  @override
  int stopSampleCapture(int group, int pad, int sampleId) {
    if (_disposed || _handle == nullptr) return -1;
    return _captureStop(_handle, group.clamp(0, 3), pad.clamp(0, 11), sampleId);
  }

  @override
  Future<bool> bounceNow({
    required int bars,
    required String directory,
    bool stems = true,
  }) async {
    if (_disposed || _handle == nullptr) return false;
    final dir = Directory(directory);
    try {
      dir.createSync(recursive: true);
    } catch (_) {
      return false;
    }
    final mixPath = '${dir.path}/bounce_mix.wav';
    final stemDir = stems ? '${dir.path}/stems' : null;
    final bpm = (readTelemetry().tempoCentiBpm / 100.0).clamp(40.0, 399.0);
    final totalMs = (bars.clamp(1, 64) * 4 * 60000.0 / bpm).round() + 450;
    stop();
    if (_startBounce(_handle, stems ? 1 : 0) != 0) return false;
    play();
    await Future<void>.delayed(Duration(milliseconds: totalMs));
    if (_disposed || _handle == nullptr) return false;
    stop();
    _stopBounce(_handle);
    final mixPtr = mixPath.toNativeUtf8();
    Pointer<Utf8>? stemPtr;
    try {
      if (stemDir != null) stemPtr = stemDir.toNativeUtf8();
      final code =
          _saveBounce(_handle, mixPtr, stemPtr ?? nullptr.cast<Utf8>());
      return code == 0;
    } finally {
      calloc.free(mixPtr);
      if (stemPtr != null) calloc.free(stemPtr);
    }
  }

  @override
  void pumpMidiOut() {
    if (_disposed || _handle == nullptr) return;
    _midiPump(_handle);
  }

  @override
  void sendMidiCC(int channel, int controller, int value) {
    if (_disposed || _handle == nullptr) return;
    _midiSendCc(_handle, channel.clamp(0, 15), controller.clamp(0, 127),
        value.clamp(0, 127));
  }

  @override
  void sendMidiPitchBend(int channel, int value) {
    if (_disposed || _handle == nullptr) return;
    _midiSendBend(_handle, channel.clamp(0, 15), value.clamp(0, 16383));
  }

  @override
  void sendMidiProgram(int channel, int program) {
    if (_disposed || _handle == nullptr) return;
    _midiSendProgram(_handle, channel.clamp(0, 15), program.clamp(0, 127));
  }

  @override
  List<double> samplePeaks(int id, {int points = 160}) {
    if (_disposed || _handle == nullptr || id <= 0) return const [];
    final n = points.clamp(8, 512);
    final buf = calloc<Float>(n * 2);
    try {
      final got = _samplePeaks(_handle, id, n, buf);
      if (got <= 0) return const [];
      return [for (var i = 0; i < got * 2; i++) buf[i].toDouble()];
    } finally {
      calloc.free(buf);
    }
  }

  @override
  int sampleFrames(int id) {
    if (_disposed || _handle == nullptr || id <= 0) return 0;
    final v = _sampleFrames(_handle, id);
    return v > 0 ? v : 0;
  }

  @override
  int transformSample(int id, int op) {
    if (_disposed || _handle == nullptr) return -1;
    return _sampleTransform(_handle, id, op);
  }

  @override
  int chopSampleLive(int id, int group, int startPad, double fraction) {
    if (_disposed || _handle == nullptr) return -1;
    return _chopSampleLive(_handle, id, group.clamp(0, 3),
        startPad.clamp(0, 11), fraction.clamp(0.02, 0.98));
  }

  @override
  int chopUserSampleBeat(String path, int group, int startPad, int slices,
      int baseId, double bpm) {
    if (_disposed || _handle == nullptr) return -1;
    final ptr = path.toNativeUtf8();
    try {
      return _chopBeat(_handle, ptr, group.clamp(0, 3), startPad.clamp(0, 11),
          slices.clamp(1, 12), baseId, bpm);
    } finally {
      calloc.free(ptr);
    }
  }

  @override
  int saveUserBank(String directory) {
    if (_disposed || _handle == nullptr) return 0;
    final ptr = directory.toNativeUtf8();
    try {
      return _saveUserBank(_handle, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  @override
  int loadUserBank(String directory) {
    if (_disposed || _handle == nullptr) return 0;
    final ptr = directory.toNativeUtf8();
    try {
      return _loadUserBank(_handle, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  @override
  void setMidiClockMode(int mode) {
    if (_disposed || _handle == nullptr) return;
    _setMidiClockMode(_handle, mode.clamp(0, 2));
  }

  @override
  void sendMidiClock() {
    if (_disposed || _handle == nullptr) return;
    _sendMidiClock(_handle);
  }

  @override
  void sendMidiTransport(int kind) {
    if (_disposed || _handle == nullptr) return;
    _sendMidiTransport(_handle, kind.clamp(0, 2));
  }

  @override
  Future<MidiStatus> midiStatus() async {
    if (_disposed || _handle == nullptr) return const MidiStatus.empty();
    final ptr = _midiStatusJson(_handle);
    if (ptr == nullptr) return const MidiStatus.empty();
    try {
      final raw = ptr.toDartString();
      final map = jsonDecode(raw) as Map<String, dynamic>;
      List<String> list(dynamic value) => (value as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList();
      return MidiStatus(
        inputs: list(map['inputs']),
        outputs: list(map['outputs']),
        connectedInput: map['connected_input'] as String?,
        connectedOutput: map['connected_output'] as String?,
      );
    } finally {
      _freeStringForMidi(ptr);
    }
  }

  // JSON is returned as char*; freeString accepts Pointer<Utf8> in the binding.
  void _freeStringForMidi(Pointer<Utf8> ptr) => _freeString(ptr);

  void _check(int code, String action) {
    if (code < 0) {
      throw SamplerBackendException('$action: ${_takeLastError()}');
    }
  }

  @override
  Future<void> connectMidiInput(int index) async {
    _check(
        _midiConnectInput(_handle, index), 'Не удалось подключить MIDI-вход');
  }

  @override
  Future<void> connectMidiOutput(int index) async {
    _check(
        _midiConnectOutput(_handle, index), 'Не удалось подключить MIDI-выход');
  }

  @override
  Future<void> disconnectMidiInput() async {
    _midiDisconnectInput(_handle);
  }

  @override
  Future<void> disconnectMidiOutput() async {
    _midiDisconnectOutput(_handle);
  }

  @override
  Future<void> disconnectAllMidi() async {
    _midiDisconnectAll(_handle);
  }

  @override
  void setMidiChannel(int? channelZeroBased) {
    if (_disposed || _handle == nullptr) return;
    _midiSetChannelFilter(_handle, channelZeroBased ?? -1);
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (_handle != nullptr) {
      _midiDisconnectAll(_handle);
      _stopAudio(_handle);
      _destroy(_handle);
      _handle = nullptr;
    }
    if (_telemetryBuf != nullptr) {
      calloc.free(_telemetryBuf);
      _telemetryBuf = nullptr;
    }
  }
}
