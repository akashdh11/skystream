/// What a viewing leaves in Continue watching, and where it goes on from there:
/// the player, its recorder and its tracker over the history the app keeps.
///
/// The store is the real one, in memory. Half of what these cases are about is
/// which write lands last, and a recording fake has no such order.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show AppDatabase;
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        episodeWatchStoreProvider,
        historyStoreProvider,
        preferencesProvider;
import 'package:skystream/core/services/download_service.dart';
import 'package:skystream/core/storage/episode_watch_repository.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/domain/playback_progress.dart';
import 'package:skystream/features/player/domain/source_check.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/common/tracking/sync_progress_item.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';

import '../../support/fake_watch_tracker.dart';
import '../../app/support/test_preferences.dart';
import 'support/engine_driver.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

/// A hundred minutes, in milliseconds: a minute is one per cent.
const int _length = 6000000;

int _at(num percent) => (percent * _length / 100).round();

/// A tracker nobody is signed in to, which keeps what it would have been told.
class _Trackers extends FakeWatchTracker {
  /// The titles said to be watched, by their URL.
  final List<String> watched = <String>[];

  @override
  Future<void> markWatched(
    MultimediaItem item,
    Episode? episode, {
    required String sessionKey,
  }) async => watched.add(item.url);
}

/// The app's history over a database of its own.
class _History {
  _History._(this._container);

  final ProviderContainer _container;
  final _Trackers trackers = _Trackers();

  /// Opens one, with [synced] as what the other devices have sent. In a widget
  /// test it takes the [tester], since its database answers as frames pass.
  static Future<_History> open({
    WidgetTester? tester,
    List<SyncProgressItem> synced = const <SyncProgressItem>[],
  }) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        preferencesProvider.overrideWithValue(await testPreferences()),
        watchTrackerProvider.overrideWithValue(
          FakeWatchTracker()..places = () async => synced,
        ),
      ],
    );
    addTearDown(container.dispose);
    final warm = Future.wait([
      container.read(historyStoreProvider).warm(),
      container.read(episodeWatchStoreProvider).warm(),
    ]);
    if (tester != null) await settle(tester);
    await warm;
    return _History._(container);
  }

  HistoryRepository get _repository =>
      _container.read(historyRepositoryProvider);

  /// The player writes here.
  List<Override> get overrides => [
    historyRepositoryProvider.overrideWithValue(_repository),
    watchHistoryProvider.overrideWith(WatchHistory.new),
    episodeWatchRepositoryProvider.overrideWithValue(
      _container.read(episodeWatchRepositoryProvider),
    ),
    watchTrackerProvider.overrideWithValue(trackers),
  ];

  /// What Continue watching holds: each title, the episode it stands at and
  /// the place there.
  List<(String, String?, int)> get rows => [
    for (final row in _repository.getWatchHistory())
      (row.item.url, row.lastEpisodeUrl, row.position),
  ];

  /// Leaves [episode] of [title] at [percent].
  Future<void> leave(MultimediaItem title, Episode episode, num percent) =>
      _repository.saveProgress(
        title,
        _at(percent),
        _length,
        lastEpisodeUrl: episode.url,
        season: episode.season,
        episode: episode.episode,
      );

  /// Where [episode] of [title] starts, in minutes; null at its beginning.
  Future<int?> startOf(MultimediaItem title, Episode episode) async =>
      (await resolveResumePoint(
        read: _container.read,
        item: title,
        episode: episode,
        videoUrl: episode.url,
      ))?.position.inMinutes;

  bool isWatched(MultimediaItem title, Episode episode) => _container
      .read(episodeWatchRepositoryProvider)
      .isWatched(title.url, episode);
}

Episode _episode(int number) => Episode(
  name: 'Episode $number',
  url: 'https://example.com/show/$number',
  season: 1,
  episode: number,
);

MultimediaItem _series([List<Episode>? episodes]) => MultimediaItem(
  title: 'Show',
  url: 'https://example.com/show',
  posterUrl: '',
  provider: 'Remote',
  contentType: MultimediaContentType.series,
  episodes: episodes,
);

/// Episode [number] of [_series] left at [percent] on another device, [ago].
SyncProgressItem _elsewhere(int number, double percent, Duration ago) =>
    SyncProgressItem(
      title: 'Show',
      progressPercentage: percent,
      pausedAt: DateTime.now().subtract(ago),
      type: MultimediaContentType.series,
      season: 1,
      episode: number,
    );

void main() {
  onEveryEngine(_cases);
  _storeCases();
}

void _cases() {
  group('Continue watching after', () {
    setUp(installEngineMocks);
    tearDown(removeEngineMocks);

    /// The address of the film that [pumpPlayer] plays.
    const film = 'https://example.com/movie.mp4';

    Future<_History> play(
      WidgetTester tester, {
      MultimediaItem? item,
      Episode? episode,
      List<StreamResult>? sources,
      Future<CheckResult> Function(StreamResult stream) check = answeringCheck,
      Future<void> Function(_History history)? before,
    }) async {
      final history = await _History.open(tester: tester);
      final seeded = before?.call(history);
      await settle(tester);
      await seeded;
      await pumpPlayer(
        tester,
        item: item,
        episode: episode,
        videoUrl: episode?.url,
        preloadedStreams: sources,
        isTv: false,
        pushed: true,
        overrides: [
          ...history.overrides,
          sourceCheckProvider.overrideWithValue(check),
          downloadServiceProvider.overrideWith(
            (ref) => GatedDownloads(ref)..gate.complete(),
          ),
        ],
      );
      return history;
    }

    Future<void> playTo(
      WidgetTester tester,
      num percent, {
      int length = _length,
    }) => sendEvent(tester, snapshot(position: _at(percent), duration: length));

    /// The source that plays breaks off, and recovery ends up at [next].
    Future<void> breakOff(WidgetTester tester, {required String next}) async {
      await sendEvent(
        tester,
        snapshot(state: 'error', position: 0, duration: _length),
      );
      await settle(tester);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      final opened = engineOpens();
      expect(opened.length, greaterThan(1));
      expect(opened.last.url, next);
    }

    Future<void> leave(WidgetTester tester) async {
      await sendBack(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(PlayerKeys.screen), findsNothing);
      await settle(tester);
    }

    testWidgets(
      'a film watched into its credits: it is gone, and stays so',
      variant: texturePlatform,
      (tester) async {
        final history = await play(tester);

        await playTo(tester, 80.1);
        expect(history.rows, [(film, null, _at(80.1))]);
        await playTo(tester, 85);
        expect(history.rows, isEmpty);
        await playTo(tester, 85.2);
        await playTo(tester, 95);
        expect(history.rows, isEmpty);

        await leave(tester);
        expect(history.rows, isEmpty);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'an episode watched into its credits: the series stands at the next one, '
      'where that was left',
      variant: texturePlatform,
      (tester) async {
        final [one, two] = [_episode(1), _episode(2)];
        final show = _series([one, two]);
        final history = await play(
          tester,
          item: show,
          episode: one,
          before: (history) => history.leave(show, two, 30),
        );

        await playTo(tester, 80.1);
        expect(history.rows, [(show.url, one.url, _at(80.1))]);
        await playTo(tester, 85);
        expect(history.rows, [(show.url, two.url, _at(30))]);
        await playTo(tester, 85.2);
        await playTo(tester, 95);
        await leave(tester);

        expect(history.rows, [(show.url, two.url, _at(30))]);
        expect(history.isWatched(show, one), isTrue);
        expect(history.isWatched(show, two), isFalse);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'going on in the middle of an episode, or back: it stands where it was '
      'left, to the minute',
      variant: texturePlatform,
      (tester) async {
        final show = _series([_episode(1), _episode(2)]);
        final [one, two] = show.episodes!;
        final history = await play(tester, item: show, episode: one);
        await playTo(tester, 30);
        // Too near to the last write to be one by itself.
        await playTo(tester, 33);

        playerHooks(tester).debugNext!();
        await settle(tester);
        expect(await history.startOf(show, one), 33);
        await playTo(tester, 1);
        expect(history.rows.single.$2, one.url, reason: 'only a look at it');

        await playTo(tester, 40);
        expect(history.rows.single.$2, two.url);
        await playTo(tester, 42);
        await revealPlayerControls(tester);
        await tester.tap(playerButton(PlayerStop.previous));
        await settle(tester);
        expect(await history.startOf(show, two), 42);
        expect(history.rows.single.$2, two.url);
        await playTo(tester, 34);
        expect(history.rows.single.$2, one.url);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'Next onto an episode that was watched but for its last minutes: it '
      'begins anew, and one that is picked goes on there',
      variant: texturePlatform,
      (tester) async {
        final show = _series([_episode(1), _episode(2), _episode(3)]);
        final [one, two, three] = show.episodes!;
        final history = await play(
          tester,
          item: show,
          episode: one,
          before: (history) async {
            await history.leave(show, two, 87);
            await history.leave(show, three, 87);
            await history.leave(show, one, 10);
          },
        );
        await playTo(tester, 11);
        playerHooks(tester).debugNext!();
        await settle(tester);
        expect(engineOpens().last.at, anyOf(isNull, 0));
        // It shows its first picture and breaks: Retry begins there too.
        await sendEvent(tester, snapshot(position: 0, duration: _length));
        final opened = engineOpens().length;
        playerHooks(tester).debugSession.retry();
        await settle(tester);
        expect(engineOpens(), hasLength(opened + 1));
        expect(engineOpens().last.at, anyOf(isNull, 0));
        await playTo(tester, 1);
        expect(history.rows.single.$2, one.url, reason: 'only a look at it');
        await playTo(tester, 5);
        expect(await history.startOf(show, two), 5);
        expect(history.rows.single.$2, two.url);
        expect(await history.startOf(show, three), 87);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'a film that went on from another source, a little shorter: it was '
      'watched at the end of that one',
      variant: texturePlatform,
      (tester) async {
        final history = await play(
          tester,
          sources: const [
            StreamResult(url: 'https://a.test/film.mkv', source: 'A'),
            StreamResult(url: 'https://b.test/film.mkv', source: 'B'),
          ],
          check: goneCheck,
        );
        await playTo(tester, 50);
        await playTo(tester, 51);
        await breakOff(tester, next: 'https://b.test/film.mkv');

        const shorter = _length - 120000;
        await playTo(tester, 52, length: shorter);
        expect(history.trackers.watched, isEmpty);
        await playTo(tester, 92, length: shorter);
        expect(history.trackers.watched, [film]);
        expect(history.rows, isEmpty);
        await tester.pumpWidget(const SizedBox());
      },
    );

    /// The engine plays all of a clip of 40 seconds, in which a host says that
    /// it has taken the file down.
    /// [offersNext] is whether the next episode is offered before its end.
    Future<void> playClip(
      WidgetTester tester, {
      required bool offersNext,
    }) async {
      for (final position in [1000, 2000, 20000, 39500]) {
        await sendEvent(tester, snapshot(position: position, duration: 40000));
      }
      expect(
        find.byKey(PlayerKeys.upNextCard),
        offersNext ? findsOneWidget : findsNothing,
      );
      await sendEvent(tester, snapshot(state: 'ended'));
      await settle(tester);
    }

    const threeServers = [
      StreamResult(url: 'https://a.test/film.mkv', source: 'A'),
      StreamResult(url: 'https://b.test/film.mkv', source: 'B'),
      StreamResult(url: 'https://c.test/film.mkv', source: 'C'),
    ];

    testWidgets(
      'a clip that says the file is gone, on the next source: the episode '
      'stands where it was, and goes on from there on the one after',
      variant: texturePlatform,
      (tester) async {
        final show = _series([_episode(1), _episode(2)]);
        final one = show.episodes!.first;
        final history = await play(
          tester,
          item: show,
          episode: one,
          sources: threeServers,
          check: goneCheck,
        );
        await playTo(tester, 50);
        await playTo(tester, 56);
        await breakOff(tester, next: 'https://b.test/film.mkv');
        await playClip(tester, offersNext: false);

        final last = engineOpens().last;
        expect(last.url, 'https://c.test/film.mkv');
        expect(last.at, _at(56));
        expect(history.rows, [(show.url, one.url, _at(56))]);
        expect(history.trackers.watched, isEmpty);
        expect(history.isWatched(show, one), isFalse);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'such a clip where the episode was only yesterday: the same',
      variant: texturePlatform,
      (tester) async {
        final show = _series([_episode(1), _episode(2)]);
        final one = show.episodes!.first;
        final history = await play(
          tester,
          item: show,
          episode: one,
          sources: threeServers,
          before: (history) => history.leave(show, one, 30),
        );
        await playClip(tester, offersNext: false);

        final last = engineOpens().last;
        expect(last.url, 'https://b.test/film.mkv');
        expect(last.at, _at(30));
        expect(history.rows, [(show.url, one.url, _at(30))]);
        await tester.pumpWidget(const SizedBox());
      },
    );

    // Nobody has seen how long it is, and there are films of 40 seconds.
    testWidgets(
      'something short that nothing is known of: it is watched at its end',
      variant: texturePlatform,
      (tester) async {
        final show = _series([_episode(1), _episode(2)]);
        final [one, two] = show.episodes!;
        final history = await play(tester, item: show, episode: one);
        await playClip(tester, offersNext: true);

        expect(history.isWatched(show, one), isTrue);
        expect(history.rows.single.$2, two.url);
        await tester.pumpWidget(const SizedBox());
      },
    );

    // A match that is still being played has more of it at each reconnect.
    testWidgets(
      'a reconnect to a recording that still grows: it was not watched at the '
      'end of what there was',
      variant: texturePlatform,
      (tester) async {
        final history = await play(
          tester,
          sources: const [
            StreamResult(url: 'https://a.test/match.mp4', source: 'A'),
          ],
        );
        await playTo(tester, 50);
        await playTo(tester, 51);
        await breakOff(tester, next: 'https://a.test/match.mp4');

        const longer = _length + 60000;
        await playTo(tester, 95, length: longer);
        await playTo(tester, 95.1, length: longer);
        await playTo(tester, 95.2, length: longer);
        expect(history.trackers.watched, isEmpty);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'going back out of the credits: the film is there again',
      variant: texturePlatform,
      (tester) async {
        final history = await play(tester);
        await playTo(tester, 10);
        await playTo(tester, 11);
        await playTo(tester, 92);
        expect(history.rows, isEmpty);

        await playTo(tester, 50);
        expect(history.rows, [(film, null, _at(50))]);
        await leave(tester);
        expect(history.rows, [(film, null, _at(50))]);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'a second time into the credits: it is gone again, and the accounts have '
      'heard of it once',
      variant: texturePlatform,
      (tester) async {
        final history = await play(tester);
        await playTo(tester, 10);
        await playTo(tester, 11);
        await playTo(tester, 92);
        await playTo(tester, 50);
        expect(history.rows, [(film, null, _at(50))]);

        await playTo(tester, 91);
        expect(history.rows, isEmpty);
        await leave(tester);
        expect(history.rows, isEmpty);
        expect(history.trackers.watched, [film]);
        await tester.pumpWidget(const SizedBox());
      },
    );
  });
}

/// The store alone, with no player.
void _storeCases() {
  // Paused at 20 % on the television, watched on here without a network, then
  // the next one: the title's row has a time too, but not this episode's.
  test('an episode starts from its newer place, wherever that was', () async {
    final [three, four] = [_episode(3), _episode(4)];
    final show = _series([three, four]);
    final history = await _History.open(
      synced: [
        _elsewhere(3, 20, const Duration(hours: 1)),
        _elsewhere(4, 60, const Duration(hours: -1)),
      ],
    );
    await history.leave(show, three, 70);
    await history.leave(show, four, 10);

    expect(await history.startOf(show, three), 70);
    expect(await history.startOf(show, four), 60, reason: 'newer elsewhere');
  });

  group('a list without numbers that grows at its top', () {
    /// The entry [id], now at [place].
    Episode entry(String id, int place) => Episode(
      name: '',
      url: 'https://example.com/show/$id',
      season: 1,
      episode: place,
      numberIsPlace: true,
    );

    test('has the new entry begin, and the older ones go on', () async {
      final history = await _History.open();
      await history.leave(_series([entry('old', 1)]), entry('old', 1), 40);

      final grown = _series([entry('new', 1), entry('old', 2)]);
      final [fresh, old] = grown.episodes!;
      expect(await history.startOf(grown, fresh), isNull);
      expect(history.isWatched(grown, fresh), isFalse);
      expect(await history.startOf(grown, old), 40);
    });

    // The app tells the trackers a place too, for want of a number.
    test("has no entry go on from another one's place elsewhere", () async {
      final history = await _History.open(
        synced: [_elsewhere(2, 60, const Duration(hours: -1))],
      );
      final before = _series([entry('b', 1), entry('a', 2)]);
      await history.leave(before, before.episodes!.first, 10);

      final grown = _series([entry('c', 1), entry('b', 2), entry('a', 3)]);
      expect(await history.startOf(grown, grown.episodes![1]), 10);
    });
  });
}
