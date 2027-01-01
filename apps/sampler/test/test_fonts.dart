import 'dart:io';

import 'package:flutter/services.dart';

/// Loads the bundled fonts plus MaterialIcons (from the local Flutter SDK) so
/// widget and golden tests render with the real metrics instead of Ahem.
Future<void> loadTestFonts() async {
  Future<void> load(String family, List<String> paths) async {
    final loader = FontLoader(family);
    for (final path in paths) {
      final bytes = File(path).readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }

  final iconFont = _findMaterialIconsFont();
  if (iconFont != null) {
    await load('MaterialIcons', [iconFont]);
  }
  await load('PirataOne', ['assets/fonts/PirataOne-Regular.ttf']);
  await load(
      'MountainsOfChristmas', ['assets/fonts/MountainsOfChristmas-Bold.ttf']);
  await load('UnifrakturCook', ['assets/fonts/UnifrakturCook-Bold.ttf']);
  await load('RuslanDisplay', ['assets/fonts/RuslanDisplay-Regular.ttf']);
  await load('BarlowCondensed', [
    'assets/fonts/BarlowCondensed-Regular.ttf',
    'assets/fonts/BarlowCondensed-Medium.ttf',
    'assets/fonts/BarlowCondensed-SemiBold.ttf',
  ]);
}

/// Locates MaterialIcons in the local Flutter SDK by walking up from the test
/// executable, avoiding a machine-specific hardcoded SDK path.
String? _findMaterialIconsFont() {
  var dir = Directory(File(Platform.resolvedExecutable).path).parent;
  for (var i = 0; i < 10; i++) {
    for (final rel in [
      'bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      'cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      'artifacts/material_fonts/MaterialIcons-Regular.otf',
    ]) {
      final f = File('${dir.path}/$rel');
      if (f.existsSync()) return f.path;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  final env = Platform.environment['FLUTTER_ROOT'];
  if (env != null) {
    final f = File(
        '$env/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (f.existsSync()) return f.path;
  }
  return null;
}
