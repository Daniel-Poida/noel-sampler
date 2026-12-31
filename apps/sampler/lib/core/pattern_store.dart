import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'sampler_backend.dart';
import 'tracker_data.dart';

/// Shared editable pattern state (4 groups, 1..99 bars each). Used by both
/// the Studio tracker and the hardware panel (record / erase / pattern length).
class PatternStore extends ChangeNotifier {
  PatternStore(this.backend) {
    for (var g = 0; g < 4; g++) {
      _steps.add(defaultTrackerSteps(g));
      _durations.add(List.generate(12, (_) => <int, int>{}));
    }
  }

  final SamplerBackend backend;
  final List<List<Map<int, int>>> _steps = [];
  final List<List<Map<int, int>>> _durations = [];
  final List<int> _bars = [1, 1, 1, 1];

  List<List<Map<int, int>>>? _committedSteps;
  List<List<Map<int, int>>>? _committedDurations;
  List<int>? _committedBars;

  List<Map<int, int>> steps(int group) => _steps[group.clamp(0, 3)];
  int durationFor(int group, int pad, int step) =>
      _durations[group.clamp(0, 3)][pad.clamp(0, 11)][step] ?? trackerStepTicks;
  int bars(int group) => _bars[group.clamp(0, 3)];
  int stepCount(int group) => _bars[group.clamp(0, 3)] * trackerStepsPerBar;

  bool get canUndo => _committedSteps != null;

  void _push(int group) {
    backend.setPattern(
      group,
      patternEventsFromSteps(_steps[group], _durations[group]),
      lenTicks: patternTicksForBars(_bars[group]),
    );
  }

  void pushAll() {
    for (var g = 0; g < 4; g++) {
      _push(g);
    }
  }

  /// Toggles a step cell; returns true when a note was added.
  bool toggleStep(int group, int pad, int step, {int velocity = 112}) {
    final row = _steps[group][pad];
    final added = !row.containsKey(step);
    if (added) {
      row[step] = velocity;
      _durations[group][pad][step] = trackerStepTicks;
    } else {
      row.remove(step);
      _durations[group][pad].remove(step);
    }
    _push(group);
    notifyListeners();
    return added;
  }

  /// Adds (or overwrites) a note; returns true when the cell was empty before.
  bool addNote(int group, int pad, int step,
      {int velocity = 112, int durationTicks = trackerStepTicks}) {
    final row = _steps[group][pad];
    final added = !row.containsKey(step);
    row[step] = velocity;
    _durations[group][pad][step] = durationTicks;
    _push(group);
    notifyListeners();
    return added;
  }

  void setBars(int group, int count) {
    final next = count.clamp(1, trackerMaxBars);
    if (_bars[group] == next) return;
    final maxStep = next * trackerStepsPerBar;
    _bars[group] = next;
    for (final row in _steps[group]) {
      row.removeWhere((step, _) => step >= maxStep);
    }
    for (final row in _durations[group]) {
      row.removeWhere((step, _) => step >= maxStep);
    }
    _push(group);
    notifyListeners();
  }

  void clearPad(int group, int pad) {
    final row = _steps[group][pad];
    if (row.isEmpty) return;
    row.clear();
    _durations[group][pad].clear();
    _push(group);
    notifyListeners();
  }

  /// Snaps all notes of one pad to a step grid (Quantum Correctus).
  void quantizePad(int group, int pad, {int gridSteps = 1}) {
    if (gridSteps <= 1) return;
    final row = _steps[group][pad];
    if (row.isEmpty) return;
    final maxStep = stepCount(group) - 1;
    final next = <int, int>{};
    for (final entry in row.entries) {
      final snapped =
          ((entry.key / gridSteps).round() * gridSteps).clamp(0, maxStep);
      final prev = next[snapped];
      next[snapped] = prev == null
          ? entry.value
          : (prev >= entry.value ? prev : entry.value);
    }
    row
      ..clear()
      ..addAll(next);
    for (final step in row.keys) {
      _durations[group][pad].putIfAbsent(step, () => trackerStepTicks);
    }
    _durations[group][pad].removeWhere((step, _) => !row.containsKey(step));
    _push(group);
    notifyListeners();
  }

  /// Generates a new musical random pattern (notes across the 12 tracks)
  /// for one group. Used by the dice button in the Scenes header.
  void randomizeGroup(int group) {
    final g = group.clamp(0, 3);
    final rng =
        math.Random(DateTime.now().microsecondsSinceEpoch ^ (g * 7919 + 17));
    for (var p = 0; p < 12; p++) {
      _steps[g][p].clear();
      _durations[g][p].clear();
    }

    void put(int pad, int step, int velocity) {
      if (pad < 0 || pad >= 12) return;
      final bar = step ~/ trackerStepsPerBar;
      if (bar < 0 || bar >= _bars[g]) return;
      final clamped = step.clamp(0, stepCount(g) - 1);
      _steps[g][pad][clamped] = velocity.clamp(1, 127);
      _durations[g][pad].putIfAbsent(clamped, () => trackerStepTicks);
    }

    const barLen = trackerStepsPerBar;
    for (var bar = 0; bar < _bars[g]; bar++) {
      final base = bar * barLen;
      final lastBar = bar == _bars[g] - 1;
      if (g == 0) {
        // Drums: kick + backbeat snare + 8th hats, with a small fill.
        const kickTemplates = [
          [0, 8, 10],
          [0, 6, 8, 14],
          [0, 3, 8, 11],
          [0, 8, 11, 14],
          [0, 7, 8, 10],
          [0, 4, 8, 12],
        ];
        final kick = kickTemplates[rng.nextInt(kickTemplates.length)];
        for (final st in kick) {
          put(0, base + st, 114 + rng.nextInt(10));
        }
        put(4, base + 4, 108 + rng.nextInt(8));
        put(4, base + 12, 110 + rng.nextInt(8));
        if (lastBar && rng.nextDouble() < 0.55) {
          put(5, base + 14, 84);
          put(5, base + 15, 96);
        } else if (rng.nextDouble() < 0.5) {
          put(5, base + 11, 70 + rng.nextInt(10));
        }
        final useOpenHat = rng.nextBool();
        final hatPad = rng.nextBool() ? 9 : 10;
        for (var st = 0; st < barLen; st += 2) {
          if (useOpenHat && (st == 6 || st == 14) && rng.nextDouble() < 0.7) {
            put(8, base + st, 82 + rng.nextInt(8));
          } else {
            put(hatPad, base + st, (st % 4 == 0 ? 96 : 82) + rng.nextInt(8));
          }
        }
        if (rng.nextDouble() < 0.5) {
          put(rng.nextBool() ? 10 : 11, base + (rng.nextBool() ? 6 : 14), 74);
        }
      } else if (g == 1) {
        // Low / stabs: bass line pattern + punctuating chord stabs.
        const bassTemplates = [
          [0, 4, 8, 12],
          [0, 3, 6, 8, 11, 14],
          [0, 6, 8, 10],
          [0, 2, 8, 10, 14],
          [0, 7, 8, 15],
        ];
        final bass = bassTemplates[rng.nextInt(bassTemplates.length)];
        for (var i = 0; i < bass.length; i++) {
          put(i == 1 && rng.nextBool() ? 1 : 0, base + bass[i],
              98 + rng.nextInt(14));
        }
        const stabTemplates = [
          [2, 10],
          [6, 14],
          [4, 12],
          [3, 11],
          [7, 15],
        ];
        final stabs = stabTemplates[rng.nextInt(stabTemplates.length)];
        final stabPad = 4 + rng.nextInt(6);
        for (final st in stabs) {
          put(stabPad, base + st, 84 + rng.nextInt(14));
        }
      } else if (g == 2) {
        // Instruments: short two-pad melodic motif repeated with variation.
        final padA = rng.nextInt(12);
        var padB = (padA + 1 + rng.nextInt(11)) % 12;
        if (padB == padA) padB = (padA + 1) % 12;
        const rhythmTemplates = [
          [0, 4, 8, 12],
          [0, 3, 6, 10, 12],
          [0, 2, 4, 8, 10],
          [0, 6, 8, 14],
          [0, 4, 6, 12, 14],
        ];
        final rhythm = rhythmTemplates[rng.nextInt(rhythmTemplates.length)];
        for (var i = 0; i < rhythm.length; i++) {
          final pad = i.isEven ? padA : padB;
          put(pad, base + rhythm[i], (i == 0 ? 100 : 86) + rng.nextInt(12));
        }
        if (lastBar && rng.nextDouble() < 0.5) {
          put(padA, base + 15, 78 + rng.nextInt(10));
        }
      } else {
        // KITS / Foley: short kit loop root + a couple of foley accents.
        final kitPad = rng.nextInt(5);
        const kitTemplates = [
          [0, 8],
          [0, 4, 8, 12],
          [0, 6, 8, 14],
        ];
        final kitSteps = kitTemplates[rng.nextInt(kitTemplates.length)];
        for (final st in kitSteps) {
          put(kitPad, base + st, 98 + rng.nextInt(12));
        }
        const foleyTemplates = [
          [2, 10],
          [4, 12],
          [3, 11],
          [6, 13],
          [7, 15],
        ];
        final foley = foleyTemplates[rng.nextInt(foleyTemplates.length)];
        final foleyPad = 5 + rng.nextInt(7);
        for (final st in foley) {
          put(foleyPad, base + st, 80 + rng.nextInt(18));
        }
      }
    }
    _push(g);
    notifyListeners();
  }

  /// Doubles pattern length and repeats existing notes (altero + plus while
  /// record-armed, as on hardware). Caps at 99 bars.
  void duplicateLength(int group) {
    final oldBars = _bars[group];
    final newBars = (oldBars * 2).clamp(1, trackerMaxBars);
    if (newBars == oldBars) return;
    final oldSteps = oldBars * trackerStepsPerBar;
    final newSteps = newBars * trackerStepsPerBar;
    for (final row in _steps[group]) {
      final old = Map<int, int>.from(row);
      for (final entry in old.entries) {
        final copy = entry.key + oldSteps;
        if (copy < newSteps && !row.containsKey(copy)) {
          row[copy] = entry.value;
        }
      }
    }
    for (var p = 0; p < 12; p++) {
      final oldDur = Map<int, int>.from(_durations[group][p]);
      for (final entry in oldDur.entries) {
        final copy = entry.key + oldSteps;
        if (copy < newSteps) {
          _durations[group][p].putIfAbsent(copy, () => entry.value);
        }
      }
    }
    _bars[group] = newBars;
    _push(group);
    notifyListeners();
  }

  void clearGroup(int group) {
    var changed = false;
    for (final row in _steps[group]) {
      if (row.isNotEmpty) {
        row.clear();
        changed = true;
      }
    }
    for (final row in _durations[group]) {
      row.clear();
    }
    if (!changed) return;
    _push(group);
    notifyListeners();
  }

  /// Replaces all groups with the bundled Phase 0 demo patterns (1 bar each).
  void loadDefaultAll() {
    for (var g = 0; g < 4; g++) {
      _steps[g]
        ..clear()
        ..addAll(defaultTrackerSteps(g));
      for (var p = 0; p < 12; p++) {
        _durations[g][p].clear();
        for (final step in _steps[g][p].keys) {
          _durations[g][p][step] = trackerStepTicks;
        }
      }
      _bars[g] = 1;
    }
    pushAll();
    notifyListeners();
  }

  /// Saves a snapshot for committo / undo.
  void commit() {
    _committedSteps = [
      for (final rows in _steps)
        [for (final row in rows) Map<int, int>.from(row)]
    ];
    _committedDurations = [
      for (final rows in _durations)
        [for (final row in rows) Map<int, int>.from(row)]
    ];
    _committedBars = List<int>.from(_bars);
    notifyListeners();
  }

  void undo() {
    final savedSteps = _committedSteps;
    final savedBars = _committedBars;
    if (savedSteps == null || savedBars == null) return;
    final savedDur = _committedDurations;
    for (var g = 0; g < 4; g++) {
      for (var p = 0; p < 12; p++) {
        _steps[g][p]
          ..clear()
          ..addAll(savedSteps[g][p]);
        _durations[g][p].clear();
        if (savedDur != null) {
          _durations[g][p].addAll(savedDur[g][p]);
        }
      }
      _bars[g] = savedBars[g];
    }
    pushAll();
    notifyListeners();
  }

  /// Deep copy used by demo mode to restore the user's current patterns.
  ({List<List<Map<int, int>>> steps, List<int> bars}) snapshot() {
    return (
      steps: [
        for (final rows in _steps)
          [for (final row in rows) Map<int, int>.from(row)]
      ],
      bars: List<int>.from(_bars),
    );
  }

  void nudgePad(int group, int pad, int deltaSteps) {
    final g = group.clamp(0, 3);
    final p = pad.clamp(0, 11);
    if (deltaSteps == 0) return;
    final maxStep = stepCount(g) - 1;
    final row = _steps[g][p];
    if (row.isEmpty) return;
    final next = <int, int>{};
    final nextDur = <int, int>{};
    for (final entry in row.entries) {
      final s = (entry.key + deltaSteps).clamp(0, maxStep);
      final prev = next[s];
      next[s] = prev == null ? entry.value : math.max(prev, entry.value);
      final dur = _durations[g][p][entry.key] ?? trackerStepTicks;
      nextDur[s] = dur;
    }
    row
      ..clear()
      ..addAll(next);
    _durations[g][p]
      ..clear()
      ..addAll(nextDur);
    _push(g);
    notifyListeners();
  }

  void setVelocity(int group, int pad, int step, int velocity) {
    final g = group.clamp(0, 3);
    final p = pad.clamp(0, 11);
    final row = _steps[g][p];
    if (!row.containsKey(step)) return;
    row[step] = velocity.clamp(1, 127);
    _push(g);
    notifyListeners();
  }

  void setDuration(int group, int pad, int step, int durationTicks) {
    final g = group.clamp(0, 3);
    final p = pad.clamp(0, 11);
    if (!_steps[g][p].containsKey(step)) return;
    _durations[g][p][step] = durationTicks.clamp(1, trackerBarTicks * _bars[g]);
    _push(g);
    notifyListeners();
  }

  void restore(({List<List<Map<int, int>>> steps, List<int> bars}) snap) {
    for (var g = 0; g < 4; g++) {
      for (var p = 0; p < 12; p++) {
        _steps[g][p]
          ..clear()
          ..addAll(snap.steps[g][p]);
      }
      _bars[g] = snap.bars[g];
    }
    pushAll();
    notifyListeners();
  }
}
