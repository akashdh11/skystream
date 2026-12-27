// The mount of the screens a CloudStream plugin opens while a person waits
// (plan 2F-10, Rulings 2F-65 and 2F-67): each is shown on the root navigator,
// over the player too, since a waiting screen holds a call and is never
// dropped as a notice is; with no screen to show it on, it is force-closed
// and one line of labels is logged. Whatever comes of it, the mount lets go
// of the session once it is done with it.
//
// It shows a plugin page's own dialog too (plan 2F-11), over whatever is up,
// and cancels it when there is no screen to show it on.
//
// The app is its real router (`pumpRouterApp`), whose player is the stand-in
// `PlayerProbe`, so the app's own signal says the player is on top
// (`playerOnTopProvider`, Ruling 2F-65). The engine's side of each screen is
// a fake, driven with `receive`.
import 'dart:async' show Completer, unawaited;

import 'package:challenge_browser/challenge_browser.dart'
    show DialogKind, PageDialog;
import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/widgets.dart' show BuildContext, Locale, ValueNotifier;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfButton, NfDialogSurface, NfFullScreenSurface;
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, MultimediaItem, PlayerLaunch;
import 'package:sky_extensions/sky_extensions.dart'
    show CloudStreamPageDialogAnswer, CloudStreamUiSession;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press;
import 'package:skystream/app/extensions/cloudstream_screen_mount.dart';
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/app/router/routes.dart' show kPlayerPath;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/navigation/root_navigator_key.dart';

import '../../features/extensions/support/cloudstream_ui_fakes.dart';
import '../../support/pump_router_app.dart';

const _plugin = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/Verse');

PlayerLaunch _launch() => PlayerLaunch(
  item: MultimediaItem(title: 't', url: 'u', posterUrl: ''),
  videoUrl: 'u',
);

/// A waiting screen of Verse's: one window, "Pick a server", a button.
CloudStreamUiSession _session(FakeUiApi api) => CloudStreamUiSession.test(
  api,
  plugin: _plugin,
  name: 'Verse',
  windows: [
    window('w1', {
      'id': 1,
      'kind': 'button',
      'text': 'Pick a server',
      'tappable': true,
    }),
  ],
);

/// Runs half a second of frames: an overlay's entrance or exit, and the focus
/// it hands back after.
Future<void> _run(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Whether [session] has been disposed: a disposed notifier refuses a
/// listener.
bool _disposed(CloudStreamUiSession session) {
  try {
    session.addListener(_nothing);
    session.removeListener(_nothing);
    return false;
  } on FlutterError {
    return true;
  }
}

void _nothing() {}

/// The button of a page's own dialog whose place is [part].
Finder _stop(String part) => find.byWidgetPredicate(
  (widget) => widget is NfButton && widget.stopId == 'cs.page-dialog.$part',
  description: "the dialog's $part",
);

/// The dialog's way to end the window.
final Finder _force = _stop('force');

/// The app with its player on top, and the mount over it.
final class _World {
  _World(this.app);

  final RouterHarness app;
  final FakeUiApi api = FakeUiApi();
  final List<String> lines = [];
  late final CloudStreamUiSession session = _session(api);
  late final CloudStreamScreenMount mount = CloudStreamScreenMount(
    context: () => rootNavigatorKey.currentContext,
    log: (line, {warning = false}) => lines.add(line),
  );
}

/// A page of the window's that asks its own questions, until it is [gone].
final class _AskingPage {
  _AskingPage(this._mount, {this.first = DialogKind.confirm});

  final CloudStreamScreenMount _mount;

  /// What its first question is; every other is a confirm.
  final DialogKind first;
  final Completer<void> gone = Completer();
  final List<CloudStreamPageDialogAnswer> answers = [];
  int asked = 0;

  Future<void> ask() async {
    asked++;
    answers.add(
      await _mount.showPageDialog(
        PageDialog(
          id: asked,
          kind: asked == 1 ? first : DialogKind.confirm,
          message: 'You have won, $asked times. Go on?',
        ),
        gone.future,
      ),
    );
  }

  /// Asks again at each answer, as soon as that is back in the page.
  Future<void> askOnAndOn() async {
    while (!gone.isCompleted) {
      await ask();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }
}

void main() {
  for (final preset in [FormFactorPreset.tv, FormFactorPreset.phonePortrait]) {
    testWidgets("${preset.name}: a waiting screen shows over the player while "
        'the app says the player is up; Back asks the screen to close, not '
        'the player, and once the screen ends the player is still there', (
      tester,
    ) async {
      final app = await pumpRouterApp(tester, preset: preset);
      unawaited(app.container.read(appNavigatorProvider).openPlayer(_launch()));
      await tester.pumpAndSettle();
      expect(app.location, kPlayerPath);
      expect(app.container.read(playerOnTopProvider).value, isTrue);
      final api = FakeUiApi();
      final session = _session(api);
      final lines = <String>[];
      final mount = CloudStreamScreenMount(
        context: () => rootNavigatorKey.currentContext,
        log: (line, {warning = false}) => lines.add(line),
      );
      var returned = false;
      unawaited(mount.show(session).then((_) => returned = true));
      await _run(tester);
      // On top of the player: its button takes a tap where it is drawn.
      expect(
        find.widgetWithText(NfButton, 'Pick a server').hitTestable(),
        findsOneWidget,
      );
      if (preset.isTv) expectFocus('cs.node.1');
      await tester.tap(find.widgetWithText(NfButton, 'Pick a server'));
      await tester.pump();
      expect(api.sent, ['1 click null']);
      await press(tester, 'B');
      await _run(tester);
      expect(api.sent, ['1 click null', 'closeUi false']);
      expect(app.location, kPlayerPath, reason: 'the player stays');
      expect(find.text('Pick a server'), findsOneWidget);
      session.receive(uiClosed(1));
      await _run(tester);
      expect(find.text('Pick a server'), findsNothing);
      expect(app.location, kPlayerPath);
      if (preset.isTv) expectFocus('player-probe');
      expect(returned, isTrue);
      expect(_disposed(session), isTrue, reason: 'the mount let it go');
      expect(lines, isEmpty);
    });
  }

  testWidgets('a window that Play opened, which goes from a form to the whole '
      "screen and back, leaves the focus on the player's own control "
      '(plan 6D-4b)', (tester) async {
    final app = await pumpRouterApp(tester, preset: FormFactorPreset.desktop);
    unawaited(app.container.read(appNavigatorProvider).openPlayer(_launch()));
    await tester.pumpAndSettle();
    // The keys are in use, as with a remote.
    await press(tester, 'D');
    expectFocus('player-probe');
    final world = _World(app);
    unawaited(world.mount.show(world.session));
    await _run(tester);
    expectFocus('cs.node.1');
    const button = {
      'id': 1,
      'kind': 'button',
      'text': 'Pick a server',
      'tappable': true,
    };
    for (final fullScreen in [true, false, true]) {
      world.session.receive(
        uiEvent(1, [windowJson('w1', button, fullScreen: fullScreen)]),
      );
      await _run(tester);
      await _run(tester);
      expect(
        find.byType(NfFullScreenSurface),
        fullScreen ? findsOneWidget : findsNothing,
      );
      expectFocus('cs.node.1');
    }
    world.session.receive(uiClosed(1));
    await _run(tester);
    expect(find.text('Pick a server'), findsNothing);
    expect(app.location, kPlayerPath);
    expectFocus('player-probe');
  });

  testWidgets('a window the app opened shows until it ends, and is left to '
      'whoever opened it; with no screen to show it on it fails, and the window '
      'is left standing', (tester) async {
    await pumpRouterApp(tester, preset: FormFactorPreset.phonePortrait);
    final session = _session(FakeUiApi());
    addTearDown(session.dispose);
    final lines = <String>[];
    void log(String line, {bool warning = false}) => lines.add(line);
    var returned = false;
    unawaited(
      CloudStreamScreenMount(
        context: () => rootNavigatorKey.currentContext,
        log: log,
      ).showOpened(session).then((_) => returned = true),
    );
    await _run(tester);
    expect(find.text('Pick a server'), findsOneWidget);
    session.receive(uiClosed(1));
    await _run(tester);
    expect(find.text('Pick a server'), findsNothing);
    expect((returned, _disposed(session)), (true, false));
    expect(lines, isEmpty);

    final nowhere = _session(FakeUiApi());
    addTearDown(nowhere.dispose);
    await expectLater(
      CloudStreamScreenMount(context: () => null, log: log).showOpened(nowhere),
      throwsStateError,
    );
    expect((nowhere.closed, _disposed(nowhere)), (false, false));
    expect(lines, isEmpty, reason: 'whoever opened it says it');
  });

  group("a plugin page's own dialog (plan 2F-11)", () {
    testWidgets('shows over whatever is up, the player too, on the root '
        'navigator, and answers what the person chose; its page going takes '
        'it away, answered no', (tester) async {
      final app = await pumpRouterApp(tester);
      unawaited(app.container.read(appNavigatorProvider).openPlayer(_launch()));
      await tester.pumpAndSettle();
      final lines = <String>[];
      final mount = CloudStreamScreenMount(
        context: () => rootNavigatorKey.currentContext,
        log: (line, {warning = false}) => lines.add(line),
      );
      final answers = <CloudStreamPageDialogAnswer>[];
      unawaited(
        mount
            .showPageDialog(
              const PageDialog(
                id: 1,
                kind: DialogKind.confirm,
                message: 'Keep playing?',
              ),
              Completer<void>().future,
            )
            .then(answers.add),
      );
      await _run(tester);
      expect(find.text('Keep playing?').hitTestable(), findsOneWidget);
      await tester.tap(find.widgetWithText(NfButton, 'OK'));
      await _run(tester);
      expect(answers, [(accept: true, text: null)]);
      expect(app.location, kPlayerPath, reason: 'the player stays');
      final gone = Completer<void>();
      unawaited(
        mount
            .showPageDialog(
              const PageDialog(id: 2, kind: DialogKind.alert, message: 'Held'),
              gone.future,
            )
            .then(answers.add),
      );
      await _run(tester);
      expect(find.text('Held'), findsOneWidget);
      gone.complete();
      await _run(tester);
      expect(find.text('Held'), findsNothing);
      expect(answers.last, (accept: false, text: null));
      expect(lines, isEmpty);
    });

    testWidgets('with no screen to show it on, it is answered no at once, '
        'with one line of labels', (tester) async {
      final lines = <String>[];
      final mount = CloudStreamScreenMount(
        context: () => null,
        log: (line, {warning = false}) => lines.add('$warning $line'),
      );
      final answer = await mount.showPageDialog(
        const PageDialog(id: 1, kind: DialogKind.prompt, message: 'Name?'),
        Completer<void>().future,
      );
      expect(answer, (accept: false, text: null));
      expect(lines, [
        "false CloudStream: a page's own dialog was answered no: no screen "
            'to show it on',
      ]);
    });

    group('that asks again at each answer (plan 6D-4b)', () {
      /// Verse's window over the player, and what mounts it.
      Future<_World> open(
        WidgetTester tester, {
        FormFactorPreset preset = FormFactorPreset.tv,
        bool withWindow = true,
        Locale? locale,
      }) async {
        final app = await pumpRouterApp(
          tester,
          preset: preset,
          locale: locale == null ? null : ValueNotifier(locale),
        );
        unawaited(
          app.container.read(appNavigatorProvider).openPlayer(_launch()),
        );
        await tester.pumpAndSettle();
        final world = _World(app);
        if (withWindow) unawaited(world.mount.show(world.session));
        await _run(tester);
        return world;
      }

      testWidgets(
        'is left by the remote alone: from its second dialog on there '
        'is a way to end its window, which is never where the focus starts, '
        'and nothing it still asks comes up after',
        (tester) async {
          final world = await open(tester);
          expectFocus('cs.node.1');
          final page = _AskingPage(world.mount);
          unawaited(page.askOnAndOn());
          await _run(tester);
          expect(page.asked, 1);
          expectFocus('cs.page-dialog.ok');
          expect(_force, findsNothing, reason: 'one alone looks as it did');

          for (final (key, asked) in [('O', 2), ('B', 3)]) {
            await press(tester, key);
            await _run(tester);
            expect(page.asked, asked);
            expect(_force, findsOneWidget);
            expectFocus('cs.page-dialog.ok');
          }
          expect(page.answers, [
            (accept: true, text: null),
            (accept: false, text: null),
          ]);

          await press(tester, 'D');
          expectFocus('cs.page-dialog.force');
          await press(tester, 'O');
          await _run(tester);
          expect(world.session.closedReason, 'forced');
          expect(world.api.sent, ['closeUi true']);
          expect(page.asked, greaterThan(4), reason: 'its page asks on');
          expect(
            page.answers.skip(2),
            everyElement((accept: false, text: null)),
          );
          expect(find.byType(NfDialogSurface), findsNothing);
          expect(find.text('Pick a server'), findsNothing);
          expect(world.app.location, kPlayerPath);
          expectFocus('player-probe');

          page.gone.complete();
          await _run(tester);
          expect(world.lines, isEmpty);
        },
      );

      for (final (language, scale) in [
        for (final language in ['en', 'hi', 'kn'])
          for (final scale in [1.0, 2.0]) (language, scale),
      ]) {
        testWidgets('by touch: the way out has no point in common with where '
            'OK or Cancel was, in $language at ${(scale * 100).round()} %', (
          tester,
        ) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final world = await open(
            tester,
            preset: FormFactorPreset.phonePortrait,
            locale: Locale(language),
          );
          final page = _AskingPage(world.mount);
          unawaited(page.askOnAndOn());
          await _run(tester);
          expect(_force, findsNothing);
          final ok = tester.getRect(_stop('ok'));
          final cancel = tester.getRect(_stop('cancel'));
          await tester.tapAt(ok.center);
          await _run(tester);
          expect(_force, findsOneWidget);
          final force = tester.getRect(_force);
          expect(force.overlaps(ok), isFalse, reason: 'OK $ok, now $force');
          expect(
            force.overlaps(cancel),
            isFalse,
            reason: 'Cancel $cancel, now $force',
          );
          await tester.tap(_force);
          await _run(tester);
          expect(world.session.closedReason, 'forced');
          expect(find.byType(NfDialogSurface), findsNothing);
          page.gone.complete();
          await _run(tester);
        });
      }

      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tabletLandscape,
        FormFactorPreset.desktop,
      ]) {
        testWidgets(
          'after a prompt, which is higher, neither has the way out a '
          'point in common with where OK was, on ${preset.name}',
          (tester) async {
            final world = await open(tester, preset: preset);
            final page = _AskingPage(world.mount, first: DialogKind.prompt);
            unawaited(page.askOnAndOn());
            await _run(tester);
            final ok = tester.getRect(_stop('ok'));
            await tester.tapAt(ok.center);
            await _run(tester);
            expect(page.asked, 2);
            final force = tester.getRect(_force);
            expect(force.overlaps(ok), isFalse, reason: 'OK $ok, now $force');
            await tester.tap(_force);
            await _run(tester);
            expect(world.session.closedReason, 'forced');
            page.gone.complete();
            await _run(tester);
          },
        );
      }

      testWidgets('is one in a row only within 3 s of the last answer, with no '
          'other touch of the window between, and with a window to end', (
        tester,
      ) async {
        final world = await open(tester, withWindow: false);
        final page = _AskingPage(world.mount);
        Future<bool> offersTheWayOut() async {
          unawaited(page.ask());
          await _run(tester);
          final offers = _force.evaluate().isNotEmpty;
          await press(tester, 'O');
          await _run(tester);
          return offers;
        }

        expect(await offersTheWayOut(), isFalse);
        expect(await offersTheWayOut(), isFalse, reason: 'there is no window');
        unawaited(world.mount.show(world.session));
        await _run(tester);
        expect(await offersTheWayOut(), isFalse, reason: "the window's first");
        expect(await offersTheWayOut(), isTrue);
        await tester.pump(const Duration(seconds: 3));
        expect(await offersTheWayOut(), isFalse, reason: 'a while later');
        expect(await offersTheWayOut(), isTrue);
        expectFocus('cs.node.1');
        await press(tester, 'O');
        await tester.pump();
        expect(world.api.sent, ['1 click null']);
        expect(await offersTheWayOut(), isFalse, reason: 'asked for by hand');
        world.session.receive(uiClosed(1));
        await _run(tester);
        page.gone.complete();
        await _run(tester);
      });
    });
  });

  testWidgets('with no screen to show it on, a waiting screen is '
      'force-closed, one line of labels is logged, and the session is let go '
      'once it has ended', (tester) async {
    final api = FakeUiApi();
    final session = _session(api);
    final lines = <String>[];
    final mount = CloudStreamScreenMount(
      context: () => null,
      log: (line, {warning = false}) => lines.add('$warning $line'),
    );
    var returned = false;
    unawaited(mount.show(session).then((_) => returned = true));
    await tester.pump();
    expect(api.sent, ['closeUi true']);
    expect(lines, [
      'false cloudstream:a1b2c3d4e5/Verse: a screen it opened while a person '
          'waited was closed: no screen to show it on',
    ]);
    expect(returned, isFalse, reason: 'it waits for the end');
    session.receive(uiClosed(1));
    await tester.pump();
    expect(returned, isTrue);
    expect(_disposed(session), isTrue);
  });

  testWidgets('a waiting screen with no screen to show it on is let go 3 s '
      'after its force close when the engine never answers', (tester) async {
    final api = FakeUiApi()..holdCloses = true;
    final session = _session(api);
    final mount = CloudStreamScreenMount(context: () => null);
    var returned = false;
    unawaited(mount.show(session).then((_) => returned = true));
    await tester.pump(const Duration(milliseconds: 2900));
    expect(returned, isFalse);
    await tester.pump(const Duration(milliseconds: 200));
    expect(returned, isTrue);
    expect(_disposed(session), isTrue);
    api.releaseCloses();
  });

  testWidgets('a waiting screen that cannot be shown is force-closed, and '
      "the error's type is logged, never its words", (tester) async {
    final api = FakeUiApi();
    final session = _session(api);
    final lines = <String>[];
    final mount = CloudStreamScreenMount(
      context: () => _FakeContext(),
      present: (_, _) async => throw StateError('the window says Pick'),
      log: (line, {warning = false}) => lines.add('$warning $line'),
    );
    var returned = false;
    unawaited(mount.show(session).then((_) => returned = true));
    await tester.pump();
    expect(api.sent, ['closeUi true']);
    expect(lines, [
      'true cloudstream:a1b2c3d4e5/Verse: a screen it opened while a person '
          'waited could not be shown (StateError)',
    ]);
    session.receive(uiClosed(1));
    await tester.pump();
    expect(returned, isTrue);
    expect(_disposed(session), isTrue);
  });
}

/// A context that is mounted, for a presenter that never reads it.
final class _FakeContext extends Fake implements BuildContext {
  @override
  bool get mounted => true;
}
