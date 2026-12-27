import 'dart:async' show StreamController, StreamSubscription, Timer;
import 'dart:math' as math;

import 'package:clock/clock.dart' show clock;
import 'package:collection/collection.dart'
    show IterableIntegerExtension, MapEquality;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show DubStatus, Episode, TitleTarget;
import 'package:sky_data/sky_data.dart'
    show
        EpisodeMark,
        EpisodeProgressEntry,
        EpisodeWatchStore,
        HistoryEntry,
        WatchedTitle,
        episodeMarkKey,
        episodeMarkKeyByPlace;
import 'package:skystream/common/data/data_providers.dart'
    show episodeWatchStoreProvider, historyStoreProvider;
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_facts.dart' show SeasonFacts;
import 'package:skystream/common/extensions/title_service.dart' show TmdbOrigin;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/title/application/title_seasons.dart';
import 'package:skystream/features/title/domain/play_plan.dart'
    show EpisodePoint, ResumeAt, episodeNamedBy, placeIn, resumeAt;

part 'title_watch.g.dart';

/// The marks of one season's episodes, watched or not watched.
@immutable
final class SeasonMarks {
  const SeasonMarks(this._keys, this._marks);

  /// Each episode's keys, by the entry itself: `Episode ==` leaves the dub out,
  /// and the keys have it. The first one that has a mark counts.
  final Map<Episode, List<String>> _keys;
  final Map<String, EpisodeMark> _marks;

  /// Whether these are the marks of [episodes], and not of a list that stood in their
  /// place before: while a season's marks are read anew, the old ones are still told.
  bool areOf(List<Episode> episodes) =>
      episodes.isEmpty || _keys.containsKey(episodes.first);

  /// The mark of [episode], or null when it has none.
  EpisodeMark? operator [](Episode episode) {
    for (final key in _keys[episode] ?? const <String>[]) {
      if (_marks[key] case final mark?) return mark;
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is SeasonMarks &&
      identical(other._keys, _keys) &&
      const MapEquality<String, EpisodeMark>().equals(other._marks, _marks);

  @override
  int get hashCode => Object.hash(
    identityHashCode(_keys),
    const MapEquality<String, EpisodeMark>().hash(_marks),
  );
}

/// An episode as a TMDB season numbers it.
typedef EpisodeNumber = ({int season, int episode});

/// The marks of a TMDB series' episodes in all its seasons, also in those that
/// aren't here: an episode is known there by its number alone.
@immutable
final class SeriesMarks {
  SeriesMarks(this._marks) {
    for (final MapEntry(key: (:season, episode: _), value: mark)
        in _marks.entries) {
      if (!mark.watched) continue;
      _watchedIn[season] = math.max(_watchedIn[season] ?? 0, mark.atMs);
    }
  }

  final Map<EpisodeNumber, EpisodeMark> _marks;
  final _watchedIn = <int, int>{};

  EpisodeMark? operator [](EpisodeNumber number) => _marks[number];

  /// When an episode of [season] was last marked as watched, or null.
  int? watchedIn(int season) => _watchedIn[season];

  @override
  bool operator ==(Object other) =>
      other is SeriesMarks &&
      const MapEquality<EpisodeNumber, EpisodeMark>().equals(
        other._marks,
        _marks,
      );

  @override
  int get hashCode =>
      const MapEquality<EpisodeNumber, EpisodeMark>().hash(_marks);
}

/// What was watched of a title, as the stores say it.
@immutable
final class TitleWatchState {
  const TitleWatchState({
    this.last,
    this.isFilm = false,
    this.places = const {},
    this.marks = const {},
    this.elsewhere,
    this.lastPlayed,
    this.finished,
  });

  /// The title's row in the history, unless it is finished.
  final HistoryEntry? last;

  /// The row of a title that is finished: where the film was left, or the last
  /// episode, for whoever plays that again. Nothing else goes by it.
  final HistoryEntry? finished;

  /// Whether the title is a film, whose place is its row's.
  final bool isFilm;

  /// The episode that [last] names, among those of the seasons that are here.
  final Episode? lastPlayed;

  /// Where each episode was left, by its address.
  final Map<String, EpisodeProgressEntry> places;

  /// The marks of each season that is here and whose marks have been read, by
  /// its number. A season that isn't among them is not known yet: whoever goes
  /// by the marks waits for it.
  final Map<int, SeasonMarks> marks;

  /// The marks of a TMDB series by number, which say what [marks] can't: those
  /// of the seasons that aren't here. Null for any other title, and until they
  /// have been read.
  final SeriesMarks? elsewhere;

  /// The mark of [episode], or null when it has none.
  EpisodeMark? markOf(Episode episode) =>
      marks[seasonNumberIn(marks.keys, episode)]?[episode] ??
      elsewhere?[(season: episode.season, episode: episode.episode)];

  /// Whether the person was at [episode] last. A row with no link names the one that
  /// comes next: the player only moved on to it (`rollForwardHistory`).
  bool wasLastAt(Episode episode) =>
      identical(lastPlayed, episode) && last?.lastStreamUrl != null;

  /// Where the player left [episode].
  EpisodePoint placeOf(Episode episode) =>
      placeIn(episode, last: last ?? finished, points: places);

  /// Where [episode] was left, or the film, and when; null for a film that has no
  /// row. A film has one place, whichever of its copies plays, and is asked for
  /// with null when it was sent without one.
  EpisodePoint? pointOf(Episode? episode) {
    final film = isFilm ? last ?? finished : null;
    if (film != null) {
      return (
        positionMs: film.positionMs,
        durationMs: film.durationMs,
        atMs: film.updatedAtMs,
      );
    }
    return episode == null ? null : placeOf(episode);
  }

  /// Where the player goes on in [episode] ([pointOf]), or null when it starts
  /// from the beginning.
  ResumeAt? resumeIn(Episode? episode) => switch (pointOf(episode)) {
    (:final positionMs, :final durationMs, atMs: _) => resumeAt(
      positionMs,
      durationMs,
    ),
    null => null,
  };

  @override
  bool operator ==(Object other) =>
      other is TitleWatchState &&
      other.last == last &&
      other.finished == finished &&
      other.isFilm == isFilm &&
      identical(other.lastPlayed, lastPlayed) &&
      other.elsewhere == elsewhere &&
      const MapEquality<String, EpisodeProgressEntry>().equals(
        other.places,
        places,
      ) &&
      const MapEquality<int, SeasonMarks>().equals(other.marks, marks);

  @override
  int get hashCode => Object.hash(
    last,
    finished,
    isFilm,
    lastPlayed,
    elsewhere,
    const MapEquality<String, EpisodeProgressEntry>().hash(places),
    const MapEquality<int, SeasonMarks>().hash(marks),
  );

  /// Names nothing that was watched.
  @override
  String toString() =>
      'TitleWatchState(${last == null ? 'no row' : 'a row'}, '
      '${places.length} places, seasons ${marks.keys})';
}

/// The history's row of the title at [titleUrl], finished or not, as it changes.
@riverpod
Stream<WatchedTitle?> titleRow(Ref ref, String titleUrl) => _orNothing(
  ref.watch(historyStoreProvider).watchAnyTitle(titleUrl),
  'the title\'s row',
  null,
);

/// Where each episode of the title at [titleUrl] was left, by the episode's
/// address, as it changes.
@riverpod
Stream<Map<String, EpisodeProgressEntry>> episodePlaces(
  Ref ref,
  String titleUrl,
) => _orNothing(
  ref
      .watch(historyStoreProvider)
      .watchEpisodesOf(titleUrl)
      .map((rows) => {for (final row in rows) row.episodeUrl: row}),
  'the places',
  const {},
);

/// How long the marks' keys are made in one turn of the event loop. The keys of
/// a season of usual length are made in one.
const Duration _turn = Duration(milliseconds: 4);

/// The marks of season [season] of one page's title, as they change. It says
/// nothing until the season is here.
///
/// A mark's key is a hash of about 60 bytes, and an anime can have a thousand
/// episodes in one season. So they are made once, in turns of [_turn].
///
/// The marks v2 set count here too, also where it knew an entry by another
/// number or in another season (`Episode.v2Number`): by its place in the list,
/// or in season 0 for a Stremio video that names none.
@riverpod
Stream<SeasonMarks> seasonMarks(
  Ref ref,
  TitleTarget target,
  Object routeKey,
  int season,
) {
  final store = ref.watch(episodeWatchStoreProvider);
  final shown = ref.watch(
    titleSeasonsProvider(target, routeKey).select(
      (seasons) => seasons == null
          ? null
          : (url: seasons.title.item.url, episodes: seasons.here[season]),
    ),
  );
  final episodes = shown?.episodes;
  if (shown == null || episodes == null) return const Stream.empty();
  return _marksOf(ref, store, shown.url, episodes);
}

/// The keys each of [episodes], of one season of the title at [titleUrl], can
/// have its mark under, by the entry itself: first its own, which a new mark is
/// written to, then those under which v2 may have left one ([seasonMarks]).
///
/// It ends early, with some of them, once [isWanted] says no.
Future<Map<Episode, List<String>>> markKeysOf(
  String titleUrl,
  Iterable<Episode> episodes, {
  bool Function() isWanted = _always,
}) async {
  final keys = Map<Episode, List<String>>.identity();
  final turns = _Turns(isWanted);
  for (final episode in episodes) {
    if (turns.isOver && !await turns.next()) break;
    keys[episode] = [
      episodeMarkKey(titleUrl, episode),
      ?episodeMarkKeyByPlace(titleUrl, episode),
    ];
  }
  return keys;
}

bool _always() => true;

/// [seasonMarks] once it is known what is asked for: this runs only after the
/// provider has been built, when it may be gone again.
Stream<SeasonMarks> _marksOf(
  Ref ref,
  EpisodeWatchStore store,
  String titleUrl,
  List<Episode> episodes,
) async* {
  final keys = await markKeysOf(
    titleUrl,
    episodes,
    isWanted: () => ref.mounted,
  );
  if (!ref.mounted) return;
  yield* _orNothing(
    store
        .watchKeys(keys.values.expand((its) => its))
        .map((marks) => SeasonMarks(keys, marks)),
    'the marks',
    SeasonMarks(keys, const {}),
  );
}

/// Work done in turns of the event loop, each of [_turn].
final class _Turns {
  _Turns(this._isWanted);

  final bool Function() _isWanted;
  final Stopwatch _watch = clock.stopwatch()..start();

  bool get isOver => _watch.elapsed >= _turn;

  /// Lets the event loop turn, and says whether the work is wanted still.
  Future<bool> next() async {
    await Future<void>.delayed(Duration.zero);
    _watch.reset();
    return _isWanted();
  }
}

/// How many keys of a series are made at the most, the last seasons' first: a
/// soap opera has fourteen thousand episodes.
const int _mostKeys = 4000;

/// The marks of one page's TMDB series in all its seasons, as they change (plan
/// 4D, 4D-R3). They say which season to ask for when the history says nothing,
/// as after the last episode there is: without them every season would have to
/// be asked for in turn.
///
/// A key takes an episode's season and number alone, and TMDB's details say how
/// many a season has. Most seasons start at 1. Some series are numbered straight
/// through, One Piece's second season from 62: those numbers are looked up too.
/// The Specials are left out, since Play never goes on in them by a mark.
@riverpod
Stream<SeriesMarks> seriesMarks(Ref ref, TitleTarget target, Object routeKey) {
  final store = ref.watch(episodeWatchStoreProvider);
  final title = ref.watch(
    titleSeasonsProvider(target, routeKey).select((seasons) => seasons?.title),
  );
  if (title == null) return const Stream.empty();
  return _seriesMarksOf(
    ref,
    store,
    title.item.url,
    title.facts?.seasons ?? const [],
  );
}

Stream<SeriesMarks> _seriesMarksOf(
  Ref ref,
  EpisodeWatchStore store,
  String titleUrl,
  List<SeasonFacts> seasons,
) async* {
  final keys = <String, EpisodeNumber>{};
  final turns = _Turns(() => ref.mounted);
  for (final number in _numbersIn(seasons).take(_mostKeys)) {
    if (turns.isOver && !await turns.next()) return;
    final key = episodeMarkKey(
      titleUrl,
      Episode(
        name: '',
        url: '',
        season: number.season,
        episode: number.episode,
      ),
    );
    keys[key] = number;
  }
  if (keys.isEmpty) {
    yield SeriesMarks(const {});
    return;
  }
  yield* _orNothing(
    store
        .watchKeys(keys.keys)
        .map(
          (marks) => SeriesMarks({
            for (final MapEntry(:key, value: mark) in marks.entries)
              keys[key]!: mark,
          }),
        ),
    'the marks of all seasons',
    SeriesMarks(const {}),
  );
}

/// The numbers that the episodes of [seasons] can have, the last season's first.
Iterable<EpisodeNumber> _numbersIn(List<SeasonFacts> seasons) sync* {
  final regular = [
    for (final season in seasons)
      if (season.number > 0) season,
  ];
  var before = regular.map((season) => season.episodeCount ?? 0).sum;
  for (final SeasonFacts(number: season, :episodeCount) in regular.reversed) {
    final count = episodeCount ?? 0;
    before -= count;
    for (var episode = 1; episode <= count; episode++) {
      yield (season: season, episode: episode);
    }
    for (
      var episode = math.max(before, count) + 1;
      episode <= before + count;
      episode++
    ) {
      yield (season: season, episode: episode);
    }
  }
}

/// How long a rest lasts at least: longer than a slow device's frame.
const Duration _aRest = Duration(milliseconds: 200);

/// [stream], in which a failure says [nothing], unless something was said
/// before. The log says what was asked for, and nothing of the title.
///
/// A failure isn't handed on: whoever listens would be built again, which rests
/// the stream for a moment, and the database asks again after a rest when it
/// has nothing to say. That would go round for as long as it fails.
///
/// Such a rest isn't handed on either, unless it lasts for [_aRest]: it is over
/// with the next frame, and what was just read, a thousand places maybe, would
/// be read again.
Stream<T> _orNothing<T>(Stream<T> stream, String what, T nothing) {
  var hasSpoken = false, hasLogged = false;
  late final StreamSubscription<T> asked;
  late final StreamController<T> told;
  Timer? rest;
  told = StreamController<T>(
    sync: true,
    onListen: () => asked = stream.listen(
      (value) {
        hasSpoken = true;
        hasLogged = false;
        told.add(value);
      },
      onError: (Object error) {
        // Whoever listens is built again as the other stores answer, and each
        // time the database is asked anew: one line says it.
        if (!hasLogged) {
          talker.warning(
            'Title page: $what did not come (${error.runtimeType})',
          );
        }
        hasLogged = true;
        if (hasSpoken) return;
        hasSpoken = true;
        told.add(nothing);
      },
      onDone: told.close,
    ),
    onPause: () => rest = Timer(_aRest, asked.pause),
    onResume: () {
      rest?.cancel();
      if (asked.isPaused) asked.resume();
    },
    onCancel: () {
      rest?.cancel();
      return asked.cancel();
    },
  );
  return told.stream;
}

/// The kind, Sub or Dub, that the person has picked on one page, or null until
/// they do. Play goes along it where the history names no episode that says its
/// own.
@riverpod
class TitleKindPick extends _$TitleKindPick {
  @override
  DubStatus? build(TitleTarget target, Object routeKey) => null;

  void pick(DubStatus kind) => state = kind;
}

/// What was watched of one page's title (plan 4B, Task 4B-2). Null until the
/// title has loaded and every store has answered, so that no label and no
/// season is shown and then taken back.
///
/// - A store that fails counts as one that knows nothing. A broken row must not
///   keep a title from playing.
/// - A TMDB series' seasons come one at a time, and the marks of each after it.
///   What is known stays meanwhile. While the episode that the row names isn't
///   here, or there is no row, it waits for the marks of all of them
///   ([seriesMarks]), which then say where Play goes on. Any other title's
///   seasons come together, and so do their marks: a plan made with half of
///   them would name an episode that is long behind the person.
/// - It rests while the page is covered, as the providers it listens to do.
@riverpod
TitleWatchState? titleWatch(Ref ref, TitleTarget target, Object routeKey) {
  final shown = ref.watch(
    titleSeasonsProvider(target, routeKey).select(
      (seasons) => seasons == null
          ? null
          : (title: seasons.title, kind: seasons.kind, here: seasons.here),
    ),
  );
  if (shown == null) return null;
  final url = shown.title.item.url;
  final row = ref.watch(titleRowProvider(url));
  final places = ref.watch(episodePlacesProvider(url));
  final marks = <int, SeasonMarks>{};
  final (last, finished) = switch (row.value) {
    (:final entry, isFinished: false) => (entry, null),
    (:final entry, isFinished: true) => (null, entry),
    null => (null, null),
  };
  final lastPlayed = last == null
      ? null
      : episodeNamedBy(
          last,
          shown.here.values.expand((season) => season),
          kind: ref.watch(titleKindPickProvider(target, routeKey)),
        );
  SeriesMarks? elsewhere;
  // A film and a live channel have none.
  if (shown.kind == TitleKind.series) {
    for (final MapEntry(key: season, value: episodes) in shown.here.entries) {
      final its = ref.watch(seasonMarksProvider(target, routeKey, season));
      if (!_hasAnswered(its)) continue;
      final read = its.value;
      if (read == null) {
        marks[season] = const SeasonMarks({}, {});
      } else if (read.areOf(episodes)) {
        marks[season] = read;
      }
    }
    if (shown.title.origin is TmdbOrigin) {
      final all = ref.watch(seriesMarksProvider(target, routeKey));
      if (!_hasAnswered(all) && lastPlayed == null) return null;
      elsewhere = all.value;
    } else if (marks.length < shown.here.length) {
      return null;
    }
  }
  if (!_hasAnswered(row) || !_hasAnswered(places)) return null;
  return TitleWatchState(
    last: last,
    finished: finished,
    isFilm: shown.kind == TitleKind.film,
    lastPlayed: lastPlayed,
    places: places.value ?? const {},
    marks: marks,
    elsewhere: elsewhere,
  );
}

bool _hasAnswered(AsyncValue<Object?> asked) =>
    asked.hasValue || asked.hasError;
