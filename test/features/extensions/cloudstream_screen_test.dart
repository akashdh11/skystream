// The plain host's screen (plan 2F-10, D7; Rulings 2F-12 and 2F-66), in the
// kit's window (`showNfWindow`; plan 6D-R10). Its top window, which alone takes
// taps and the focus; the error of the last action; a spinner until the first
// window comes; and the ways out of it, on every device and whatever the plugin
// does: × asks, "Force close" ends it three seconds later, Back and Esc are the
// button while there is one window, and in the full screen two Backs are always
// enough. The rules alone are in `cloudstream_screen_controller_test.dart`, and
// the frame alone in the kit's `nf_window_test.dart`.
//
// The screen opens as the app opens it, through `showCloudStreamScreen`, on a
// page of `pumpAppScreen`. The spinner turns for ever (`NfSpinner`), so a
// screen that shows one is pumped for a set time, never settled. The goldens
// skip off Linux (skipGoldens); the kit-goldens workflow draws their masters,
// on Linux. Right to left is the locale Arabic (1E Ruling 30).
import 'dart:async' show unawaited;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/semantics.dart' show debugSemanticsDisableAnimations;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:nightfall/nightfall.dart'
    show
        NfButton,
        NfFullScreenSurface,
        NfInteractive,
        NfSheetSurface,
        NfSpinner;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CloudStreamUiSession,
        CloudStreamUiWindow,
        ExtensionFailed,
        ExtensionTimedOut;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press, skipGoldens;
import 'package:skystream/features/extensions/application/cloudstream_screen_controller.dart'
    show cloudStreamPatience;
import 'package:skystream/features/extensions/presentation/show_cloudstream_screen.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/app_golden.dart';
import 'support/cloudstream_ui_fakes.dart';

const _page = ValueKey<String>('page');

const _plugin = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/Verse');

/// Whether the screen [_open] opened has returned.
final class _Shown {
  bool returned = false;
}

/// Opens [session]'s screen through `showCloudStreamScreen`, on a page laid
/// out like [preset], in [locale], and lets its entrance run.
Future<_Shown> _open(
  WidgetTester tester,
  CloudStreamUiSession session, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  bool reduceMotion = false,
}) async {
  await pumpAppScreen(
    tester,
    const SizedBox.expand(key: _page),
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
  );
  final shown = _Shown();
  unawaited(
    showCloudStreamScreen(
      tester.element(find.byKey(_page)),
      session,
    ).then((_) => shown.returned = true),
  );
  await _run(tester);
  return shown;
}

/// Runs half a second of frames: an overlay's entrance or exit, and a focus
/// handed after it. Never settled: a spinner turns for ever.
Future<void> _run(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// A session of a plugin named Made-up Films, showing [windows], as the engine's
/// JSON gives them.
CloudStreamUiSession _session(
  FakeUiApi api,
  List<Map<String, Object?>> windows,
) {
  final session = CloudStreamUiSession.test(
    api,
    plugin: _plugin,
    name: 'Made-up Films',
    windows: [for (final json in windows) CloudStreamUiWindow.fromJson(json)],
  );
  addTearDown(session.dispose);
  return session;
}

/// The button that ends a screen by force.
Finder get _forceClose => find.widgetWithText(NfButton, 'Force close');

/// A button of a window: [id], saying [text].
Map<String, Object?> _button(int id, String text) => {
  'id': id,
  'kind': 'button',
  'text': text,
  'tappable': true,
};

/// The settings window of the goldens and the D-pad: a heading, a toggle row,
/// a field, a dropdown, a radio, a slider and Save.
Map<String, Object?> _settings() => windowJson(
  'w1',
  column(1, [
    textNode(10, 'Streaming settings', heading: true),
    {
      'id': 2,
      'kind': 'checkbox',
      'text': 'Second provider',
      'checked': true,
      'tappable': true,
    },
    {'id': 3, 'kind': 'field', 'text': '', 'hint': 'Paste a token'},
    {
      'id': 4,
      'kind': 'dropdown',
      'options': ['480p', '720p', '1080p'],
      'selected': 0,
    },
    {'id': 5, 'kind': 'radio', 'text': 'Fast', 'tappable': true},
    {'id': 6, 'kind': 'slider', 'value': 30, 'max': 60},
    {'id': 9, 'kind': 'button', 'text': 'Save', 'tappable': true},
  ]),
);

void main() {
  setUpAll(loadAppTestFonts);

  late FakeUiApi api;
  setUp(() => api = FakeUiApi());

  testWidgets('the screen shows its top window under a Close, and that '
      'window alone; once it goes, the one under it is back', (tester) async {
    final session = _session(api, [
      windowJson('w1', textNode(1, 'Studios')),
      windowJson('w2', textNode(2, 'Pick a source')),
      windowJson('w3', {
        'id': 3,
        'kind': 'button',
        'text': 'OK',
        'tappable': true,
      }),
    ]);
    await _open(tester, session);
    expect(find.text('OK'), findsOneWidget);
    expect(find.text('Pick a source'), findsNothing);
    expect(find.text('Studios'), findsNothing);
    expect(iconButtonNamed('Close'), findsOneWidget);
    await tester.tap(find.widgetWithText(NfButton, 'OK'));
    await tester.pump();
    expect(api.sent, ['3 click null']);
    session.receive(uiEvent(1, [windowJson('w1', textNode(1, 'Studios'))]));
    await _run(tester);
    expect(find.text('Studios'), findsOneWidget);
    expect(find.text('OK'), findsNothing);
  });

  testWidgets('Back with one window is its Close: it asks the whole screen to '
      "close, one that can't be cancelled too, and stays until the plugin's "
      'screen ends', (tester) async {
    final session = _session(api, [
      windowJson('w1', textNode(1, 'Terms'), cancelable: false),
    ]);
    final shown = await _open(tester, session);
    await press(tester, 'B');
    await _run(tester);
    expect(api.sent, ['closeUi false']);
    expect(find.text('Terms'), findsOneWidget, reason: 'it stays');
    expect(shown.returned, isFalse);
    session.receive(uiClosed(1));
    await _run(tester);
    expect(find.text('Terms'), findsNothing);
    expect(shown.returned, isTrue);
  });

  testWidgets("Back with several windows sends the top one's `close`, as the "
      "plugin's own Back", (tester) async {
    final settings = windowJson('w1', textNode(1, 'Studios'));
    final session = _session(api, [
      settings,
      windowJson('w2', textNode(2, 'Pick a source')),
    ]);
    await _open(tester, session);
    await press(tester, 'B');
    expect(api.sent, ['2 close null']);
    session.receive(uiEvent(1, [settings]));
    await _run(tester);
    expect(find.text('Studios'), findsOneWidget, reason: 'the screen stays');
    await press(tester, 'B');
    expect(api.sent, ['2 close null', 'closeUi false']);
  });

  testWidgets('Esc on a desktop is Back too', (tester) async {
    final session = _session(api, [windowJson('w1', textNode(1, 'Terms'))]);
    await _open(tester, session, preset: FormFactorPreset.desktop);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _run(tester);
    expect(api.sent, ['closeUi false']);
    expect(find.text('Terms'), findsOneWidget);
  });

  for (final (name, key) in [
    ('Esc', LogicalKeyboardKey.escape),
    ('Enter on the button', LogicalKeyboardKey.enter),
  ]) {
    testWidgets('$name alone leaves a plugin that never answers, on a '
        'desktop', (tester) async {
      api.holdCloses = true;
      final session = _session(api, [windowJson('w1', textNode(1, 'Terms'))]);
      final shown = await _open(
        tester,
        session,
        preset: FormFactorPreset.desktop,
      );
      if (key == LogicalKeyboardKey.enter) {
        for (var i = 0; i < 4 && focusedStopId() != 'cs.close'; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
        expectFocus('cs.close');
      }
      await tester.sendKeyEvent(key);
      await tester.pump(cloudStreamPatience);
      await tester.pump();
      expect(_forceClose, findsOneWidget);
      await tester.sendKeyEvent(key);
      await _run(tester);
      expect(shown.returned, isTrue);
      expect(api.sent, ['closeUi false', 'closeUi true']);
      api.releaseCloses();
    });
  }

  testWidgets('Close asks the whole screen to close, and what its author does '
      'then is still seen', (tester) async {
    final session = _session(api, [
      windowJson('w1', textNode(1, 'Please wait'), cancelable: false),
      windowJson('w2', textNode(2, 'Still working'), cancelable: false),
    ]);
    final shown = await _open(tester, session);
    await tester.tap(iconButtonNamed('Close'));
    await _run(tester);
    expect(api.sent, ['closeUi false']);
    expect(find.text('Still working'), findsOneWidget);
    expect(shown.returned, isFalse);
    session.receive(uiClosed(1));
    await _run(tester);
    expect(find.text('Still working'), findsNothing);
    expect(shown.returned, isTrue);
  });

  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.tabletLandscape,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ]) {
    testWidgets('${preset.name}: a plugin that never answers keeps nobody: '
        'three seconds after Close, "Force close" takes its place, a screen '
        'reader is told, and within a second of its press the screen is '
        'gone', (tester) async {
      final kind = preset == FormFactorPreset.desktop
          ? PointerDeviceKind.mouse
          : PointerDeviceKind.touch;
      api.holdCloses = true;
      final session = _session(api, [
        windowJson('w1', textNode(1, 'Please wait'), cancelable: false),
      ]);
      final shown = await _open(tester, session, preset: preset);
      if (preset.isTv) {
        expectFocus('cs.close');
        await press(tester, 'O');
      } else {
        await tester.tap(iconButtonNamed('Close'), kind: kind);
      }
      await tester.pump(const Duration(milliseconds: 2800));
      expect(_forceClose, findsNothing, reason: 'it has its three seconds');
      expect(iconButtonNamed('Close'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
      expect(_forceClose, findsOneWidget);
      expect(iconButtonNamed('Close'), findsNothing);
      final semantics = tester.ensureSemantics();
      await tester.pump();
      expect(
        tester.getSemantics(_forceClose),
        isSemantics(label: 'Force close', isButton: true, isLiveRegion: true),
      );
      semantics.dispose();
      expect(find.text('Please wait'), findsOneWidget, reason: 'it stays');
      if (preset.isTv) {
        expectFocus('cs.close');
        await press(tester, 'O');
      } else {
        await tester.tap(_forceClose, kind: kind);
      }
      for (var i = 0; i < 9; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          iconButtonNamed('Close'),
          findsNothing,
          reason: 'the button keeps its face while the window goes',
        );
      }
      expect(find.text('Please wait'), findsNothing);
      expect(_forceClose, findsNothing);
      expect(shown.returned, isTrue);
      expect(session.closedReason, 'forced');
      expect(api.sent, ['closeUi false', 'closeUi true']);
      api.releaseCloses();
    });
  }

  testWidgets('Back is Close, and then "Force close", with no other key', (
    tester,
  ) async {
    api.holdCloses = true;
    final session = _session(api, [_settings()]);
    final shown = await _open(tester, session);
    await press(tester, 'B');
    await press(tester, 'B');
    expect(api.sent, ['closeUi false'], reason: 'asked once');
    await tester.pump(cloudStreamPatience);
    await press(tester, 'B');
    await _run(tester);
    expect(shown.returned, isTrue);
    expect(api.sent, ['closeUi false', 'closeUi true']);
    api.releaseCloses();
  });

  testWidgets('asked to close once more after a question, it keeps its overlay '
      'and its clock though a window comes that asks for the whole screen', (
    tester,
  ) async {
    api.holdCloses = true;
    final settings = windowJson('w1', textNode(1, 'Studios'));
    final question = windowJson('w2', textNode(2, 'Save first?'));
    final session = _session(api, [settings]);
    final shown = await _open(tester, session);
    await tester.tap(iconButtonNamed('Close'));
    session.receive(uiEvent(1, [settings, question]));
    await _run(tester);
    await tester.pump(cloudStreamPatience);
    expect(find.text('Save first?'), findsOneWidget);
    expect(_forceClose, findsNothing, reason: 'the question may take its time');
    await tester.tap(iconButtonNamed('Close'));
    await tester.pump(const Duration(seconds: 2));
    session.receive(
      uiEvent(1, [
        settings,
        question,
        windowJson('w3', textNode(3, 'One more thing'), fullScreen: true),
      ]),
    );
    await _run(tester);
    expect(find.byType(NfSheetSurface), findsOneWidget);
    expect(find.byType(NfFullScreenSurface), findsNothing);
    expect(find.text('One more thing'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600));
    expect(_forceClose, findsOneWidget, reason: 'three seconds after Close');
    await tester.tap(_forceClose);
    await _run(tester);
    expect(shown.returned, isTrue);
    api.releaseCloses();
  });

  testWidgets('asked to close, the full screen still shows the window that is '
      'left once the one that asked for it has gone', (tester) async {
    final settings = windowJson('w1', textNode(1, 'Studios'));
    final session = _session(api, [
      settings,
      windowJson('w2', textNode(2, 'Sign in'), fullScreen: true),
    ]);
    final shown = await _open(tester, session);
    await tester.tap(iconButtonNamed('Close'));
    session.receive(uiEvent(1, [settings]));
    await _run(tester);
    expect(find.byType(NfFullScreenSurface), findsOneWidget);
    expect(find.byType(NfSheetSurface), findsNothing);
    expect(find.text('Studios'), findsOneWidget, reason: 'not a black screen');
    session.receive(uiClosed(1));
    await _run(tester);
    expect(shown.returned, isTrue);
  });

  group('TV: out of the full screen by the remote alone', () {
    final game = windowJson('w1', textNode(1, 'Game'), fullScreen: true);
    final quit = windowJson(
      'w2',
      column(20, [textNode(21, 'Quit the game?'), _button(22, 'Yes')]),
    );

    testWidgets('with its question: Back raises it, and Back says yes', (
      tester,
    ) async {
      final session = _session(api, [game]);
      final shown = await _open(tester, session, preset: FormFactorPreset.tv);
      await press(tester, 'B');
      expect(api.sent, ['1 close null']);
      session.receive(uiEvent(1, [game, quit]));
      await _run(tester);
      expectFocus('cs.node.22');
      await press(tester, 'B');
      expect(api.sent, ['1 close null', 'closeUi false']);
      session.receive(uiClosed(1));
      await _run(tester);
      expect(shown.returned, isTrue);
    });

    testWidgets('without a question, and it swallows Back: it is gone within '
        'four seconds of the second', (tester) async {
      final session = _session(api, [game]);
      final shown = await _open(tester, session, preset: FormFactorPreset.tv);
      await press(tester, 'BB');
      expect(api.sent, ['1 close null', '1 close null']);
      await tester.pump(const Duration(milliseconds: 2500));
      expect(find.text('Game'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 500));
      await _run(tester);
      expect(find.text('Game'), findsNothing);
      expect(shown.returned, isTrue);
      expect(session.closedReason, 'forced');
    });

    testWidgets('with a dialog that was there before: Back closes that one, '
        'and two more end it', (tester) async {
      final session = _session(api, [game, quit]);
      final shown = await _open(tester, session, preset: FormFactorPreset.tv);
      await press(tester, 'B');
      expect(api.sent, ['20 close null']);
      session.receive(uiEvent(1, [game]));
      await _run(tester);
      await press(tester, 'BB');
      expect(api.sent, ['20 close null', '1 close null', '1 close null']);
      await tester.pump(cloudStreamPatience);
      await _run(tester);
      expect(shown.returned, isTrue);
    });

    testWidgets('a window that asks for no full screen, and hangs: Back twice '
        'ends it too', (tester) async {
      api.holdCloses = true;
      final session = _session(api, [_settings()]);
      final shown = await _open(tester, session, preset: FormFactorPreset.tv);
      await press(tester, 'BB');
      expect(api.sent, ['closeUi false']);
      await tester.pump(cloudStreamPatience);
      await _run(tester);
      expect(shown.returned, isTrue);
      expect(session.closedReason, 'forced');
      api.releaseCloses();
    });

    testWidgets('↑ from a dialog over the game gets to Close, which it does '
        'not cover', (tester) async {
      final session = _session(api, [game, quit]);
      await _open(tester, session, preset: FormFactorPreset.tv);
      expectFocus('cs.node.22');
      await press(tester, 'U');
      expectFocus('cs.close');
      await press(tester, 'O');
      expect(api.sent, ['closeUi false']);
    });
  });

  testWidgets('TV: the focus waits on Close for the first control, and goes to '
      'it as it comes, unless the person has moved it by then', (tester) async {
    final session = _session(api, const []);
    await pumpAppScreen(
      tester,
      const SizedBox.expand(key: _page),
      preset: FormFactorPreset.tv,
    );
    unawaited(
      showCloudStreamScreen(tester.element(find.byKey(_page)), session),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await _run(tester);
    expectFocus('cs.close');
    session.receive(uiEvent(1, [_settings()]));
    await _run(tester);
    expectFocus('cs.node.2');
    // One more window, with nothing in it to stand on yet, and then with two.
    Map<String, Object?> later(List<Map<String, Object?>> children) =>
        windowJson('w2', column(30, children));
    session.receive(uiEvent(1, [_settings(), later([])]));
    await _run(tester);
    expectFocus('cs.close');
    session.receive(
      uiEvent(1, [
        _settings(),
        later([_button(31, 'One'), _button(32, 'Two')]),
      ]),
    );
    await _run(tester);
    expectFocus('cs.node.31');
    await press(tester, 'D');
    expectFocus('cs.node.32');
    session.receive(
      uiEvent(1, [
        _settings(),
        later([_button(31, 'One'), _button(32, 'Two'), _button(33, 'Three')]),
      ]),
    );
    await _run(tester);
    // The person moved it there.
    expectFocus('cs.node.32');
  });

  testWidgets('a screen that ends shows no spinner as it goes (M5)', (
    tester,
  ) async {
    final session = _session(api, [windowJson('w1', textNode(1, 'Studios'))]);
    await _open(tester, session);
    session.receive(uiClosed(1));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 30));
      expect(find.byType(NfSpinner), findsNothing, reason: 'frame $i');
    }
  });

  testWidgets("a screen that ends while its dropdown's menu is open takes "
      'the menu away with it (M1)', (tester) async {
    final session = _session(api, [
      windowJson('w1', {
        'id': 4,
        'kind': 'dropdown',
        'options': ['480p', '720p'],
        'selected': 0,
      }),
    ]);
    final shown = await _open(tester, session);
    await tester.tap(
      find.ancestor(
        of: find.text('480p'),
        matching: find.byType(NfInteractive),
      ),
    );
    await _run(tester);
    expect(find.text('720p'), findsOneWidget, reason: 'the menu is open');
    session.receive(uiClosed(1));
    await _run(tester);
    expect(find.text('720p'), findsNothing);
    expect(find.text('480p'), findsNothing);
    expect(find.byType(NfSheetSurface), findsNothing);
    expect(shown.returned, isTrue);
  });

  testWidgets('a second Close, before the screen has gone, sends nothing '
      'more', (tester) async {
    final session = _session(api, [windowJson('w1', textNode(1, 'Studios'))]);
    await _open(tester, session);
    // Both in one frame: the screen has not built again in between.
    await tester.tap(iconButtonNamed('Close'));
    await tester.tap(iconButtonNamed('Close'));
    await tester.pump();
    expect(api.sent, ['closeUi false']);
    session.receive(uiClosed(1));
    await _run(tester);
  });

  testWidgets("an action the plugin failed on is said in words, redacted, "
      'until an action succeeds', (tester) async {
    final session = _session(api, [windowJson('w1', textNode(1, 'Studios'))]);
    await _open(tester, session);
    api.failing = const ExtensionFailed(
      _plugin,
      'GET https://site.test/a?token=supersecret was refused',
    );
    await session.act(1, 'click');
    await tester.pump();
    final error = find.textContaining("The extension didn't take that: ");
    expect(error, findsOneWidget);
    expect(find.textContaining('supersecret'), findsNothing);
    final semantics = tester.ensureSemantics();
    try {
      expect(tester.getSemantics(error), isSemantics(isLiveRegion: true));
    } finally {
      semantics.dispose();
    }
    api.failing = null;
    await session.act(1, 'click');
    await tester.pump();
    expect(error, findsNothing);
  });

  testWidgets("a failure that is not the plugin's own is said in the app's "
      'words, never in its English message', (tester) async {
    final session = _session(api, [windowJson('w1', textNode(1, 'Studios'))]);
    await _open(tester, session, locale: const Locale('hi'));
    api.failing = const ExtensionTimedOut(_plugin, Duration(seconds: 20));
    await session.act(1, 'click');
    await tester.pump();
    final hindi = AppLocalizations.of(tester.element(find.text('Studios')))!;
    expect(
      find.text(hindi.extensionSheetError(hindi.extFaultTimeout('other', ''))),
      findsOneWidget,
    );
    expect(find.textContaining('did not answer'), findsNothing);
  });

  testWidgets('a screen with no window yet shows a spinner that says it is '
      'loading, and its window once it comes', (tester) async {
    final session = _session(api, const []);
    await pumpAppScreen(tester, const SizedBox.expand(key: _page));
    unawaited(
      showCloudStreamScreen(tester.element(find.byKey(_page)), session),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(NfSpinner), findsNothing, reason: 'it waits first');
    await tester.pump(const Duration(seconds: 1));
    await _run(tester);
    final spinner = tester.widget<NfSpinner>(find.byType(NfSpinner));
    expect(spinner.semanticLabel, 'Loading…');
    session.receive(uiEvent(1, [windowJson('w1', textNode(1, 'Studios'))]));
    await _run(tester);
    expect(find.byType(NfSpinner), findsNothing);
    expect(find.text('Studios'), findsOneWidget);
  });

  testWidgets('the screen is named by its plugin for a screen reader, and '
      'its Close by the app', (tester) async {
    final session = _session(api, [windowJson('w1', textNode(1, 'Studios'))]);
    final semantics = tester.ensureSemantics();
    try {
      await _open(tester, session);
      expect(
        tester.getSemantics(find.text('Made-up Films')),
        isSemantics(label: 'Made-up Films', isHeader: true, namesRoute: true),
      );
      expect(
        tester.getSemantics(iconButtonNamed('Close')),
        isSemantics(label: 'Close', isButton: true, hasTapAction: true),
      );
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('TV: focus starts on the first control of the window, the '
      'D-pad goes down through every kind to Save, which OK clicks, and Up '
      'from the top reaches Close', (tester) async {
    final session = _session(api, [_settings()]);
    await _open(tester, session, preset: FormFactorPreset.tv);
    expectFocus('cs.node.2');
    await press(tester, 'DDDD');
    expectFocus('cs.node.6.less');
    await press(tester, 'D');
    expectFocus('cs.node.9');
    expect(api.sent, isEmpty, reason: 'passing the slider moves nothing');
    await press(tester, 'O');
    expect(api.sent, ['9 click null']);
    // Up through the window to its first control, and once more to Close.
    await press(tester, 'UUUUUUU');
    expectFocus('cs.close');
  });

  for (final fullScreen in [false, true]) {
    testWidgets('TV: a part of the window that goes with the focus in it and '
        'comes back leaves the control that has the focus in sight'
        '${fullScreen ? ', in the full screen too' : ''}', (tester) async {
      Map<String, Object?> window({required bool isWhole}) => windowJson(
        'w1',
        column(1, [
          if (isWhole)
            column(2, [
              for (var i = 0; i < 24; i++) _button(20 + i, 'Line $i'),
            ]),
          _button(9, 'Done'),
        ]),
        fullScreen: fullScreen,
      );
      final session = _session(api, [window(isWhole: true)]);
      await _open(tester, session, preset: FormFactorPreset.tv);
      await press(tester, 'DD');
      expectFocus('cs.node.22');

      session.receive(uiEvent(1, [window(isWhole: false)]));
      await _run(tester);
      expectFocus('cs.node.9');
      session.receive(uiEvent(1, [window(isWhole: true)]));
      await _run(tester);
      expectFocus('cs.node.9');
      final view = tester.getRect(
        find.ancestor(of: find.text('Done'), matching: find.byType(Scrollable)),
      );
      final done = tester.getRect(find.widgetWithText(NfButton, 'Done'));
      expect(done.top, greaterThanOrEqualTo(view.top));
      expect(done.bottom, lessThanOrEqualTo(view.bottom));
    });
  }

  for (final preset in [FormFactorPreset.phonePortrait, FormFactorPreset.tv]) {
    testWidgets('${preset.name}: a finger that scrolled is left where it is as '
        'the window gets longer', (tester) async {
      Map<String, Object?> window(int lines) => windowJson(
        'w1',
        column(1, [for (var i = 0; i < lines; i++) _button(20 + i, 'Line $i')]),
      );
      final session = _session(api, [window(24)]);
      await _open(tester, session, preset: preset);
      final list = find.ancestor(
        of: find.text('Line 0'),
        matching: find.byType(Scrollable),
      );
      await tester.drag(list, const Offset(0, -300));
      await _run(tester);
      final offset = tester.state<ScrollableState>(list).position.pixels;
      expect(offset, greaterThan(200));
      session.receive(uiEvent(1, [window(30)]));
      await _run(tester);
      expect(tester.state<ScrollableState>(list).position.pixels, offset);
    });
  }

  testWidgets("TV: OK opens a dropdown in the kit's panel, and OK on an "
      'option picks it', (tester) async {
    final session = _session(api, [_settings()]);
    await _open(tester, session, preset: FormFactorPreset.tv);
    await press(tester, 'DD');
    expectFocus('cs.node.4');
    await press(tester, 'O');
    await _run(tester);
    await press(tester, 'D');
    await press(tester, 'O');
    await _run(tester);
    expect(api.sent, ['4 select 1']);
  });

  testWidgets('TV: a window that comes on top takes the focus, and the one '
      'under it gets it back where it was once that one goes', (tester) async {
    final settings = _settings();
    final session = _session(api, [settings]);
    await _open(tester, session, preset: FormFactorPreset.tv);
    await press(tester, 'D');
    expectFocus('cs.node.3');
    session.receive(
      uiEvent(1, [
        settings,
        windowJson('w2', {
          'id': 20,
          'kind': 'row',
          'children': [
            {'id': 21, 'kind': 'button', 'text': 'Yes', 'tappable': true},
            {'id': 22, 'kind': 'button', 'text': 'No', 'tappable': true},
          ],
        }),
      ]),
    );
    await _run(tester);
    expectFocus('cs.node.21');
    session.receive(uiEvent(1, [settings]));
    await _run(tester);
    expectFocus('cs.node.3');
  });

  testWidgets('right to left, Close is at the end edge, the left', (
    tester,
  ) async {
    Future<double> closeX(Locale? locale) async {
      final session = _session(api, [windowJson('w1', textNode(1, 'Studios'))]);
      await _open(tester, session, locale: locale);
      final l10n = lookupAppLocalizations(locale ?? const Locale('en'));
      return tester.getCenter(iconButtonNamed(l10n.extensionSheetClose)).dx;
    }

    expect(await closeX(null), greaterThan(195));
    expect(await closeX(const Locale('ar')), lessThan(195));
  });

  for (final reduceMotion in [true, false]) {
    testWidgets('Reduce Motion $reduceMotion: the sheet '
        '${reduceMotion ? 'fades in where it rests' : 'rises as it enters'}, '
        'and works the same', (tester) async {
      // The app reads Reduce Motion from the platform, as a device does.
      debugSemanticsDisableAnimations = false;
      addTearDown(() => debugSemanticsDisableAnimations = null);
      final session = _session(api, [
        windowJson('w1', {
          'id': 1,
          'kind': 'button',
          'text': 'Save',
          'tappable': true,
        }),
      ]);
      await pumpAppScreen(
        tester,
        const SizedBox.expand(key: _page),
        reduceMotion: reduceMotion,
      );
      unawaited(
        showCloudStreamScreen(tester.element(find.byKey(_page)), session),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      final entering = tester.getTopLeft(find.byType(NfSheetSurface)).dy;
      await _run(tester);
      final resting = tester.getTopLeft(find.byType(NfSheetSurface)).dy;
      expect(entering == resting, reduceMotion);
      await tester.tap(find.widgetWithText(NfButton, 'Save'));
      await tester.pump();
      expect(api.sent, ['1 click null']);
    });
  }

  for (final preset in FormFactorPreset.values) {
    for (final (name, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
      testWidgets('golden: a settings screen, ${preset.name}, $name', (
        tester,
      ) async {
        final session = _session(api, [_settings()]);
        await _open(tester, session, preset: preset, locale: locale);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'goldens/cloudstream_screen_${preset.name}_$name.png',
          ),
        );
      }, skip: skipGoldens);
    }
  }
}
