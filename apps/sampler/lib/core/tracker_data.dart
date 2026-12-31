import 'sampler_backend.dart';

/// Phase 0 tracker step grid. Steps are 16th notes on a 1-bar pattern at
/// 96 PPQN, matching the Rust engine's demo patterns. Patterns can be 1..99
/// bars long, like the original (hold codex + plus/minus).
const int trackerStepTicks = 24;
const int trackerStepsPerBar = 16;
const int trackerStepCount = trackerStepsPerBar;
const int trackerBarTicks = trackerStepTicks * trackerStepsPerBar;
const int trackerLengthTicks = trackerBarTicks;
const int trackerMaxBars = 99;

int patternTicksForBars(int bars) =>
    bars.clamp(1, trackerMaxBars) * trackerBarTicks;

class TrackerStep {
  const TrackerStep(this.step, this.velocity);

  final int step;
  final int velocity;
}

class TrackerRow {
  const TrackerRow({
    required this.pad,
    required this.label,
    required this.name,
    required this.steps,
  });

  final int pad;
  final String label;
  final String name;
  final List<TrackerStep> steps;

  bool get hasEvents => steps.isNotEmpty;
}

const trackerPadLabels = [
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

/// Group A: demo drums. Group B: demo low/bass. Groups C/D: empty at start.
/// Each result is a 12-row list of `step -> velocity` maps that the Studio can
/// edit with mouse/touch and send back to the engine.
List<Map<int, int>> defaultTrackerSteps(int group) {
  final rows = List.generate(12, (_) => <int, int>{});
  if (group == 0) {
    rows[0].addAll({0: 120, 4: 120, 8: 120, 12: 120});
    rows[4].addAll({4: 112, 12: 112});
    rows[9].addAll({2: 84, 6: 84, 10: 84, 14: 84});
    rows[8].addAll({7: 72, 15: 72});
  } else if (group == 1) {
    rows[0].addAll({0: 104, 6: 104, 8: 104, 14: 104});
    rows[6].addAll({4: 96, 12: 96});
  }
  return rows;
}

List<TrackerRow> trackerRowsFor(
  int group,
  List<String> names,
  List<Map<int, int>> steps,
) {
  final rows = <TrackerRow>[];
  for (var pad = 0; pad < 12; pad++) {
    final rowSteps = <TrackerStep>[];
    final entries = steps[pad].entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    for (final e in entries) {
      rowSteps.add(TrackerStep(e.key, e.value));
    }
    rows.add(TrackerRow(
      pad: pad,
      label: trackerPadLabels[pad],
      name: names[pad],
      steps: rowSteps,
    ));
  }
  return rows;
}

/// Converts the editable grid back to engine events (tick in 96 PPQN).
/// Optional `durations` maps pad -> step -> duration ticks (default one step).
List<PatternEvent> patternEventsFromSteps(
  List<Map<int, int>> steps, [
  List<Map<int, int>>? durations,
]) {
  final events = <PatternEvent>[];
  for (var pad = 0; pad < 12; pad++) {
    for (final entry in steps[pad].entries) {
      final dur = durations != null && pad < durations.length
          ? durations[pad][entry.key] ?? trackerStepTicks
          : trackerStepTicks;
      events.add(PatternEvent(
        tick: entry.key * trackerStepTicks,
        durationTicks:
            dur.clamp(trackerStepTicks, trackerBarTicks * trackerMaxBars),
        pad: pad,
        velocity: entry.value,
      ));
    }
  }
  events.sort((a, b) => a.tick.compareTo(b.tick));
  return events;
}
