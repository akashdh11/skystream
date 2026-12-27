// Home's header while Home loads over its titles: what the person stands on stays the
// one it is, with the focus on it, in every form of the header; and one sign turns, not
// two (the owner's program lead, 30 December 2026).
//
// Every provider, title and name is made up.
import 'dart:async' show Completer;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        NfArtworkScope,
        NfIcons,
        NfSpinner,
        PassThroughArtworkUrlResolver;
import 'package:sky_data/in_memory.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, findStop, focusedStopId, press, stopNode;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/profiles/profile_choice.dart';
import 'package:skystream/common/profiles/profiles.dart';
import 'package:skystream/features/home/home.dart';
import 'package:skystream/features/profiles/profiles.dart' show ProfilePicture;

import '../../app/support/test_preferences.dart';
import '../../common/home/support/home_fakes.dart' show alphaBase;
import '../../support/app_golden.dart';
import '../../support/silent_cache_manager.dart';
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/home_screen_fakes.dart';

/// Two, so that the open one's picture stands in the header, after the provider.
const _profiles = [
  Profile(id: Profile.firstId, position: 0, name: 'Akira'),
  Profile(id: '000000000000000000000000000000a2', position: 1, name: 'Maya'),
];

/// Home with the titles of `Alpha`, in a window like [preset]: the feed it shows.
Future<FixedHomeFeed> _pump(
  WidgetTester tester,
  FormFactorPreset preset,
) async {
  addTearDown(tester.view.reset);
  final settings = await testPreferences();
  await pumpAppScreen(
    tester,
    ShellInsets(
      insets: switch (preset) {
        FormFactorPreset.phonePortrait || FormFactorPreset.desktopNarrow =>
          const EdgeInsetsDirectional.only(bottom: 84),
        FormFactorPreset.tv => const EdgeInsetsDirectional.only(start: 40),
        _ => const EdgeInsetsDirectional.only(top: 80),
      },
      child: NfArtworkScope(
        resolver: const PassThroughArtworkUrlResolver(),
        cacheManager: SilentCacheManager(),
        child: HomeScreen(
          openPicker: (context, {required choice}) async => null,
        ),
      ),
    ),
    preset: preset,
    overrides: [
      ...homeScreenOverrides(
        choice: HomeChosen(alphaBase.id),
        view: const AsyncData(HomeProviders([alphaBase])),
        feed: rowsFeed(),
        continueWatching: const [],
        navigator: FakeNavigator(),
        facts: preset.isTv ? tvMidFacts : homePhoneFacts,
      ),
      profileStoreProvider.overrideWithValue(
        InMemoryProfileStore(profiles: _profiles),
      ),
      preferencesProvider.overrideWithValue(settings),
      profileChoiceProvider.overrideWithValue(
        ProfileChoice()..make(Profile.firstId),
      ),
    ],
  );
  for (var i = 0; i < 4; i++) {
    await tester.pump();
  }
  return ProviderScope.containerOf(tester.element(find.byType(HomeScreen)))
          .read(homeFeedProvider.notifier)
      as FixedHomeFeed;
}

void _focusOn(WidgetTester tester, String id) {
  final home = tester.element(find.byType(HomeScreen));
  expect(
    FocusEngine.of(home).focusStop(FocusMemory.routeKeyOf(home), id),
    isTrue,
    reason: 'focus on $id',
  );
}

/// A pull by finger, far enough to ask.
Future<void> _pull(WidgetTester tester) async {
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  final finger = await tester.startGesture(size.center(Offset.zero));
  for (var step = 0; step < 12; step++) {
    await finger.moveBy(Offset(0, size.height / 24));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await finger.up();
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  setUpAll(loadAppTestFonts);

  const refresh = 'home-refresh';

  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.phoneLandscape,
    FormFactorPreset.tabletPortrait,
    FormFactorPreset.desktop,
    FormFactorPreset.desktopNarrow,
    FormFactorPreset.tv,
  ]) {
    for (final end in [
      rowsFeed(),
      // The status comes as the load's word goes.
      rowsFeed(phase: HomeFeedPhase.failed, failure: FailureReason.offline),
    ]) {
      testWidgets("the header's controls stay the ones they are, with the focus, as a load "
          'begins and ends ${end.phase.name}: ${preset.name}', (tester) async {
        final feed = await _pump(tester, preset);
        final stops = [
          for (final id in [
            refresh,
            'home-search',
            'home-pill',
            ProfilePicture.stopId,
          ])
            if (findStop(id).evaluate().isNotEmpty) id,
        ];
        expect(stops, containsAll(['home-pill', ProfilePicture.stopId]));
        expect(
          stops.contains(refresh),
          preset != FormFactorPreset.phonePortrait,
        );
        for (final on in stops) {
          feed.emit(rowsFeed());
          await tester.pumpAndSettle();
          _focusOn(tester, on);
          await tester.pumpAndSettle();
          final before = {
            for (final id in stops) id: tester.element(findStop(id)),
          };
          final node = stopNode(on);
          Future<void> look(String when) async {
            for (var frame = 0; frame < 4; frame++) {
              await tester.pump(const Duration(milliseconds: 16));
              final why = '$on, $when, frame $frame';
              expect(focusedStopId(), on, reason: why);
              expect(stopNode(on), same(node), reason: why);
              for (final MapEntry(key: id, value: element) in before.entries) {
                expect(
                  tester.element(findStop(id)),
                  same(element),
                  reason: '$why: $id',
                );
              }
            }
          }

          if (on == refresh) {
            final answer = feed.holdRefresh();
            await press(tester, 'O', between: Duration.zero);
            expect(feed.calls, ['refresh']);
            feed.emit(rowsFeed(phase: HomeFeedPhase.loading));
            await look('it begins');
            expect(find.byType(NfSpinner), findsOneWidget);
            await tester.pump(const Duration(seconds: 1));
            feed.emit(end);
            answer.complete();
            await look('it ends');
          } else {
            feed.emit(rowsFeed(phase: HomeFeedPhase.loading));
            await look('it begins');
            await tester.pump(const Duration(seconds: 1));
            feed.emit(end);
            await look('it ends');
          }
          expect(find.byType(NfSpinner), findsNothing);
        }
      });
    }
  }

  for (final preset in [
    FormFactorPreset.phoneLandscape,
    FormFactorPreset.tabletPortrait,
    FormFactorPreset.tabletLandscape,
  ]) {
    testWidgets(
      "one sign turns: the disc after a pull, else Refresh's own: ${preset.name}",
      (tester) async {
        final feed = await _pump(tester, preset);
        final arrow = find.descendant(
          of: findStop(refresh),
          matching: find.byIcon(NfIcons.refresh),
        );
        final spinner = find.byType(NfSpinner);
        final word = find.semantics.byLabel('Loading…');
        // Where the word is heard: on the disc under the controls, or on their line.
        double wordTop() =>
            tester.getRect(find.bySemanticsLabel('Loading…')).top;
        double foot() => tester.getRect(findStop(refresh)).bottom;
        void onDisc(String why) {
          expect(spinner, findsNothing, reason: why);
          expect(arrow, findsOneWidget, reason: why);
          expect(word, findsOne, reason: why);
          expect(wordTop(), greaterThanOrEqualTo(foot()), reason: why);
        }

        void onRefresh(String why) {
          expect(spinner, findsOneWidget, reason: why);
          expect(arrow, findsNothing, reason: why);
          expect(word, findsOne, reason: why);
          expect(wordTop(), lessThan(foot()), reason: why);
        }

        void atRest(String why) {
          expect(spinner, findsNothing, reason: why);
          expect(arrow, findsOneWidget, reason: why);
          expect(word, findsNothing, reason: why);
        }

        Completer<void> begins() {
          feed.calls.clear();
          return feed.holdRefresh();
        }

        Future<void> ends(Completer<void> answer) async {
          feed.emit(rowsFeed());
          answer.complete();
          // Nothing turns on after it, not for one frame.
          for (var frame = 0; frame < 4; frame++) {
            await tester.pump(const Duration(milliseconds: 16));
          }
        }

        // A pull, and a press on Refresh while it runs: one action, on the disc.
        var answer = begins();
        await _pull(tester);
        feed.emit(rowsFeed(phase: HomeFeedPhase.loading));
        await tester.pump();
        onDisc('a pull');
        await tester.tap(findStop(refresh));
        await tester.pump(const Duration(seconds: 1));
        expect(feed.calls, ['refresh']);
        onDisc('a press while it runs');
        await ends(answer);
        expect(spinner, findsNothing);
        await tester.pumpAndSettle();
        atRest('the pull is over');

        // A press, and a pull while it runs: the disc takes over.
        answer = begins();
        await tester.tap(findStop(refresh));
        feed.emit(rowsFeed(phase: HomeFeedPhase.loading));
        await tester.pump(const Duration(milliseconds: 100));
        onRefresh('a press');
        await _pull(tester);
        expect(feed.calls, ['refresh']);
        onDisc('a pull while it runs');
        await ends(answer);
        await tester.pumpAndSettle();
        atRest('both are over');

        // One that comes by itself, and a pull while it runs.
        answer = begins();
        feed.emit(rowsFeed(phase: HomeFeedPhase.loading));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        onRefresh('by itself');
        await _pull(tester);
        onDisc('a pull while that runs');
        await ends(answer);
        await tester.pumpAndSettle();
        atRest('that is over');
      },
      semanticsEnabled: true,
    );
  }
}
