import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, MethodCall, MethodChannel, StandardMethodCodec;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noel_sampler/core/sample_catalog.dart';
import 'package:noel_sampler/core/starter_kit.dart';
import 'package:noel_sampler/core/sampler_backend.dart';
import 'package:noel_sampler/main.dart';
import 'package:noel_sampler/screens/studio_screen.dart';
import 'package:noel_sampler/widgets/hardware_panel.dart';
import 'package:noel_sampler/widgets/segment_display.dart';

import 'test_fonts.dart';

Future<void> _pumpApp(WidgetTester tester, FakeSamplerBackend backend,
    {Size size = const Size(720, 996), String packDir = 'test'}) async {
  // Unless a test simulates a mobile device, exercise the real desktop macOS
  // layout (flutter_test otherwise defaults to Android/tablet at this size).
  if (debugDefaultTargetPlatformOverride == null) {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
  }
  await tester.binding.setSurfaceSize(size);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.binding.setSurfaceSize(null);
  });
  await tester.pumpWidget(SamplerApp(backend: backend, packDir: packDir));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 30));
}

void main() {
  setUpAll(loadTestFonts);

  testWidgets('desktop hardware panel: starts, plays and stops',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);

    expect(find.text('HOLLY KIK'), findsOneWidget);
    expect(find.byKey(const ValueKey('hw-play-off')), findsOneWidget);
    expect(find.byKey(const ValueKey('hw-record-off')), findsOneWidget);
    final panel = find.byKey(const ValueKey('desktop-hardware-panel'));
    expect(panel, findsOneWidget);
    final panelSize = tester.getSize(panel);
    expect(panelSize.width, closeTo(720, 0.01));
    expect(panelSize.height / panelSize.width, closeTo(1659 / 1200, 0.0005));

    await tester.tap(find.byKey(const ValueKey('hw-fabula')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.byKey(const ValueKey('hw-play-on')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('hw-fabula')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.byKey(const ValueKey('hw-play-off')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('desktop hardware panel: group B and pad trigger',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);

    await tester.tap(find.byKey(const ValueKey('hw-group-B')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.text('BASS BELL'), findsOneWidget);
    expect(find.text('HOLLY KIK'), findsNothing);

    final pad = find.byKey(const ValueKey('pad-B-0'));
    final gesture = await tester.startGesture(tester.getCenter(pad));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.readTelemetry().activeGroup, 1);
    expect(backend.readTelemetry().isPadLit(1, 0), isTrue);
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.readTelemetry().isPadLit(1, 0), isFalse);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('desktop hardware panel: X knob changes tempo', (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);

    await tester.drag(
        find.byKey(const ValueKey('hw-tempo-knob')), const Offset(0, -40));
    await tester.pump(const Duration(milliseconds: 40));
    final raised = backend.readTelemetry().tempoCentiBpm;
    expect(raised, greaterThan(12000));

    // Knob gloss/bevel painter must repaint with a new angle so rotation is
    // visible on the knob face.
    final knobPaint = find.descendant(
      of: find.byKey(const ValueKey('hw-tempo-knob')),
      matching: find.byType(CustomPaint),
    );
    final turned = tester.widget<CustomPaint>(knobPaint).painter!;
    expect(turned.shouldRepaint(turned), isFalse);
    await tester.drag(
        find.byKey(const ValueKey('hw-knob-y')), const Offset(0, -30));
    await tester.pump(const Duration(milliseconds: 40));
    final other = tester
        .widget<CustomPaint>(find.descendant(
          of: find.byKey(const ValueKey('hw-knob-y')),
          matching: find.byType(CustomPaint),
        ))
        .painter!;
    expect(other.shouldRepaint(turned), isTrue);

    await tester.drag(
        find.byKey(const ValueKey('hw-tempo-knob')), const Offset(0, 40));
    await tester.pump(const Duration(milliseconds: 40));
    expect(backend.readTelemetry().tempoCentiBpm, lessThan(raised));

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('desktop hardware panel: fader (group) and magnitudo (master)',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);

    await tester.drag(
        find.byKey(const ValueKey('hw-master-fader')), const Offset(0, 30));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugGroupGain(0), lessThan(1.0));

    final masterBefore = backend.debugMasterGain;
    await tester.drag(
        find.byKey(const ValueKey('hw-knob-magnitudo')), const Offset(0, 40));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugMasterGain, lessThan(masterBefore));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('display status block matches original 3x4 icon layout live',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);

    bool lit(String name, bool on) => tester
        .widgetList(
            find.byKey(ValueKey('hw-status-$name-${on ? 'on' : 'off'}')))
        .isNotEmpty;

    // Original 12 fixed slots on the left edge of the display.
    expect(lit('battery', true), isTrue);
    expect(lit('muto', false), isTrue);
    expect(lit('claves-mode', false), isTrue);
    expect(lit('faedr-automation', false), isTrue);
    // Fader value: exactly one of four icons per quarter (default 77%).
    expect(lit('faedr-highest', true), isTrue);
    expect(lit('faedr-high', false), isTrue);
    expect(lit('faedr-low', false), isTrue);
    expect(lit('faedr-lowest', false), isTrue);
    // Group column: active group lit.
    expect(lit('group-a', true), isTrue);
    expect(lit('group-b', false), isTrue);
    expect(lit('group-c', false), isTrue);
    expect(lit('group-d', false), isTrue);

    // Switching group moves the lit icon in the third column.
    await tester.tap(find.byKey(const ValueKey('hw-group-B')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(lit('group-a', false), isTrue);
    expect(lit('group-b', true), isTrue);

    // Moving the fader switches the faedr value icon (77% -> 45% -> 13% -> 93%).
    final fader = find.byKey(const ValueKey('hw-master-fader'));
    await tester.drag(fader, const Offset(0, 80));
    await tester.pump(const Duration(milliseconds: 30));
    expect(lit('faedr-low', true), isTrue);
    expect(lit('faedr-highest', false), isTrue);
    await tester.drag(fader, const Offset(0, 80));
    await tester.pump(const Duration(milliseconds: 30));
    expect(lit('faedr-lowest', true), isTrue);
    expect(lit('faedr-low', false), isTrue);
    await tester.drag(fader, const Offset(0, -200));
    await tester.pump(const Duration(milliseconds: 30));
    expect(lit('faedr-highest', true), isTrue);
    expect(lit('faedr-lowest', false), isTrue);

    // Claves mode lights the keys icon.
    await tester.tap(find.byKey(const ValueKey('hw-claves')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(lit('claves-mode', true), isTrue);
    await tester.tap(find.byKey(const ValueKey('hw-claves')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(lit('claves-mode', false), isTrue);

    // MUTO needs two pads sharing a mute group.
    await tester.tap(find.byKey(const ValueKey('hw-sonus')));
    await tester.pump(const Duration(milliseconds: 30));
    await tester.tap(find.byKey(const ValueKey('hw-edito')));
    await tester.pump(const Duration(milliseconds: 30));
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const ValueKey('hw-plus')));
      await tester.pump(const Duration(milliseconds: 20));
    }
    final knob = find.byKey(const ValueKey('hw-tempo-knob'));
    await tester.drag(knob, const Offset(0, -24));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugPadParam(1, 0, 8), 3.0);
    expect(lit('muto', false), isTrue); // only one pad in the mute group

    await tester.tap(find.byKey(const ValueKey('pad-B-1')));
    await tester.pump(const Duration(milliseconds: 30));
    await tester.drag(knob, const Offset(0, -24));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugPadParam(1, 1, 8), 3.0);
    expect(lit('muto', true), isTrue);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('MIDI sheet lists ports and connects/disconnects input',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);

    await tester.tap(find.byKey(const ValueKey('midi-devices-button')));
    await tester.pumpAndSettle();
    expect(find.text('SL-88 USB MIDI'), findsWidgets);
    expect(find.text('Bluetooth Keys'), findsOneWidget);

    await tester.tap(find.text('CONNECT').first);
    await tester.pumpAndSettle();
    expect(await backend.midiStatus().then((s) => s.connectedInput),
        'SL-88 USB MIDI');
    expect(find.text('DISCONNECT'), findsWidgets);

    await tester.tap(find.text('DISCONNECT').first);
    await tester.pumpAndSettle();
    expect(await backend.midiStatus().then((s) => s.connectedInput), isNull);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('phone compact deck stays hardware-faithful and functional',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend, size: const Size(390, 844));

    expect(find.text('HOLLY KIK'), findsOneWidget);
    expect(find.textContaining('STOPPED'), findsWidgets);

    await tester.tap(find.byTooltip('Tempo +1 BPM'));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.readTelemetry().tempoCentiBpm, 12100);

    await tester.ensureVisible(find.byKey(const ValueKey('compact-fabula')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('compact-fabula')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.readTelemetry().playing, isTrue);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('hardware panel prints the exact reference captions',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);
    const captions = [
      'fx',
      'input',
      'studio',
      'power',
      'sync',
      'midi',
      'sound',
      'edit',
      'main',
      'commit',
      'tempo',
      'loop',
      'demo',
      'sample',
      'timing',
      'correct',
      'punch fx',
      'master fx',
      'erase',
      'system',
      'keys',
      'fader',
      'shift',
      'rec',
      'play',
      'enter',
      'volume',
      'knob x',
      'knob y',
      'level',
      'mod',
      'time',
      'lpf',
      'hpf',
      'fx send',
      'attack',
      'release',
      'pan',
      'pitch',
      'velocity',
      'mod rate',
    ];

    for (final caption in captions) {
      expect(find.text(caption), findsWidgets,
          reason: 'missing caption "$caption"');
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('hardware keys visibly sink while pressed', (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);

    final pocus = find.byKey(const ValueKey('hw-pocus'));
    final gesture = await tester.startGesture(tester.getCenter(pocus));
    await tester.pump(const Duration(milliseconds: 80));
    final pressedPads = tester.widgetList<AnimatedPadding>(
        find.descendant(of: pocus, matching: find.byType(AnimatedPadding)));
    expect(pressedPads.any((p) => (p.padding as EdgeInsets).top > 5.0), isTrue,
        reason: 'pressed key cap should sink into its socket');
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 120));
    final releasedPads = tester.widgetList<AnimatedPadding>(
        find.descendant(of: pocus, matching: find.byType(AnimatedPadding)));
    expect(releasedPads.every((p) => (p.padding as EdgeInsets).top <= 5.0),
        isTrue);

    // Single keys (plus/minus) and groups also show a pressed cap.
    final plus = find.byKey(const ValueKey('hw-plus'));
    final plusGesture = await tester.startGesture(tester.getCenter(plus));
    await tester.pump(const Duration(milliseconds: 80));
    final plusPad = tester.widget<AnimatedPadding>(
        find.descendant(of: plus, matching: find.byType(AnimatedPadding)));
    expect((plusPad.padding as EdgeInsets).top, greaterThan(5.0));
    await plusGesture.up();
    await tester.pump(const Duration(milliseconds: 120));

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'ipad portrait fills the entire screen with the 1:1 hardware panel',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend, size: const Size(834, 1194));

    expect(find.byType(HardwarePanel), findsOneWidget);
    final panelBox = find.byKey(const ValueKey('ipad-full-bleed-panel'));
    expect(panelBox, findsOneWidget);
    expect(tester.getSize(panelBox), const Size(834, 1194));
    // No letterboxed compact deck is used on iPad portrait.
    expect(find.byKey(const ValueKey('compact-fabula')), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('keyboard digits 1-0 play the matching hardware pads',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit7);
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.readTelemetry().isPadLit(0, 0), isTrue,
        reason: 'key 7 should trigger pad "7" (index 0)');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.digit7);
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.readTelemetry().isPadLit(0, 0), isFalse);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit1);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit0);
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.readTelemetry().isPadLit(0, 6), isTrue,
        reason: 'key 1 should trigger pad "1" (index 6)');
    expect(backend.readTelemetry().isPadLit(0, 10), isTrue,
        reason: 'key 0 should trigger pad "0" (index 10)');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.digit1);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.digit0);
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.readTelemetry().isPadLit(0, 6), isFalse);
    expect(backend.readTelemetry().isPadLit(0, 10), isFalse);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('keyboard digits work while Studio is open (main and docked)',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend, size: const Size(1180, 996));

    // Open Studio as the main view and press 7: pad A-0 must still trigger.
    await tester.tap(find.byKey(const ValueKey('hw-data-tab')));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.byType(StudioScreen), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit7);
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.readTelemetry().isPadLit(0, 0), isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.digit7);
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.readTelemetry().isPadLit(0, 0), isFalse);

    // Dock Studio to the side and press 1: pad A-6 must trigger too.
    await tester.tap(find.byKey(const ValueKey('studio-dock-toggle')));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit1);
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.readTelemetry().isPadLit(0, 6), isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.digit1);
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.readTelemetry().isPadLit(0, 6), isFalse);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('keyboard shortcuts: Space = play/pause, -/+ = minus/plus',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);

    // Space starts and pauses playback (fabula).
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.readTelemetry().playing, isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(milliseconds: 20));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.readTelemetry().playing, isFalse);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(milliseconds: 20));

    // - / + drive the same context actions as the hardware minus/plus keys.
    await tester.tap(find.byKey(const ValueKey('hw-sonus')));
    await tester.pump(const Duration(milliseconds: 30));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.equal);
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugAssignedSample(0, 0), 2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.equal);
    await tester.pump(const Duration(milliseconds: 20));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.equal);
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugAssignedSample(0, 0), 3);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.equal);
    await tester.pump(const Duration(milliseconds: 20));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.minus);
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugAssignedSample(0, 0), 2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.minus);
    await tester.pump(const Duration(milliseconds: 20));

    await tester.pump(const Duration(milliseconds: 320));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Studio tracker opens from data tab, switches groups and tabs',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);

    await tester.tap(find.byKey(const ValueKey('hw-data-tab')));
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('Scenes'), findsWidgets);
    expect(find.byKey(const ValueKey('tracker-cell-A-0-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('tracker-cell-A-0-12')), findsOneWidget);
    expect(find.byKey(const ValueKey('tracker-cell-A-4-4')), findsOneWidget);

    // Switch tracker to Group B.
    await tester.tap(find.byKey(const ValueKey('tracker-group-B')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.byKey(const ValueKey('tracker-cell-B-0-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('tracker-cell-A-0-0')), findsNothing);

    // Samples tab lists pad-assigned samples and previews via engine pad.
    await tester.tap(find.byKey(const ValueKey('studio-nav-samples')));
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.byKey(const ValueKey('sample-row-A-0')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sample-row-A-0')));
    await tester.pump(const Duration(milliseconds: 40));
    expect(backend.readTelemetry().isPadLit(0, 0), isTrue);
    await tester.pump(const Duration(milliseconds: 260));
    expect(backend.readTelemetry().isPadLit(0, 0), isFalse);

    // Pads nav returns to the 1:1 hardware panel; the panel follows the
    // group selected in Studio (B -> BASS BELL on pad 1).
    await tester.tap(find.byKey(const ValueKey('studio-nav-pads')));
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.byType(HardwarePanel), findsOneWidget);
    expect(find.text('BASS BELL'), findsOneWidget);
    expect(find.text('HOLLY KIK'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Studio tracker cells toggle notes and update engine pattern',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);

    await tester.tap(find.byKey(const ValueKey('hw-data-tab')));
    await tester.pump(const Duration(milliseconds: 40));

    // Add a note in an empty cell of Group A (pad 2, step 4 = tick 72).
    await tester.tap(find.byKey(const ValueKey('tracker-cell-A-2-3')));
    await tester.pump(const Duration(milliseconds: 40));
    var pattern = backend.debugPattern(0);
    expect(pattern.any((e) => e.pad == 2 && e.tick == 72), isTrue);
    expect(pattern.length, 13); // 12 demo events + the new one.

    // Remove a demo note (pad 0, step 1 = tick 0).
    await tester.tap(find.byKey(const ValueKey('tracker-cell-A-0-0')));
    await tester.pump(const Duration(milliseconds: 40));
    pattern = backend.debugPattern(0);
    expect(pattern.any((e) => e.pad == 0 && e.tick == 0), isFalse);
    expect(pattern.length, 12);

    // Group C starts empty and accepts edits too.
    await tester.tap(find.byKey(const ValueKey('tracker-group-C')));
    await tester.pump(const Duration(milliseconds: 30));
    await tester.tap(find.byKey(const ValueKey('tracker-cell-C-5-8')));
    await tester.pump(const Duration(milliseconds: 40));
    expect(backend.debugPattern(2).any((e) => e.pad == 5 && e.tick == 8 * 24),
        isTrue);

    // Let pad-preview release timers finish.
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Studio pattern length selector supports up to 99 bars',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);

    await tester.tap(find.byKey(const ValueKey('hw-data-tab')));
    await tester.pump(const Duration(milliseconds: 40));
    final lenLabel = find.byKey(const ValueKey('tracker-bars-label'));
    expect(lenLabel, findsOneWidget);
    expect(tester.widget<Text>(lenLabel).data, '1 bar');

    // Extend Group A pattern to 4 bars like codex + plus on hardware.
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const ValueKey('tracker-bars-plus')));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(find.text('4 bars'), findsOneWidget);
    expect(backend.debugPatternLenTicks(0), 4 * 384);

    // Page to bar 3 and add a note at local step 6 (global step 38).
    await tester.tap(find.byKey(const ValueKey('tracker-bar-next')));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tap(find.byKey(const ValueKey('tracker-bar-next')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('3 / 4'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tracker-cell-A-5-37')));
    await tester.pump(const Duration(milliseconds: 30));
    final pattern = backend.debugPattern(0);
    expect(pattern.any((e) => e.pad == 5 && e.tick == 37 * 24), isTrue);
    expect(backend.debugPatternLenTicks(0), 1536);

    // Shrinking 4 -> 3 -> 2 -> 1 bar truncates notes beyond the new length.
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const ValueKey('tracker-bars-minus')));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(find.text('1 bar'), findsOneWidget);
    expect(find.text('1 / 1'), findsOneWidget);
    expect(backend.debugPatternLenTicks(0), 384);
    expect(backend.debugPattern(0).any((e) => e.pad == 5 && e.tick == 37 * 24),
        isFalse);

    await tester.pump(const Duration(milliseconds: 260));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('display drum lights animate with pad/pattern hits',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);

    AnimatedOpacity drumLight(int i) => tester.widget<AnimatedOpacity>(
          find.descendant(
            of: find.byKey(ValueKey('drum-light-$i')),
            matching: find.byType(AnimatedOpacity),
          ),
        );

    expect(drumLight(0).opacity, 0);
    backend.padDown(0, 0);
    await tester.pump(const Duration(milliseconds: 20));
    expect(drumLight(0).opacity, 1);
    backend.padUp(0, 0);
    await tester.pump(const Duration(milliseconds: 20));
    expect(drumLight(0).opacity, 0);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('desktop panel stays contained in a wide resized window',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend, size: const Size(1280, 720));

    final panel = find.byKey(const ValueKey('desktop-hardware-panel'));
    final size = tester.getSize(panel);
    expect(size.width / size.height, closeTo(1200 / 1659, 0.0005));
    expect(size.height, closeTo(720, 0.5));
    expect(size.width, lessThan(700));
    // Centered horizontally with dark margins on both sides.
    final center = tester.getCenter(panel);
    expect(center.dx, closeTo(640, 1));
    expect(center.dy, closeTo(360, 1));

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('panel modes and knobs follow original button semantics',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);

    // Sonus: software list browse with minus/plus, preview and pad rename.
    await tester.tap(find.byKey(const ValueKey('hw-sonus')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.textContaining('SOUND DRUMS 1/13 HOLLY KIK'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('hw-plus')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.textContaining('SOUND DRUMS 2/13 SLEIGH KIK'), findsWidgets);
    expect(backend.debugAssignedSample(0, 0), 2);
    expect(find.text('SLEIGH KIK'), findsWidgets);
    // X = amp, Y = pitch in sonus mode.
    await tester.drag(
        find.byKey(const ValueKey('hw-tempo-knob')), const Offset(0, -24));
    await tester.drag(
        find.byKey(const ValueKey('hw-knob-y')), const Offset(0, -24));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugPadParam(0, 0, 0), greaterThan(1.0));
    expect(backend.debugPadParam(0, 0, 1), greaterThan(0.0));

    // Sonus edito: pages cycle with plus, X changes play mode to legato.
    await tester.tap(find.byKey(const ValueKey('hw-edito')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.textContaining('EDIT SND'), findsWidgets);
    await tester.drag(
        find.byKey(const ValueKey('hw-tempo-knob')), const Offset(0, -26));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugPadParam(0, 0, 3), 2.0);
    await tester.tap(find.byKey(const ValueKey('hw-plus')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('EDIT TRIM'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('hw-plus')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('EDIT ENV'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('hw-plus')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('EDIT MUTE'), findsWidgets);

    // Claves toggle, octave with minus, off again.
    await tester.tap(find.byKey(const ValueKey('hw-claves')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugClavesEnabled, isTrue);
    expect(find.textContaining('KEYS'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('hw-minus')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.debugClavesOctave, -1);
    await tester.tap(find.byKey(const ValueKey('hw-claves')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.debugClavesEnabled, isFalse);

    // Tempus, necto, quantum (+/free), correctus, pocus, manus.
    await tester.tap(find.byKey(const ValueKey('hw-tempus')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('TEMPO'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('hw-necto')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('LOOP'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('hw-quantum')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('TIMING 1/16'), findsWidgets);
    await tester.drag(
        find.byKey(const ValueKey('hw-knob-y')), const Offset(0, -30));
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.debugSwing, greaterThan(0.0));
    await tester.tap(find.byKey(const ValueKey('hw-plus')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('FREE'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('hw-correctus')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('CORRECT '), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('hw-pocus')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('PUNCH FX 1'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('hw-manus')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('GRP A'), findsWidgets);

    // Altero latch + sonus = edito.
    await tester.tap(find.byKey(const ValueKey('hw-altero')));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tap(find.byKey(const ValueKey('hw-sonus')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('EDIT '), findsWidgets);

    // Let sample preview release timer finish.
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('pocus mode turns pads into momentary punch-in effects',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);

    await tester.tap(find.byKey(const ValueKey('hw-pocus')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.textContaining('PUNCH FX 1/12 TREMOLO'), findsWidgets);
    // Pad labels show the 12 effect names while pocus is active.
    expect(find.text('TREMOLO'), findsOneWidget);
    expect(find.text('STUTTER'), findsOneWidget);

    final p0 = find.byKey(const ValueKey('pad-A-0'));
    final g0 = await tester.startGesture(tester.getCenter(p0));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugPunchDepth(0), greaterThan(0.0));
    expect(backend.debugPunchDownCalls, 1);
    // Punch-in pads must not trigger the sampler voice/LED.
    expect(backend.readTelemetry().isPadLit(0, 0), isFalse);

    // Combine two effects at once.
    final p3 = find.byKey(const ValueKey('pad-A-3'));
    final g3 = await tester.startGesture(tester.getCenter(p3));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugPunchDepth(3), greaterThan(0.0));

    await g0.up();
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.debugPunchDepth(0), 0.0);
    expect(backend.debugPunchDepth(3), greaterThan(0.0));
    await g3.up();
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.debugPunchDepth(3), 0.0);

    // minus/plus cycle the slot and the label names it.
    await tester.tap(find.byKey(const ValueKey('hw-plus')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('PUNCH FX 2/12 BASS DROP'), findsWidgets);

    // Releasing pocus leaves the mode; held punch pads are cleared.
    final g0b = await tester.startGesture(tester.getCenter(p0));
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.debugPunchDepth(0), greaterThan(0.0));
    await tester.tap(find.byKey(const ValueKey('hw-pocus')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.debugPunchDepth(0), 0.0);
    await g0b.up();
    await tester.pump(const Duration(milliseconds: 20));

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('codex records, pattern length follows plus/minus, erado clears',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);

    await tester.tap(find.byKey(const ValueKey('hw-codex')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.textContaining('REC READY'), findsWidgets);

    // While record-armed, plus/minus changes pattern length like hardware.
    await tester.tap(find.byKey(const ValueKey('hw-plus')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.debugPatternLenTicks(0), 2 * 384);
    await tester.tap(find.byKey(const ValueKey('hw-minus')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.debugPatternLenTicks(0), 384);

    // Record a pad on step 1 (pad A-2 = FROST KIK), cursor advances.
    final pad = find.byKey(const ValueKey('pad-A-2'));
    final g = await tester.startGesture(tester.getCenter(pad));
    await tester.pump(const Duration(milliseconds: 20));
    await g.up();
    await tester.pump(const Duration(milliseconds: 20));
    expect(
        backend
            .debugPattern(0)
            .any((e) => e.pad == 2 && e.tick == 0 && e.velocity == 112),
        isTrue);

    // Disarm codex: display shows the advanced step cursor.
    await tester.tap(find.byKey(const ValueKey('hw-codex')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.textContaining('S02'), findsWidgets);

    // Erase mode: holding/tapping erado + pad removes notes on that pad.
    await tester.tap(find.byKey(const ValueKey('hw-erado')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('ERASE'), findsWidgets);
    final g2 = await tester.startGesture(tester.getCenter(pad));
    await tester.pump(const Duration(milliseconds: 20));
    await g2.up();
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.debugPattern(0).any((e) => e.pad == 2), isFalse);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('sheets, demo mode and ignito standby work from the panel',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);

    // intus opens input source sheet.
    await tester.tap(find.byKey(const ValueKey('hw-intus-tab')));
    await tester.pumpAndSettle();
    expect(find.text('Input · Source'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('input-source-L')));
    await tester.pump(const Duration(milliseconds: 30));
    Navigator.of(tester.element(find.text('Input · Source'))).pop();
    await tester.pumpAndSettle();

    // faedr toggles fader mode indicator.
    await tester.tap(find.byKey(const ValueKey('hw-faedr')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('FADER LEVEL'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('hw-manus')));
    await tester.pump(const Duration(milliseconds: 20));

    // summa opens master out sheet.
    await tester.tap(find.byKey(const ValueKey('hw-summa')));
    await tester.pumpAndSettle();
    expect(find.text('FX · Master Out'), findsOneWidget);
    Navigator.of(tester.element(find.text('FX · Master Out'))).pop();
    await tester.pumpAndSettle();

    // systema opens settings sheet; CH 2 maps to zero-based channel 1.
    await tester.tap(find.byKey(const ValueKey('hw-systema')));
    await tester.pumpAndSettle();
    expect(find.text('System · Settings'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('system-midi-ch-2')));
    await tester.pump(const Duration(milliseconds: 40));
    expect(backend.debugChannel, 1);
    Navigator.of(tester.element(find.text('System · Settings'))).pop();
    await tester.pumpAndSettle();

    // demus toggles the bundled demo groove and restores user patterns.
    await tester.tap(find.byKey(const ValueKey('hw-demus')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.textContaining('DEMO 1'), findsWidgets);
    expect(backend.readTelemetry().playing, isTrue);
    await tester.tap(find.byKey(const ValueKey('hw-demus')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.readTelemetry().playing, isFalse);

    // exemp enters sample mode.
    await tester.tap(find.byKey(const ValueKey('hw-exemp')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('SAMPLE'), findsWidgets);

    // committo saves a snapshot.
    await tester.tap(find.byKey(const ValueKey('hw-committo')));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.textContaining('Committed'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    // ignito standby stops output and restores master volume.
    await tester.tap(find.text('power'));
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.textContaining('POWER OFF'), findsWidgets);
    expect(backend.debugMasterGain, 0.0);
    await tester.tap(find.text('power'));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugMasterGain, closeTo(1.0, 0.05));

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('pocus solo, X/Y master FX knobs and live count-in',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);

    await tester.tap(find.byKey(const ValueKey('hw-pocus')));
    await tester.pump(const Duration(milliseconds: 20));
    // In pocus mode group keys become momentary/stackable solos.
    await tester.tap(find.byKey(const ValueKey('hw-group-B')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.debugSoloMask, 2);
    expect(backend.readTelemetry().activeGroup, 0);
    await tester.tap(find.byKey(const ValueKey('hw-group-B')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.debugSoloMask, 0);

    // X/Y knobs adjust the selected master pocus effect parameters.
    await tester.drag(
        find.byKey(const ValueKey('hw-tempo-knob')), const Offset(0, -40));
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.debugMasterFxX, greaterThan(0.5));
    await tester.drag(
        find.byKey(const ValueKey('hw-knob-y')), const Offset(0, -40));
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.debugMasterFxY, greaterThan(0.5));

    await tester.tap(find.byKey(const ValueKey('hw-pocus')));
    await tester.pump(const Duration(milliseconds: 20));

    // Rec-armed play starts with a 4-beat count-in before recording.
    await tester.tap(find.byKey(const ValueKey('hw-codex')));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tap(find.byKey(const ValueKey('hw-fabula')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('COUNT-IN'), findsWidgets);
    expect(backend.readTelemetry().playing, isFalse);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 50));
    expect(backend.readTelemetry().playing, isTrue);
    expect(backend.debugRecording, isTrue);
    await tester.tap(find.byKey(const ValueKey('hw-fabula')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugRecording, isFalse);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('note repeat retriggers a held pad in quantum mode',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);
    await tester.tap(find.byKey(const ValueKey('hw-quantum')));
    await tester.pump(const Duration(milliseconds: 20));
    final pad = find.byKey(const ValueKey('pad-A-0'));
    final g = await tester.startGesture(tester.getCenter(pad));
    await tester.pump(const Duration(milliseconds: 380));
    final held = backend.debugPadDownCount;
    expect(held, greaterThanOrEqualTo(3));
    await g.up();
    await tester.pump(const Duration(milliseconds: 60));
    final afterRelease = backend.debugPadDownCount;
    await tester.pump(const Duration(milliseconds: 400));
    expect(backend.debugPadDownCount, afterRelease);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('faedr mode selects group fader assignments', (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);
    await tester.tap(find.byKey(const ValueKey('hw-faedr')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('FADER LEVEL'), findsWidgets);

    // Choosing pad 4 in faedr mode assigns "ater" (LPF) to group A.
    final pad = find.byKey(const ValueKey('pad-A-3'));
    await tester.tap(pad);
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.debugFaderAssign(0), 3);
    expect(find.textContaining('FADER LPF'), findsWidgets);

    await tester.drag(
        find.byKey(const ValueKey('hw-master-fader')), const Offset(0, 60));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugFaderValue(0), lessThan(0.77));

    await tester.tap(find.byKey(const ValueKey('hw-manus')));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Studio note edit strip edits velocity, duration and nudge',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);
    await tester.tap(find.byKey(const ValueKey('hw-data-tab')));
    await tester.pump(const Duration(milliseconds: 60));

    final cell = find.byKey(const ValueKey('tracker-cell-A-4-4'));
    await tester.longPress(cell);
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.byKey(const ValueKey('tracker-vel-up')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tracker-vel-up')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(
        backend
            .debugPattern(0)
            .any((e) => e.pad == 4 && e.tick == 96 && e.velocity == 120),
        isTrue);

    await tester.tap(find.byKey(const ValueKey('tracker-dur-up')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(
        backend
            .debugPattern(0)
            .any((e) => e.pad == 4 && e.tick == 96 && e.durationTicks == 48),
        isTrue);

    await tester.tap(find.byKey(const ValueKey('tracker-nudge-right')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugPattern(0).any((e) => e.pad == 4 && e.tick == 120),
        isTrue);
    expect(backend.debugPattern(0).any((e) => e.pad == 4 && e.tick == 96),
        isFalse);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('master pocus sheet, sends, compressor and claves scales',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);

    await tester.tap(find.byKey(const ValueKey('hw-summa')));
    await tester.pumpAndSettle();
    expect(find.text('FX · Master Out'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('master-fx-kind-1')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugMasterFxKind, 1);

    await tester.drag(
        find.byKey(const ValueKey('master-fx-x')), const Offset(60, 0));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugMasterFxX, greaterThan(0.5));

    await tester.ensureVisible(find.byKey(const ValueKey('master-send-0')));
    await tester.pumpAndSettle();
    await tester.drag(
        find.byKey(const ValueKey('master-send-0')), const Offset(80, 0));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugGroupSend(0), greaterThan(0.0));

    await tester.ensureVisible(find.byKey(const ValueKey('master-comp-drive')));
    await tester.pumpAndSettle();
    await tester.drag(
        find.byKey(const ValueKey('master-comp-drive')), const Offset(80, 0));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugMasterCompDrive, greaterThan(0.0));

    Navigator.of(tester.element(find.text('FX · Master Out'))).pop();
    await tester.pumpAndSettle();

    // altero + pocus opens the same output/master settings sheet.
    await tester.tap(find.byKey(const ValueKey('hw-altero')));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tap(find.byKey(const ValueKey('hw-pocus')));
    await tester.pumpAndSettle();
    expect(find.text('FX · Master Out'), findsOneWidget);
    Navigator.of(tester.element(find.text('FX · Master Out'))).pop();
    await tester.pumpAndSettle();

    // Claves scale selector in systema.
    await tester.tap(find.byKey(const ValueKey('hw-systema')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('system-scale-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('system-scale-1')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugClavesScale, 1);
    await tester
        .ensureVisible(find.byKey(const ValueKey('system-metronome-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('system-timesig-3-4')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugTimeSigNum, 3);
    expect(backend.debugTimeSigDen, 4);
    await tester.tap(find.byKey(const ValueKey('system-metronome-2')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugMetronomeMode, 2);
    await tester
        .ensureVisible(find.byKey(const ValueKey('system-metronome-vol')));
    await tester.pumpAndSettle();
    await tester.drag(find.byKey(const ValueKey('system-metronome-vol')),
        const Offset(60, 0));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugMetronomeVolume, greaterThan(0.5));
    Navigator.of(tester.element(find.text('System · Settings'))).pop();
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Studio docks to the right of the sampler on wide desktop',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend, size: const Size(1180, 996));

    await tester.tap(find.byKey(const ValueKey('hw-data-tab')));
    await tester.pump(const Duration(milliseconds: 60));

    // Default: Studio/tracks open as the main window (not side-by-side).
    expect(find.byType(HardwarePanel), findsNothing);
    expect(find.byType(StudioScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('tracker-cell-A-0-0')), findsOneWidget);
    expect(find.text('Scenes'), findsWidgets);

    // Only the explicit dock button opens the track as a side panel.
    await tester.tap(find.byKey(const ValueKey('studio-dock-toggle')));
    await tester.pump(const Duration(milliseconds: 60));
    final panel = find.byKey(const ValueKey('desktop-hardware-panel'));
    expect(panel, findsOneWidget);
    final panelRect = tester.getRect(panel);
    final studioRect = tester.getRect(find.byType(StudioScreen));
    expect(studioRect.left, greaterThan(panelRect.right - 1));
    expect(panelRect.width, greaterThan(500));
    expect(studioRect.width, greaterThan(560));

    // Undock button brings the track back to the main window.
    await tester.tap(find.byKey(const ValueKey('studio-dock-toggle')));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.byType(HardwarePanel), findsNothing);
    expect(find.byType(StudioScreen), findsOneWidget);

    // Dock again, then close via Pads nav: hardware panel remains.
    await tester.tap(find.byKey(const ValueKey('studio-dock-toggle')));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.byKey(const ValueKey('studio-nav-pads')));
    await tester.pump(const Duration(milliseconds: 40));
    expect(
        find.byKey(const ValueKey('desktop-hardware-panel')), findsOneWidget);
    expect(find.byKey(const ValueKey('tracker-cell-A-0-0')), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('notifications stay inside their block and fullscreen exits',
      (tester) async {
    const channel = MethodChannel('noel/window');
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'setFullscreen') {
        return call.arguments['value'] as bool;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend, size: const Size(1180, 996));

    // Dock Studio to the right of the sampler panel.
    await tester.tap(find.byKey(const ValueKey('hw-data-tab')));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.byKey(const ValueKey('studio-dock-toggle')));
    await tester.pump(const Duration(milliseconds: 80));

    final studioRect = tester.getRect(find.byType(StudioScreen));
    final panelRect =
        tester.getRect(find.byKey(const ValueKey('desktop-hardware-panel')));

    Rect snackRect() => tester.getRect(find
        .descendant(of: find.byType(SnackBar), matching: find.byType(Material))
        .first);

    // Studio notification (dice) stays inside the Studio block.
    await tester.tap(find.byKey(const ValueKey('studio-dice-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final studioSnack = snackRect();
    expect(studioSnack.left, greaterThanOrEqualTo(studioRect.left - 1));
    expect(studioSnack.right, lessThanOrEqualTo(studioRect.right + 1));
    expect(studioSnack.width, lessThanOrEqualTo(studioRect.width));
    await tester.pump(const Duration(seconds: 3));

    // Panel notification (committo) stays inside the sampler block.
    await tester.tap(find.byKey(const ValueKey('hw-committo')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final panelSnack = snackRect();
    expect(panelSnack.left, greaterThanOrEqualTo(panelRect.left - 1));
    expect(panelSnack.right, lessThanOrEqualTo(panelRect.right + 1));
    expect(panelSnack.width, lessThanOrEqualTo(panelRect.width));
    await tester.pump(const Duration(seconds: 3));

    // Native fullscreen state shows an on-screen exit button; tap exits.
    final fullscreenOn = const StandardMethodCodec()
        .encodeMethodCall(const MethodCall('fullscreenChanged', true));
    final fullscreenOff = const StandardMethodCodec()
        .encodeMethodCall(const MethodCall('fullscreenChanged', false));
    await messenger.handlePlatformMessage('noel/window', fullscreenOn, (_) {});
    await tester.pump(const Duration(milliseconds: 30));
    final exitBtn = find.byKey(const ValueKey('exit-fullscreen'));
    expect(exitBtn, findsOneWidget);

    await tester.tap(exitBtn);
    await tester.pump(const Duration(milliseconds: 30));
    expect(
      calls.any(
          (c) => c.method == 'setFullscreen' && c.arguments['value'] == false),
      isTrue,
    );
    expect(exitBtn, findsNothing);

    // Esc exits fullscreen as well.
    await messenger.handlePlatformMessage('noel/window', fullscreenOn, (_) {});
    await tester.pump(const Duration(milliseconds: 30));
    expect(exitBtn, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 30));
    expect(exitBtn, findsNothing);
    await messenger.handlePlatformMessage('noel/window', fullscreenOff, (_) {});

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Scenes dice randomizes only the selected group with music',
      (tester) async {
    String sig(List<PatternEvent> events) =>
        (events.map((e) => '${e.pad}:${e.tick}').toList()..sort()).join(',');

    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);
    await tester.tap(find.byKey(const ValueKey('hw-data-tab')));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('Scenes'), findsWidgets);
    final dice = find.byKey(const ValueKey('studio-dice-button'));
    expect(dice, findsOneWidget);

    // First press: new random drums pattern for active group A, pushed to engine.
    await tester.tap(dice);
    await tester.pump(const Duration(milliseconds: 320));
    final first = backend.debugPattern(0);
    expect(first, isNotEmpty);
    expect(first.every((e) => e.pad >= 0 && e.pad < 12), isTrue);
    expect(first.every((e) => e.tick < 384), isTrue);
    // Musical drums: backbeat snare on 2 and 4 + 8th-note hats.
    expect(first.any((e) => e.pad == 4 && e.tick == 96), isTrue);
    expect(first.any((e) => e.pad == 4 && e.tick == 288), isTrue);
    expect(
        first
            .where((e) =>
                (e.pad == 8 || e.pad == 9 || e.pad == 10) && e.tick % 48 == 0)
            .length,
        greaterThanOrEqualTo(6));
    final firstSig = sig(first);

    // Second press: the parts (notes/tracks) actually change.
    await tester.tap(dice);
    await tester.pump(const Duration(milliseconds: 320));
    final second = backend.debugPattern(0);
    expect(sig(second), isNot(firstSig));

    // Long press stays on the selected group: B/C/D are untouched.
    final beforeB = sig(backend.debugPattern(1));
    final beforeC = sig(backend.debugPattern(2));
    final beforeD = sig(backend.debugPattern(3));
    await tester.longPress(dice);
    await tester.pump(const Duration(milliseconds: 320));
    expect(sig(backend.debugPattern(1)), beforeB);
    expect(sig(backend.debugPattern(2)), beforeC);
    expect(sig(backend.debugPattern(3)), beforeD);

    // Select group B: dice rewrites only B, group A stays unchanged.
    await tester.tap(find.byKey(const ValueKey('tracker-group-B')));
    await tester.pump(const Duration(milliseconds: 40));
    final aBefore = sig(backend.debugPattern(0));
    await tester.tap(dice);
    await tester.pump(const Duration(milliseconds: 320));
    final bAfter = backend.debugPattern(1);
    expect(bAfter, isNotEmpty);
    expect(bAfter.every((e) => e.pad >= 0 && e.pad < 12), isTrue);
    expect(bAfter.every((e) => e.tick < 384), isTrue);
    // Low / stabs: bass on the pulse + a chord stab later in the bar.
    expect(bAfter.any((e) => e.pad <= 1 && e.tick == 0), isTrue);
    expect(bAfter.any((e) => e.pad >= 4 && e.pad <= 9), isTrue);
    expect(sig(backend.debugPattern(0)), aBefore);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Library shows button guide with minus/plus description',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend, size: const Size(1180, 996));
    await tester.tap(find.byKey(const ValueKey('hw-data-tab')));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.byKey(const ValueKey('studio-nav-library')));
    await tester.pump(const Duration(milliseconds: 40));
    final guide = find.byKey(const ValueKey('button-guide'));
    await tester.scrollUntilVisible(
      guide,
      300,
      scrollable: find.descendant(
        of: find.byType(StudioScreen),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pump(const Duration(milliseconds: 40));
    expect(guide, findsOneWidget);
    expect(find.text('minus / plus'), findsOneWidget);
    expect(
        find.textContaining('Центральные контекстные кнопки'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('random sample distribution works from Studio and RAND page',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend, size: const Size(1180, 996));

    // Studio Samples: randomize Group A (12 distinct samples), then all 48.
    await tester.tap(find.byKey(const ValueKey('hw-data-tab')));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.byKey(const ValueKey('studio-nav-samples')));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tap(find.byKey(const ValueKey('samples-random-group-0')));
    await tester.pump(const Duration(milliseconds: 320));
    final groupA = [
      for (var p = 0; p < 12; p++) backend.debugAssignedSample(0, p)
    ];
    expect(groupA.where((id) => id != null).length, 12);
    expect(groupA.toSet().length, 12);

    // Section D randomizes within its KITS/Foley sample bank (12 distinct).
    final randomD = find.byKey(const ValueKey('samples-random-group-3'));
    await tester.scrollUntilVisible(
      randomD,
      260,
      scrollable: find.descendant(
        of: find.byType(StudioScreen),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tap(randomD);
    await tester.pump(const Duration(milliseconds: 320));
    await tester.pump(const Duration(milliseconds: 60));
    final groupD = [
      for (var p = 0; p < 12; p++) backend.debugAssignedSample(3, p)!
    ];
    expect(groupD.toSet().length, 12);
    for (final id in groupD) {
      expect((id >= 156 && id <= 220) || (id >= 1001 && id <= 1005), isTrue,
          reason: 'section D sample $id must come from KITS/Foley bank');
    }

    await tester.tap(find.byKey(const ValueKey('samples-random-all')));
    await tester.pump(const Duration(milliseconds: 320));
    for (var g = 0; g < 4; g++) {
      for (var p = 0; p < 12; p++) {
        expect(backend.debugAssignedSample(g, p), isNotNull,
            reason: 'group $g pad $p should be assigned');
      }
    }

    // Panel: edito -> RAND page, scope ALL / ANY, pad tap randomizes.
    await tester.tap(find.byKey(const ValueKey('studio-nav-pads')));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tap(find.byKey(const ValueKey('hw-edito')));
    await tester.pump(const Duration(milliseconds: 30));
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byKey(const ValueKey('hw-plus')));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(find.textContaining('EDIT RAND A CAT'), findsWidgets);
    await tester.drag(
        find.byKey(const ValueKey('hw-tempo-knob')), const Offset(0, -34));
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.textContaining('EDIT RAND ALL CAT'), findsWidgets);
    await tester.drag(
        find.byKey(const ValueKey('hw-knob-y')), const Offset(0, -20));
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.textContaining('EDIT RAND ALL ANY'), findsWidgets);
    final pad = find.byKey(const ValueKey('pad-A-0'));
    final g = await tester.startGesture(tester.getCenter(pad));
    await tester.pump(const Duration(milliseconds: 20));
    await g.up();
    await tester.pump(const Duration(milliseconds: 320));

    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpWidget(const SizedBox());
  });

  test('section D is a complete set of 12 distinct factory samples', () {
    final catalog = loadSampleCatalog('../../content/factory_pack');
    final byId = {for (final e in catalog) e.id: e};
    final groupD = starterKit[3];
    expect(groupD.length, 12);
    expect(groupD.map((p) => p.sampleId).toSet().length, 12,
        reason: 'section D pads must use 12 distinct samples');
    for (final pad in groupD) {
      final entry = byId[pad.sampleId];
      expect(entry, isNotNull,
          reason:
              'section D pad ${pad.number} (${pad.name}) missing from pack');
      expect(entry!.name.trim(), isNotEmpty);
    }
    expect(
        groupD.where((p) => p.sampleId >= 1001 && p.sampleId <= 1005).length, 5,
        reason: 'section D includes all 5 KITS');
    expect(
        groupD.where((p) => p.sampleId >= 156 && p.sampleId <= 220).length, 7,
        reason: 'section D includes 7 SFX/Foley samples');
  });

  testWidgets('Studio library shows all 225 samples and assigns to target pad',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend,
        size: const Size(1180, 996), packDir: '../../content/factory_pack');

    await tester.tap(find.byKey(const ValueKey('hw-data-tab')));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.byKey(const ValueKey('studio-nav-samples')));
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('LIBRARY · 225'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('samples-view-library')));
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('DRUMS · 69'), findsWidgets);

    // Bank chips switch sample banks on the fly without scrolling all 225.
    await tester.tap(find.byKey(const ValueKey('samples-bank-kits')));
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('KITS · 5'), findsWidgets);
    expect(find.byKey(const ValueKey('library-sample-1001')), findsOneWidget);
    expect(find.byKey(const ValueKey('library-sample-1')), findsNothing);

    // Target pad selector switches group and pad directly inside Studio.
    await tester.tap(find.byKey(const ValueKey('samples-target-group-C')));
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.textContaining('TARGET  C · 7'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('samples-target-pad-next')));
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.textContaining('TARGET  C · 8'), findsOneWidget);

    // Assign KIT 1001 to target pad C · 8.
    await tester.tap(find.byKey(const ValueKey('library-sample-1001')));
    await tester.pump(const Duration(milliseconds: 60));
    expect(backend.debugAssignedSample(2, 1), 1001);
    expect(find.textContaining('TARGET  C · 8 · NOEL KIT 001'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 320));
    await tester.pumpWidget(const SizedBox());
  });

  test('factory catalog contains all 220 ROM + 5 KITS samples', () {
    final catalog = loadSampleCatalog('../../content/factory_pack');
    expect(catalog.length, 225);
    final ids = catalog.map((e) => e.id).toSet();
    for (var id = 1; id <= 220; id++) {
      expect(ids.contains(id), isTrue, reason: 'missing ROM sample $id');
    }
    for (var id = 1001; id <= 1005; id++) {
      expect(ids.contains(id), isTrue, reason: 'missing KIT sample $id');
    }
  });

  testWidgets('shows fatal error screen when engine cannot start',
      (tester) async {
    final backend = FakeSamplerBackend(startError: 'boom: library missing');
    await _pumpApp(tester, backend);
    expect(find.text('ENGINE OFFLINE'), findsOneWidget);
    expect(find.textContaining('boom: library missing'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('segment display width grows with digit count', () {
    expect(SegmentDisplay.widthFor('120.0', 50),
        greaterThan(SegmentDisplay.widthFor('12', 50)));
  });

  testWidgets(
      'waveform editor shows peaks, normalize, reverse, rename, live chop',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);
    await tester.tap(find.byKey(const ValueKey('hw-exemp')));
    await tester.pump(const Duration(milliseconds: 20));
    final pad = find.byKey(const ValueKey('pad-A-0'));
    final g = await tester.startGesture(tester.getCenter(pad));
    await tester.pump(const Duration(milliseconds: 30));
    await g.up();
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.text('USER 221'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('hw-data-tab')));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.byKey(const ValueKey('studio-nav-samples')));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.byKey(const ValueKey('samples-wave-btn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('WAVEFORM'), findsOneWidget);
    expect(find.byKey(const ValueKey('wave-preview')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('wave-normalize')));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tap(find.byKey(const ValueKey('wave-reverse')));
    await tester.pump(const Duration(milliseconds: 40));
    expect(
        backend.debugTransformOps,
        containsAll([
          [221, 0],
          [221, 1]
        ]));

    final cut = find.byKey(const ValueKey('wave-live-chop'));
    final hold = await tester.startGesture(tester.getCenter(cut));
    await tester.pump(const Duration(milliseconds: 160));
    await hold.up();
    await tester.pump(const Duration(milliseconds: 60));
    expect(backend.debugChopSampleLiveCalls, 1);
    expect(backend.debugLastChopSampleFraction, greaterThan(0.02));

    await tester.enterText(
        find.byKey(const ValueKey('wave-name')), 'MY SAMPLE');
    await tester.tap(find.byKey(const ValueKey('wave-save-name')));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.textContaining('MY SAMPLE'), findsWidgets);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('beat-chop passes BPM and slices to backend', (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);
    await tester.tap(find.byKey(const ValueKey('hw-data-tab')));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.byKey(const ValueKey('studio-nav-samples')));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.text('48 pads'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('sample-chop-slices')), '4');
    await tester.enterText(find.byKey(const ValueKey('sample-chop-bpm')), '90');
    await tester.enterText(
        find.byKey(const ValueKey('sample-import-path')), '/tmp/demo.wav');
    await tester.tap(find.byKey(const ValueKey('sample-beat-chop-btn')));
    await tester.pump(const Duration(milliseconds: 40));
    expect(backend.debugChopBeatCalls, 1);
    expect(backend.debugLastChopBeatBpm, 90);
    expect(backend.debugLastChopBeatSlices, 4);
    expect(find.textContaining('Beat-chop'), findsWidgets);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('projects/scenes sheet, scene commit and bounce export',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);
    await tester.tap(find.byKey(const ValueKey('hw-data-tab')));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('Scenes'), findsWidgets);

    await tester.tap(find.text('Scene 01'));
    await tester.pumpAndSettle();
    expect(find.text('Projects & Scenes'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('scene-commit-btn')));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.byKey(const ValueKey('scene-slot-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('scene-slot-3')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('project-close-btn')));
    await tester.pumpAndSettle();
    expect(find.text('Scene 02'), findsWidgets);

    await tester.tap(find.text('Scene 02'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('project-slot-2')));
    await tester.pump(const Duration(milliseconds: 80));
    expect(backend.readTelemetry().tempoCentiBpm, 10800);
    await tester.tap(find.byKey(const ValueKey('project-close-btn')));
    await tester.pumpAndSettle();
    expect(find.text('Scene 01'), findsWidgets);

    await tester.tap(find.text('Bounce').first);
    await tester.pumpAndSettle();
    expect(find.text('Bounce · Export'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bounce-export-btn')));
    await tester.pump(const Duration(milliseconds: 80));
    expect(backend.debugBounceCalls, 1);
    expect(backend.debugBounceBars, 4);
    expect(find.textContaining('Bounce saved'), findsWidgets);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('sample mode records from input on pad hold', (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);
    await tester.tap(find.byKey(const ValueKey('hw-exemp')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('SAMPLE LR'), findsWidgets);

    final pad = find.byKey(const ValueKey('pad-A-3'));
    final g = await tester.startGesture(tester.getCenter(pad));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugCaptureStarts, 1);
    expect(backend.debugLastCaptureSource, 0);
    expect(find.textContaining('SAMPLE REC'), findsWidgets);
    await g.up();
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugStopCaptureCalls, 1);
    expect(backend.debugLastCaptureId, 221);
    expect(find.text('USER 221'), findsOneWidget);
    expect(find.textContaining('Sampled'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('systema expands time signatures, arp octaves and MIDI clock',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);
    await tester.tap(find.byKey(const ValueKey('hw-systema')));
    await tester.pumpAndSettle();
    await tester
        .ensureVisible(find.byKey(const ValueKey('system-timesig-7-8')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('system-timesig-7-8')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugTimeSigNum, 7);
    expect(backend.debugTimeSigDen, 8);

    await tester.ensureVisible(find.byKey(const ValueKey('system-arp-oct-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('system-arp-oct-2')));
    await tester.pump(const Duration(milliseconds: 20));

    await tester
        .ensureVisible(find.byKey(const ValueKey('system-midi-clock-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('system-midi-clock-2')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(backend.debugMidiClockMode, 2);
    await tester
        .ensureVisible(find.byKey(const ValueKey('system-necto-len-4')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('system-necto-len-4')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(backend.debugNectoLength, 4.0);
    Navigator.of(tester.element(find.text('System · Settings'))).pop();
    await tester.pumpAndSettle();

    // Clock OUT emits transport start and 24 PPQN ticks while playing.
    await tester.tap(find.byKey(const ValueKey('hw-fabula')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(backend.debugMidiTransportSent, contains(0));
    expect(backend.debugMidiClockTicks, greaterThan(0));
    await tester.tap(find.byKey(const ValueKey('hw-fabula')));
    await tester.pump(const Duration(milliseconds: 40));
    expect(backend.debugMidiTransportSent, contains(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('sampling dialog supports slices count and live chop',
      (tester) async {
    final backend = FakeSamplerBackend();
    await _pumpApp(tester, backend);
    await tester.tap(find.byKey(const ValueKey('hw-data-tab')));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.byKey(const ValueKey('studio-nav-samples')));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.text('48 pads'));
    await tester.pumpAndSettle();
    expect(find.text('Sample import / auto-chop'), findsOneWidget);
    await tester.enterText(
        find.byKey(const ValueKey('sample-chop-slices')), '4');
    await tester.enterText(
        find.byKey(const ValueKey('sample-import-path')), '/tmp/demo.wav');
    await tester.tap(find.byKey(const ValueKey('sample-chop-btn')));
    await tester.pump(const Duration(milliseconds: 40));
    expect(backend.debugLastChopCount, 4);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(const SizedBox());
  });
}
