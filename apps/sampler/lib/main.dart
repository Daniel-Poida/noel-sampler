import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'app/theme.dart';
import 'core/native_backend.dart';
import 'core/sampler_backend.dart';
import 'screens/sampler_home_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isIOS || Platform.isAndroid) {
    // Edge-to-edge instrument surface: hide status/navigation overlays so the
    // hardware panel can fill the entire display (especially iPad portrait).
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }
  runApp(
    SamplerApp(
      backend: NativeSamplerBackend(),
      packDir: resolvePackDir(),
    ),
  );
}

const _packDefine = String.fromEnvironment('SAMPLER_PACK_DIR');

/// Finds `content/factory_pack` relative to the current working directory or
/// the explicit `--dart-define=SAMPLER_PACK_DIR=...` override.
String resolvePackDir() {
  if (_packDefine.isNotEmpty) return _packDefine;
  final exeDir = p.dirname(Platform.resolvedExecutable);
  final cwd = Directory.current.path;
  final candidates = <String>[
    // Bundled inside the macOS .app (Contents/Resources/factory_pack).
    p.join(exeDir, '..', 'Resources', 'factory_pack'),
    p.join(exeDir, '..', '..', 'Resources', 'factory_pack'),
    p.join(cwd, 'content', 'factory_pack'),
    p.join(cwd, '..', 'content', 'factory_pack'),
    p.join(cwd, '..', '..', 'content', 'factory_pack'),
    p.join(cwd, 'flutter_assets', 'factory_pack'),
  ];
  for (final candidate in candidates) {
    if (File(p.join(candidate, 'manifest.json')).existsSync()) {
      return p.normalize(p.absolute(candidate));
    }
  }
  return candidates.first;
}

class SamplerApp extends StatelessWidget {
  const SamplerApp({
    super.key,
    required this.backend,
    required this.packDir,
  });

  final SamplerBackend backend;
  final String packDir;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Noel Sampler',
      debugShowCheckedModeBanner: false,
      theme: buildSamplerTheme(),
      home: SamplerHomePage(backend: backend, packDir: packDir),
    );
  }
}
