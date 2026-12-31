import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'starter_kit.dart';

class SampleEntry {
  const SampleEntry({
    required this.id,
    required this.name,
    required this.category,
    required this.frames,
    required this.rom,
  });

  final int id;
  final String name;
  final String category;
  final int frames;
  final bool rom;
}

/// Loads the bundled sample manifest (225 entries). When the manifest is not
/// present (unit tests with packDir = 'test') falls back to the starter kit.
List<SampleEntry> loadSampleCatalog(String packDir) {
  final file = File(p.join(packDir, 'manifest.json'));
  if (file.existsSync()) {
    try {
      final map = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final list = (map['samples'] as List<dynamic>? ?? const []);
      final entries = <SampleEntry>[];
      for (final raw in list) {
        final m = raw as Map<String, dynamic>;
        entries.add(SampleEntry(
          id: (m['id'] as num).toInt(),
          name: (m['name'] as String? ?? '').trim(),
          category: m['category'] as String? ?? '',
          frames: (m['frames'] as num?)?.toInt() ?? 0,
          rom: (m['rom'] as bool?) ?? true,
        ));
      }
      entries.sort((a, b) => a.id.compareTo(b.id));
      if (entries.isNotEmpty) return entries;
    } catch (_) {
      // Fall through to the starter kit fallback below.
    }
  }
  final seen = <int>{};
  final entries = <SampleEntry>[];
  for (var g = 0; g < starterKit.length; g++) {
    for (final pad in starterKit[g]) {
      if (!seen.add(pad.sampleId)) continue;
      entries.add(SampleEntry(
        id: pad.sampleId,
        name: pad.name,
        category: sampleCategoryForId(pad.sampleId),
        frames: 48000,
        rom: true,
      ));
    }
  }
  entries.sort((a, b) => a.id.compareTo(b.id));
  return entries;
}

String sampleCategoryForId(int id) {
  if (id >= 1 && id <= 69) return 'drums';
  if (id >= 70 && id <= 114) return 'phrases';
  if (id >= 115 && id <= 127) return 'instruments';
  if (id >= 128 && id <= 155) return 'one_shots';
  if (id >= 156 && id <= 220) return 'sfx_foley';
  return 'kits';
}
