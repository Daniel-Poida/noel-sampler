import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noel_sampler/core/pattern_store.dart';
import 'package:noel_sampler/core/sampler_backend.dart';

void main() {
  test('projects, scenes, patterns and persistence round-trip', () {
    final dir = Directory.systemTemp.createTempSync('noel_store_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final backend = FakeSamplerBackend();
    final store = PatternStore(backend, storageDir: dir.path);

    expect(PatternStore.projectCount, 9);
    expect(store.projectIndex, 0);
    expect(store.projectName, 'Initium');
    expect(store.sceneCount, 1);
    expect(store.patternNumber(0), 1);

    // Factory slots 2..5 are filled; slots 6..9 are empty.
    store.switchProject(1);
    expect(store.projectName, 'First Snow');
    expect(store.projectBpm, 108.0);
    expect(store.sceneCount, 2);
    expect(store.sceneIndex, 0);
    expect(backend.readTelemetry().tempoCentiBpm, 10800);
    final originalScene0 =
        store.steps(0).map((r) => Map<int, int>.from(r)).toList();
    expect(originalScene0.any((r) => r.isNotEmpty), isTrue);

    // Edit scene 1, commit a new scene, change it: the previous scene stays.
    store.toggleStep(0, 0, 380, velocity: 100);
    final committedScene = store.commit();
    expect(committedScene, 2);
    expect(store.sceneCount, 3);
    expect(store.sceneIndex, 2);
    store.toggleStep(0, 0, 381, velocity: 90);
    store.switchScene(0);
    expect(store.steps(0)[0][380], 100);
    expect(store.steps(0)[0].containsKey(381), isFalse);
    store.switchScene(2);
    expect(store.steps(0)[0][380], 100);
    expect(store.steps(0)[0][381], 90);

    // 99 pattern slots per group: switch to empty pattern 5, edit, switch back.
    final beforePattern5 =
        store.steps(1).map((r) => Map<int, int>.from(r)).toList();
    expect(store.patternNumber(1), 3);
    store.selectPattern(1, 4);
    expect(store.patternNumber(1), 5);
    expect(store.steps(1).every((r) => r.isEmpty), isTrue);
    store.toggleStep(1, 3, 16, velocity: 77);
    store.selectPattern(1, 2);
    expect(store.patternNumber(1), 3);
    expect(store.steps(1).toString(), beforePattern5.toString());
    store.selectPattern(1, 4);
    expect(store.steps(1)[3][16], 77);

    // Slots 6..9 are empty.
    store.switchProject(5);
    expect(store.projectName, 'Empty 6');
    expect(store.steps(0).every((r) => r.isEmpty), isTrue);

    // Persist and reload in a fresh store.
    store.switchProject(1);
    final reloaded = PatternStore(FakeSamplerBackend(), storageDir: dir.path);
    expect(reloaded.projectIndex, 1);
    expect(reloaded.projectName, 'First Snow');
    expect(reloaded.sceneCount, 3);
    expect(reloaded.sceneIndex, 2);
    expect(reloaded.patternNumber(1), 5);
    expect(reloaded.steps(0)[0][380], 100);
    expect(reloaded.steps(0)[0][381], 90);
    expect(reloaded.steps(1)[3][16], 77);

    // Nine original demo songs are temporary and restore the user project.
    expect(store.demoCount, 9);
    expect(store.demoNameAt(2), 'Mistletoe Market');
    store.enterDemo(2);
    expect(store.inDemo, isTrue);
    expect(store.projectName, 'Mistletoe Market');
    expect(store.sceneCount, 1);
    expect(store.steps(0).any((r) => r.isNotEmpty), isTrue);
    expect(store.steps(2).any((r) => r.isNotEmpty), isTrue);
    store.toggleStep(3, 11, 62, velocity: 63);
    store.exitDemo();
    expect(store.inDemo, isFalse);
    expect(store.projectName, 'First Snow');
    expect(store.steps(3)[11].containsKey(62), isFalse);
  });
}
