// What Play says and plays on a title's page (plan 4B, Task 4B-2; 4B-R2, R7 to
// R9): the episode to go on with, by the same way as that episode's own row.
// What it plays is worked out in play_plan.dart; which season the page opens at
// is title_opening_test.dart's.
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show TmdbOffline;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/playback/external_call.dart';
import 'package:skystream/common/playback/external_players.dart';
import 'package:skystream/common/playback/external_start.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart'
    show PlayerSettings, playerSettingsProvider;
import 'package:skystream/features/title/application/other_player.dart';
import 'package:skystream/features/title/presentation/episode_list.dart';
import 'package:skystream/features/title/title.dart';

import '../../support/app_golden.dart';
import '../developer/support/fakes.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

const _play = 'title-play';

/// A provider's series of two seasons of three.
final _series = skyLoaded(
  episodes: [
    ...episodesAt('https://site.test', 3),
    ...episodesAt('https://site.test', 3, season: 2),
  ],
);

/// What Play says.
String _said(WidgetTester tester) => tester
    .widget<NfButton>(
      find.ancestor(of: findStop(_play), matching: find.byType(NfButton)),
    )
    .label;

FakeHistory _at(LoadedTitle loaded, Episode? episode, {double at = 0.4}) =>
    FakeHistory(row: rowOf(loaded.item.url, episode, at: at));

OtherPlayer _player(String id, TargetPlatform platform) {
  final player = externalPlayerById(id)!;
  return OtherPlayer(player, player.starts[platform]!);
}

void main() {
  final second = _series.item.episodes![4];

  for (final (what, loaded, history, says) in [
    ('a film', skyLoaded(), null, 'Play'),
    ('a film in the middle', skyLoaded(), _at(skyLoaded(), null), 'Resume'),
    (
      'a film watched, but for its last minutes',
      skyLoaded(),
      _at(skyLoaded(), null, at: 0.87),
      'Resume',
    ),
    (
      'a film watched to its end',
      skyLoaded(),
      _at(skyLoaded(), null, at: 0.95),
      'Play',
    ),
    ('a series', _series, null, 'Play S1 E1'),
    ('a series in the middle', _series, _at(_series, second), 'Resume S2 E2'),
    (
      'a series between two episodes',
      _series,
      _at(_series, second, at: 1),
      'Play S2 E3',
    ),
    (
      'a series of one season',
      skyLoaded(episodes: episodesAt('https://site.test', 3)),
      null,
      'Play E1',
    ),
    (
      'a live channel, whose first entry has a number',
      skyLoaded(
        type: MultimediaContentType.livestream,
        episodes: episodesAt('https://site.test', 2),
      ),
      null,
      'Play',
    ),
  ]) {
    testWidgets('$what: $says', (tester) async {
      await pumpLoadedTitle(
        tester,
        loaded: loaded,
        calls: FakeSourcesCalls(),
        history: history,
      );
      expect(_said(tester), says);
    });
  }

  testWidgets('the title, Play\'s words and the season come in one frame, and '
      'stay', (tester) async {
    final service = FakeTitleService();
    final (:target, :view) = targetOf(_series);
    final history = _at(_series, second)..row.hold();
    await pumpAppScreen(
      tester,
      TitleScreen(target: target),
      preset: FormFactorPreset.tv,
      overrides: [
        ...titleOverrides(
          service: service,
          views: Stream.value(view),
          history: history,
        ),
        ...sourcesOverrides(FakeSourcesCalls()),
      ],
    );
    await tester.pump();
    service.loads.single.answer(_series);
    final seen = <(bool, String?, bool, bool)>[];
    for (var frame = 0; frame < 30; frame++) {
      // The history answers after the title has.
      if (frame == 10) history.row.letGo();
      await tester.pump(const Duration(milliseconds: 16));
      final hasPlay = findStop(_play).evaluate().isNotEmpty;
      final now = (
        find.byType(NfSkeleton).evaluate().isEmpty,
        hasPlay ? _said(tester) : null,
        findStop('title-episode-2-1').evaluate().isNotEmpty,
        findStop('title-episode-1-1').evaluate().isNotEmpty,
      );
      if (seen.isEmpty || seen.last != now) seen.add(now);
    }
    expect(seen, [
      (false, 'Play', false, false),
      (true, 'Resume S2 E2', true, false),
    ]);
    expectFocus(_play);
  });

  testWidgets('Play plays the episode it names, as its row does', (
    tester,
  ) async {
    final navigator = FakeNavigator();
    await pumpLoadedTitle(
      tester,
      loaded: _series,
      calls: FakeSourcesCalls(),
      navigator: navigator,
      history: _at(_series, second),
    );
    await makeTall(tester);
    await tester.tap(findStop(_play));
    await tester.pump();
    await tester.tap(findStop('title-episode-2-2'));
    await tester.pump();
    final [byPlay, byRow] = navigator.launches;
    expect(byPlay.episode, second);
    expect(byPlay.videoUrl, second.url);
    expect((byRow.episode, byRow.videoUrl), (byPlay.episode, byPlay.videoUrl));
  });

  testWidgets('once the player has gone on to the next season, Play names '
      'that, and the page stays at the season it had open', (tester) async {
    final history = _at(_series, _series.item.episodes![2]);
    await pumpLoadedTitle(
      tester,
      loaded: _series,
      calls: FakeSourcesCalls(),
      history: history,
    );
    expect(_said(tester), 'Resume S1 E3');
    history.row.say(
      rowOf(
        _series.item.url,
        _series.item.episodes![3],
        at: 0,
        movedOn: true,
        time: 2000,
      ),
    );
    await tester.pumpAndSettle();
    expect(_said(tester), 'Play S2 E1');
    expect(findStop('title-episode-1-1'), findsOneWidget);
    expect(findStop('title-episode-2-1'), findsNothing);
  });

  group('TV: Play that waits for a season', () {
    final series = tmdbLoaded(
      kind: TmdbKind.tv,
      id: 1001,
      title: 'Stand-in Series 1001',
      seasons: const [1, 2],
    );

    /// Opens the page at the end of the first season, and then finishes that:
    /// Play goes on in the second, which was asked for and hasn't come.
    Future<FakeTitleService> openAtTheEnd(
      WidgetTester tester,
      FakeSourcesCalls calls,
    ) async {
      final service = FakeTitleService();
      final first = tmdbEpisodesAt(1001, 1, 3);
      final history = _at(series, first.last);
      final (:target, :view) = targetOf(series);
      await pumpAppScreen(
        tester,
        TitleScreen(target: target),
        preset: FormFactorPreset.tv,
        overrides: [
          ...titleOverrides(
            service: service,
            views: Stream.value(view),
            history: history,
          ),
          ...sourcesOverrides(calls),
        ],
      );
      await tester.pump();
      service.loads.single.answer(series);
      await letLand(tester);
      service.episodeLoads.single.answer(first);
      await tester.pumpAndSettle();
      expectFocus(_play);
      history.row.say(rowOf(series.item.url, first.last, at: 1, time: 2000));
      await tester.pumpAndSettle();
      expect(_said(tester), 'Play');
      expect(service.episodeLoads.last.season, 2);
      return service;
    }

    testWidgets('and can\'t have it opens that season, and the focus stays on '
        'Play', (tester) async {
      final service = await openAtTheEnd(tester, FakeSourcesCalls());
      makeRoomForSources(tester);
      service.episodeLoads.last.fail(const TmdbOffline());
      await tester.pumpAndSettle();
      expect(find.text("Couldn't connect"), findsNothing);

      await press(tester, 'O');
      service.episodeLoads.last.fail(const TmdbOffline());
      await tester.pumpAndSettle();
      expect(find.text("Couldn't connect"), findsOneWidget);
      expect(findStop(seasonRetryStop), findsOneWidget);
      expectFocus(_play);
    });

    testWidgets('plays once it is there, but not when another page has covered '
        'this one meanwhile', (tester) async {
      for (final isCovered in [false, true]) {
        await tester.pumpWidget(const SizedBox());
        final calls = FakeSourcesCalls();
        final service = await openAtTheEnd(tester, calls);
        await press(tester, 'O');
        final navigator = Navigator.of(
          tester.element(find.byType(TitleScreen)),
        );
        if (isCovered) {
          navigator.push(_cover());
          await tester.pumpAndSettle();
        }
        service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 2, 3));
        await tester.pumpAndSettle();
        if (isCovered) {
          navigator.pop();
          await tester.pumpAndSettle();
        }
        // A TMDB title's play asks for its sources.
        expect(calls.scopes, isCovered ? isEmpty : isNotEmpty);
      }
    });
  });

  group('with another player', () {
    /// Presses Play of a film 24 minutes in, whose provider gives one link.
    Future<ExternalCall> play(WidgetTester tester, OtherPlayer other) async {
      final calls = FakeSourcesCalls(nuvioActive: false);
      final starter = _Starter();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        _network,
        (_) async => ['wifi'],
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          _network,
          null,
        ),
      );
      final film = skyLoaded();
      await pumpLoadedTitle(
        tester,
        loaded: film,
        calls: calls,
        history: _at(film, null),
        otherPlayer: other,
        more: [
          playerSettingsProvider.overrideWithBuild(
            (_, _) => const PlayerSettings(),
          ),
          externalStarterProvider.overrideWithValue(starter),
        ],
      );
      expect(_said(tester), other.takesPlace ? 'Resume' : 'Play');
      // Never pumpAndSettle here: the dialog that asks has a spinner.
      Future<void> pass() async {
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 150));
        }
      }

      await tester.tap(findStop(_play));
      await pass();
      calls.providerCalls.single.answer([
        providerStream('https://cdn.test/1.mp4'),
      ]);
      await pass();
      await tester.pump(const Duration(seconds: 6));
      return starter.calls.single;
    }

    testWidgets('one that takes a place is told it', (tester) async {
      final call = await play(tester, _player('mpv', TargetPlatform.linux));
      expect((call as CommandCall).arguments.join(' '), contains('1440'));
    });

    testWidgets('one that takes none starts over, and Play says so', (
      tester,
    ) async {
      final others = [
        for (final player in kExternalPlayers)
          for (final start in player.starts.values)
            if (!start.takesPlace) OtherPlayer(player, start),
      ];
      expect(others, isNotEmpty);
      await play(tester, others.first);
    });
  });

  testWidgets('a page that another covers reads nothing of what was watched, '
      'and has the latest when that one goes', (tester) async {
    final history = _at(_series, second);
    await pumpLoadedTitle(
      tester,
      loaded: _series,
      calls: FakeSourcesCalls(),
      history: history,
    );
    expect(history.row.awake, 1);
    final navigator = Navigator.of(tester.element(find.byType(TitleScreen)));
    navigator.push(_cover());
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 300));
    expect(history.row.awake, 0);
    final third = _series.item.episodes![5];
    history.row.say(rowOf(_series.item.url, third, time: 2000));
    await tester.pumpAndSettle();
    navigator.pop();
    await tester.pumpAndSettle();
    expect(_said(tester), 'Resume S2 E3');
  });
}

/// Another page, there at once.
Route<void> _cover() => PageRouteBuilder<void>(
  transitionDuration: Duration.zero,
  reverseTransitionDuration: Duration.zero,
  pageBuilder: (_, _, _) => const SizedBox.expand(),
);

const _network = MethodChannel('dev.fluttercommunity.plus/connectivity');

/// Starts nothing, and says that it did.
final class _Starter implements ExternalStarter {
  final calls = <ExternalCall>[];

  @override
  Future<ExternalOutcome> start(ExternalCall call) async {
    calls.add(call);
    return ExternalOutcome.started;
  }
}
