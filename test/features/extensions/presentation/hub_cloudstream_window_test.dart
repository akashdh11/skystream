// An extension's own window over the page of all that CloudStream has installed
// (plan 6D-4b): the app's own door and runtime, over an engine the test plays, and the app's own frame. The
// window is opened from the row's gear, from the detail's Settings and from its
// Support; when it has gone, the focus stands where it was opened from, and what
// came of it is said once.
//
// `hub_cloudstream_test` has the hub's side of a window alone, over a door that
// says what it is told to; `show_cloudstream_screen_test` has the frame's. Every
// extension and host is made up.
import 'dart:async' show unawaited;

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, NfDialogSurface, NfFullScreenSurface;
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_extensions/sky_extensions.dart'
    show CloudStreamRuntime, ShelfView;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_windows.dart';
import 'package:skystream/features/extensions/extensions.dart'
    show HubSystem, RepositoryPage, showCloudStreamScreen;

import '../../../app/support/bootstrap_test_hygiene.dart' show settleRealIo;
import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../../../support/fake_cs3_engine.dart';
import '../domain/support/hub_shelf.dart';
import '../support/cloudstream_hub.dart';
import '../support/cloudstream_ui_fakes.dart';
import '../support/detail_world.dart' show settle;
import '../support/hub_fakes.dart';
import '../support/hub_pump.dart';

const _group = 'settings-cloudstream-${RepositoryPage.installed}';
const _detail = 'settings-cloudstream-detail';
final _gear = cloudIdOf('gear');

/// The page of all that is installed, with `gear` between two others, and the engine that has its window.
final class _World {
  _World(this.tester) {
    addTearDown(engine.close);
    engine
      ..held.addAll(['openSettings', 'openPopups'])
      ..hasSettings[_path] = true;
    stage.shelve(_shelf());
    side
      ..hasOwnDoor = true
      ..hasWindow.value = {_gear: true}
      ..messages.value = {_gear: 1}
      ..runtime.startEngine = (() => Cs3Client.start(dataDir: '/made/up'))
      ..runtime.register(_gear);
  }

  static final _path = StagedCloudStream.pathOf('gear');

  final WidgetTester tester;
  final FakeCs3Engine engine = FakeCs3Engine();
  final HubStage stage = HubStage(system: ExtensionSystem.cloudstream);
  int _screens = 0;

  /// The page is another one for each, as when the window gets another width.
  final ValueNotifier<int> _built = ValueNotifier(0);

  /// The page is built anew, under whatever lies over it.
  Future<void> buildsAnew() async {
    _built.value++;
    await settle(tester);
  }

  /// The app's window is made narrow.
  Future<void> narrows() async {
    tester.view.physicalSize =
        const Size(600, 900) * tester.view.devicePixelRatio;
    await settle(tester);
  }

  CloudStreamSide get side => stage.cloudStream;

  static final String row = rowStop(cloudTokenOf('gear'), group: _group);
  static final String control = '$row.control';

  String get says => rowSays(tester, cloudTokenOf('gear'), group: _group);

  ProviderContainer get _container => ProviderScope.containerOf(
    tester.element(find.byType(Navigator).first),
    listen: false,
  );
  CloudStreamRuntime get _runtime =>
      _container.read(cloudStreamRuntimeProvider);

  ExtensionWindow? get stands =>
      _container.read(extensionWindowsProvider)[_gear];

  Future<void> open(FormFactorPreset preset) async {
    await pumpHub(
      tester,
      stage,
      preset: preset,
      prefs: {PrefKeys.cloudStreamEnabled.name: true},
      page: ValueListenableBuilder(
        valueListenable: _built,
        builder: (_, built, _) => HubPanes(
          HubSystem.cloudstream,
          key: ValueKey(built),
          page: RepositoryPage.installed,
        ),
      ),
    );
    await settle(tester);
    final navigator = tester.element(find.byType(Navigator).first);
    _container
        .read(extensionWindowsProvider.notifier)
        .showWith((session) => showCloudStreamScreen(navigator, session));
  }

  /// Leaves nothing of the engine under way.
  Future<void> close() async {
    var closed = false;
    unawaited(_runtime.close().then((_) => closed = true));
    await settleRealIo(tester, () => closed);
    await settle(tester);
    expect(tester.takeException(), isNull);
  }

  /// Goes down with a remote until [stop] has the focus.
  Future<void> walkTo(String stop) async {
    for (var i = 0; i < 16 && focusedStopId() != stop; i++) {
      await press(tester, 'D');
    }
    expectFocus(stop);
  }

  /// To the row's gear, from wherever the page starts.
  Future<void> walkToGear() async {
    FocusEngine.of(tester.element(find.byType(RepositoryPage)))
        .requestEntry(_group);
    await settle(tester);
    await walkTo(row);
    await press(tester, 'R');
    expectFocus(control);
  }

  /// The engine opens the window it was asked for by [method].
  Future<void> comes({
    String method = 'openSettings',
    bool fullScreen = false,
  }) async {
    bool waits(FakeCs3Request request) => !request.answered;
    await settleRealIo(tester, () => engine.requestsOf(method).any(waits));
    engine.requestsOf(method).lastWhere(waits).answer({'session': ++_screens});
    await settleRealIo(tester, () => stands is ExtensionWindowOpen);
    await becomes(fullScreen: fullScreen);
    expect(find.text('Sign in'), findsOneWidget);
  }

  /// Its window is this from now on.
  Future<void> becomes({required bool fullScreen}) async {
    engine.emit(
      uiEvent(_screens, [
        windowJson(
          'w1',
          column(1, [
            {'id': 2, 'kind': 'button', 'text': 'Sign in', 'tappable': true},
          ]),
          fullScreen: fullScreen,
        ),
      ]),
    );
    await heard();
  }

  /// The window ends, for [reason].
  Future<void> ends({String reason = 'closed', int actions = 0}) async {
    engine.emit({
      ...uiClosed(_screens, reason: reason),
      'plugin': _path,
      'actions': actions,
      if (reason == 'error') 'error': 'it tripped',
    });
    await hasGone();
  }

  /// The window has ended, and is off the screen.
  Future<void> hasGone() async {
    await settleRealIo(tester, () => stands is! ExtensionWindowOpen);
    await settle(tester);
    expect(find.text('Sign in'), findsNothing);
  }

  /// What the engine has said so far has been heard, and drawn.
  Future<void> heard() async {
    var answered = false;
    unawaited(_runtime.memory().then((_) => answered = true));
    await settleRealIo(tester, () => answered);
    await settle(tester);
  }
}

/// `gear` between two others, or without it, and with [more] ahead of it.
ShelfView _shelf({bool hasGear = true, int more = 0}) {
  final names = {
    for (var i = 0; i < more; i++) 'more$i': 'Anchor ${10 + i}',
    'buoy': 'Buoy',
    if (hasGear) 'gear': 'Harbour',
    'plain': 'Lantern',
  };
  return cloudStreamed(
    shelfOf(
      installed: [
        for (final MapEntry(key: id, value: name) in names.entries)
          installedOf(id, name: name, from: 'one'),
      ],
      repositories: [
        repositoryOf(
          'one',
          title: 'Nimbus',
          items: [
            for (final MapEntry(key: id, value: name) in names.entries)
              itemOf(id, name: name),
          ],
        ),
      ],
    ),
  );
}

/// The toasts on the screen; their card is nightfall's own.
final Finder _toasts = find.byWidgetPredicate(
  (widget) => widget.runtimeType.toString() == 'NfToastCard',
);

void main() {
  setUpAll(loadAppTestFonts);

  for (final preset in [FormFactorPreset.tv, FormFactorPreset.desktop]) {
    group('on a ${preset.name}, after the window the focus is', () {
      testWidgets("on the row's gear, through the load that applies what was "
          'set too', (tester) async {
        final world = _World(tester);
        await world.open(preset);
        await world.walkToGear();
        await press(tester, 'O');
        await world.comes();
        expectFocus('cs.node.2');
        await press(tester, 'O');
        await press(tester, 'U');
        expectFocus('cs.close');
        await press(tester, 'O');
        await world.heard();
        expect(world.engine.requestsOf('closeUi'), isNotEmpty);
        world.engine.held.add('reloadPlugin');
        await world.ends(actions: 1);
        expect(world.stands, isA<ExtensionWindowApplying>());
        expectFocus(_World.control);
        await settleRealIo(
          tester,
          () => world.engine.requestsOf('reloadPlugin').isNotEmpty,
        );
        world.engine.requestsOf('reloadPlugin').last.answer({
          'providers': [
            {'name': 'Harbour'},
          ],
          'hasSettings': true,
        });
        await settleRealIo(
          tester,
          () => world.stands is ExtensionWindowApplied,
        );
        await settle(tester);
        expectFocus(_World.control);
        expect(world.says, contains('Settings applied'));
        expect(_toasts, findsNothing);
        await world.close();
      });

      testWidgets('on the gear when the window went from a form to the whole '
          'screen, and back', (tester) async {
        final world = _World(tester);
        await world.open(preset);
        await world.walkToGear();
        await press(tester, 'O');
        await world.comes();
        await world.becomes(fullScreen: true);
        expect(find.byType(NfFullScreenSurface), findsOneWidget);
        expectFocus('cs.node.2');
        await world.becomes(fullScreen: false);
        if (!preset.isTv) expect(find.byType(NfDialogSurface), findsOneWidget);
        expectFocus('cs.node.2');
        await world.becomes(fullScreen: true);
        await world.ends();
        expectFocus(_World.control);
        await world.close();
      });

      for (final fullScreen in [false, true]) {
        for (final (what, change) in <(String, Future<void> Function(_World))>[
          ('of a page that was built anew', (world) => world.buildsAnew()),
          (
            'of a row with others ahead of it',
            (world) async => world.stage.shelve(_shelf(more: 40)),
          ),
          if (!preset.isTv)
            ('in a window of another width', (world) => world.narrows()),
        ]) {
          testWidgets('on the gear $what'
              '${fullScreen ? ', under the whole screen' : ''}', (
            tester,
          ) async {
            final world = _World(tester);
            await world.open(preset);
            await world.walkToGear();
            await press(tester, 'O');
            await world.comes(fullScreen: fullScreen);
            await change(world);
            await settle(tester);
            await world.ends();
            expectFocus(_World.control);
            expect(hubStop(_World.control).hitTestable(), findsOneWidget);
            await world.close();
          });
        }

        testWidgets('on the row, when it went meanwhile, which says so'
            '${fullScreen ? ', under the whole screen' : ''}', (tester) async {
          final world = _World(tester);
          await world.open(preset);
          await world.walkToGear();
          await press(tester, 'O');
          await world.comes(fullScreen: fullScreen);
          world.stage.shelve(_shelf(hasGear: false));
          await settle(tester);
          await world.ends();
          expectFocus(_World.row);
          expect(world.says, contains('Removed'));
          await world.close();
        });
      }

      for (final (act, method) in [
        ('settings', 'openSettings'),
        ('support', 'openPopups'),
      ]) {
        testWidgets("on the detail's $act", (tester) async {
          final world = _World(tester);
          await world.open(preset);
          await world.walkToGear();
          await press(tester, 'L');
          await press(tester, 'O');
          await settle(tester);
          await world.walkTo('$_detail.$act');
          await press(tester, 'O');
          await world.comes(method: method);
          expectFocus('cs.node.2');
          await world.becomes(fullScreen: true);
          await world.ends();
          expectFocus('$_detail.$act');
          await press(tester, 'B');
          await settle(tester);
          expectFocus(_World.row);
          await world.close();
        });
      }
    });
  }

  group('on a TV, a window whose engine answers nothing more leaves the focus '
      'on the gear', () {
    Future<_World> open(WidgetTester tester, {required bool fullScreen}) async {
      final world = _World(tester);
      await world.open(FormFactorPreset.tv);
      await world.walkToGear();
      await press(tester, 'O');
      await world.comes(fullScreen: fullScreen);
      world.engine.held.addAll(['closeUi', 'uiAction']);
      expectFocus('cs.node.2');
      return world;
    }

    Future<void> endedByForce(_World world) async {
      await world.hasGone();
      expect(
        world.stands,
        const ExtensionWindowNone(ended: ExtensionWindowEnd.forced),
      );
      bool isForced(FakeCs3Request request) => request.params['force'] == true;
      await settleRealIo(
        world.tester,
        () => world.engine.requestsOf('closeUi').any(isForced),
      );
      expectFocus(_World.control);
      expect(_toasts, findsNothing);
      await world.close();
    }

    for (final fullScreen in [true, false]) {
      final where = fullScreen
          ? 'one that asks for the whole screen'
          : 'a form';
      testWidgets('by "Force close", $where', (tester) async {
        final world = await open(tester, fullScreen: fullScreen);
        await press(tester, 'U');
        expectFocus('cs.close');
        await press(tester, 'O');
        await tester.pump(const Duration(milliseconds: 3100));
        await settle(tester);
        expect(find.text('Force close'), findsOneWidget);
        expectFocus('cs.close');
        await press(tester, 'O');
        await endedByForce(world);
      });

      testWidgets('three seconds after a second Back, $where', (tester) async {
        final world = await open(tester, fullScreen: fullScreen);
        await press(tester, 'B');
        await press(tester, 'B');
        await settle(tester);
        expect(find.text('Sign in'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 2500));
        await endedByForce(world);
      });
    }
  });

  group('a window that stops, with nothing set in it, says so once', () {
    for (final (where, preset, fullScreen) in [
      ('on a TV', FormFactorPreset.tv, false),
      ('over the whole screen', FormFactorPreset.phonePortrait, true),
      ('in a sheet', FormFactorPreset.phonePortrait, false),
    ]) {
      testWidgets(where, (tester) async {
        final world = _World(tester);
        await world.open(preset);
        await tester.tap(hubStop(_World.control));
        await world.comes(fullScreen: fullScreen);
        await world.ends(reason: 'error');
        expect(world.stands, isA<ExtensionWindowFailed>());
        expect(world.says, contains('Its window stopped'));
        expect(_toasts, findsNothing, reason: 'the row says it');
        await world.close();
      });
    }

    testWidgets('by a toast when the person had gone from the rows', (
      tester,
    ) async {
      final world = _World(tester);
      await world.open(FormFactorPreset.tv);
      await tester.tap(hubStop(_World.control));
      await world.comes();
      tester
          .state<HubPanesState>(find.byType(HubPanes, skipOffstage: false))
          .leave();
      await settle(tester);
      await world.ends(reason: 'error');
      expect(_toasts, findsOneWidget);
      expect(find.textContaining('Its window stopped'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await world.close();
    });
  });
}
