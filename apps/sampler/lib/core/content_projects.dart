/// Original factory projects and demo songs bundled with Noel Sampler.
///
/// All melodies, rhythms and names here are new festive compositions assembled
/// from the bundled 220 samples and 5 kits.
library;

class ContentNote {
  const ContentNote(
    this.pad,
    this.step, {
    this.velocity = 104,
    this.durationSteps = 1,
  });

  final int pad;
  final int step;
  final int velocity;
  final int durationSteps;
}

class ContentPattern {
  const ContentPattern({this.bars = 1, this.notes = const []});

  final int bars;
  final List<ContentNote> notes;
}

class ContentScene {
  const ContentScene(this.refs);

  /// Pattern index per group A..D.
  final List<int> refs;
}

class ContentProject {
  const ContentProject({
    required this.name,
    required this.bpm,
    this.timeSigNum = 4,
    this.timeSigDen = 4,
    required this.patterns,
    required this.scenes,
  });

  final String name;
  final double bpm;
  final int timeSigNum;
  final int timeSigDen;

  /// patterns[group][index] -> pattern
  final List<List<ContentPattern>> patterns;
  final List<ContentScene> scenes;
}

class _Rng {
  _Rng(int seed) : _state = (seed * 1103515245 + 12345) & 0x7fffffff;

  int _state;

  int nextInt(int max) {
    _state = (_state * 1103515245 + 12345) & 0x7fffffff;
    return max <= 0 ? 0 : _state % max;
  }

  bool chance(int percent) => nextInt(100) < percent;
}

ContentProject _buildSong({
  required String name,
  required int seed,
  required double bpm,
  required int bars,
  int style = 0,
  int timeSigNum = 4,
  int timeSigDen = 4,
  int scenes = 1,
}) {
  final rng = _Rng(seed);

  List<ContentNote> drums(int variant) {
    final notes = <ContentNote>[];
    final kickSets = [
      [0, 4, 8, 12],
      [0, 3, 8, 10, 12],
      [0, 6, 8, 14],
      [0, 4, 7, 12, 14],
      [0, 8, 11, 14],
    ];
    final kicks =
        kickSets[(style + variant + rng.nextInt(2)) % kickSets.length];
    for (var bar = 0; bar < bars; bar++) {
      final base = bar * 16;
      for (final k in kicks) {
        final pad = k == 0 ? 0 : (rng.chance(15) ? 2 : (k % 8 == 4 ? 1 : 0));
        notes.add(ContentNote(pad, base + k, velocity: 112 + rng.nextInt(10)));
      }
      // Backbeat snare/clap on 2 and 4.
      notes.add(ContentNote(style.isEven ? 4 : 5, base + 4, velocity: 108));
      notes.add(ContentNote(style.isEven ? 4 : 5, base + 12, velocity: 110));
      if (rng.chance(45)) {
        notes.add(ContentNote(6, base + 15, velocity: 82));
      }
      // 8th hats / tambourine.
      final hatPad = style % 3 == 0 ? 8 : 9;
      for (var s = 0; s < 16; s += 2) {
        if (variant > 0 && bar == bars - 1 && s > 10) continue;
        notes.add(ContentNote(hatPad, base + s,
            velocity: (s % 4 == 0 ? 94 : 80) + rng.nextInt(8)));
      }
      if (style != 2 && rng.chance(55)) {
        notes.add(ContentNote(7, base + (bar.isEven ? 10 : 6), velocity: 78));
      }
      if (bar == bars - 1 && rng.chance(70)) {
        notes.add(ContentNote(5, base + 13, velocity: 88));
        notes.add(ContentNote(5, base + 14, velocity: 94));
        notes.add(ContentNote(5, base + 15, velocity: 100));
      }
    }
    return notes;
  }

  List<ContentNote> bass(int variant) {
    final notes = <ContentNote>[];
    final roots = [0, 1, 2];
    final root = roots[(style + variant) % roots.length];
    final templates = [
      [0, 6, 8, 14],
      [0, 4, 8, 12],
      [0, 3, 8, 11, 14],
      [0, 7, 8, 10],
    ];
    final tpl = templates[(style + rng.nextInt(2)) % templates.length];
    for (var bar = 0; bar < bars; bar++) {
      final base = bar * 16;
      for (var i = 0; i < tpl.length; i++) {
        final pad =
            i == tpl.length - 1 && rng.chance(35) ? (root + 1) % 3 : root;
        notes.add(ContentNote(pad, base + tpl[i],
            velocity: 98 + rng.nextInt(12), durationSteps: 2));
      }
      if (rng.chance(40)) {
        notes.add(ContentNote(3, base + 10, velocity: 84));
      }
    }
    return notes;
  }

  List<ContentNote> melody(int variant) {
    final notes = <ContentNote>[];
    // Instruments live on pads 0..11; pick a 4-6 note rising/falling motif.
    final pool = style == 1
        ? [5, 6, 7, 8, 4]
        : style == 2
            ? [0, 1, 2, 3, 4]
            : [5, 7, 8, 9, 10, 4, 11];
    var cursor = rng.nextInt(pool.length);
    final rhythms = [
      [0, 4, 8, 12],
      [0, 3, 6, 10, 12],
      [0, 2, 8, 10, 14],
      [0, 6, 8, 14],
    ];
    final rhythm = rhythms[(style + variant) % rhythms.length];
    for (var bar = 0; bar < bars; bar++) {
      final base = bar * 16;
      for (var i = 0; i < rhythm.length; i++) {
        cursor = (cursor + rng.nextInt(3) - 1).clamp(0, pool.length - 1);
        final pad = pool[cursor];
        notes.add(ContentNote(pad, base + rhythm[i],
            velocity: (i == 0 ? 100 : 86) + rng.nextInt(10), durationSteps: 2));
      }
      if (bar == bars - 1 && variant > 0) {
        notes.add(ContentNote(pool.last, base + 15, velocity: 78));
      }
    }
    return notes;
  }

  List<ContentNote> foley(int variant) {
    final notes = <ContentNote>[];
    final pads = [5, 6, 7, 8, 9, 10, 11];
    for (var bar = 0; bar < bars; bar++) {
      final base = bar * 16;
      if (bar == 0 || rng.chance(45)) {
        notes.add(ContentNote(
            pads[rng.nextInt(pads.length)], base + (variant == 0 ? 0 : 8),
            velocity: 76 + rng.nextInt(16)));
      }
      if (variant > 0 && bar == bars - 1) {
        notes.add(ContentNote(11, base + 14, velocity: 84));
      }
      if (bars >= 4 && bar == 2 && rng.chance(60)) {
        notes.add(ContentNote(9, base + 12, velocity: 88, durationSteps: 2));
      }
    }
    return notes;
  }

  final patterns = <List<ContentPattern>>[
    [
      for (var v = 0; v < scenes; v++)
        ContentPattern(bars: bars, notes: drums(v))
    ],
    [
      for (var v = 0; v < scenes; v++)
        ContentPattern(bars: bars, notes: bass(v))
    ],
    [
      for (var v = 0; v < scenes; v++)
        ContentPattern(bars: bars, notes: melody(v))
    ],
    [
      for (var v = 0; v < scenes; v++)
        ContentPattern(bars: bars, notes: foley(v))
    ],
  ];
  final sceneList = <ContentScene>[
    for (var v = 0; v < scenes; v++)
      ContentScene([for (var g = 0; g < 4; g++) v]),
  ];
  return ContentProject(
    name: name,
    bpm: bpm,
    timeSigNum: timeSigNum,
    timeSigDen: timeSigDen,
    patterns: patterns,
    scenes: sceneList,
  );
}

/// Five original factory projects (projects 1..5). Slots 6..9 start empty.
List<ContentProject> buildFactoryProjects() {
  return [
    _buildSong(
        name: 'First Snow',
        seed: 101,
        bpm: 108,
        bars: 2,
        style: 0,
        scenes: 2),
    _buildSong(
        name: 'Yule Log',
        seed: 202,
        bpm: 122,
        bars: 2,
        style: 1,
        scenes: 2),
    _buildSong(
        name: 'Workshop Waltz',
        seed: 303,
        bpm: 96,
        bars: 2,
        style: 2,
        timeSigNum: 3,
        timeSigDen: 4),
    _buildSong(
        name: 'Midnight Bells',
        seed: 404,
        bpm: 84,
        bars: 4,
        style: 3,
        scenes: 2),
    _buildSong(
        name: 'North Pole Run',
        seed: 505,
        bpm: 132,
        bars: 2,
        style: 4,
        scenes: 2),
  ];
}

/// Nine original demo songs (Demus pads 1..9).
List<ContentProject> buildDemoSongs() {
  final titles = [
    'First Snowfall',
    'Candlelit Eve',
    'Mistletoe Market',
    'Silent Stable',
    'Fireside Waltz',
    'Northern Lights',
    'Starlight Rush',
    'Midnight Choir',
    'New Year Dawn',
  ];
  final bpms = [92.0, 104.0, 118.0, 88.0, 126.0, 78.0, 136.0, 100.0, 112.0];
  final bars = [4, 4, 4, 8, 4, 8, 4, 4, 8];
  return [
    for (var i = 0; i < 9; i++)
      _buildSong(
        name: titles[i],
        seed: 1000 + i * 37,
        bpm: bpms[i],
        bars: bars[i],
        style: i,
        scenes: 1,
      ),
  ];
}
