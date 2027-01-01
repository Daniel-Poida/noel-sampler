import 'dart:ffi' show sizeOf;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noel_sampler/core/native_backend.dart';

/// Offline FFI smoke test. It intentionally passes `enableAudio: false` so it
/// never opens an audio device or launches the application.
void main() {
  test('C telemetry struct matches the Rust layout', () {
    expect(sizeOf<SamplerTelemetryC>(), 88);
  });

  test(
      'native backend loads the factory pack and answers control calls offline',
      () async {
    final packDir = Directory('../../content/factory_pack').absolute.path;
    if (!File('$packDir/manifest.json').existsSync()) {
      markTestSkipped('factory pack not built at $packDir');
      return;
    }
    final backend = NativeSamplerBackend();
    try {
      final result = await backend.start(packDir, enableAudio: false);
      expect(result.error, isNull);
      expect(result.sampleCount, 225);
      expect(result.audioRunning, isFalse);

      final t0 = backend.readTelemetry();
      expect(t0.sampleCount, 225);
      expect(t0.audioRunning, isFalse);

      backend.setActiveGroup(2);
      backend.setTempo(128.5);
      backend.padDown(2, 3, velocity: 100);
      backend.padUp(2, 3);
      backend.punchDown(2, 0.8);
      backend.punchMove(2, 0.5);
      backend.punchUp(2);
      backend.punchAllUp();
      backend.setGroupSend(0, 0.5);
      backend.setMasterFx(1, 0.5, 0.5);
      backend.setMasterCompressor(0.5, 0.5);
      backend.setClavesScale(1);
      backend.setSoloMask(5);
      backend.setMetronome(2, 0.5);
      backend.setRecording(true);
      backend.setTimeSignature(3, 4);
      backend.setNectoLoop(true);
      backend.setFader(0, 3, 0.5);
      backend.clearFaderAutomation(0);
      backend.setPadStretch(0, 0, 1, 1.2);
      backend.setMidiClockMode(2);
      backend.setMidiClockMode(0);
      backend.pumpMidiOut();
      final peaks = backend.samplePeaks(1, points: 16);
      expect(peaks.length, 32);
      expect(backend.sampleFrames(1), greaterThan(0));
      expect(backend.transformSample(1, 0), -1);
      expect(backend.chopSampleLive(1, 0, 0, 0.5), -1);
      // Without an audio callback the queued commands are not consumed, but
      // control calls must not crash and telemetry must reflect shared state.
      final t1 = backend.readTelemetry();
      expect(t1.tempoCentiBpm, 12850);

      final midi = await backend.midiStatus();
      expect(midi.inputs, isA<List<String>>());
      expect(midi.outputs, isA<List<String>>());
    } finally {
      backend.dispose();
    }
  });
}
