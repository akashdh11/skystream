// What the stores say was watched, by the test (plan 4B, Task 4B-2): a title's
// row and its episodes' places ([FakeHistory]), and the marks ([FakeMarks]).
// Each answers at once, as the database does, unless the test holds it back.
import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show Episode, kCompletedFraction;
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/home/watched_words.dart' show isEpisodicRow;

/// One thing a store says, as it changes: told to whoever listens, and at every
/// change. A listener that is paused gets the latest when it goes on, as from
/// the stores.
final class Said<T> {
  Said(this._value);

  T _value;
  Object? _error;
  var _isHeld = false;
  final _listeners = <StreamController<T>>[];

  T get value => _value;

  /// How often it was asked: by a listener that is new, or that rested.
  int asked = 0;

  /// How many listen, the paused ones among them.
  int get listeners => _listeners.length;

  /// How many listen and aren't paused.
  int get awake => _listeners.where((told) => !told.isPaused).length;

  /// Says nothing from now on, until [letGo].
  void hold() => _isHeld = true;

  void letGo() {
    _isHeld = false;
    _tell();
  }

  void say(T value) {
    _value = value;
    _error = null;
    _tell();
  }

  void fail([Object error = const FormatException('a broken row')]) {
    _error = error;
    _tell();
  }

  /// What a listener hears.
  Stream<T> stream() {
    late final StreamController<T> told;
    told = StreamController<T>(
      onListen: () {
        _listeners.add(told);
        asked++;
        _tellOne(told);
      },
      onResume: () {
        asked++;
        _tellOne(told);
      },
      onCancel: () => _listeners.remove(told),
    );
    return told.stream;
  }

  void _tell() => [..._listeners].forEach(_tellOne);

  void _tellOne(StreamController<T> told) {
    if (_isHeld || told.isPaused) return;
    final error = _error;
    error == null ? told.add(_value) : told.addError(error);
  }
}

/// The history, of whatever title is asked for.
final class FakeHistory extends Fake implements HistoryStore {
  FakeHistory({HistoryEntry? row, List<EpisodeProgressEntry> places = const []})
    : row = Said(row),
      places = Said(places);

  final Said<HistoryEntry?> row;
  final Said<List<EpisodeProgressEntry>> places;

  /// The addresses that were asked for.
  final asked = <String>[];

  /// The addresses that were taken out, and what taking one out fails with.
  final removed = <String>[];
  Object? failure;

  @override
  Future<void> remove(String titleUrl) async {
    removed.add(titleUrl);
    if (failure case final failure?) throw failure;
    places.say(const []);
    row.say(null);
  }

  /// The one read a TMDB series' page makes before its title is here. It waits
  /// while the row is held back, and fails with it.
  @override
  Future<HistoryEntry?> title(String titleUrl) => row.stream().first;

  @override
  Stream<HistoryEntry?> watchTitle(String titleUrl) {
    asked.add(titleUrl);
    return row.stream().distinct();
  }

  /// The same row, and whether it is finished: a film by its place, as in the store.
  @override
  Future<WatchedTitle?> anyTitle(String titleUrl) async =>
      _watched(await title(titleUrl));

  @override
  Stream<WatchedTitle?> watchAnyTitle(String titleUrl) =>
      watchTitle(titleUrl).map(_watched);

  static WatchedTitle? _watched(HistoryEntry? row) => row == null
      ? null
      : (
          entry: row,
          isFinished:
              !isEpisodicRow(row) &&
              row.durationMs > 0 &&
              row.positionMs >= row.durationMs * kCompletedFraction,
        );

  @override
  Stream<List<EpisodeProgressEntry>> watchEpisodesOf(String titleUrl) =>
      places.stream().distinct(const ListEquality<Object?>().equals);
}

/// The marks, by their keys (`episodeMarkKey`).
final class FakeMarks extends Fake implements EpisodeWatchStore {
  FakeMarks([Map<String, EpisodeMark> marks = const {}]) : said = Said(marks);

  final Said<Map<String, EpisodeMark>> said;

  /// How many keys each ask had.
  final asked = <int>[];

  /// The one read a TMDB series' page makes before its title is here, of a few
  /// of its keys. It waits while the marks are held back, and fails with them.
  @override
  Future<Map<String, EpisodeMark>> marksOf(Iterable<String> keys) async {
    final wanted = keys.toSet();
    final marks = await said.stream().first;
    return {
      for (final MapEntry(:key, :value) in marks.entries)
        if (wanted.contains(key)) key: value,
    };
  }

  @override
  Stream<Map<String, EpisodeMark>> watchKeys(Iterable<String> keys) {
    final wanted = keys.toSet();
    asked.add(wanted.length);
    return said
        .stream()
        .map(
          (marks) => {
            for (final MapEntry(:key, :value) in marks.entries)
              if (wanted.contains(key)) key: value,
          },
        )
        .distinct(const MapEquality<String, EpisodeMark>().equals);
  }
}

const int _hourMs = 60 * 60 * 1000;

/// The row the player leaves for the title at [titleUrl], [at] of the way
/// through [episode], or through the title itself. [movedOn]: the player went
/// on to it by itself, and hasn't played it.
HistoryEntry rowOf(
  String titleUrl,
  Episode? episode, {
  double at = 0.4,
  int time = 1000,
  bool movedOn = false,
}) => HistoryEntry(
  titleUrl: titleUrl,
  title: 'Glass Harbor',
  posterUrl: '',
  contentType: episode == null ? 'movie' : 'series',
  positionMs: (at * _hourMs).round(),
  durationMs: _hourMs,
  lastStreamUrl: movedOn ? null : 'https://cdn.test/film.mp4',
  lastEpisodeUrl: episode?.url,
  season: episode?.season,
  episode: episode?.episode,
  episodeTitle: episode?.name,
  updatedAtMs: time,
);

/// A title that was begun, whose Play starts [episode], or its film, from the
/// beginning: the player went on to it by itself.
FakeHistory begunAt(String titleUrl, [Episode? episode]) =>
    FakeHistory(row: rowOf(titleUrl, episode, at: 0, movedOn: true));

/// The place the player leaves in [episode] of the title at [titleUrl]: at its
/// end, unless [at] says how far.
EpisodeProgressEntry leftIn(
  String titleUrl,
  Episode episode, {
  double at = kCompletedFraction,
  int time = 500,
}) => EpisodeProgressEntry(
  episodeUrl: episode.url,
  titleUrl: titleUrl,
  season: episode.season,
  episode: episode.episode,
  positionMs: (at * _hourMs).round(),
  durationMs: _hourMs,
  updatedAtMs: time,
);
