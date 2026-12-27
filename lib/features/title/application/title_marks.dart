import 'dart:async' show unawaited;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/foundation.dart' show immutable;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show DubStatus, Episode, TitleTarget;
import 'package:sky_data/sky_data.dart'
    show
        EpisodeMark,
        EpisodeProgressEntry,
        EpisodeWatchStore,
        HistoryChange,
        HistoryEntry,
        HistoryStore,
        MarksChange;
import 'package:skystream/common/data/data_providers.dart'
    show episodeWatchStoreProvider, historyStoreProvider;
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle, SavedOrigin, TitleService, titleServiceProvider;
import 'package:skystream/common/playback/filler_marks.dart' show passedNow;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/title/application/title_season_ask.dart';
import 'package:skystream/features/title/application/title_seasons.dart';
import 'package:skystream/features/title/application/title_shelf.dart'
    show titleShelfProvider;
import 'package:skystream/features/title/application/title_watch.dart'
    show markKeysOf, titleKindPickProvider, titleWatchProvider;
import 'package:skystream/features/title/domain/air_date.dart' show hasAired;
import 'package:skystream/features/title/domain/dub_kind.dart' show shownOf;
import 'package:skystream/features/title/domain/play_plan.dart';

part 'title_marks.g.dart';

/// What came of a press that marks episodes.
@immutable
sealed class MarkOutcome {
  const MarkOutcome();
}

/// [count] episodes were marked as watched, or as unwatched. [TitleMarks.undo]
/// takes that back.
final class EpisodesMarked extends MarkOutcome {
  const EpisodesMarked(this.count, {required this.watched});

  final int count;
  final bool watched;
}

/// Season [season] was needed and didn't come. Nothing was marked.
final class MarkSeasonMissing extends MarkOutcome {
  const MarkSeasonMissing(this.season);

  final int season;
}

/// The marks couldn't be saved, and all is as it was.
final class MarksNotSaved extends MarkOutcome {
  const MarksNotSaved();
}

/// What came of taking a change back.
enum MarksUndo {
  /// All is as it was before it.
  done,

  /// There was nothing to take back, or something else since.
  nothing,

  /// It couldn't be written. It can be tried again.
  failed,
}

/// The marks a person sets by hand on one page's episodes, and taking the last
/// of them back (plan 4E, 4E-R2 and 4E-R2a). The state is null when there is
/// nothing to take back.
///
/// - **Home follows.** Its card goes by the title's row in the history alone. So
///   when the episode that names is among those marked as watched, the row goes
///   on as when the player ends an episode (`homeAfterMarks`), but keeps its
///   time: Home doesn't change its order because somebody tidied up.
/// - **"Unwatched" forgets the places too**, or the card would say nothing while
///   Play says "Resume".
/// - **One after the other.** A change that comes while another is written waits
///   for it, and only the last can be taken back, once.
/// - **What was begun is written to its end,** also when the page closes, and
///   [undo] works after that, for a toast that is still there.
/// - Marks aren't sent to the linked trackers, as in v2.
///
/// A film and a live channel have no marks. The page holds this for as long as
/// it lives: without a listener it would forget what there is to take back.
@riverpod
class TitleMarks extends _$TitleMarks {
  /// How often the history is read anew when something else wrote it meanwhile.
  static const int _mostTries = 3;

  /// Ends when everything asked for so far has been written.
  Future<void> _tail = Future<void>.value();

  _Change? _last;

  @override
  EpisodesMarked? build(TitleTarget target, Object routeKey) => null;

  /// Marks [episodes] of this page as watched, or as unwatched. Of several,
  /// those that aren't out yet are left out ([_seenOf]).
  Future<MarkOutcome> mark(
    Iterable<Episode> episodes, {
    required bool watched,
  }) {
    final all = Set<Episode>.identity()..addAll(episodes);
    final wanted = watched ? _seenOf(all) : all;
    final page = _page();
    return _inTurn(() => _mark(page, wanted, watched: watched));
  }

  /// Those of [episodes] that a person can have seen. An episode that isn't out
  /// yet and is marked with the others would be passed by once it is. When none
  /// is out they mean just those.
  static Set<Episode> _seenOf(Set<Episode> episodes) {
    final now = clock.now();
    final out = Set<Episode>.identity()
      ..addAll(episodes.where((it) => hasAired(it, now)));
    return out.isEmpty ? episodes : out;
  }

  /// Marks [episode] as watched and all before it, from the first season on:
  /// those of its kind, Sub or Dub, as the page shows them. Of a Special, the
  /// Specials before it.
  ///
  /// The seasons that aren't here are asked for first, one after the other;
  /// [onAsk] hears the number of each. Nothing else waits for them: what is
  /// marked or taken back meanwhile is done then.
  Future<MarkOutcome> markUpTo(
    Episode episode, {
    void Function(int season)? onAsk,
  }) async {
    final seasons = ref.mounted
        ? ref.read(titleSeasonsProvider(target, routeKey))
        : null;
    if (seasons == null) return const EpisodesMarked(0, watched: true);
    final wanted = _upTo(seasons.numbers, episode);
    for (final number in wanted) {
      if (!seasons.here.containsKey(number)) onAsk?.call(number);
      final its = await ref
          .read(titleSeasonsProvider(target, routeKey).notifier)
          .fetch(number);
      if (its == null || !ref.mounted) return MarkSeasonMissing(number);
    }
    final page = _page();
    final kind = _kindOf(episode);
    final marked = Set<Episode>.identity();
    for (final number in wanted) {
      for (final one in shownOf(page?.here[number] ?? const [], kind)) {
        if (identical(one, episode)) break;
        marked.add(one);
      }
    }
    final now = clock.now();
    marked
      ..removeWhere((one) => !hasAired(one, now))
      ..add(episode);
    return _inTurn(() => _mark(page, marked, watched: true));
  }

  /// Whether [markUpTo] would mark more than [episode] itself: one before it is
  /// out and isn't watched, or is in a season that isn't here, where nobody knows.
  /// Never on a page that shows a title as it was saved: those before it that aren't
  /// saved aren't there to be marked.
  bool hasUnwatchedBefore(Episode episode) {
    final seasons = ref.read(titleSeasonsProvider(target, routeKey));
    if (seasons == null || seasons.title.origin is SavedOrigin) return false;
    final watched = ref.read(titleWatchProvider(target, routeKey));
    final kind = _kindOf(episode);
    final now = clock.now();
    for (final number in _upTo(seasons.numbers, episode)) {
      final its = seasons.here[number];
      if (its == null) return true;
      for (final one in shownOf(its, kind)) {
        if (identical(one, episode)) return false;
        if (hasAired(one, now) && !(watched?.markOf(one)?.watched ?? false)) {
          return true;
        }
      }
    }
    return false;
  }

  /// The seasons of [numbers] from the first to that of [episode], or the
  /// Specials for a Special.
  static List<int> _upTo(List<int> numbers, Episode episode) {
    final last = seasonNumberIn(numbers, episode);
    return [
      for (final number in numbers)
        if (last == 0 ? number == 0 : number > 0 && number <= last) number,
    ];
  }

  /// Sub or Dub, as [episode] is, or as the page shows its season.
  DubStatus? _kindOf(Episode episode) => episode.dubStatus == DubStatus.none
      ? ref.read(titleShelfProvider(target, routeKey))?.shown.kind
      : episode.dubStatus;

  /// Takes the last change back: the marks, the places and the title's row are
  /// what they were, but for what has been written since. With [of] only when
  /// that is still the last.
  Future<MarksUndo> undo({EpisodesMarked? of}) => _inTurn(() async {
    final change = _last;
    if (change == null || of != null && !identical(change.said, of)) {
      return MarksUndo.nothing;
    }
    try {
      await change.takeBack();
    } on Object catch (error) {
      _log('taken back', error);
      return MarksUndo.failed;
    }
    _last = null;
    if (ref.mounted) state = null;
    return MarksUndo.done;
  });

  Future<T> _inTurn<T>(Future<T> Function() work) {
    final done = _tail.then((_) => work());
    _tail = done.then((_) {}, onError: (_) {});
    return done;
  }

  /// What the page has now, read before anything is waited for: it may close
  /// meanwhile. Null when it has no episodes.
  _Page? _page() {
    final seasons = ref.read(titleSeasonsProvider(target, routeKey));
    if (seasons == null || seasons.kind != TitleKind.series) return null;
    return _Page(
      title: seasons.title,
      numbers: seasons.numbers,
      here: seasons.here,
      kind: ref.read(titleKindPickProvider(target, routeKey)),
      passes: passedNow(ref.read, seasons.title.item),
      service: ref.read(titleServiceProvider),
      marks: ref.read(episodeWatchStoreProvider),
      history: ref.read(historyStoreProvider),
    );
  }

  Future<MarkOutcome> _mark(
    _Page? page,
    Set<Episode> marked, {
    required bool watched,
  }) async {
    if (page == null || marked.isEmpty) {
      return EpisodesMarked(0, watched: watched);
    }
    final said = EpisodesMarked(marked.length, watched: watched);
    final change = _Change(page, said);
    try {
      final keys = await markKeysOf(page.url, marked);
      change.marks = await page.marks.change({
        for (final its in keys.values) its.first: watched,
      });
      await (watched ? _goOn(change, page, marked) : _forget(change, marked));
    } on Object catch (error) {
      _log('saved', error);
      // The marks without the history would have Play and Home say two things.
      try {
        await change.takeBack();
        return const MarksNotSaved();
      } on Object catch (error) {
        // They are there, then, and Undo can try again.
        _log('taken back', error);
      }
    }
    _last = change;
    if (ref.mounted) state = said;
    return said;
  }

  /// Takes the title's row on from the episode it names, when that is one of
  /// [marked]. With [from] only when the row is still that one. Of a title that
  /// stands in as it was saved ([SavedOrigin]) it stays: what comes next, or whether
  /// anything does, isn't known there.
  Future<void> _goOn(
    _Change change,
    _Page page,
    Set<Episode> marked, {
    HistoryEntry? from,
  }) async {
    if (page.title.origin is SavedOrigin) return;
    for (var tries = 0; tries < _mostTries; tries++) {
      final last = await page.history.title(page.url);
      if (last == null || from != null && last != from) return;
      if (!marked.contains(page.namedBy(last))) return;
      final points = {
        for (final row in await page.history.episodesOf(page.url))
          row.episodeUrl: row,
      };
      final step = homeAfterMarks(
        seasons: page.seasons,
        last: last,
        points: points,
        markOf: await page.readMarks(),
        kind: page.kind,
        passes: page.passes,
      );
      final HistoryChange? done;
      switch (step) {
        case HomeStays():
          return;
        case HomeNeedsSeason(:final number):
          unawaited(_goOnLater(change, page, marked, last, number));
          return;
        case HomeGoesTo(:final episode):
          done = await page.history.change(
            page.url,
            title: _movedTo(last, episode, points),
            onlyIf: last,
          );
        case HomeEnds():
          done = await page.history.change(
            page.url,
            finishedAtMs: clock.now().millisecondsSinceEpoch,
            onlyIf: last,
          );
      }
      if (done != null) {
        change.steps.add(done);
        return;
      }
    }
  }

  /// [_goOn] once season [number] is here. Nobody waits for it: until then, and
  /// when it doesn't come, the row stays as it is. It belongs to [change], and
  /// goes with it.
  Future<void> _goOnLater(
    _Change change,
    _Page page,
    Set<Episode> marked,
    HistoryEntry last,
    int number,
  ) async {
    // An ask of its own: the page's end with the page.
    final ask = change.ask = SeasonAsk(
      number,
      (scope) => page.service.episodes(page.title, number, scope: scope),
    );
    await ask.landed;
    final episodes = ask.episodes;
    if (episodes == null) return;
    try {
      await _inTurn(() async {
        if (change.isTakenBack) return;
        await _goOn(change, page.having(number, episodes), marked, from: last);
      });
    } on Object catch (error) {
      _log('followed by the history', error);
    }
  }

  /// Forgets where [marked] were left. The row that names one of them keeps it,
  /// at its start and without a length: with the old one a linked tracker's
  /// place in it would come back (`resumePointFor`).
  Future<void> _forget(_Change change, Set<Episode> marked) async {
    final page = change.page;
    final forget = {
      for (final episode in marked)
        if (episode.url.isNotEmpty) episode.url,
    };
    for (var tries = 0; tries < _mostTries; tries++) {
      final last = await page.history.title(page.url);
      final isNamed = last != null && marked.contains(page.namedBy(last));
      final done = await page.history.change(
        page.url,
        title: isNamed ? _atItsStart(last) : null,
        forget: forget,
        onlyIf: isNamed ? last : null,
      );
      if (done != null) {
        change.steps.add(done);
        return;
      }
    }
  }

  /// Says what failed, and nothing of the title.
  static void _log(String what, Object error) => talker.warning(
    'Title page: marks could not be $what (${error.runtimeType})',
  );
}

/// What a change goes by: the page as it was when the person asked for it.
final class _Page {
  const _Page({
    required this.title,
    required this.numbers,
    required this.here,
    required this.kind,
    required this.passes,
    required this.service,
    required this.marks,
    required this.history,
  });

  final LoadedTitle title;
  final List<int> numbers;
  final Map<int, List<Episode>> here;

  /// Sub or Dub, where the person has picked one.
  final DubStatus? kind;

  /// Which episodes the next one goes past, or null for none ([passedNow]).
  final bool Function(Episode episode)? passes;

  final TitleService service;
  final EpisodeWatchStore marks;
  final HistoryStore history;

  String get url => title.item.url;

  Iterable<Episode> get episodes => here.values.expand((season) => season);

  /// The episode that the title's row names: of a title that stands in as it was saved
  /// one of its whole list, or a Sub would count as the Dub that isn't saved.
  Episode? namedBy(HistoryEntry row) => episodeNamedBy(
    row,
    title.origin is SavedOrigin ? savedListOf(title) : episodes,
    kind: kind,
  );

  List<PlanSeason> get seasons => [
    for (final number in numbers) (number: number, episodes: here[number]),
  ];

  /// This page, with [episodes] as its season [number].
  _Page having(int number, List<Episode> episodes) => _Page(
    title: title,
    numbers: numbers,
    here: {...here, number: episodes},
    kind: kind,
    passes: passes,
    service: service,
    marks: marks,
    history: history,
  );

  /// The marks of every episode that is here, as the store has them now.
  Future<EpisodeMark? Function(Episode)> readMarks() async {
    final keys = Map<Episode, List<String>>.identity();
    for (final season in here.values) {
      keys.addAll(await markKeysOf(url, season));
    }
    final marked = await marks.marksOf(keys.values.expand((its) => its));
    return (Episode episode) =>
        keys[episode]?.map((key) => marked[key]).nonNulls.firstOrNull;
  }
}

/// One change, with what it takes to undo it.
final class _Change {
  _Change(this.page, this.said);

  final _Page page;

  /// What it was said to have done.
  final EpisodesMarked said;

  MarksChange? marks;
  final steps = <HistoryChange>[];

  /// The season it waits for, to take the history on.
  SeasonAsk? ask;

  bool isTakenBack = false;

  Future<void> takeBack() async {
    isTakenBack = true;
    ask?.scope.cancel();
    if (marks case final marks?) await page.marks.takeBack(marks);
    for (final step in steps.reversed) {
      await page.history.takeBack(step);
    }
  }
}

/// [last], gone on to [next]: with the place that one was left at, and no link,
/// as when the player goes on (`rollForwardHistory`), but at its old time.
HistoryEntry _movedTo(
  HistoryEntry last,
  Episode next,
  Map<String, EpisodeProgressEntry> points,
) {
  final place = placeIn(next, points: points);
  return HistoryEntry(
    titleUrl: last.titleUrl,
    title: last.title,
    posterUrl: last.posterUrl,
    bannerUrl: last.bannerUrl,
    description: last.description,
    contentType: last.contentType,
    provider: last.provider,
    tmdbId: last.tmdbId,
    imdbId: last.imdbId,
    source: last.source,
    addonUrl: last.addonUrl,
    addonType: last.addonType,
    positionMs: place.positionMs,
    durationMs: place.durationMs,
    lastEpisodeUrl: next.url,
    season: next.season,
    episode: next.episode,
    episodeTitle: next.name,
    episodePosterUrl: next.posterUrl,
    updatedAtMs: last.updatedAtMs,
  );
}

/// [last] at the start of the episode it names, whose length nobody knows.
HistoryEntry _atItsStart(HistoryEntry last) => HistoryEntry(
  titleUrl: last.titleUrl,
  title: last.title,
  posterUrl: last.posterUrl,
  bannerUrl: last.bannerUrl,
  description: last.description,
  contentType: last.contentType,
  provider: last.provider,
  tmdbId: last.tmdbId,
  imdbId: last.imdbId,
  source: last.source,
  addonUrl: last.addonUrl,
  addonType: last.addonType,
  positionMs: 0,
  durationMs: 0,
  lastStreamUrl: last.lastStreamUrl,
  lastEpisodeUrl: last.lastEpisodeUrl,
  season: last.season,
  episode: last.episode,
  episodeTitle: last.episodeTitle,
  episodePosterUrl: last.episodePosterUrl,
  updatedAtMs: last.updatedAtMs,
);
