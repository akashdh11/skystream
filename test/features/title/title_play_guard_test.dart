// Plan 2J (Task 2J-9; Review Focus 4; Ruling 2J-23's M14) and plan 4A (Task
// 4A-4; R6 and 4A-R9): at most one player opens, whatever page asks. OK
// pressed again and again on a provider's Play opens one, and so does a source
// picked twice; a play while a player opens, on this page or on another, while
// one is up, or while one still leaves, opens none and says so in the log; and
// a tap that lands during the panel's exit pops nothing. What holds a launch
// goes with it: when its player is up, when its page goes, and when its player
// can't open. Two pages of one title have a play of their own each (plan 4B,
// Task 4B-1).
//
// The runtimes are faked at the seams (FakeTitleService, FakeSourcesCalls),
// and the player at the navigator: a FakeNavigator, or the real router's
// PlayerProbe (pumpRouterApp). Every address is synthetic.
import 'dart:async';

import 'package:flutter/foundation.dart' show TargetPlatform, ValueNotifier;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' hide LogLevel;
import 'package:sky_extensions/sky_extensions.dart'
    show StremioQueryOutcome, StremioStreamsProgress;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, press;
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/app/router/player_presence.dart'
    show playerPagesProvider, playerPresenceProvider;
import 'package:skystream/app/router/routes.dart' show kPlayerPath;
import 'package:skystream/app/router/title_links.dart' show titleLocation;
import 'package:skystream/common/browse/title_seeds.dart'
    show titleSeedsProvider;
import 'package:skystream/common/extensions/sources_request.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/player_up_provider.dart';
import 'package:skystream/features/title/title.dart'
    show TitleScreen, titlePageOf;

import '../../support/app_golden.dart';
import '../../support/player_probe.dart' show PlayerProbe;
import '../../support/pump_router_app.dart';
import '../../support/silent_cache_manager.dart';
import '../developer/support/fakes.dart';
import 'support/page_view_support.dart' show seedOf;
import 'support/play_fakes.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

/// The addresses of the two links the tests' add-on answers with.
const _first = 'https://a.test/1.m3u8';
const _second = 'https://a.test/2.m3u8';

/// Opens the panel of the page's Stremio film with Play, and answers it with
/// the add-on's two links.
Future<void> _openAndAnswer(WidgetTester tester, FakeSourcesCalls calls) async {
  await tester.tap(findStop('title-find-streams'));
  await tester.pumpAndSettle();
  calls.stremioCalls.last.send(
    StremioStreamsProgress(
      streams: [
        stremioStream(addonA, _first),
        stremioStream(addonA, _second, name: '720p'),
      ],
      statuses: [stremioStatus(addonA, StremioQueryOutcome.links)],
      completedCount: 1,
      totalCount: 1,
    ),
  );
  await tester.pumpAndSettle();
}

/// Debrid switched off: a Stremio title's panel starts its settings' first
/// read.
List<Override> get _noDebrid => debridOverrides(debridOff, FakeDebridService());

/// OK on a TV's remote, with no frame after it.
Future<void> _ok(WidgetTester tester) => tester.sendKeyEvent(
  LogicalKeyboardKey.select,
  platform: 'android',
  physicalKey: PhysicalKeyboardKey.enter,
);

/// The page of [loaded] on the app's real router, whose player is a
/// [PlayerProbe], its title loaded.
Future<RouterHarness> _onRouter(
  WidgetTester tester,
  LoadedTitle loaded,
  FakeSourcesCalls calls, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  List<Override> more = const [],
}) async {
  final service = FakeTitleService();
  final (:target, :view) = targetOf(loaded);
  final app = await pumpRouterApp(
    tester,
    preset: preset,
    overrides: [
      ...titleOverrides(service: service, views: Stream.value(view)),
      ...sourcesOverrides(calls),
      ..._noDebrid,
      ...more,
    ],
  );
  unawaited(app.container.read(appNavigatorProvider).openTitle(target));
  await tester.pumpAndSettle();
  service.loads.single.answer(loaded);
  await tester.pumpAndSettle();
  return app;
}

/// The players in the tree, one that opens or leaves among them.
final _players = find.byType(PlayerProbe, skipOffstage: false);

/// Presses Play with [press] while the player of [app], closed a moment ago, is
/// still leaving: no second player comes, the press is refused and logged, and
/// the title page is on top once the first has gone.
Future<void> _pressWhileItLeaves(
  WidgetTester tester,
  RouterHarness app,
  Future<void> Function() press,
) async {
  expect(app.location, startsWith('/title'), reason: 'the player was closed');
  expect(_players, findsOneWidget, reason: 'and is still leaving');
  await press();
  await tester.pump();
  expect(_players, findsOneWidget, reason: 'no second player');
  expect(refusals(), [
    'Title page: ignored a play request while the player is up',
  ]);
  await tester.pumpAndSettle();
  expect(_players, findsNothing, reason: 'nor one that comes later');
  expect(find.byType(TitleScreen), findsOneWidget);
}

/// A navigator whose player can't open while [fails].
final class _FailingNavigator extends FakeNavigator {
  bool fails = true;

  @override
  Future<void> openPlayer(PlayerLaunch launch) async {
    await super.openPlayer(launch);
    if (fails) throw StateError('no player');
  }
}

void main() {
  setUpAll(loadAppTestFonts);

  // -- One player a press ------------------------------------------------------

  // A TV stick in a long frame, or a remote that sends its code twice, puts
  // every press on Play, since no frame has moved focus to the player yet.
  testWidgets("TV: OK pressed five times inside one frame on a provider's Play "
      'opens one player', (tester) async {
    await quietly(() async {
      await _onRouter(
        tester,
        skyLoaded(),
        FakeSourcesCalls(),
        preset: FormFactorPreset.tv,
      );
      expectFocus('title-play');
      for (var i = 0; i < 5; i++) {
        await _ok(tester);
      }
      await tester.pumpAndSettle();
      expect(_players, findsOneWidget);
      expect(refusals(), hasLength(4));
    });
  });

  // -- A player that leaves ----------------------------------------------------

  // Play has focus again, and takes a click, from the moment Back is pressed,
  // while the player's page fades out, or slides away on Apple's systems, with
  // its engine still playing. A press in that time opened a second player
  // (4A-4's review, finding 2). Each case presses before the exit ends, and
  // counts at once: the two are together only until the first has gone.
  for (final after in const [60, 180]) {
    testWidgets('TV: OK $after ms after Back, as the player leaves, opens no '
        'second one; once it has gone, OK opens one', (tester) async {
      await quietly(() async {
        final app = await _onRouter(
          tester,
          skyLoaded(),
          FakeSourcesCalls(),
          preset: FormFactorPreset.tv,
        );
        await _ok(tester);
        await tester.pumpAndSettle();
        expect(_players, findsOneWidget);

        // Back, a frame, and the time to the next press.
        await press(tester, 'B', between: Duration(milliseconds: after));
        await _pressWhileItLeaves(tester, app, () {
          expectFocus('title-play');
          return _ok(tester);
        });

        expectFocus('title-play');
        await _ok(tester);
        await tester.pumpAndSettle();
        expect(_players, findsOneWidget);
        expect(refusals(), hasLength(1));
      });
    });
  }

  // The pointer has stayed where it pressed Play. The player fades away in
  // 200 ms, on a Mac as elsewhere (the owner, 27 December 2026).
  for (final (platform, after) in const [
    (TargetPlatform.linux, 60),
    (TargetPlatform.linux, 180),
    (TargetPlatform.macOS, 60),
    (TargetPlatform.macOS, 180),
  ]) {
    testWidgets(
      'desktop: a click on Play $after ms after the player closed, as it '
      'leaves, opens no second one; once it has gone, a click opens one',
      (tester) async {
        await quietly(() async {
          final app = await _onRouter(
            tester,
            skyLoaded(),
            FakeSourcesCalls(),
            preset: FormFactorPreset.desktop,
          );
          final play = tester.getCenter(findStop('title-play'));
          Future<void> click() =>
              tester.tapAt(play, kind: PointerDeviceKind.mouse);
          await click();
          await tester.pumpAndSettle();
          expect(_players, findsOneWidget);

          app.router.pop();
          await tester.pump();
          await tester.pump(Duration(milliseconds: after));
          await _pressWhileItLeaves(tester, app, click);

          await click();
          await tester.pumpAndSettle();
          expect(_players, findsOneWidget);
          expect(refusals(), hasLength(1));
        });
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }

  testWidgets(
    "a play that begins as the title's page still slides in takes the "
    'picture where it will lie',
    (tester) async {
      await quietly(() async {
        const art = 'https://img.test/back.png';
        final film = skyLoaded();
        final loaded = LoadedTitle(
          film.item.copyWith(bannerUrl: art),
          film.origin,
        );
        final service = FakeTitleService();
        final (:target, :view) = targetOf(loaded);
        final app = await pumpRouterApp(
          tester,
          pictures: SilentCacheManager(),
          overrides: [
            ...titleOverrides(service: service, views: Stream.value(view)),
            ...sourcesOverrides(FakeSourcesCalls()),
            ..._noDebrid,
          ],
        );
        // As from a card, whose picture the page has from its first frame.
        app.container
            .read(titleSeedsProvider)
            .put(seedOf(loaded, backdropUrl: art));
        unawaited(
          app.container
              .read(appNavigatorProvider)
              .openTitle(target, autoPlay: true),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        service.loads.single.answer(loaded);
        for (var i = 0; i < 4 && _players.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        final page = find.byType(TitleScreen, skipOffstage: false);
        expect(
          tester.getRect(page).left,
          greaterThan(20),
          reason: 'the page is still on its way',
        );
        final picture = tester.widget<PlayerProbe>(_players).launch.picture;
        expect((picture?.left, picture?.width), (0, 390));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('a source picked twice opens one player', (tester) async {
    await quietly(() async {
      final calls = FakeSourcesCalls(nuvioActive: false);
      // The player stays up until the gate opens, as a real one stays until
      // it is closed.
      final navigator = FakeNavigator()..gate = Completer<void>();
      final loaded = stremioLoaded();
      await pumpLoadedTitle(
        tester,
        loaded: loaded,
        calls: calls,
        navigator: navigator,
      );
      // The pick reaches the page twice before the player is pushed, as a
      // source activated twice does.
      final page = playsOf(tester);
      final request = SourcesRequest(title: loaded);
      final shown = linksOf([firstStream, secondStream]);
      final pick = pickOf(shown[1], shown);
      unawaited(page.play(request, pick, prompts: const NoPrompts()));
      unawaited(page.play(request, pick, prompts: const NoPrompts()));
      await tester.pump();
      expect(navigator.launches, hasLength(1));
      expect(handedOver(navigator.launches.single), [
        secondStream.url,
        firstStream.url,
      ]);
      expect(refusals(), ['Title page: ignored a pick while a player opens']);

      // Once that player has closed, a pick plays.
      navigator.gate!.complete();
      await tester.pump();
      navigator.gate = null;
      await page.play(
        request,
        pickOf(shown[0], shown),
        prompts: const NoPrompts(),
      );
      expect(navigator.launches, hasLength(2));
      expect(handedOver(navigator.launches.last), [
        firstStream.url,
        secondStream.url,
      ]);
      expect(refusals(), hasLength(1));
    });
  });

  // The final review's M1: OK pressed twice inside one frame, as on a TV
  // stick in a long frame, or from a remote that sends its code twice. Both
  // presses land on Play, since focus moves into the panel only once a frame
  // has built it, and a second panel under the first would go on asking
  // under the player.
  testWidgets('TV: OK pressed twice inside one frame opens one sources panel, '
      'which asks once; once it has closed, OK opens one again', (
    tester,
  ) async {
    final calls = FakeSourcesCalls(nuvioActive: false);
    await pumpLoadedTitle(
      tester,
      loaded: stremioLoaded(),
      calls: calls,
      preset: FormFactorPreset.tv,
      more: _noDebrid,
    );
    expectFocus('title-find-streams');
    // No frame between them.
    await _ok(tester);
    await _ok(tester);
    await tester.pumpAndSettle();
    expect(sourcesPanels, findsOneWidget);
    expect(calls.stremioCalls, hasLength(1));

    // Back closes it, focus goes back to Play, and OK opens one again.
    await press(tester, 'B');
    await tester.pumpAndSettle();
    expect(sourcesPanels, findsNothing);
    expectFocus('title-find-streams');
    await _ok(tester);
    await tester.pumpAndSettle();
    expect(sourcesPanels, findsOneWidget);
    expect(calls.stremioCalls, hasLength(2));
  });

  // OK pressed twice on a TV: the second press lands on Play, which has
  // focus back as the panel leaves.
  testWidgets('Play opens no sources while a launch opens, or a player is '
      'up, and logs', (tester) async {
    await quietly(() async {
      final calls = FakeSourcesCalls(nuvioActive: false);
      final navigator = FakeNavigator()..gate = Completer<void>();
      final up = ValueNotifier<bool>(false);
      addTearDown(up.dispose);
      await pumpLoadedTitle(
        tester,
        loaded: stremioLoaded(),
        calls: calls,
        navigator: navigator,
        more: [..._noDebrid, playerUpProvider.overrideWithValue(up)],
      );
      await _openAndAnswer(tester, calls);
      await tester.tap(findStop(linkStop(1)));
      await tester.pumpAndSettle();
      expect(navigator.launches, hasLength(1));

      // Its launch opens: Play asks nothing.
      await tester.tap(findStop('title-find-streams'));
      await tester.pumpAndSettle();
      expect(sourcesPanels, findsNothing);
      expect(calls.stremioCalls, hasLength(1));
      // Its player is up: nor then.
      up.value = true;
      await tester.tap(findStop('title-find-streams'));
      await tester.pumpAndSettle();
      expect(sourcesPanels, findsNothing);
      expect(calls.stremioCalls, hasLength(1));
      expect(refusals(), [
        'Title page: ignored a play request while a player opens',
        'Title page: ignored a play request while the player is up',
      ]);

      // Its player closed: Play opens the sources again.
      up.value = false;
      navigator.gate!.complete();
      await tester.pumpAndSettle();
      await tester.tap(findStop('title-find-streams'));
      await tester.pumpAndSettle();
      expect(sourcesPanels, findsOneWidget);
      expect(calls.stremioCalls, hasLength(2));
    });
  });

  testWidgets('a launch has been pushed once its player is up: from then on '
      'the player being up is what refuses a pick', (tester) async {
    await quietly(() async {
      final calls = FakeSourcesCalls(nuvioActive: false);
      // A player that no pop closes: its openPlayer never completes.
      final navigator = FakeNavigator()..gate = Completer<void>();
      final up = ValueNotifier<bool>(false);
      addTearDown(up.dispose);
      await pumpLoadedTitle(
        tester,
        loaded: stremioLoaded(),
        calls: calls,
        navigator: navigator,
        more: [..._noDebrid, playerUpProvider.overrideWithValue(up)],
      );
      await _openAndAnswer(tester, calls);
      await tester.tap(findStop(linkStop(1)));
      await tester.pumpAndSettle();
      expect(navigator.launches, hasLength(1));

      // The player comes up, and goes some other way, as a link that
      // replaces the stack takes it.
      up.value = true;
      up.value = false;
      await _openAndAnswer(tester, calls);
      await tester.tap(findStop(linkStop(2)));
      await tester.pumpAndSettle();
      expect(navigator.launches, hasLength(2));
      expect(handedOver(navigator.launches.last), [_second, _first]);
      expect(refusals(), isEmpty);
    });
  });

  // The final review's M2: go_router completes a push's future only on a
  // pop, and a warm link while the player is up takes the player and the
  // title page off with a `go`: `openPlayer` never completes. A listener the
  // launch left on the app-wide player-up signal would hold the gone page, its
  // title and every episode, for the rest of the session.
  testWidgets('a warm link while the player is up leaves no listener of the '
      "page's on the player-up signal: it went as the player came up", (
    tester,
  ) async {
    final calls = FakeSourcesCalls(nuvioActive: false);
    final loaded = stremioLoaded();
    final app = await _onRouter(
      tester,
      loaded,
      calls,
      more: [
        playerPresenceProvider.overrideWith((ref) {
          final presence = KeptPlayerPresence(
            ref.watch(playerOnTopProvider),
            ref.watch(playerPagesProvider),
          );
          ref.onDispose(presence.dispose);
          return presence;
        }),
      ],
    );
    final up = app.container.read(playerUpProvider) as KeptPlayerPresence;
    final page = titlePageOf(tester.element(find.byType(TitleScreen)));
    expect(app.container.read(page.launch.exists), isTrue);
    await _openAndAnswer(tester, calls);
    expect(up.listeners, isEmpty, reason: 'nothing else listens to it');

    await tester.tap(findStop(linkStop(1)));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerProbe), findsOneWidget);
    expect(up.value, isTrue);
    expect(
      up.listeners,
      isEmpty,
      reason: 'the launch stops listening once it is up',
    );

    // A warm link for another title, while the player is up: the player and
    // the page go with a go, and openPlayer never completes.
    await sendLink(
      tester,
      'skystreamapp://open'
      '${titleLocation(const ProviderTitle(skyPlugin, 'https://site.test/other', name: 'Other'))}',
    );
    expect(find.byType(PlayerProbe, skipOffstage: false), findsNothing);
    expect(up.value, isFalse);
    expect(
      app.container.read(page.launch.exists),
      isFalse,
      reason: 'the page went',
    );
    expect(up.listeners, isEmpty, reason: 'no listener of it is left');
  });

  // The launch's listener goes with the page too, when the page goes before
  // the player is up.
  test('a page that goes while its launch waits to be pushed leaves no '
      'listener on the player-up signal', () async {
    final loaded = stremioLoaded();
    final up = PlayerUp();
    addTearDown(up.dispose);
    // A launch that is never pushed: the player never comes up, and
    // openPlayer never completes.
    final navigator = FakeNavigator()..gate = Completer<void>();
    final page = await loadedPage(
      loaded,
      config: debridOff,
      service: FakeDebridService(),
      navigator: navigator,
      up: up,
    );
    final shown = linksOf([firstStream, secondStream]);
    unawaited(
      page.launch.play(
        SourcesRequest(title: loaded),
        pickOf(shown[0], shown),
        prompts: const NoPrompts(),
      ),
    );
    expect(navigator.launches, hasLength(1));
    expect(up.listeners, hasLength(1), reason: 'the launch waits for it');

    // The page goes, as a go takes it, before the player is up.
    page.close();
    await pumpEventQueue();
    expect(page.container.read(page.key.launch.exists), isFalse);
    expect(up.listeners, isEmpty);
  });

  // -- One launcher for the app ------------------------------------------------

  // Two pages of one title have their plays each: their routes differ (plan
  // 4B, 4B-R1).
  for (final (what, other) in [
    ('two titles', stremioLoaded(id: 'tt0078748')),
    ('two pages of one title', stremioLoaded()),
  ]) {
    test('$what never both launch: while a player opens for one, or is up, '
        'the other opens neither a player nor its sources', () async {
      await quietly(() async {
        final navigator = FakeNavigator()..gate = Completer<void>();
        final up = PlayerUp();
        addTearDown(up.dispose);
        final film = stremioLoaded();
        final page = await loadedPage(
          film,
          config: debridOff,
          service: FakeDebridService(),
          navigator: navigator,
          up: up,
        );
        final first = page.launch;
        final second = (await openPage(
          page.container,
          other,
          route: 'another route',
        )).launch;
        expect(second, isNot(same(first)));
        final shown = linksOf([firstStream]);
        final pick = pickOf(shown.single, shown);
        final request = SourcesRequest(title: other);

        unawaited(
          first.play(
            SourcesRequest(title: film),
            pick,
            prompts: const NoPrompts(),
          ),
        );
        unawaited(second.play(request, pick, prompts: const NoPrompts()));
        expect(navigator.launches, hasLength(1));
        expect(second.mayOpenSources(), isFalse);

        // Its player is up: nor then.
        up.value = true;
        unawaited(second.play(request, pick, prompts: const NoPrompts()));
        expect(navigator.launches, hasLength(1));
        expect(refusals(), [
          'Title page: ignored a pick while a player opens',
          'Title page: ignored a play request while a player opens',
          'Title page: ignored a pick while the player is up',
        ]);

        // It closed: the other page plays.
        up.value = false;
        expect(second.mayOpenSources(), isTrue);
        unawaited(second.play(request, pick, prompts: const NoPrompts()));
        expect(navigator.launches, hasLength(2));
      });
    });
  }

  test("a player that can't open holds nothing: the next pick plays", () async {
    final navigator = _FailingNavigator();
    final film = stremioLoaded();
    final page = await loadedPage(
      film,
      config: debridOff,
      service: FakeDebridService(),
      navigator: navigator,
    );
    final request = SourcesRequest(title: film);
    final shown = linksOf([firstStream]);
    final pick = pickOf(shown.single, shown);
    await expectLater(
      page.launch.play(request, pick, prompts: const NoPrompts()),
      throwsStateError,
    );
    navigator.fails = false;
    await page.launch.play(request, pick, prompts: const NoPrompts());
    expect(navigator.launches, hasLength(2));
  });

  // -- The panel's exit --------------------------------------------------------

  // Ruling 2J-23, M14: the pick pops the panel, and a tap that lands during
  // its exit would pop the next route, the title page. Flutter keeps a
  // pointer from it (the navigator absorbs pointers until the next frame, and
  // a leaving route ignores them), and gives focus, and so a key, back to the
  // page. A screen reader's tap still reaches the row until the next frame
  // draws the panel leaving, so the second tap here is one.
  testWidgets("M14: a second tap during the panel's exit pops nothing: the "
      'title page is still there, under one player', (tester) async {
    final semantics = tester.ensureSemantics();
    // Disposed in a finally block and not with addTearDown: the framework's
    // end-of-test check runs before the tear-downs (1E Ruling 26).
    try {
      await _secondTapDuringExit(tester);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('a pick while a player is up opens none, and logs', (
    tester,
  ) async {
    await quietly(() async {
      final calls = FakeSourcesCalls(nuvioActive: false);
      final navigator = FakeNavigator();
      final up = ValueNotifier<bool>(false);
      addTearDown(up.dispose);
      await pumpLoadedTitle(
        tester,
        loaded: stremioLoaded(),
        calls: calls,
        navigator: navigator,
        more: [..._noDebrid, playerUpProvider.overrideWithValue(up)],
      );
      await _openAndAnswer(tester, calls);
      // A player came up while the panel was open.
      up.value = true;
      await tester.tap(findStop(linkStop(1)));
      await tester.pumpAndSettle();
      expect(navigator.launches, isEmpty);
      expect(refusals(), hasLength(1));
      expect(find.byType(TitleScreen), findsOneWidget);
      expect(findStop(linkStop(1)), findsNothing, reason: 'it closed');
    });
  });
}

/// Opens a film's panel on the real router, picks its first source, and has
/// a screen reader tap that source again before the next frame, as the panel
/// begins to leave; then checks that the title page is still there, under one
/// player, and comes back with Back.
Future<void> _secondTapDuringExit(WidgetTester tester) => quietly(() async {
  final calls = FakeSourcesCalls(nuvioActive: false);
  final app = await _onRouter(tester, stremioLoaded(), calls);
  await _openAndAnswer(tester, calls);

  final source = find.semantics.byPredicate(
    (node) =>
        // The card, not the chip "1080p+".
        node.label.contains('Glass Harbor 1080p') &&
        node.getSemanticsData().hasAction(SemanticsAction.tap),
  );
  tester.semantics.tap(source); // the pick: the panel begins to leave
  await tester.idle(); // the pick plays: the player is pushed
  expect(app.location, kPlayerPath);
  tester.semantics.tap(source); // a second tap, as the panel leaves
  await tester.pumpAndSettle();
  expect(app.location, kPlayerPath);
  expect(find.byType(PlayerProbe, skipOffstage: false), findsOneWidget);
  expect(
    find.byType(TitleScreen, skipOffstage: false),
    findsOneWidget,
    reason: 'the title page is still under the player',
  );
  expect(
    handedOver(
      tester
          .widget<PlayerProbe>(find.byType(PlayerProbe, skipOffstage: false))
          .launch,
    ),
    [_first, _second],
  );

  // Back closes the player, and the title page shows again.
  app.router.pop();
  await tester.pumpAndSettle();
  expect(find.byType(PlayerProbe, skipOffstage: false), findsNothing);
  expect(find.byType(TitleScreen), findsOneWidget);
  expect(app.location, startsWith('/title'));
});
