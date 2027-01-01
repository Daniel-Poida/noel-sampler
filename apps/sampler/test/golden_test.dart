import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noel_sampler/core/sampler_backend.dart';
import 'package:noel_sampler/main.dart';

import 'test_fonts.dart';

Future<void> _setTestSize(WidgetTester tester, Size size) async {
  await tester.binding.setSurfaceSize(size);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.binding.setSurfaceSize(null);
  });
}

Future<void> _precacheArt(WidgetTester tester) async {
  // The Noel display miniature is vector-painted, so no image precache is needed.
  await tester.pump();
}

void main() {
  setUpAll(loadTestFonts);

  testWidgets('desktop instrument panel golden', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await _setTestSize(tester, const Size(720, 996));
    final backend = FakeSamplerBackend();
    await tester.pumpWidget(SamplerApp(backend: backend, packDir: 'test'));
    await tester.pump();
    await _precacheArt(tester);
    await tester.pump(const Duration(milliseconds: 30));
    await expectLater(
      find.byType(SamplerApp),
      matchesGoldenFile('goldens/sampler_desktop.png'),
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('ipad portrait instrument panel golden', (tester) async {
    // Simulate iPadOS so the iPad full-bleed portrait layout is exercised.
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await _setTestSize(tester, const Size(834, 1194));
    final backend = FakeSamplerBackend();
    await tester.pumpWidget(SamplerApp(backend: backend, packDir: 'test'));
    await tester.pump();
    await _precacheArt(tester);
    await tester.pump(const Duration(milliseconds: 30));
    await expectLater(
      find.byType(SamplerApp),
      matchesGoldenFile('goldens/sampler_ipad.png'),
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('docked sampler + studio seam golden', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        const MethodChannel('noel/window'), (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(
        const MethodChannel('noel/window'), null));
    await _setTestSize(tester, const Size(1360, 900));
    final backend = FakeSamplerBackend();
    await tester.pumpWidget(SamplerApp(backend: backend, packDir: 'test'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('hw-data-tab')));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tap(find.byKey(const ValueKey('studio-dock-toggle')));
    await tester.pump(const Duration(milliseconds: 60));
    await expectLater(
      find.byType(SamplerApp),
      matchesGoldenFile('goldens/sampler_docked.png'),
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('studio scenes tracker golden', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await _setTestSize(tester, const Size(720, 996));
    final backend = FakeSamplerBackend();
    await tester.pumpWidget(SamplerApp(backend: backend, packDir: 'test'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    await tester.tap(find.byKey(const ValueKey('hw-data-tab')));
    await tester.pump(const Duration(milliseconds: 40));
    await expectLater(
      find.byType(SamplerApp),
      matchesGoldenFile('goldens/sampler_studio_scenes.png'),
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('phone instrument panel golden', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await _setTestSize(tester, const Size(390, 844));
    final backend = FakeSamplerBackend();
    await tester.pumpWidget(SamplerApp(backend: backend, packDir: 'test'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    await expectLater(
      find.byType(SamplerApp),
      matchesGoldenFile('goldens/sampler_phone.png'),
    );
    await tester.pumpWidget(const SizedBox());
  });
}
