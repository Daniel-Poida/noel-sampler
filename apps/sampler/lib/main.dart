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
      storageDir: resolveStorageDir(),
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
    // Bundled inside the iOS/iPadOS Runner.app (bundle root/factory_pack).
    p.join(exeDir, 'factory_pack'),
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

/// Persistent projects/settings directory. Tests omit it (null) to stay
/// isolated from the user's real library.
String resolveStorageDir() {
  const override = String.fromEnvironment('SAMPLER_DATA_DIR');
  if (override.isNotEmpty) return override;
  final env = Platform.environment;
  final home = env['HOME'] ?? env['USERPROFILE'];
  if ((Platform.isMacOS || Platform.isIOS) && home != null) {
    return p.join(home, 'Library', 'Application Support', 'NoelSampler');
  }
  if (Platform.isWindows && env['APPDATA'] != null) {
    return p.join(env['APPDATA']!, 'NoelSampler');
  }
  if (home != null) return p.join(home, '.local', 'share', 'NoelSampler');
  return p.join(Directory.systemTemp.path, 'NoelSampler');
}

class SamplerApp extends StatelessWidget {
  const SamplerApp({
    super.key,
    required this.backend,
    required this.packDir,
    this.storageDir,
  });

  final SamplerBackend backend;
  final String packDir;
  final String? storageDir;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Noel Sampler',
      debugShowCheckedModeBanner: false,
      theme: buildSamplerTheme(),
      home: SamplerHomePage(
        backend: backend,
        packDir: packDir,
        storageDir: storageDir,
      ),
    );
  }
}
