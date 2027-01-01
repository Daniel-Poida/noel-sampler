import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'content_projects.dart';
import 'sampler_backend.dart';
import 'tracker_data.dart';

/// Editable project bank: 9 projects, up to 99 scenes and 99 patterns per
/// group, with copy-on-write scene commit, per-project BPM/time signature,
/// persistence to [storageDir]/projects.json and temporary demo songs that
/// never overwrite user projects.
class PatternStore extends ChangeNotifier {
  PatternStore(this.backend, {this.storageDir}) {
    for (var g = 0; g < 4; g++) {
      _steps.add(List.generate(12, (_) => <int, int>{}));
      _durations.add(List.generate(12, (_) => <int, int>{}));
    }
    final factory = buildFactoryProjects();
    // Slot 1 keeps the bundled Phase 0 starter groove; slots 2..5 are four
    // additional original factory projects (slots 6..9 stay empty).
    _projects.add(_defaultProject());
    for (var i = 1; i < 9; i++) {
      if (i <= 4 && i - 1 < factory.length) {
        _projects.add(_projectFromContent(factory[i - 1]));
      } else {
        _projects.add(_blankProject('Empty ${i + 1}'));
      }
    }
    _demoContent = buildDemoSongs();
    _demoProject = null;
    if (!_loadPersisted()) {
      _activeProject = 0;
      _loadWorking();
    }
    _committedSteps = null;
    _committedDurations = null;
    _committedBars = null;
  }

  final SamplerBackend backend;
  final String? storageDir;

  final List<List<Map<int, int>>> _steps = [];
  final List<List<Map<int, int>>> _durations = [];
  final List<int> _bars = [1, 1, 1, 1];

  final List<_ProjectData> _projects = [];
  late final List<ContentProject> _demoContent;
  _ProjectData? _demoProject;
  int _activeProject = 0;
  int _demoIndex = 0;
  bool _inDemo = false;

  List<List<Map<int, int>>>? _committedSteps;
  List<List<Map<int, int>>>? _committedDurations;
  List<int>? _committedBars;

  // ---------------------------------------------------------------------
  // Project / scene / pattern accessors
  // ---------------------------------------------------------------------

  static const int projectCount = 9;
  static const int maxScenes = 99;
  static const int maxPatterns = 99;

  _ProjectData get _currentProject =>
      _inDemo ? _demoProject! : _projects[_activeProject];

  bool get inDemo => _inDemo;
  int get projectIndex => _activeProject;
  String get projectName => _currentProject.name;
  String projectNameAt(int index) =>
      index >= 0 && index < _projects.length ? _projects[index].name : '';
  double get projectBpm => _currentProject.bpm;
  int get timeSigNum => _currentProject.timeSigNum;
  int get timeSigDen => _currentProject.timeSigDen;

  int get sceneIndex => _currentProject.sceneIndex;
  int get sceneCount => _currentProject.scenes.length;

  int get demoCount => _demoContent.length;
  int get demoIndex => _demoIndex;
  String get demoName => _inDemo ? _currentProject.name : '';
  String demoNameAt(int index) =>
      index >= 0 && index < _demoContent.length ? _demoContent[index].name : '';

  int patternNumber(int group) {
    final g = group.clamp(0, 3);
    final refs = _currentProject.scenes[_currentProject.sceneIndex].refs;
    return refs[g].clamp(0, maxPatterns - 1) + 1;
  }

  List<Map<int, int>> steps(int group) => _steps[group.clamp(0, 3)];
  int durationFor(int group, int pad, int step) =>
      _durations[group.clamp(0, 3)][pad.clamp(0, 11)][step] ?? trackerStepTicks;
  int bars(int group) => _bars[group.clamp(0, 3)];
  int stepCount(int group) => _bars[group.clamp(0, 3)] * trackerStepsPerBar;

  bool get canUndo => _committedSteps != null;

  // ---------------------------------------------------------------------
  // Persistence
  // ---------------------------------------------------------------------

  File? get _file {
    final dir = storageDir;
    if (dir == null || dir.isEmpty) return null;
    return File('$dir/projects.json');
  }

  bool _loadPersisted() {
    final file = _file;
    if (file == null || !file.existsSync()) return false;
    try {
      final raw = jsonDecode(file.readAsStringSync());
      if (raw is! Map) return false;
      final list = raw['projects'];
      if (list is! List) return false;
      for (var i = 0; i < 9; i++) {
        if (i < list.length && list[i] is Map) {
          _projects[i] = _projectFromJson(list[i] as Map);
        }
      }
      _activeProject = (raw['activeProject'] as num?)?.toInt().clamp(0, 8) ?? 0;
      final p = _projects[_activeProject];
      p.sceneIndex = p.sceneIndex.clamp(0, p.scenes.length - 1);
      _loadWorking();
      return true;
    } catch (_) {
      return false;
    }
  }

  void _persist() {
    if (_inDemo) return;
    final file = _file;
    if (file == null) return;
    try {
      _flushWorking();
      file.parent.createSync(recursive: true);
      final data = <String, dynamic>{
        'version': 2,
        'activeProject': _activeProject,
        'projects': [for (final p in _projects) _projectToJson(p)],
      };
      file.writeAsStringSync(jsonEncode(data), flush: true);
    } catch (_) {
      // Persistence is best-effort; playback must keep working if disk fails.
    }
  }

  Map<String, dynamic> _patternToJson(_PatternData p) => {
        'bars': p.bars,
        'steps': [
          for (final row in p.steps)
            [
              for (final e in row.entries) [e.key, e.value]
            ]
        ],
        'durations': [
          for (final row in p.durations)
            [
              for (final e in row.entries) [e.key, e.value]
            ]
        ],
      };

  _PatternData _patternFromJson(Map raw) {
    final steps = _emptySteps();
    final durations = _emptyDurations();
    final bars = ((raw['bars'] as num?)?.toInt() ?? 1).clamp(1, trackerMaxBars);
    _readRows(raw['steps'], steps);
    _readRows(raw['durations'], durations);
    return _PatternData(steps: steps, durations: durations, bars: bars);
  }

  void _readRows(dynamic raw, List<Map<int, int>> target) {
    if (raw is! List) return;
    for (var p = 0; p < 12 && p < raw.length; p++) {
      final row = raw[p];
      if (row is! List) continue;
      for (final item in row) {
        if (item is List && item.length >= 2) {
          final k = (item[0] as num).toInt();
          final v = (item[1] as num).toInt();
          target[p][k] = v;
        }
      }
    }
  }

  Map<String, dynamic> _projectToJson(_ProjectData p) => {
        'name': p.name,
        'bpm': p.bpm,
        'timeSigNum': p.timeSigNum,
        'timeSigDen': p.timeSigDen,
        'sceneIndex': p.sceneIndex,
        'scenes': [
          for (final s in p.scenes) {'refs': List<int>.from(s.refs)}
        ],
        'patterns': [
          for (var g = 0; g < 4; g++)
            [
              for (final pat in p.patterns[g])
                pat == null ? null : _patternToJson(pat)
            ]
        ],
      };

  _ProjectData _projectFromJson(Map raw) {
    final name = raw['name'] is String ? raw['name'] as String : 'Project';
    final bpm = ((raw['bpm'] as num?)?.toDouble() ?? 120.0).clamp(40.0, 399.0);
    final tsNum = ((raw['timeSigNum'] as num?)?.toInt() ?? 4).clamp(1, 12);
    final den = ((raw['timeSigDen'] as num?)?.toInt() ?? 4);
    final project = _blankProject(name);
    project.bpm = bpm;
    project.timeSigNum = tsNum;
    project.timeSigDen = [2, 4, 8, 16].contains(den) ? den : 4;
    final scenesRaw = raw['scenes'];
    if (scenesRaw is List && scenesRaw.isNotEmpty) {
      project.scenes.clear();
      for (final s in scenesRaw.take(maxScenes)) {
        final refs = List<int>.filled(4, 0);
        if (s is Map && s['refs'] is List) {
          final list = s['refs'] as List;
          for (var g = 0; g < 4 && g < list.length; g++) {
            refs[g] = ((list[g] as num).toInt()).clamp(0, maxPatterns - 1);
          }
        }
        project.scenes.add(_SceneData(refs));
      }
    }
    final patternsRaw = raw['patterns'];
    if (patternsRaw is List) {
      for (var g = 0; g < 4 && g < patternsRaw.length; g++) {
        final groupList = patternsRaw[g];
        if (groupList is! List) continue;
        for (var i = 0; i < maxPatterns && i < groupList.length; i++) {
          final item = groupList[i];
          if (item is Map) {
            project.patterns[g][i] = _patternFromJson(item);
          }
        }
      }
    }
    for (var g = 0; g < 4; g++) {
      final refs = project.scenes.first.refs;
      project.patterns[g][refs[g]] ??= _emptyPattern();
    }
    project.sceneIndex = ((raw['sceneIndex'] as num?)?.toInt() ?? 0)
        .clamp(0, project.scenes.length - 1);
    return project;
  }

  List<Map<int, int>> _emptySteps() => List.generate(12, (_) => <int, int>{});

  List<Map<int, int>> _emptyDurations() =>
      List.generate(12, (_) => <int, int>{});

  _PatternData _emptyPattern() =>
      _PatternData(steps: _emptySteps(), durations: _emptyDurations(), bars: 1);

  _ProjectData _blankProject(String name) {
    final project = _ProjectData(
      name: name,
      bpm: 120.0,
      timeSigNum: 4,
      timeSigDen: 4,
      sceneIndex: 0,
      scenes: [
        _SceneData([0, 0, 0, 0])
      ],
      patterns: [
        for (var g = 0; g < 4; g++)
          List<_PatternData?>.filled(maxPatterns, null)
      ],
    );
    for (var g = 0; g < 4; g++) {
      project.patterns[g][0] = _emptyPattern();
    }
    return project;
  }

  _ProjectData _defaultProject() {
    final project = _blankProject('Initium');
    project.bpm = 120.0;
    project.timeSigNum = 4;
    project.timeSigDen = 4;
    for (var g = 0; g < 4; g++) {
      final pat = _emptyPattern();
      final steps = defaultTrackerSteps(g);
      for (var p = 0; p < 12; p++) {
        for (final e in steps[p].entries) {
          pat.steps[p][e.key] = e.value;
          pat.durations[p][e.key] = trackerStepTicks;
        }
      }
      project.patterns[g][0] = pat;
    }
    project.scenes
      ..clear()
      ..add(_SceneData([0, 0, 0, 0]));
    project.sceneIndex = 0;
    return project;
  }

  _ProjectData _projectFromContent(ContentProject cp) {
    final project = _blankProject(cp.name);
    project.bpm = cp.bpm.clamp(40.0, 399.0);
    project.timeSigNum = cp.timeSigNum.clamp(1, 12);
    project.timeSigDen = cp.timeSigDen;
    project.scenes.clear();
    if (cp.scenes.isEmpty) {
      project.scenes.add(_SceneData([0, 0, 0, 0]));
    } else {
      for (final scene in cp.scenes.take(maxScenes)) {
        final refs = List<int>.filled(4, 0);
        for (var g = 0; g < 4 && g < scene.refs.length; g++) {
          refs[g] = scene.refs[g].clamp(0, maxPatterns - 1);
        }
        project.scenes.add(_SceneData(refs));
      }
    }
    for (var g = 0; g < 4; g++) {
      final list =
          cp.patterns.length > g ? cp.patterns[g] : const <ContentPattern>[];
      for (var i = 0; i < list.length && i < maxPatterns; i++) {
        final pat = list[i];
        final data = _PatternData(
          steps: _emptySteps(),
          durations: _emptyDurations(),
          bars: pat.bars.clamp(1, trackerMaxBars),
        );
        for (final note in pat.notes) {
          if (note.pad < 0 || note.pad >= 12) continue;
          final maxStep = data.bars * trackerStepsPerBar;
          final step = note.step.clamp(0, maxStep - 1);
          data.steps[note.pad][step] = note.velocity.clamp(1, 127);
          data.durations[note.pad][step] =
              (note.durationSteps * trackerStepTicks)
                  .clamp(1, trackerBarTicks * data.bars);
        }
        project.patterns[g][i] = data;
      }
    }
    for (var g = 0; g < 4; g++) {
      final refs = project.scenes.first.refs;
      project.patterns[g][refs[g]] ??= _emptyPattern();
    }
    project.sceneIndex = 0;
    return project;
  }

  // ---------------------------------------------------------------------
  // Working pattern <-> stored pattern sync
  // ---------------------------------------------------------------------

  void _copyToWorking(_PatternData src, int g) {
    for (var p = 0; p < 12; p++) {
      _steps[g][p]
        ..clear()
        ..addAll(src.steps[p]);
      _durations[g][p]
        ..clear()
        ..addAll(src.durations[p]);
    }
    _bars[g] = src.bars;
  }

  void _copyFromWorking(int g, _PatternData dst) {
    for (var p = 0; p < 12; p++) {
      dst.steps[p]
        ..clear()
        ..addAll(_steps[g][p]);
      dst.durations[p]
        ..clear()
        ..addAll(_durations[g][p]);
    }
    dst.bars = _bars[g];
  }

  _PatternData _ensurePattern(_ProjectData project, int group, int index) {
    final idx = index.clamp(0, maxPatterns - 1);
    return project.patterns[group][idx] ??= _emptyPattern();
  }

  void _flushWorking() {
    final project = _currentProject;
    final refs = project.scenes[project.sceneIndex].refs;
    for (var g = 0; g < 4; g++) {
      final dst = _ensurePattern(project, g, refs[g]);
      _copyFromWorking(g, dst);
    }
  }

  void _loadWorking() {
    final project = _currentProject;
    final scene =
        project.scenes[project.sceneIndex.clamp(0, project.scenes.length - 1)];
    for (var g = 0; g < 4; g++) {
      final src = _ensurePattern(project, g, scene.refs[g]);
      _copyToWorking(src, g);
    }
  }

  void _applyProjectToEngine() {
    final project = _currentProject;
    backend.setTempo(project.bpm);
    backend.setTimeSignature(project.timeSigNum, project.timeSigDen);
    pushAll();
  }

  // ---------------------------------------------------------------------
  // Project / scene switching
  // ---------------------------------------------------------------------

  void switchProject(int index) {
    final next = index.clamp(0, projectCount - 1);
    if (!_inDemo && next == _activeProject) return;
    if (!_inDemo) _flushWorking();
    _inDemo = false;
    _demoProject = null;
    _activeProject = next;
    _loadWorking();
    _applyProjectToEngine();
    _persist();
    notifyListeners();
  }

  void switchScene(int index) {
    final project = _currentProject;
    final next = index.clamp(0, project.scenes.length - 1);
    if (next == project.sceneIndex) return;
    _flushWorking();
    project.sceneIndex = next;
    _loadWorking();
    pushAll();
    _persist();
    notifyListeners();
  }

  /// committo: clones the current scene (and its four patterns) into a new
  /// scene and makes it current. Returns the new scene index.
  int commit() {
    final project = _currentProject;
    _flushWorking();
    _committedSteps = [
      for (final rows in _steps)
        [for (final row in rows) Map<int, int>.from(row)]
    ];
    _committedDurations = [
      for (final rows in _durations)
        [for (final row in rows) Map<int, int>.from(row)]
    ];
    _committedBars = List<int>.from(_bars);
    if (project.scenes.length >= maxScenes) {
      notifyListeners();
      return project.sceneIndex;
    }
    final currentRefs = project.scenes[project.sceneIndex].refs;
    final newRefs = <int>[];
    for (var g = 0; g < 4; g++) {
      var free = 0;
      while (free < maxPatterns && project.patterns[g][free] != null) {
        free++;
      }
      final target = free < maxPatterns ? free : currentRefs[g];
      if (target != currentRefs[g]) {
        final src = _ensurePattern(project, g, currentRefs[g]);
        final copy = _PatternData(
          steps: [for (final r in src.steps) Map<int, int>.from(r)],
          durations: [for (final r in src.durations) Map<int, int>.from(r)],
          bars: src.bars,
        );
        project.patterns[g][target] = copy;
      }
      newRefs.add(target);
    }
    project.scenes.add(_SceneData(newRefs));
    project.sceneIndex = project.scenes.length - 1;
    _loadWorking();
    pushAll();
    _persist();
    notifyListeners();
    return project.sceneIndex;
  }

  void selectPattern(int group, int index) {
    final g = group.clamp(0, 3);
    final project = _currentProject;
    final refs = project.scenes[project.sceneIndex].refs;
    final next = ((index % maxPatterns) + maxPatterns) % maxPatterns;
    if (refs[g] == next) return;
    _flushWorking();
    refs[g] = next;
    _ensurePattern(project, g, next);
    _loadWorking();
    pushAll();
    _persist();
    notifyListeners();
  }

  void nextPattern(int group, int delta) {
    selectPattern(group, patternNumber(group) - 1 + delta);
  }

  void clearScene() {
    for (var g = 0; g < 4; g++) {
      for (final row in _steps[g]) {
        row.clear();
      }
      for (final row in _durations[g]) {
        row.clear();
      }
      _bars[g] = 1;
    }
    pushAll();
    _persist();
    notifyListeners();
  }

  void clearProject() {
    final project = _currentProject;
    project.scenes
      ..clear()
      ..add(_SceneData([0, 0, 0, 0]));
    project.sceneIndex = 0;
    for (var g = 0; g < 4; g++) {
      for (var i = 0; i < maxPatterns; i++) {
        project.patterns[g][i] = null;
      }
      project.patterns[g][0] = _emptyPattern();
    }
    _loadWorking();
    pushAll();
    _persist();
    notifyListeners();
  }

  void updateProjectTempo(double bpm) {
    if (_inDemo) return;
    final next = bpm.clamp(40.0, 399.0);
    if ((_projects[_activeProject].bpm - next).abs() < 0.001) return;
    _projects[_activeProject].bpm = next;
    _persist();
  }

  void updateProjectTimeSignature(int num, int den) {
    if (_inDemo) return;
    final project = _projects[_activeProject];
    if (project.timeSigNum == num && project.timeSigDen == den) return;
    project.timeSigNum = num.clamp(1, 12);
    project.timeSigDen = [2, 4, 8, 16].contains(den) ? den : 4;
    _persist();
  }

  // ---------------------------------------------------------------------
  // Demo songs (Demus)
  // ---------------------------------------------------------------------

  void enterDemo(int index) {
    final next = index.clamp(0, _demoContent.length - 1);
    if (!_inDemo) {
      _flushWorking();
    }
    _inDemo = true;
    _demoIndex = next;
    _demoProject = _projectFromContent(_demoContent[next]);
    _loadWorking();
    _applyProjectToEngine();
    notifyListeners();
  }

  void exitDemo() {
    if (!_inDemo) return;
    _inDemo = false;
    _demoProject = null;
    _loadWorking();
    _applyProjectToEngine();
    notifyListeners();
  }

  // ---------------------------------------------------------------------
  // Pattern editing (working copy)
  // ---------------------------------------------------------------------

  void _pushRaw(int group) {
    backend.setPattern(
      group,
      patternEventsFromSteps(_steps[group], _durations[group]),
      lenTicks: patternTicksForBars(_bars[group]),
    );
  }

  void _push(int group) {
    _pushRaw(group);
    _persist();
  }

  void pushAll() {
    for (var g = 0; g < 4; g++) {
      _pushRaw(g);
    }
    _persist();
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
    _push(group);
    notifyListeners();
  }

  void setDuration(int group, int pad, int step, int durationTicks) {
    final g = group.clamp(0, 3);
    final p = pad.clamp(0, 11);
    if (!_steps[g][p].containsKey(step)) return;
    _durations[g][p][step] = durationTicks.clamp(1, trackerBarTicks * _bars[g]);
    _push(group);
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
    for (var g = 0; g < 4; g++) {
      for (var p = 0; p < 12; p++) {
        _durations[g][p]
            .removeWhere((step, _) => !_steps[g][p].containsKey(step));
        for (final step in _steps[g][p].keys) {
          _durations[g][p].putIfAbsent(step, () => trackerStepTicks);
        }
      }
    }
    pushAll();
    notifyListeners();
  }
}

class _PatternData {
  _PatternData({
    required this.steps,
    required this.durations,
    required this.bars,
  });

  final List<Map<int, int>> steps;
  final List<Map<int, int>> durations;
  int bars;
}

class _SceneData {
  _SceneData(this.refs);

  final List<int> refs;
}

class _ProjectData {
  _ProjectData({
    required this.name,
    required this.bpm,
    required this.timeSigNum,
    required this.timeSigDen,
    required this.sceneIndex,
    required this.scenes,
    required this.patterns,
  });

  String name;
  double bpm;
  int timeSigNum;
  int timeSigDen;
  int sceneIndex;
  final List<_SceneData> scenes;
  final List<List<_PatternData?>> patterns;
}
