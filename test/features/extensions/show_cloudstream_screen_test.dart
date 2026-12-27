// How the plain host presents a CloudStream plugin's screen (plan 2F-10, D7;
// Rulings 2F-12 and 2F-66): `showCloudStreamScreen` waits for the screen's
// first windows, opens the kit's window (`showNfWindow`; plan 6D-R10): a sheet
// or a dialog, or the whole screen on a TV and wherever a window asks for it,
// follows the windows from one to the other with the same session, and returns
// once the screen has ended. An overlay that goes without the screen ending (the
// app took it away) force-ends the screen, and every wait for the end is
// bounded: an engine whose plugin blocks its main thread may never answer.
import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfButton,
        NfDialogSurface,
        NfFullScreenSurface,
        NfSheetSurface,
        NfTextField;
import 'package:sky_extensions/sky_extensions.dart'
    show CloudStreamUiSession, CloudStreamUiWindow;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press;
import 'package:skystream/features/extensions/presentation/cloudstream_screen.dart';
import 'package:skystream/features/extensions/presentation/show_cloudstream_screen.dart';

import '../../support/app_golden.dart';
import 'support/cloudstream_ui_fakes.dart';

const _page = ValueKey<String>('page');

/// Whether the screen [_open] opened has returned.
final class _Shown {
  bool returned = false;
}

/// A session named Verse, showing [windows], as the engine's JSON gives them.
CloudStreamUiSession _session(
  FakeUiApi api,
  List<Map<String, Object?>> windows,
) {
  final session = CloudStreamUiSession.test(
    api,
    name: 'Verse',
    windows: [for (final json in windows) CloudStreamUiWindow.fromJson(json)],
  );
  addTearDown(session.dispose);
  return session;
}

/// Opens [session]'s screen on a page laid out like [preset], and lets the
/// overlay's entrance run.
Future<_Shown> _open(
  WidgetTester tester,
  CloudStreamUiSession session, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
}) async {
  await pumpAppScreen(
    tester,
    const SizedBox.expand(key: _page),
    preset: preset,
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

/// Runs half a second of frames: an overlay's entrance or exit.
Future<void> _run(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// A window [id] saying [text], full screen when [fullScreen].
Map<String, Object?> _window(
  String id,
  String text, {
  int node = 1,
  bool fullScreen = false,
}) => windowJson(id, textNode(node, text), fullScreen: fullScreen);

void main() {
  setUpAll(loadAppTestFonts);

  late FakeUiApi api;
  setUp(() => api = FakeUiApi());

  for (final (preset, surface) in [
    (FormFactorPreset.phonePortrait, NfSheetSurface),
    (FormFactorPreset.tabletLandscape, NfDialogSurface),
    (FormFactorPreset.desktop, NfDialogSurface),
    (FormFactorPreset.tv, NfFullScreenSurface),
  ]) {
    testWidgets("${preset.name}: the kit's window for the device, the whole "
        "screen on a TV, titled by the plugin's name", (tester) async {
      final session = _session(api, [_window('w1', 'Studios')]);
      await _open(tester, session, preset: preset);
      expect(find.byType(surface), findsOneWidget);
      expect(
        find.descendant(of: find.byType(surface), matching: find.text('Verse')),
        findsOneWidget,
      );
      expect(find.text('Studios'), findsOneWidget);
      expect(
        find.ancestor(
          of: iconButtonNamed('Close'),
          matching: find.byType(CloudStreamScreen),
        ),
        findsNothing,
        reason: 'the button is outside of what the plugin draws',
      );
    });
  }

  testWidgets('a screen whose top window asks for the whole screen opens '
      'over the whole window, with its Close', (tester) async {
    final session = _session(api, [_window('w1', 'Game', fullScreen: true)]);
    await _open(tester, session);
    expect(find.byType(NfFullScreenSurface), findsOneWidget);
    expect(find.byType(NfSheetSurface), findsNothing);
    expect(find.text('Game'), findsOneWidget);
    expect(iconButtonNamed('Close'), findsOneWidget);
    expect(
      tester.getRect(iconButtonNamed('Close')).bottom,
      lessThanOrEqualTo(tester.getRect(find.text('Game')).top),
      reason: 'Close covers nothing of the window',
    );
    final semantics = tester.ensureSemantics();
    try {
      expect(
        tester.getSemantics(find.text('Verse')),
        isSemantics(label: 'Verse', isHeader: true, namesRoute: true),
      );
    } finally {
      semantics.dispose();
    }
  });

  testWidgets("the full-screen switch: as the top window's fullScreen "
      'changes, the overlay that is up goes and the other opens, with the '
      'same session; the end closes it', (tester) async {
    final settings = _window('w1', 'Settings');
    final session = _session(api, [settings]);
    final shown = await _open(tester, session);
    expect(find.byType(NfSheetSurface), findsOneWidget);
    // StreamHubOne's sign-in page, over its settings.
    session.receive(
      uiEvent(1, [
        settings,
        _window('w2', 'Sign in', node: 2, fullScreen: true),
      ]),
    );
    await _run(tester);
    expect(find.byType(NfFullScreenSurface), findsOneWidget);
    expect(find.byType(NfSheetSurface), findsNothing);
    expect(find.text('Sign in'), findsOneWidget);
    session.receive(uiEvent(1, [settings]));
    await _run(tester);
    expect(find.byType(NfFullScreenSurface), findsNothing);
    expect(
      find.descendant(
        of: find.byType(NfSheetSurface),
        matching: find.text('Settings'),
      ),
      findsOneWidget,
    );
    expect(api.sent, isEmpty, reason: 'the switch sends nothing');
    expect(shown.returned, isFalse);
    session.receive(uiClosed(1));
    await _run(tester);
    expect(find.byType(NfSheetSurface), findsNothing);
    expect(shown.returned, isTrue);
  });

  testWidgets('a field in the window that switches overlays is drawn by one '
      'overlay at a time: the one going draws nothing of it', (tester) async {
    final settings = _window('w1', 'Settings');
    final signIn = windowJson(
      'w2',
      column(2, [
        {'id': 3, 'kind': 'field', 'text': '', 'hint': 'Email'},
        {'id': 4, 'kind': 'button', 'text': 'Sign in', 'tappable': true},
      ]),
      fullScreen: true,
    );
    final session = _session(api, [settings]);
    await _open(tester, session);
    session.receive(uiEvent(1, [settings, signIn]));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      expect(tester.takeException(), isNull);
      expect(find.text('Sign in').evaluate().length, lessThanOrEqualTo(1));
    }
    session.receive(uiEvent(1, [settings]));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      expect(tester.takeException(), isNull);
      expect(find.text('Settings').evaluate().length, lessThanOrEqualTo(1));
    }
    expect(find.byType(NfSheetSurface), findsOneWidget);
  });

  group('a dialog over a full-screen window (Ruling 2F-71)', () {
    /// A full-screen sign-in page: a field holding [typed], and a button.
    Map<String, Object?> signIn({String typed = ''}) => windowJson(
      'w1',
      column(1, [
        {'id': 3, 'kind': 'field', 'text': typed, 'hint': 'Email'},
        {'id': 4, 'kind': 'button', 'text': 'Sign in', 'tappable': true},
      ]),
      fullScreen: true,
    );

    /// A dialog [id] over it, which says [text] and has a button [button].
    Map<String, Object?> dialog(
      String id,
      int node,
      String text,
      String button,
    ) => windowJson(
      id,
      column(node, [
        textNode(node + 1, text),
        {'id': node + 2, 'kind': 'button', 'text': button, 'tappable': true},
      ]),
    );

    /// The route the full screen is.
    ModalRoute<Object?>? fullScreenRoute(WidgetTester tester) =>
        ModalRoute.of(tester.element(find.byType(NfFullScreenSurface)));

    testWidgets('the full screen stays up under the dialog, with no switch, '
        'and its window is never built again: what was typed in it stays', (
      tester,
    ) async {
      final session = _session(api, [signIn()]);
      await _open(tester, session);
      final route = fullScreenRoute(tester);
      await tester.enterText(find.byType(EditableText), 'abc');
      await tester.pump(const Duration(milliseconds: 400));
      expect(api.sent, ['3 text abc']);
      final field = tester.state(find.byType(EditableText));
      // The engine's windows from now on hold what reached the plugin.
      final page = signIn(typed: 'abc');
      session.receive(
        uiEvent(1, [page, dialog('w2', 20, 'Wrong password', 'OK')]),
      );
      await _run(tester);
      expect(find.byType(NfSheetSurface), findsNothing);
      expect(fullScreenRoute(tester), same(route), reason: 'no switch');
      expect(find.text('Wrong password'), findsOneWidget);
      expect(tester.state(find.byType(EditableText)), same(field));
      await tester.tap(find.widgetWithText(NfButton, 'OK'));
      await tester.pump();
      expect(api.sent.last, '22 click null');
      session.receive(uiEvent(1, [page]));
      await _run(tester);
      expect(find.text('Wrong password'), findsNothing);
      expect(fullScreenRoute(tester), same(route));
      expect(tester.state(find.byType(EditableText)), same(field));
      expect(
        tester.widget<NfTextField>(find.byType(NfTextField)).controller.text,
        'abc',
      );
    });

    testWidgets('a screen that opens with a dialog over a full-screen window '
        'opens the full screen, the dialog over the window', (tester) async {
      final session = _session(api, [
        signIn(),
        dialog('w2', 20, 'Verify you are human', 'OK'),
      ]);
      await _open(tester, session);
      expect(find.byType(NfFullScreenSurface), findsOneWidget);
      expect(find.byType(NfSheetSurface), findsNothing);
      expect(find.text('Verify you are human'), findsOneWidget);
      expect(find.widgetWithText(NfButton, 'Sign in'), findsOneWidget);
    });

    testWidgets('only the top dialog takes taps: the window and a dialog '
        'under another are behind its barrier', (tester) async {
      final session = _session(api, [
        signIn(),
        dialog('w2', 20, 'Lower', 'Under'),
        dialog('w3', 30, 'Upper', 'Over'),
      ]);
      await _open(tester, session);
      expect(find.text('Lower'), findsOneWidget, reason: 'drawn, under');
      expect(
        find.widgetWithText(NfButton, 'Sign in').hitTestable(),
        findsNothing,
      );
      expect(
        find.widgetWithText(NfButton, 'Under').hitTestable(),
        findsNothing,
      );
      expect(
        find.widgetWithText(NfButton, 'Over').hitTestable(),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(NfButton, 'Over'));
      await tester.pump();
      expect(api.sent, ['32 click null']);
    });

    testWidgets('the switch to the form overlay comes when the last '
        'full-screen window goes', (tester) async {
      final session = _session(api, [
        signIn(),
        dialog('w2', 20, 'Signed in', 'OK'),
      ]);
      await _open(tester, session);
      expect(find.byType(NfFullScreenSurface), findsOneWidget);
      session.receive(uiEvent(1, [dialog('w2', 20, 'Signed in', 'OK')]));
      await _run(tester);
      expect(find.byType(NfFullScreenSurface), findsNothing);
      expect(
        find.descendant(
          of: find.byType(NfSheetSurface),
          matching: find.text('Signed in'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('TV: the focus goes into a dialog that comes over the '
        'window, and back to where it was in the window when it goes', (
      tester,
    ) async {
      final page = windowJson(
        'w1',
        column(1, [
          {'id': 2, 'kind': 'button', 'text': 'One', 'tappable': true},
          {'id': 3, 'kind': 'button', 'text': 'Two', 'tappable': true},
        ]),
        fullScreen: true,
      );
      final session = _session(api, [page]);
      await _open(tester, session, preset: FormFactorPreset.tv);
      expectFocus('cs.node.2');
      await press(tester, 'D');
      expectFocus('cs.node.3');
      session.receive(uiEvent(1, [page, dialog('w2', 20, 'Sure?', 'Yes')]));
      await _run(tester);
      expectFocus('cs.node.22');
      session.receive(uiEvent(1, [page]));
      await _run(tester);
      expectFocus('cs.node.3');
    });
  });

  testWidgets('TV: a dialog with nothing to focus leaves the focus on Close, '
      'and once it goes the focus is back in the window under it, where it '
      'was, and not on Close (N4)', (tester) async {
    final page = windowJson(
      'w1',
      column(1, [
        {'id': 2, 'kind': 'button', 'text': 'One', 'tappable': true},
        {'id': 3, 'kind': 'button', 'text': 'Two', 'tappable': true},
      ]),
      fullScreen: true,
    );
    final session = _session(api, [page]);
    await _open(tester, session, preset: FormFactorPreset.tv);
    await press(tester, 'D');
    expectFocus('cs.node.3');
    session.receive(
      uiEvent(1, [page, windowJson('w2', textNode(20, 'Please wait'))]),
    );
    await _run(tester);
    expectFocus('cs.close');
    session.receive(uiEvent(1, [page]));
    await _run(tester);
    expectFocus('cs.node.3');
  });

  testWidgets('TV: the same for windows that ask for no full screen: one with '
      'nothing to focus goes, and the focus is back in the one under it (N4)', (
    tester,
  ) async {
    final settings = windowJson(
      'w1',
      column(1, [
        {'id': 2, 'kind': 'button', 'text': 'One', 'tappable': true},
        {'id': 3, 'kind': 'button', 'text': 'Two', 'tappable': true},
      ]),
    );
    final session = _session(api, [settings]);
    await _open(tester, session, preset: FormFactorPreset.tv);
    await press(tester, 'D');
    expectFocus('cs.node.3');
    session.receive(
      uiEvent(1, [settings, windowJson('w2', textNode(20, 'Please wait'))]),
    );
    await _run(tester);
    expectFocus('cs.close');
    session.receive(uiEvent(1, [settings]));
    await _run(tester);
    expectFocus('cs.node.3');
  });

  testWidgets('TV: a window with nothing to focus gives the first focus to '
      'Close', (tester) async {
    final session = _session(api, [_window('w1', 'Please wait')]);
    await _open(tester, session, preset: FormFactorPreset.tv);
    expectFocus('cs.close');
  });

  testWidgets('a screen that opens with a full-screen window on top shows '
      'it at once, and the window under it once that one goes', (tester) async {
    final session = _session(api, [
      _window('w1', 'Settings'),
      _window('w2', 'Sign in', node: 2, fullScreen: true),
    ]);
    await _open(tester, session);
    expect(find.byType(NfFullScreenSurface), findsOneWidget);
    session.receive(uiEvent(1, [_window('w1', 'Settings')]));
    await _run(tester);
    expect(find.byType(NfSheetSurface), findsOneWidget);
  });

  testWidgets('it waits up to 2 s for the first windows, and opens on what '
      'it has then', (tester) async {
    final session = _session(api, const []);
    await pumpAppScreen(tester, const SizedBox.expand(key: _page));
    unawaited(
      showCloudStreamScreen(tester.element(find.byKey(_page)), session),
    );
    await tester.pump(const Duration(milliseconds: 100));
    session.receive(uiEvent(1, [_window('w1', 'Game', fullScreen: true)]));
    await _run(tester);
    expect(
      find.byType(NfFullScreenSurface),
      findsOneWidget,
      reason: 'the first windows decide the overlay',
    );
    expect(find.byType(NfSheetSurface), findsNothing);
  });

  testWidgets('a screen that ended before it was shown shows nothing, sends '
      'nothing and returns', (tester) async {
    final session = _session(api, [_window('w1', 'Studios')]);
    session.receive(uiClosed(1));
    final shown = await _open(tester, session);
    expect(find.text('Studios'), findsNothing);
    expect(find.byType(NfSheetSurface), findsNothing);
    expect(api.sent, isEmpty);
    expect(shown.returned, isTrue);
  });

  testWidgets('an overlay that goes without the screen ending (the app took '
      'it away) force-ends the screen, and waits 3 s at most for its end', (
    tester,
  ) async {
    api.holdCloses = true;
    final session = _session(api, [_window('w1', 'Studios')]);
    final shown = await _open(tester, session);
    // The app pops the route from under the screen: Back never reaches it.
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await _run(tester);
    expect(find.text('Studios'), findsNothing);
    expect(api.sent, ['closeUi true']);
    await tester.pump(const Duration(milliseconds: 2400));
    expect(shown.returned, isFalse, reason: 'it waits for the end');
    await tester.pump(const Duration(milliseconds: 200));
    expect(shown.returned, isTrue, reason: 'for 3 s at most');
    api.releaseCloses();
  });

  testWidgets('an overlay taken away returns as soon as the screen ends', (
    tester,
  ) async {
    final session = _session(api, [_window('w1', 'Studios')]);
    final shown = await _open(tester, session);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pump();
    await tester.pump();
    expect(api.sent, ['closeUi true']);
    session.receive(uiClosed(1));
    await tester.pump();
    expect(shown.returned, isTrue);
  });

  testWidgets('Close leaves the overlay up until the screen has ended; '
      '"Force close" takes it away at once, and returns though the engine never '
      'answers', (tester) async {
    api.holdCloses = true;
    final session = _session(api, [_window('w1', 'Studios')]);
    final shown = await _open(tester, session);
    await tester.tap(iconButtonNamed('Close'));
    await _run(tester);
    expect(find.text('Studios'), findsOneWidget);
    expect(api.sent, ['closeUi false'], reason: 'asked once');
    expect(shown.returned, isFalse);
    await tester.pump(const Duration(seconds: 3));
    await tester.tap(find.widgetWithText(NfButton, 'Force close'));
    await _run(tester);
    expect(find.text('Studios'), findsNothing);
    expect(api.sent, ['closeUi false', 'closeUi true']);
    expect(shown.returned, isTrue, reason: 'it waits for no answer');
    api.releaseCloses();
  });

  for (final preset in [FormFactorPreset.tv, FormFactorPreset.desktop]) {
    testWidgets('${preset.name}: the focus goes back to what opened it, across '
        'a switch to the whole screen too', (tester) async {
      final opener = FocusNode();
      addTearDown(opener.dispose);
      final settings = windowJson(
        'w1',
        column(1, [
          {'id': 2, 'kind': 'button', 'text': 'One', 'tappable': true},
        ]),
      );
      final session = _session(api, [settings]);
      await pumpAppScreen(
        tester,
        Center(
          key: _page,
          child: NfButton(
            label: 'Settings',
            stopId: 'opener',
            focusNode: opener,
            onPressed: () => unawaited(
              showCloudStreamScreen(tester.element(find.byKey(_page)), session),
            ),
          ),
        ),
        preset: preset,
      );
      opener.requestFocus();
      await tester.pump();
      // A key opens it, so the focus is one that shows.
      await press(tester, 'O');
      await _run(tester);
      expectFocus('cs.node.2');
      session.receive(
        uiEvent(1, [
          settings,
          windowJson(
            'w2',
            column(10, [
              {'id': 11, 'kind': 'button', 'text': 'In', 'tappable': true},
            ]),
            fullScreen: true,
          ),
        ]),
      );
      await _run(tester);
      await _run(tester);
      expect(find.byType(NfFullScreenSurface), findsOneWidget);
      expectFocus('cs.node.11');
      session.receive(uiClosed(1));
      await _run(tester);
      expect(find.byType(NfFullScreenSurface), findsNothing);
      expectFocus('opener');
    });
  }

  testWidgets('a context that is gone shows nothing, and force-ends the '
      'screen', (tester) async {
    final session = _session(api, [_window('w1', 'Studios')]);
    await pumpAppScreen(tester, const SizedBox.expand(key: _page));
    final context = tester.element(find.byKey(_page));
    await pumpAppScreen(tester, const SizedBox());
    var returned = false;
    unawaited(
      showCloudStreamScreen(context, session).then((_) => returned = true),
    );
    await tester.pump();
    expect(api.sent, ['closeUi true']);
    session.receive(uiClosed(1));
    await tester.pump();
    expect(returned, isTrue);
  });
}
