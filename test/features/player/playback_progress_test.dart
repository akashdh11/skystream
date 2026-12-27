// Test doubles expose what they recorded.
// ignore_for_file: riverpod_lint/avoid_public_notifier_properties

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaContentType, MultimediaItem, resumablePosition;
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/domain/playback_progress.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart';
import 'package:skystream/common/tracking/sync_progress_item.dart';

import '../../support/fake_watch_tracker.dart';

void main() {
  ProgressSample sample(int posMs, int durMs, {int token = 1}) =>
      ProgressSample(
        position: Duration(milliseconds: posMs),
        duration: Duration(milliseconds: durMs),
        token: token,
      );

  group('ProgressSample', () {
    test('a stopped or freshly-swapped engine reports zero and is unwritable', () {
      // An engine says position 0 as it opens and once it has stopped. This is
      // the guard that stops a real position being overwritten with it.
      expect(sample(0, 3600000).isWritable, isFalse);
    });

    test('a duration too short to be real is unwritable', () {
      expect(sample(5000, 12000).isWritable, isFalse);
      expect(sample(5000, 30000).isWritable, isTrue);
    });

    test('fraction clamps a position that overruns its duration', () {
      expect(sample(4000000, 3600000).fraction, 1.0);
      expect(sample(1800000, 3600000).fraction, 0.5);
    });

    test('completion is 85 percent', () {
      expect(sample(3059000, 3600000).isComplete, isFalse);
      expect(sample(3060000, 3600000).isComplete, isTrue);
    });

    test('a zero duration never divides', () {
      expect(sample(1000, 0).fraction, 0);
      expect(sample(1000, 0).isComplete, isFalse);
    });
  });

  group('PlaybackProgressRecorder guards', () {
    // Every rejection below must short-circuit before Riverpod is touched, so
    // a reader that throws proves no write was attempted.
    T neverRead<T>(_) =>
        throw StateError('recorder attempted a write it should have refused');

    PlaybackProgressRecorder recorderFor(
      MultimediaContentType type, {
      ProviderReader? read,
    }) {
      return PlaybackProgressRecorder(
        read: read ?? neverRead,
        item: MultimediaItem(
          title: 'T',
          url: 'https://example.com/t',
          posterUrl: '',
          contentType: type,
        ),
        episode: null,
        videoUrl: 'https://example.com/t',
        token: 7,
      );
    }

    test('rejects a sample stamped with a different session', () {
      final recorder = recorderFor(MultimediaContentType.movie);
      // The exact hazard: after setMedia, the value still describes the
      // previous media. Writing it would file the old position under the new
      // episode key.
      expect(recorder.record(sample(600000, 3600000, token: 6)), isFalse);
    });

    test('rejects a zero position from a stopped engine', () {
      final recorder = recorderFor(MultimediaContentType.movie);
      expect(recorder.record(sample(0, 3600000)), isFalse);
    });

    test('rejects a duration too short to be real', () {
      final recorder = recorderFor(MultimediaContentType.movie);
      expect(recorder.record(sample(5000, 10000)), isFalse);
    });

    test('never writes progress for a livestream', () {
      final recorder = recorderFor(MultimediaContentType.livestream);
      expect(recorder.record(sample(600000, 3600000)), isFalse);
    });

    test('moves nothing once completion latches, so the rollover survives', () {
      // dispose() always forces a final write. Without this guard that write
      // would point Continue Watching back at the episode just finished,
      // undoing the roll-forward to the next one. The place itself is kept, for
      // whoever comes back for the last minutes.
      final stub = _StubHistory();
      final recorder = PlaybackProgressRecorder(
        // The recorder reads exactly one provider; the cast fails loudly if
        // it ever reaches for something else.
        read: <T>(_) => stub as T,
        item: MultimediaItem(
          title: 'T',
          url: 'https://example.com/t',
          posterUrl: '',
          contentType: MultimediaContentType.movie,
        ),
        episode: null,
        videoUrl: 'https://example.com/t',
        token: 1, // matches the sample() helper's default
      );

      // Cross 85%: this write happens and latches completion.
      expect(recorder.record(sample(3400000, 3600000)), isTrue);
      expect(recorder.isCompleted, isTrue);
      expect(stub.moved, [3400000]);

      // Nothing after it moves the row, the forced teardown flush neither.
      expect(recorder.record(sample(3500000, 3600000), force: true), isFalse);
      expect(recorder.record(sample(3500000, 3600000), force: true), isFalse);
      expect(stub.placed, [3500000], reason: 'once, for it says nothing new');
      expect(recorder.record(sample(3000000, 3600000), force: true), isFalse);
      expect(stub.moved, [3400000]);
      expect(stub.placed, [3500000], reason: 'a flush from before the line');
    });

    test('the first sample past the line is written, however near to the last '
        'write, and only places after it', () {
      final stub = _StubHistory();
      final recorder = recorderFor(
        MultimediaContentType.movie,
        read: <T>(_) => stub as T,
      );
      bool at(double percent) =>
          recorder.record(sample((percent * 36000).round(), 3600000, token: 7));

      expect(at(80.1), isTrue);
      expect(at(84.9), isFalse, reason: 'too near to the last write');
      expect(at(85), isTrue);
      expect(recorder.isCompleted, isTrue);
      expect([at(85.2), at(90), at(94.9), at(100)], everyElement(isFalse));
      expect(stub.moved, [2883600, 3060000]);
      expect(stub.placed, [3240000, 3600000], reason: 'as rarely as before it');
    });

    test('a rewind out of the credits is written at once, however short', () {
      // The history moved on at the line, and may have no row for this now.
      final stub = _StubHistory();
      final recorder = recorderFor(
        MultimediaContentType.movie,
        read: <T>(_) => stub as T,
      );
      bool at(double percent) =>
          recorder.record(sample((percent * 36000).round(), 3600000, token: 7));
      expect(at(86), isTrue);

      expect(at(84), isTrue);
      expect(stub.lastPosition, 3024000);
      expect(at(84.5), isFalse, reason: 'and from there as ever');
      expect(at(85), isTrue, reason: 'finished once more');
      expect(at(85.5), isFalse);
      expect(stub.writes, 3);
    });

    test('is not complete until a write actually happens', () {
      final recorder = recorderFor(MultimediaContentType.movie);
      recorder.record(sample(3500000, 3600000, token: 6));
      expect(recorder.isCompleted, isFalse);
    });

    test('a rewind back below the line reopens the latch', () {
      // The latch stops a finished episode's row being written back over the
      // roll-forward. It must not also mean "this session never writes again":
      // a viewer who rewinds to the middle is watching it, and backing out
      // then should leave Continue Watching where they actually are.
      final stub = _StubHistory();
      final recorder = PlaybackProgressRecorder(
        read: <T>(_) => stub as T,
        item: MultimediaItem(
          title: 'T',
          url: 'https://example.com/t',
          posterUrl: '',
          contentType: MultimediaContentType.movie,
        ),
        episode: null,
        videoUrl: 'https://example.com/t',
        token: 1,
      );

      expect(recorder.record(sample(3400000, 3600000)), isTrue);
      expect(recorder.isCompleted, isTrue);

      // A live sample from before the line: position only moves backwards on
      // a seek, so this is the viewer rewinding.
      expect(recorder.record(sample(1800000, 3600000)), isTrue);
      expect(recorder.isCompleted, isFalse);
      expect(stub.lastPosition, 1800000);

      // And the teardown flush now lands, which is the point.
      expect(recorder.record(sample(1810000, 3600000), force: true), isTrue);
      expect(stub.lastPosition, 1810000);
    });

    test('a forced flush cannot reopen the latch on its own', () {
      // dispose() forces a write of whatever sample the screen last held, and
      // after an episode ends that sample can be anything. Only the live path
      // is allowed to un-finish an episode.
      final stub = _StubHistory();
      final recorder = PlaybackProgressRecorder(
        read: <T>(_) => stub as T,
        item: MultimediaItem(
          title: 'T',
          url: 'https://example.com/t',
          posterUrl: '',
          contentType: MultimediaContentType.movie,
        ),
        episode: null,
        videoUrl: 'https://example.com/t',
        token: 1,
      );

      expect(recorder.record(sample(3400000, 3600000)), isTrue);
      expect(recorder.record(sample(1800000, 3600000), force: true), isFalse);
      expect(recorder.isCompleted, isTrue);
      expect(stub.writes, 1);
    });
  });

  group('PlaybackProgressRecorder.close', () {
    PlaybackProgressRecorder recorderFor(
      _StubHistory history,
      MultimediaContentType type,
    ) => PlaybackProgressRecorder(
      read: <T>(_) => history as T,
      item: MultimediaItem(
        title: 'T',
        url: 'https://example.com/t',
        posterUrl: '',
        contentType: type,
      ),
      episode: null,
      videoUrl: 'https://example.com/t',
      token: 1,
    );

    // The player's page fades out for up to half a second after Back, and the
    // engine plays on until it has gone.
    test('nothing is recorded after it, forced or not', () {
      final history = _StubHistory();
      final recorder = recorderFor(history, MultimediaContentType.movie);
      expect(recorder.record(sample(600000, 3600000), force: true), isTrue);

      recorder.close();

      expect(recorder.record(sample(1800000, 3600000)), isFalse);
      expect(recorder.record(sample(1800000, 3600000), force: true), isFalse);
      expect(history.writes, 1);
      expect(history.lastPosition, 600000);
    });

    test('nor is a livestream', () {
      final history = _StubHistory();
      recorderFor(history, MultimediaContentType.livestream)
        ..close()
        ..recordLivestream();
      expect(history.writes, 0);
    });
  });

  // The title pages ask the same rule, so that their buttons say what the
  // player does.
  group('the resume rule', () {
    const length = 6000000; // 100 minutes: a minute is one per cent

    ResumePoint? stored(
      int positionMs, {
      int durationMs = length,
      MultimediaContentType type = MultimediaContentType.movie,
    }) => resumePointFor(
      read: <T>(_) => _StubRepo(
        positionMs: positionMs,
        durationMs: durationMs,
        timestamp: 0,
      ) as T,
      item: MultimediaItem(
        title: 'Film',
        url: 'https://example.com/film',
        posterUrl: '',
        contentType: type,
      ),
      episode: null,
      videoUrl: 'https://example.com/film',
    );

    test('is what a stored place goes by', () {
      for (final positionMs in [
        0, 114000, 120000, 3000000, 5094000, 5400000, 5694000, 5700000, //
        6000000, 6100000,
      ]) {
        final position = Duration(milliseconds: positionMs);
        const duration = Duration(milliseconds: length);
        final point = stored(positionMs);
        expect(
          point?.position,
          resumablePosition(position: position, duration: duration),
          reason: '$position of $duration',
        );
        if (point != null) expect(point.total, duration);
      }
      expect(stored(15000, durationMs: 29000), isNull, reason: 'too short');
      expect(stored(15000, durationMs: 0), isNull, reason: 'length unknown');
      expect(
        stored(3000000, type: MultimediaContentType.livestream),
        isNull,
        reason: 'live',
      );
    });

    // 95 % of this length is no whole millisecond: cut to one, it would fall
    // just short of the line and start in the credits.
    test(
      'and so does a place from another device, to the line itself',
      () async {
        const uneven = 7200006;
        Future<ResumePoint?> synced(double percent) => resolveResumePoint(
          read: <T>(_) {
            final repo = _StubRepo(
              positionMs: 600000,
              durationMs: uneven,
              timestamp: DateTime(2026).millisecondsSinceEpoch,
            );
            if (repo is T) return repo as T;
            return (FakeWatchTracker()
                  ..places = () async => [
                    SyncProgressItem(
                      title: 'Film',
                      progressPercentage: percent,
                      pausedAt: DateTime(2026, 1, 2),
                      type: MultimediaContentType.movie,
                    ),
                  ])
                as T;
          },
          item: MultimediaItem(
            title: 'Film',
            url: 'https://example.com/film',
            posterUrl: '',
            contentType: MultimediaContentType.movie,
          ),
          episode: null,
          videoUrl: 'https://example.com/film',
        );

        expect(await synced(95), isNull);
        expect(
          (await synced(94.9))?.position.inMilliseconds,
          closeTo(uneven * 0.949, 1),
        );
      },
    );
  });

  group('resolveResumePoint', () {
    final movie = MultimediaItem(
      title: 'Film',
      url: 'https://example.com/film',
      posterUrl: '',
      contentType: MultimediaContentType.movie,
      tmdbId: 42,
    );

    ProviderReader readerOf(_StubRepo repo, List<SyncProgressItem> synced) =>
        <T>(_) {
          if (repo is T) return repo as T;
          return (FakeWatchTracker()..places = () async => synced) as T;
        };

    SyncProgressItem remote({
      required double percent,
      required DateTime pausedAt,
      String? tmdbId = '42',
      MultimediaContentType type = MultimediaContentType.movie,
      int? season,
      int? episode,
    }) => SyncProgressItem(
      title: 'Film',
      progressPercentage: percent,
      pausedAt: pausedAt,
      type: type,
      tmdbId: tmdbId,
      season: season,
      episode: episode,
    );

    test('prefers a newer remote position over the local one', () async {
      final repo = _StubRepo(
        positionMs: 600000, // 10 minutes here
        durationMs: 7200000,
        timestamp: DateTime(2026, 1, 1).millisecondsSinceEpoch,
      );
      final resolved = await resolveResumePoint(
        read: readerOf(repo, [
          remote(percent: 50, pausedAt: DateTime(2026, 1, 2)),
        ]),
        item: movie,
        episode: null,
        videoUrl: movie.url,
      );
      expect(resolved?.position, const Duration(minutes: 60));
    });

    test('keeps the local position when this device wrote last', () async {
      final repo = _StubRepo(
        positionMs: 600000,
        durationMs: 7200000,
        timestamp: DateTime(2026, 1, 3).millisecondsSinceEpoch,
      );
      final resolved = await resolveResumePoint(
        read: readerOf(repo, [
          remote(percent: 50, pausedAt: DateTime(2026, 1, 2)),
        ]),
        item: movie,
        episode: null,
        videoUrl: movie.url,
      );
      expect(resolved?.position, const Duration(minutes: 10));
    });

    test("a row without a place doesn't count, however new it is", () async {
      // Finishing an episode points the title at the next one, and stamps
      // that one's row with the time of it.
      final show = MultimediaItem(
        title: 'Show',
        url: 'https://example.com/show',
        posterUrl: '',
        contentType: MultimediaContentType.series,
        tmdbId: 42,
      );
      final next = Episode(
        name: 'Two',
        url: 'https://example.com/show/2',
        season: 1,
        episode: 2,
      );
      final repo = _StubRepo(
        positionMs: 0,
        durationMs: 7200000,
        timestamp: DateTime(2026, 1, 3).millisecondsSinceEpoch,
      );
      final resolved = await resolveResumePoint(
        read: readerOf(repo, [
          remote(
            percent: 40,
            pausedAt: DateTime(2026, 1, 2),
            type: MultimediaContentType.series,
            season: 1,
            episode: 2,
          ),
        ]),
        item: show,
        episode: next,
        videoUrl: next.url,
      );
      expect(resolved?.position, const Duration(minutes: 48));
    });

    test('ignores a remote entry for a different title', () async {
      // Both sides carry a tmdbId, so the title fallback must never be reached.
      final repo = _StubRepo(
        positionMs: 600000,
        durationMs: 7200000,
        timestamp: DateTime(2026, 1, 1).millisecondsSinceEpoch,
      );
      final resolved = await resolveResumePoint(
        read: readerOf(repo, [
          remote(percent: 50, pausedAt: DateTime(2026, 1, 2), tmdbId: '999'),
        ]),
        item: movie,
        episode: null,
        videoUrl: movie.url,
      );
      expect(resolved?.position, const Duration(minutes: 10));
    });

    test('ignores a trivial remote position', () async {
      final repo = _StubRepo(
        positionMs: 600000,
        durationMs: 7200000,
        timestamp: DateTime(2026, 1, 1).millisecondsSinceEpoch,
      );
      final resolved = await resolveResumePoint(
        read: readerOf(repo, [
          remote(percent: 1.9, pausedAt: DateTime(2026, 1, 2)),
        ]),
        item: movie,
        episode: null,
        videoUrl: movie.url,
      );
      expect(resolved?.position, const Duration(minutes: 10));
    });

    test('a newer remote that finished leaves nothing to resume', () async {
      final repo = _StubRepo(
        positionMs: 600000,
        durationMs: 7200000,
        timestamp: DateTime(2026, 1, 1).millisecondsSinceEpoch,
      );
      final resolved = await resolveResumePoint(
        read: readerOf(repo, [
          remote(percent: 97, pausedAt: DateTime(2026, 1, 2)),
        ]),
        item: movie,
        episode: null,
        videoUrl: movie.url,
      );
      expect(resolved, isNull);
    });

    test('a remote share of a title never played here is handed on, but for '
        'its first and last part', () async {
      Future<ResumePoint?> elsewhere(double percent) => resolveResumePoint(
        read: readerOf(_StubRepo(positionMs: 0, durationMs: 0, timestamp: 0), [
          remote(percent: percent, pausedAt: DateTime(2026, 1, 2)),
        ]),
        item: movie,
        episode: null,
        videoUrl: movie.url,
      );
      final point = await elsewhere(40);
      expect(point?.share, 0.4);
      expect(point?.position, Duration.zero);
      expect(
        point?.within(const Duration(hours: 2))?.position,
        const Duration(minutes: 48),
      );
      expect(point?.within(const Duration(seconds: 20)), isNull);
      expect((await elsewhere(2))?.share, 0.02);
      expect(await elsewhere(1.9), isNull);
      expect((await elsewhere(94.9))?.share, closeTo(0.949, 1e-9));
      expect(await elsewhere(95), isNull);
    });

    test('falls back to local when the tracker pull throws', () async {
      final repo = _StubRepo(
        positionMs: 600000,
        durationMs: 7200000,
        timestamp: DateTime(2026, 1, 1).millisecondsSinceEpoch,
      );
      final resolved = await resolveResumePoint(
        read: <T>(_) {
          if (repo is T) return repo as T;
          return (FakeWatchTracker()
                ..places = () => Future.error(StateError('tracker down')))
              as T;
        },
        item: movie,
        episode: null,
        videoUrl: movie.url,
      );
      expect(resolved?.position, const Duration(minutes: 10));
    });

    test('never consults trackers for a livestream', () async {
      final repo = _StubRepo(positionMs: 0, durationMs: 0, timestamp: 0);
      final resolved = await resolveResumePoint(
        read: <T>(_) {
          if (repo is T) return repo as T;
          throw StateError('a livestream asked a tracker for a position');
        },
        item: MultimediaItem(
          title: 'Channel',
          url: 'https://example.com/live',
          posterUrl: '',
          contentType: MultimediaContentType.livestream,
        ),
        episode: null,
        videoUrl: 'https://example.com/live',
      );
      expect(resolved, isNull);
    });
  });

  group('recordLivestream', () {
    PlaybackProgressRecorder recorderFor(
      MultimediaContentType type,
      ProviderReader read, {
      String? provider,
    }) {
      return PlaybackProgressRecorder(
        read: read,
        item: MultimediaItem(
          title: 'Channel',
          url: 'https://example.com/live.m3u8',
          posterUrl: '',
          contentType: type,
          provider: provider,
        ),
        episode: null,
        videoUrl: 'https://example.com/live.m3u8',
        token: 1,
      );
    }

    test('writes the channel to history with no position', () {
      // Continue Watching deletes a live entry the moment it is tapped and
      // relies on playback putting it back. record() cannot do it - a
      // livestream has no position - so this is the only path that can.
      final stub = _StubHistory();
      recorderFor(
        MultimediaContentType.livestream,
        <T>(_) => stub as T,
      ).recordLivestream();

      expect(stub.writes, 1);
      expect(stub.lastPosition, 0);
      expect(stub.lastDuration, 0);
    });

    test('substitutes a provider so the row is never filed under null', () {
      final stub = _StubHistory();
      recorderFor(
        MultimediaContentType.livestream,
        <T>(_) => stub as T,
      ).recordLivestream();

      expect(stub.lastItem?.provider, 'Unknown');
    });

    test('refuses anything that is not a livestream', () {
      // A reader that throws proves no write was attempted.
      T neverRead<T>(_) =>
          throw StateError('recordLivestream wrote for a non-livestream');
      expect(
        () => recorderFor(
          MultimediaContentType.movie,
          neverRead,
        ).recordLivestream(),
        returnsNormally,
      );
    });
  });
}

/// Counts writes without touching Hive. Only saveProgress is ever called.
class _StubHistory implements WatchHistory {
  int writes = 0;
  MultimediaItem? lastItem;
  int? lastPosition;
  int? lastDuration;

  /// The places that moved the history on to their title, and those that were
  /// written over one alone.
  final List<int> moved = [];
  final List<int> placed = [];

  @override
  Future<void> saveProgress(
    MultimediaItem item,
    int position,
    int duration, {
    String? lastStreamUrl,
    String? lastEpisodeUrl,
    int? season,
    int? episode,
    String? episodeTitle,
    String? episodePosterUrl,
    bool moves = true,
  }) async {
    writes++;
    (moves ? moved : placed).add(position);
    lastItem = item;
    lastPosition = position;
    lastDuration = duration;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('not needed: ${invocation.memberName}');
}

/// One stored place, whatever it is asked for.
class _StubRepo implements HistoryRepository {
  _StubRepo({
    required this.positionMs,
    required this.durationMs,
    required this.timestamp,
  });

  final int positionMs;
  final int durationMs;
  final int timestamp;

  @override
  ({int positionMs, int durationMs, int updatedAtMs})? placeOf(
    MultimediaItem item, [
    Episode? episode,
  ]) =>
      (positionMs: positionMs, durationMs: durationMs, updatedAtMs: timestamp);

  @override
  bool isEnded(String url) => false;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('not needed: ${invocation.memberName}');
}
