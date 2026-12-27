// Plan 5A, task 5A-7 (5A-R19): what the player's own recorder and tracker leave
// in the history when a title ends, over the real store: the title is in the
// person's history as watched to its end, and in no other list.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/core/storage/episode_watch_repository.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/core/storage/storage_service.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/application/playback_history.dart';
import 'package:skystream/features/player/domain/playback_progress.dart';
import 'package:skystream/features/player/domain/playback_tracker.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';

import '../../support/fake_watch_tracker.dart';
import '../../app/support/test_preferences.dart';

/// An hour, which every title here lasts.
const int _hour = 3600000;

final _film = MultimediaItem(
  title: 'A Film',
  url: 'https://films.example.test/1',
  posterUrl: '',
  contentType: MultimediaContentType.movie,
  provider: 'films',
);

final _show = MultimediaItem(
  title: 'A Show',
  url: 'https://shows.example.test/1',
  posterUrl: '',
  contentType: MultimediaContentType.series,
  provider: 'shows',
  episodes: [
    for (var number = 1; number <= 3; number++)
      Episode(
        name: 'Part $number',
        url: 'https://shows.example.test/1/$number',
        season: 1,
        episode: number,
      ),
  ],
);

/// What the services hear of the end of a title, in per cent.
class _Services extends FakeWatchTracker {
  final List<String> heard = [];

  /// How often one was told to begin, or to go on.
  int starts = 0;

  @override
  Future<void> scrobbleStart(
    MultimediaItem item,
    Episode? episode,
    double fraction,
  ) async => starts++;

  @override
  Future<void> markWatched(
    MultimediaItem item,
    Episode? episode, {
    required String sessionKey,
  }) async => heard.add('watched');

  @override
  Future<void> scrobbleStop(
    MultimediaItem item,
    Episode? episode,
    double fraction, {
    required String sessionKey,
  }) async => heard.add('stop:${(fraction * 100).round()}');
}

/// The app's stores, as the player reaches them.
final class _App {
  _App._(this._db, Preferences prefs) : store = HistoryStore(_db) {
    container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(prefs),
        watchTrackerProvider.overrideWithValue(services),
        storageServiceProvider.overrideWithValue(
          StorageService(
            history: store,
            episodeWatch: _episodes,
            clock: () => DateTime.fromMillisecondsSinceEpoch(now),
          ),
        ),
      ],
    );
  }

  static Future<_App> open() async {
    final app = _App._(AppDatabase.memory(), await testPreferences());
    addTearDown(() async {
      app.container.dispose();
      await app._db.close();
    });
    await Future.wait([app.store.warm(), app._episodes.warm()]);
    return app;
  }

  final AppDatabase _db;
  final HistoryStore store;
  final services = _Services();
  late final _episodes = EpisodeWatchStore(_db);
  late final ProviderContainer container;

  /// What the clock says, which a case moves.
  int now = 1000;

  /// Every write that was sent has been made.
  Future<void> settle() async {
    await pumpEventQueue();
    await store.recent();
    await pumpEventQueue();
  }

  /// What History shows: each title, and whether it was watched to its end.
  Future<List<(String, bool)>> get history async => [
    for (final row in await store.watchAll(limit: 100).first)
      (row.entry.title, row.isFinished),
  ];

  /// What Home's row and v2's list show.
  Future<List<String>> get goingOn async {
    final titles = [for (final row in await store.recent()) row.title];
    expect(
      [for (final row in container.read(watchHistoryProvider)) row.item.title],
      titles,
      reason: "v2's list",
    );
    return titles;
  }
}

/// One session of the player: its recorder and its tracker, given the same
/// samples as the player gives them.
final class _Playing {
  _Playing(_App app, MultimediaItem item, {Episode? episode})
    : _recorder = PlaybackProgressRecorder(
        read: app.container.read,
        item: item,
        episode: episode,
        videoUrl: episode?.url ?? item.url,
        token: 1,
      ),
      _tracker = PlaybackTracker(
        read: app.container.read,
        item: item,
        episode: episode,
        videoUrl: episode?.url ?? item.url,
        token: 1,
      );

  final PlaybackProgressRecorder _recorder;
  final PlaybackTracker _tracker;
  ProgressSample? _last;

  /// It plays at [part] of its length.
  void at(double part) {
    final sample = _last = ProgressSample(
      position: Duration(milliseconds: (_hour * part).round()),
      duration: const Duration(milliseconds: _hour),
      token: 1,
    );
    _recorder.record(sample);
    _tracker.onPlaying(sample);
  }

  /// The person leaves: the player writes what it knew last.
  void leave() {
    _recorder.record(_last!, force: true);
    _tracker.finish();
  }
}

/// The player opens [item], whose closing credits start at [credits] of it.
PlaybackHistory _opened(
  _App app,
  MultimediaItem item, {
  Episode? episode,
  double? credits,
}) {
  final url = episode?.url ?? item.url;
  return PlaybackHistory(
      read: app.container.read,
      item: item,
      moreEpisodes: false,
      credits: () => [if (credits != null) _at(credits)],
    )
    ..beginSession(episode: episode, videoUrl: url)
    ..opens('$url.mkv');
}

Duration _at(double part) => Duration(milliseconds: (_hour * part).round());

ProgressSample _sample(PlaybackHistory player, double part) => ProgressSample(
  position: _at(part),
  duration: const Duration(milliseconds: _hour),
  token: player.token,
);

void _plays(PlaybackHistory player, double part) =>
    player.recordRunning(_sample(player, part), counts: true);

/// Where [item], or [episode] of it, goes on.
ResumePoint? _pointOf(_App app, MultimediaItem item, [Episode? episode]) =>
    resumePointFor(
      read: app.container.read,
      item: item,
      episode: episode,
      videoUrl: episode?.url ?? item.url,
    );

/// [_opened], going on where it was left, as the player does.
PlaybackHistory _wentOn(
  _App app,
  MultimediaItem item, {
  Episode? episode,
  double? credits,
}) =>
    _opened(app, item, episode: episode, credits: credits)
      ..resumeFrom(_pointOf(app, item, episode));

/// Plays [parts] of [item] from its beginning, and leaves.
Future<void> _watched(
  _App app,
  MultimediaItem item,
  List<double> parts, {
  Episode? episode,
  double? credits,
}) async {
  final player = _opened(app, item, episode: episode, credits: credits);
  for (final part in parts) {
    _plays(player, part);
  }
  player.end();
  await app.settle();
}

void main() {
  test('a film left at 92 % is in the history as watched, and nowhere else: '
      'its last minutes are there for whoever opens it again', () async {
    final app = await _App.open();
    final playing = _Playing(app, _film)
      ..at(0.1)
      ..at(0.5);
    await app.settle();
    expect(await app.history, [('A Film', false)]);
    expect(await app.goingOn, ['A Film']);
    playing
      ..at(0.92)
      ..leave();
    await app.settle();
    expect(await app.history, [('A Film', true)]);
    expect(await app.goingOn, isEmpty);
    final point = _pointOf(app, _film)!;
    expect((point.position, point.isFinished), (_at(0.92), true));
  });

  test('the save that comes after the ending changes nothing: the title is '
      'watched, on Home and in the history alike', () async {
    final app = await _App.open();
    _Playing(app, _film)
      ..at(0.1)
      ..at(0.5)
      ..at(0.92);
    await app.settle();
    // As the player's old recorder does when it goes, some minutes later.
    app.now = 2000;
    await app.container
        .read(watchHistoryProvider.notifier)
        .saveProgress(_film, (_hour * 0.99).round(), _hour);
    await app.settle();
    expect(await app.history, [('A Film', true)]);
    expect(await app.goingOn, isEmpty);
    final entry = (await app.store.watchAll(limit: 1).first).single.entry;
    expect(entry.updatedAtMs, 2000);
  });

  test("a show's episodes roll on, and its last one ends it", () async {
    final app = await _App.open();
    final [first, second, last] = _show.episodes!;
    _Playing(app, _show, episode: first)
      ..at(0.1)
      ..at(0.5)
      ..at(0.95)
      ..leave();
    await app.settle();
    expect(await app.history, [('A Show', false)]);
    expect(await app.goingOn, ['A Show']);
    expect((await app.store.recent()).single.lastEpisodeUrl, second.url);
    _Playing(app, _show, episode: last)
      ..at(0.1)
      ..at(0.5)
      ..at(0.95)
      ..leave();
    await app.settle();
    expect(await app.history, [('A Show', true)]);
    expect(await app.goingOn, isEmpty);
    expect(await app.store.episodesOf(_show.url), isEmpty);
    // The marks on its episodes are another store's, and stay.
    final watched = app.container.read(episodeWatchRepositoryProvider);
    expect(
      [
        for (final episode in _show.episodes!)
          watched.isWatched(_show.url, episode),
      ],
      [true, false, true],
    );
  });

  test(
    'watched to the end twice, it is there once, as of the last time',
    () async {
      final app = await _App.open();
      for (final now in [1000, 5000]) {
        app.now = now;
        _Playing(app, _film)
          ..at(0.1)
          ..at(0.5)
          ..at(0.92)
          ..leave();
        await app.settle();
      }
      final row = (await app.store.watchAll(limit: 100).first).single;
      expect((row.isFinished, row.entry.updatedAtMs), (true, 5000));
    },
  );

  test('begun again, it is on Home again with how far it is, until it ends '
      'again', () async {
    final app = await _App.open();
    _Playing(app, _film)
      ..at(0.1)
      ..at(0.5)
      ..at(0.92)
      ..leave();
    await app.settle();
    final again = _Playing(app, _film)..at(0.2);
    await app.settle();
    expect(await app.history, [('A Film', false)]);
    expect(await app.goingOn, ['A Film']);
    expect((await app.store.recent()).single.positionMs, _hour ~/ 5);
    again
      ..at(0.5)
      ..at(0.95);
    await app.settle();
    expect(await app.history, [('A Film', true)]);
    expect(await app.goingOn, isEmpty);
  });

  test('cleared while a film plays, the history has that film again as it '
      'plays on', () async {
    final app = await _App.open();
    final playing = _Playing(app, _film)
      ..at(0.1)
      ..at(0.3);
    _Playing(app, _show, episode: _show.episodes!.first).at(0.2);
    await app.settle();
    await app.store.clear();
    expect(await app.history, isEmpty);
    playing.at(0.4);
    await app.settle();
    expect(await app.history, [('A Film', false)]);
  });

  test('ends in the history also while nothing new is recorded', () async {
    final app = await _App.open();
    _Playing(app, _film).at(0.5);
    await app.settle();
    await app.container
        .read(preferencesProvider)
        .set(PrefKeys.watchHistoryEnabled, false);
    _Playing(app, _film)
      ..at(0.6)
      ..at(0.7)
      ..at(0.92)
      ..leave();
    _Playing(app, _show, episode: _show.episodes!.last)
      ..at(0.1)
      ..at(0.5)
      ..at(0.95);
    await app.settle();
    expect(await app.history, [('A Film', true)]);
    expect(await app.goingOn, isEmpty);
  });

  group('left once the closing credits have begun', () {
    /// How far [episode] of the show, or the film, was seen by its stored place.
    double? seen(_App app, [Episode? episode]) {
      final place = app.container
          .read(historyRepositoryProvider)
          .placeOf(episode == null ? _film : _show, episode);
      return place == null ? null : place.positionMs / place.durationMs;
    }

    test('a film is watched, as from the line on', () async {
      final app = await _App.open();
      final player = _opened(app, _film, credits: 0.82);
      for (final part in [0.1, 0.5, 0.84]) {
        _plays(player, part);
      }
      await app.settle();
      expect(await app.history, [('A Film', false)], reason: 'it plays still');
      expect(app.services.heard, isEmpty);
      player.end();
      await app.settle();
      expect(await app.history, [('A Film', true)]);
      expect(await app.goingOn, isEmpty);
      expect(app.services.heard, ['watched']);
      final row = (await app.store.watchAll(limit: 1).first).single.entry;
      expect(
        row.positionMs / row.durationMs,
        greaterThanOrEqualTo(kStartsOverFraction),
        reason: 'it starts over, and all go by the place',
      );
    });

    test('an episode is watched, and its show goes on to the next', () async {
      final app = await _App.open();
      final [first, second, last] = _show.episodes!;
      final player = _opened(app, _show, episode: first, credits: 0.82);
      for (final part in [0.1, 0.5, 0.84]) {
        _plays(player, part);
      }
      player
        ..finish()
        // As the page goes, too: the episode mustn't come back.
        ..end();
      await app.settle();
      expect((await app.store.recent()).single.lastEpisodeUrl, second.url);
      expect(seen(app, first), greaterThanOrEqualTo(kStartsOverFraction));
      expect(app.services.heard, ['watched']);
      final watched = app.container.read(episodeWatchRepositoryProvider);
      expect(watched.isWatched(_show.url, first), isTrue);
      expect(watched.isWatched(_show.url, second), isFalse);

      final end = _opened(app, _show, episode: last, credits: 0.82);
      for (final part in [0.1, 0.5, 0.84]) {
        _plays(end, part);
      }
      end.end();
      await app.settle();
      expect(await app.history, [('A Show', true)]);
      expect(await app.goingOn, isEmpty);
    });

    test('who had been past the line and gone back into them has seen it, and '
        'the services hear that once', () async {
      final app = await _App.open();
      final [first, second, _] = _show.episodes!;
      final player = _opened(app, _show, episode: first, credits: 0.82);
      for (final part in [0.1, 0.5, 0.92, 0.84]) {
        _plays(player, part);
      }
      await app.settle();
      expect((await app.store.recent()).single.lastEpisodeUrl, first.url);
      player.end();
      await app.settle();
      expect((await app.store.recent()).single.lastEpisodeUrl, second.url);
      expect(app.services.heard, ['watched']);
    });

    /// [does] ends with the film at [place], and nobody has seen it.
    void notSeen(
      String who, {
      double? credits = 0.82,
      required void Function(PlaybackHistory player) does,
      required double place,
      required String heard,
    }) => test('$who has not seen it', () async {
      final app = await _App.open();
      final player = _opened(app, _film, credits: credits);
      for (final part in [0.1, 0.4, 0.5]) {
        _plays(player, part);
      }
      does(player);
      player.end();
      await app.settle();
      expect(await app.history, [('A Film', false)]);
      expect(await app.goingOn, ['A Film']);
      expect(seen(app), closeTo(place, 0.001));
      expect(app.services.heard, [heard]);
    });

    notSeen(
      'who leaves before they begin',
      does: (player) => _plays(player, 0.81),
      place: 0.81,
      heard: 'stop:81',
    );
    notSeen(
      'who leaves where nobody knows of any',
      credits: null,
      does: (player) => _plays(player, 0.84),
      place: 0.84,
      heard: 'stop:84',
    );
    notSeen(
      'who leaves after some that begin before 80 %',
      credits: 0.79,
      does: (player) => _plays(player, 0.84),
      place: 0.84,
      heard: 'stop:84',
    );
    notSeen(
      'who looks at them and goes back',
      does: (player) {
        _plays(player, 0.84);
        _plays(player, 0.55);
      },
      place: 0.55,
      heard: 'stop:55',
    );
    notSeen(
      'who pauses in them and drags back',
      does: (player) {
        _plays(player, 0.84);
        player
          ..paused()
          ..headsFor(_at(0.4), length: _at(1));
      },
      place: 0.4,
      heard: 'stop:84',
    );
    notSeen(
      'who drags there while it is paused',
      does: (player) => player
        ..paused()
        ..headsFor(_at(0.84), length: _at(1)),
      place: 0.5,
      heard: 'stop:50',
    );

    test(
      'who drags to the very end is not told as having watched it',
      () async {
        final app = await _App.open();
        final player = _opened(app, _film, credits: 0.82);
        for (final part in [0.1, 0.4, 0.5]) {
          _plays(player, part);
        }
        player
          ..sample = _sample(player, 1)
          ..finish();
        await app.settle();
        expect(app.services.heard, ['stop:50']);
      },
    );

    test('a pause in them stores the place itself', () async {
      final app = await _App.open();
      final player = _opened(app, _film, credits: 0.82);
      for (final part in [0.1, 0.5, 0.84]) {
        _plays(player, part);
      }
      player.paused();
      await app.settle();
      expect(seen(app), closeTo(0.84, 0.001));
      expect(await app.goingOn, ['A Film']);
    });
  });

  group('what was chosen of the tracks', () {
    const ja = (audio: 'ja', subtitle: null);
    const off = (audio: null, subtitle: '-off');

    const opened = _opened;
    const plays = _plays;

    test('before the title was stored for the first time is there the next '
        'time', () async {
      final app = await _App.open();
      final player = opened(app, _film);
      expect(player.chosenTracks, isNull);
      plays(player, 0.01);
      player
        ..choseTracks(ja)
        ..choseTracks(off)
        ..paused();
      await app.settle();
      expect(await app.history, isEmpty, reason: 'nothing is stored so early');
      plays(player, 0.02);
      await app.settle();
      expect(opened(app, _film).chosenTracks, (audio: 'ja', subtitle: '-off'));
    });

    test('of a title that was only looked into goes with it, unless it has a '
        'row from before', () async {
      final app = await _App.open();
      final [first, second, _] = _show.episodes!;
      plays(opened(app, _show, episode: first), 0.4);
      await app.settle();
      for (final player in [
        opened(app, _film),
        opened(app, _show, episode: second),
      ]) {
        plays(player, 0.01);
        player
          ..choseTracks(ja)
          ..end();
      }
      await app.settle();
      expect(await app.history, [('A Show', false)]);
      expect(opened(app, _film).chosenTracks, isNull);
      expect(opened(app, _show, episode: second).chosenTracks, ja);
    });

    test('is there in every episode, also after the last one ended', () async {
      final app = await _App.open();
      final [first, second, last] = _show.episodes!;
      final player = opened(app, _show, episode: first);
      plays(player, 0.2);
      player.choseTracks(ja);
      plays(player, 0.95);
      player.end();
      await app.settle();
      final next = opened(app, _show, episode: second);
      expect(next.chosenTracks, ja);
      expect(opened(app, _film).chosenTracks, isNull);
      // Past the line, when the title has moved on.
      final end = opened(app, _show, episode: last);
      for (final part in [0.1, 0.5, 0.95]) {
        plays(end, part);
      }
      end
        ..choseTracks(off)
        ..end();
      await app.settle();
      expect(await app.history, [('A Show', true)]);
      expect(opened(app, _show, episode: first).chosenTracks, (
        audio: 'ja',
        subtitle: '-off',
      ));
    });

    test('goes with the title when it is taken out, and playing on brings the '
        'title back without it', () async {
      final app = await _App.open();
      final player = opened(app, _film);
      plays(player, 0.2);
      player.choseTracks(ja);
      plays(player, 0.3);
      await app.settle();
      await app.store.remove(_film.url);
      expect(player.chosenTracks, isNull);
      plays(player, 0.4);
      player.end();
      await app.settle();
      expect(await app.history, [('A Film', false)]);
      expect(opened(app, _film).chosenTracks, isNull);
    });

    test('is not kept with the history switched off, and what was kept before '
        'stays with the title', () async {
      final app = await _App.open();
      final player = opened(app, _film);
      plays(player, 0.2);
      player.choseTracks(ja);
      await app.settle();
      await app.container
          .read(preferencesProvider)
          .set(PrefKeys.watchHistoryEnabled, false);
      final another = opened(app, _show, episode: _show.episodes!.first);
      for (final player in [opened(app, _film), another]) {
        plays(player, 0.3);
        player
          ..choseTracks(off)
          ..end();
      }
      await app.settle();
      expect(await app.history, [('A Film', false)]);
      expect(opened(app, _film).chosenTracks, ja);
      expect(another.chosenTracks, isNull);
    });

    test('in a file beside the title says nothing of the title', () async {
      final app = await _App.open();
      const extra = 'http://127.0.0.1/extra.mkv';
      final player = opened(app, _film);
      plays(player, 0.2);
      player
        ..choseTracks(ja)
        ..filePicked(extra)
        ..opens(extra)
        ..choseTracks((audio: 'en', subtitle: '-off'));
      plays(player, 0.3);
      player
        ..opens('${_film.url}.mkv')
        ..end();
      await app.settle();
      expect(opened(app, _film).chosenTracks, ja);
    });

    test('of a channel is kept with it, though it has no place', () async {
      final app = await _App.open();
      final channel = MultimediaItem(
        title: 'A Channel',
        url: 'https://live.example.test/1',
        posterUrl: '',
        contentType: MultimediaContentType.livestream,
      );
      final player = opened(app, channel)..choseTracks(ja);
      player.recordRunning(
        ProgressSample(
          position: Duration.zero,
          duration: Duration.zero,
          token: player.token,
        ),
        counts: true,
      );
      await app.settle();
      expect(opened(app, channel).chosenTracks, ja);
    });
  });

  group('only looked into', () {
    test('a title is nowhere, and is stored as soon as it is more', () async {
      final app = await _App.open();
      await _watched(app, _film, [0.005, 0.015]);
      await _watched(app, _show, [0.019], episode: _show.episodes!.first);
      expect(await app.history, isEmpty);
      expect(await app.store.episodesOf(_show.url), isEmpty);

      final player = _opened(app, _film);
      _plays(player, 0.01);
      _plays(player, 0.02);
      await app.settle();
      expect(await app.goingOn, ['A Film'], reason: 'it plays still');
      expect(_pointOf(app, _film)?.position, _at(0.02));
    });

    test('a film started over stays in the row, and begins again', () async {
      final app = await _App.open();
      await _watched(app, _film, [0.1, 0.4]);
      final player = _wentOn(app, _film);
      _plays(player, 0.4);
      player.sought();
      _plays(player, 0.01);
      player.end();
      await app.settle();
      expect(await app.goingOn, ['A Film']);
      expect(_pointOf(app, _film), isNull);
    });

    test('an episode leaves the show where it is, and the show goes to it once '
        'it is more', () async {
      final app = await _App.open();
      final [first, _, last] = _show.episodes!;
      await _watched(app, _show, [0.1, 0.4], episode: first);
      await _watched(app, _show, [0.01], episode: last);
      expect((await app.store.recent()).single.lastEpisodeUrl, first.url);
      expect(_pointOf(app, _show, first)?.position, _at(0.4));
      expect(await app.store.episode(last.url), isNull);

      await _watched(app, _show, [0.01, 0.03], episode: last);
      expect((await app.store.recent()).single.lastEpisodeUrl, last.url);
      expect(_pointOf(app, _show, first)?.position, _at(0.4));
    });

    test('the next one keeps the show that has gone on to it', () async {
      final app = await _App.open();
      final [first, second, _] = _show.episodes!;
      await _watched(app, _show, [0.1, 0.96], episode: first);
      await _watched(app, _show, [0.01], episode: second);
      final row = (await app.store.recent()).single;
      expect(row.lastEpisodeUrl, second.url);
      expect(row.positionMs, _at(0.01).inMilliseconds);
      expect(_pointOf(app, _show, second), isNull);
    });

    test('what is finished stays so', () async {
      final app = await _App.open();
      await _watched(app, _film, [0.1, 0.5, 0.96]);
      await _watched(app, _film, [0.01]);
      expect(await app.history, [('A Film', true)]);
      expect(await app.goingOn, isEmpty);
    });
  });

  group('what is finished keeps its place until 95 %', () {
    test('a film goes on there, and nobody hears of it again', () async {
      final app = await _App.open();
      await _watched(app, _film, [0.1, 0.5, 0.86, 0.87]);
      expect(await app.history, [('A Film', true)]);
      expect(await app.goingOn, isEmpty);
      final point = _pointOf(app, _film)!;
      expect((point.position, point.isFinished), (_at(0.87), true));
      final starts = app.services.starts;

      final player = _wentOn(app, _film);
      _plays(player, 0.87);
      _plays(player, 0.9);
      player.paused();
      await app.settle();
      expect(await app.goingOn, isEmpty);
      expect(_pointOf(app, _film)?.position, _at(0.9));
      _plays(player, 0.91);
      player.end();
      await app.settle();
      expect(await app.history, [('A Film', true)]);
      expect(_pointOf(app, _film)?.position, _at(0.91));
      expect(app.services.heard, ['watched']);
      expect(app.services.starts, starts);

      final again = _wentOn(app, _film);
      _plays(again, 0.91);
      _plays(again, 0.97);
      again.end();
      await app.settle();
      expect(_pointOf(app, _film), isNull, reason: 'nothing is left to see');
      expect(app.services.heard, ['watched']);
    });

    test('an episode does, and its show stays with the next one', () async {
      final app = await _App.open();
      final [first, second, _] = _show.episodes!;
      await _watched(app, _show, [0.1, 0.5, 0.87], episode: first);
      expect(_pointOf(app, _show, first)?.position, _at(0.87));
      final player = _wentOn(app, _show, episode: first);
      _plays(player, 0.87);
      _plays(player, 0.93);
      player.end();
      await app.settle();
      expect(_pointOf(app, _show, first)?.position, _at(0.93));
      final row = (await app.store.recent()).single;
      expect((row.lastEpisodeUrl, row.positionMs), (second.url, 0));
      expect(app.services.heard, ['watched']);
    });

    test('the last episode does, though its show is over', () async {
      final app = await _App.open();
      final [first, _, last] = _show.episodes!;
      await _watched(app, _show, [0.1, 0.5, 0.87], episode: last);
      expect(await app.history, [('A Show', true)]);
      final point = _pointOf(app, _show, last)!;
      expect((point.position, point.isFinished), (_at(0.87), true));
      expect(_pointOf(app, _show, first), isNull);
      // The address can be a new one at each visit.
      final moved = Episode(
        name: 'Part 3',
        url: 'https://shows.example.test/1/3?visit=2',
        season: 1,
        episode: 3,
      );
      expect(_pointOf(app, _show, moved)?.position, _at(0.87));

      final player = _wentOn(app, _show, episode: last);
      _plays(player, 0.87);
      _plays(player, 0.92);
      player.end();
      await app.settle();
      expect(_pointOf(app, _show, last)?.position, _at(0.92));
      expect(await app.history, [('A Show', true)]);
      expect(await app.goingOn, isEmpty);
      expect(app.services.heard, ['watched']);
    });

    test('not once its credits have begun, nor for whoever goes on to another '
        'episode', () async {
      final app = await _App.open();
      final [first, _, _] = _show.episodes!;
      await _watched(app, _film, [0.1, 0.5, 0.87], credits: 0.86);
      expect(await app.history, [('A Film', true)]);
      expect(_pointOf(app, _film), isNull);

      final player = _opened(app, _show, episode: first);
      for (final part in [0.1, 0.5, 0.87]) {
        _plays(player, part);
      }
      player.finish(goesOn: true);
      await app.settle();
      expect(_pointOf(app, _show, first), isNull);
      expect(app.services.heard, ['watched', 'watched']);
    });

    test('begun anew it is a viewing of its own', () async {
      final app = await _App.open();
      await _watched(app, _film, [0.1, 0.5, 0.87]);
      final starts = app.services.starts;
      final player = _wentOn(app, _film);
      _plays(player, 0.87);
      player.sought();
      _plays(player, 0.005);
      await app.settle();
      expect(app.services.starts, starts + 1);
      expect(await app.goingOn, isEmpty, reason: 'a look at it so far');
      _plays(player, 0.03);
      await app.settle();
      expect(await app.goingOn, ['A Film']);
      for (final part in [0.5, 0.86, 0.87]) {
        _plays(player, part);
      }
      player.end();
      await app.settle();
      expect(await app.history, [('A Film', true)]);
      expect(app.services.heard, ['watched', 'watched']);
    });

    test(
      'gone back to its first half, it is in the row until it ends again, and '
      'nobody hears of it',
      () async {
        final app = await _App.open();
        final [first, second, _] = _show.episodes!;
        await _watched(app, _show, [0.1, 0.5, 0.87], episode: first);
        final player = _wentOn(app, _show, episode: first);
        _plays(player, 0.87);
        player.sought();
        _plays(player, 0.4);
        await app.settle();
        expect((await app.store.recent()).single.lastEpisodeUrl, first.url);
        _plays(player, 0.88);
        player.end();
        await app.settle();
        expect((await app.store.recent()).single.lastEpisodeUrl, second.url);
        expect(app.services.heard, ['watched']);
      },
    );

    test('left again further back, it stays watched and goes on there, and one '
        'that is left in its first half is watched again', () async {
      for (final (item, episode) in [
        (_film, null),
        (_show, _show.episodes!.first),
      ]) {
        final app = await _App.open();
        await _watched(app, item, [0.1, 0.5, 0.87], episode: episode);
        final before = await app.goingOn;

        final back = _wentOn(app, item, episode: episode);
        _plays(back, 0.87);
        back.sought();
        _plays(back, 0.7);
        back.end();
        await app.settle();
        expect(await app.goingOn, before, reason: 'only a look back');
        final point = _pointOf(app, item, episode)!;
        expect((point.position, point.isFinished), (_at(0.7), true));

        final on = _wentOn(app, item, episode: episode);
        for (final part in [0.7, 0.86, 0.88]) {
          _plays(on, part);
        }
        on.end();
        await app.settle();
        expect(await app.goingOn, before);
        expect(app.services.heard, ['watched']);

        final again = _wentOn(app, item, episode: episode);
        _plays(again, 0.88);
        again.sought();
        _plays(again, 0.3);
        again.end();
        await app.settle();
        expect(await app.goingOn, [item.title]);
        expect((await app.store.recent()).single.lastEpisodeUrl, episode?.url);
        expect(_pointOf(app, item, episode)?.isFinished, isFalse);
        expect(app.services.heard, ['watched'], reason: 'it never ended');
      }
    });

    test('dragged back while it is paused, and left there', () async {
      final app = await _App.open();
      await _watched(app, _film, [0.1, 0.5, 0.87]);
      final player = _wentOn(app, _film);
      _plays(player, 0.87);
      player
        ..paused()
        ..headsFor(_at(0.6), length: _at(1))
        ..end();
      await app.settle();
      expect(_pointOf(app, _film)?.position, _at(0.6));
      expect(await app.history, [('A Film', true)]);
      expect(await app.goingOn, isEmpty);
    });

    test('goes on with the link it was left on', () async {
      final app = await _App.open();
      await _watched(app, _film, [0.1, 0.5, 0.87]);
      expect(
        app.container
            .read(historyRepositoryProvider)
            .getLastStreamUrl(_film.url),
        '${_film.url}.mkv',
      );
    });

    test(
      'watched with the history switched off it starts over: its place is an '
      'old one',
      () async {
        final app = await _App.open();
        await _watched(app, _film, [0.1, 0.3]);
        await app.container
            .read(preferencesProvider)
            .set(PrefKeys.watchHistoryEnabled, false);
        await _watched(app, _film, [0.3, 0.6, 0.87]);
        expect(await app.history, [('A Film', true)]);
        expect(_pointOf(app, _film), isNull);
      },
    );

    test('a newer place of another device is where it goes on, as a viewing '
        'of its own', () async {
      final app = await _App.open();
      await _watched(app, _film, [0.1, 0.5, 0.87]);
      final player = _wentOn(app, _film)
        ..resumeFrom(
          ResumePoint(position: _at(0.4), total: _at(1), isElsewhere: true),
        );
      for (final part in [0.4, 0.7, 0.86, 0.87]) {
        _plays(player, part);
      }
      player.end();
      await app.settle();
      expect(app.services.heard, ['watched', 'watched']);
    });

    test(
      'a show that comes to an episode with such a place begins it anew',
      () async {
        final app = await _App.open();
        final [first, second, _] = _show.episodes!;
        await _watched(app, _show, [0.1, 0.5, 0.88], episode: second);
        expect(_pointOf(app, _show, second)?.position, _at(0.88));
        await _watched(app, _show, [0.1, 0.5, 0.96], episode: first);
        expect((await app.store.recent()).single.lastEpisodeUrl, second.url);
        expect(_pointOf(app, _show, second), isNull);
      },
    );

    test('one that an older version left there is finished at once, and its '
        'services hear of it when it is played out', () async {
      final app = await _App.open();
      await app.container
          .read(watchHistoryProvider.notifier)
          .saveProgress(_film, _at(0.87).inMilliseconds, _hour);
      await app.settle();
      expect(await app.history, [('A Film', true)]);
      expect(await app.goingOn, isEmpty);
      final point = _pointOf(app, _film)!;
      expect((point.position, point.isFinished), (_at(0.87), false));

      final player = _wentOn(app, _film);
      _plays(player, 0.87);
      _plays(player, 0.88);
      player.end();
      await app.settle();
      expect(app.services.heard, ['watched']);
      expect(_pointOf(app, _film)?.isFinished, isTrue);
    });
  });
}
