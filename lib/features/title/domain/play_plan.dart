/// What a title's Play plays, and from where (plan 4B, 4B-R2 and 4B-R9; R10 of
/// the phase's overview). Pure: it is handed the title's episodes, what the
/// stores say was watched, and the time.
///
/// Whoever asked for one episode, from another device say, gets that one (`asked`),
/// and what follows is for everybody else.
///
/// **The person's last act decides.**
/// 1. The episode the history names, wherever it stands. The player moves the
///    history on to the next one by itself, once it is finished.
/// 2. Once that one is finished, the next that isn't watched, among those the
///    page shows with it: Sub or Dub where a season has both (`dub_kind.dart`).
///    It is finished when it was marked as watched since, or was left at
///    [kCompletedFraction] or more: the player saves it once more after it has
///    moved on.
/// 3. With no history, which is also what the last episode of a running series
///    leaves behind: the first unwatched one after the last watched, in the
///    season of the newest mark, so that a new episode plays next week. Whoever
///    came by a card that stands for an episode goes on with that one, and
///    whoever opened an anime by its own season has that season first.
/// 4. With nothing left after it: the first unwatched, else the first.
///
/// **A series seen a second time** is marked from the first time. Whoever goes
/// through the first season again before the second starts must not be sent to
/// the second after three episodes. So a mark counts only when it is no older
/// than the player's place at the end of the episode before the finished one:
/// with two episodes in a row played again, the marks behind them are from the
/// first time. Marks alone never say so, since a person sets them in any order:
/// the second season, then the first, and all of it has been seen.
///
/// An episode that hasn't aired is passed over, unless the person has begun it:
/// a site can have it early. So is one that is `passes`, a filler that the person
/// skips, as long as another is left.
library;

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart'
    show
        DubStatus,
        Episode,
        kCompletedFraction,
        kMinResumeFraction,
        resumablePosition;
import 'package:sky_data/sky_data.dart'
    show EpisodeMark, EpisodeProgressEntry, HistoryEntry;
import 'package:skystream/features/title/domain/air_date.dart';
import 'package:skystream/features/title/domain/dub_kind.dart';

/// A season as the page knows it: its number, 0 for Specials, and its episodes
/// in their order, or null while they aren't here. A TMDB season comes by
/// itself.
typedef PlanSeason = ({int number, List<Episode>? episodes});

/// Where the player goes on in something that was begun.
@immutable
final class ResumeAt {
  const ResumeAt({required this.positionMs, required this.durationMs});

  final int positionMs;
  final int durationMs;

  /// How far it is, 0 to 1.
  double get fraction => positionMs / durationMs;

  /// How much is left of it.
  Duration get left => Duration(milliseconds: durationMs - positionMs);

  @override
  bool operator ==(Object other) =>
      other is ResumeAt &&
      other.positionMs == positionMs &&
      other.durationMs == durationMs;

  @override
  int get hashCode => Object.hash(positionMs, durationMs);

  @override
  String toString() => 'ResumeAt($positionMs of $durationMs ms)';
}

/// Where the player goes on in what was left at [positionMs] of [durationMs],
/// or null when it starts from the beginning. The rule is the player's own
/// ([resumablePosition]), so "Resume" is said only where the player resumes
/// (4B-R9).
ResumeAt? resumeAt(int positionMs, int durationMs) {
  final resumed = resumablePosition(
    position: Duration(milliseconds: positionMs),
    duration: Duration(milliseconds: durationMs),
  );
  return resumed == null
      ? null
      : ResumeAt(positionMs: positionMs, durationMs: durationMs);
}

/// Where the player left something, and when.
typedef EpisodePoint = ({int positionMs, int durationMs, int atMs});

/// Where [episode] was left: on its own row among [points], else on the
/// title's, [last], when that one was saved on it. That is told by the address,
/// or by season and number where the episode has a number of its own.
EpisodePoint placeIn(
  Episode episode, {
  HistoryEntry? last,
  Map<String, EpisodeProgressEntry> points = const {},
}) {
  if (points[episode.url] case final own?) {
    return (
      positionMs: own.positionMs,
      durationMs: own.durationMs,
      atMs: own.updatedAtMs,
    );
  }
  final isIts =
      last != null &&
      (last.lastEpisodeUrl == episode.url ||
          episode.hasNumber &&
              last.season == episode.season &&
              last.episode == episode.episode);
  return isIts
      ? (
          positionMs: last.positionMs,
          durationMs: last.durationMs,
          atMs: last.updatedAtMs,
        )
      : (positionMs: 0, durationMs: 0, atMs: 0);
}

/// The one of [episodes] that [row] names: by its address, and among several of
/// one address, or when its address has changed, by its season and number. An
/// entry whose number is only its place in the list is known by its address
/// alone. Of a Sub and a Dub under one address it is the one of [kind], which the
/// person has chosen, else the first.
Episode? episodeNamedBy(
  HistoryEntry row,
  Iterable<Episode> episodes, {
  DubStatus? kind,
}) {
  final url = row.lastEpisodeUrl ?? '';
  Episode? exact;
  Episode? byAddress;
  Episode? byNumber;
  for (final episode in episodes) {
    final numbered =
        episode.season == row.season && episode.episode == row.episode;
    if (url.isNotEmpty && episode.url == url) {
      if (numbered) {
        if (kind == null || episode.dubStatus == kind) return episode;
        exact ??= episode;
      }
      byAddress ??= episode;
    } else if (numbered && episode.hasNumber) {
      byNumber = switch (byNumber) {
        final found? when found.name == row.episodeTitle => found,
        null => episode,
        _ => episode.name == row.episodeTitle ? episode : byNumber,
      };
    }
  }
  return exact ?? byAddress ?? byNumber;
}

/// What Play does.
@immutable
sealed class PlayPlan {
  const PlayPlan();
}

/// The title has nothing to play.
final class PlayNothing extends PlayPlan {
  const PlayNothing();

  @override
  bool operator ==(Object other) => other is PlayNothing;

  @override
  int get hashCode => (PlayNothing).hashCode;

  @override
  String toString() => 'PlayNothing()';
}

/// The plan goes on in season [number], whose episodes aren't here. It is asked
/// again once they are.
final class PlayNeedsSeason extends PlayPlan {
  const PlayNeedsSeason(this.number, {this.opensAt, this.mayGoOn = false});

  final int number;

  /// Where the page opens, when that is in a season that is here:
  /// [PlayThis.opensAt].
  final Episode? opensAt;

  /// Whether Play may go on past season [number] once it is here, since what it
  /// is asked for lies behind the person: the last one watched, whose next may
  /// be in another season. Until then nobody knows where the page opens.
  /// Otherwise it opens at [number], whatever that has.
  final bool mayGoOn;

  @override
  bool operator ==(Object other) =>
      other is PlayNeedsSeason &&
      other.number == number &&
      other.opensAt == opensAt &&
      other.mayGoOn == mayGoOn;

  @override
  int get hashCode => Object.hash(PlayNeedsSeason, number, opensAt, mayGoOn);

  @override
  String toString() {
    final opens = opensAt;
    return 'PlayNeedsSeason($number'
        '${opens == null ? '' : ', opens at S${opens.season} E${opens.episode}'}'
        '${mayGoOn ? ', may go on' : ''})';
  }
}

/// Play plays [episode], or the title itself when that is null, as for a film
/// and a live channel.
final class PlayThis extends PlayPlan {
  const PlayThis(this.episode, {this.resume, this.opensAt});

  final Episode? episode;

  /// Where the player goes on in it: null when it starts from the beginning.
  final ResumeAt? resume;

  /// Where the page opens instead of at [episode]: at the title's last one, when
  /// nothing was left after the last watched one. A new episode will show there.
  final Episode? opensAt;

  @override
  bool operator ==(Object other) =>
      other is PlayThis &&
      other.episode == episode &&
      other.resume == resume &&
      other.opensAt == opensAt;

  @override
  int get hashCode => Object.hash(PlayThis, episode, resume, opensAt);

  /// Names an episode by its season and number, never by its address.
  @override
  String toString() {
    String nameOf(Episode? of) =>
        of == null ? 'the title' : 'S${of.season} E${of.episode}';
    return 'PlayThis(${nameOf(episode)}, resume: $resume'
        '${opensAt == null ? '' : ', opens at ${nameOf(opensAt)}'})';
  }
}

/// The plan of a film, whose place is on the title's own row, [last], also when
/// that is finished: of its [copies] the one that was watched, which the row knows
/// by its name. With none of that name, or two, it is the title's first.
PlayPlan filmPlan(HistoryEntry? last, {Iterable<Episode> copies = const []}) =>
    PlayThis(
      last == null
          ? null
          : copies.where((copy) => copy.name == last.episodeTitle).singleOrNull,
      resume: last == null ? null : resumeAt(last.positionMs, last.durationMs),
    );

/// The plan of a title with episodes, by the rules at the top of this file.
///
/// - [seasons] in their order. Specials (0) are never picked unless the history
///   names one, or there is nothing else.
/// - [last] is the title's row in the history, or [finished] when the series is:
///   that says only where its last episode goes on. [points] are the place in each
///   episode by its address, [markOf] an episode's mark. It is asked of episodes
///   that aren't here too, by their season and number.
/// - [watchedIn] says when an episode of a season that isn't here was last
///   marked as watched, or null for none.
/// - [kind] is the one, Sub or Dub, the person has chosen on the page. An
///   episode the history names comes first, when it says which it is.
/// - [card] is the episode that the card stood for which opened the page, and
///   [from] the season that the anime it opened stands for. Both count only
///   without a history.
/// - [asked] is the episode somebody has asked for, which comes before all of that.
///   It counts for nothing where the title has no such episode.
/// - [passes] says which episodes Play goes past: neither [asked] nor [card] nor
///   one that was begun, and none when nothing else is left.
PlayPlan seriesPlan({
  required List<PlanSeason> seasons,
  required DateTime now,
  HistoryEntry? last,
  HistoryEntry? finished,
  Map<String, EpisodeProgressEntry> points = const {},
  EpisodeMark? Function(Episode episode)? markOf,
  int? Function(int season)? watchedIn,
  DubStatus? kind,
  ({int season, int episode})? card,
  int? from,
  ({int season, int episode})? asked,
  bool Function(Episode episode)? passes,
}) => _Series(
  seasons,
  now,
  last,
  finished,
  points,
  markOf ?? (_) => null,
  watchedIn ?? (_) => null,
  passes ?? (_) => false,
).plan(kind, card, from, asked);

/// Where a title's row in the history goes on to ([homeAfterMarks]).
@immutable
sealed class HomeStep {
  const HomeStep();
}

/// It stays as it is.
final class HomeStays extends HomeStep {
  const HomeStays();

  @override
  String toString() => 'HomeStays()';
}

/// To something in season [number] or after it, whose episodes aren't here. It
/// is asked again once they are.
final class HomeNeedsSeason extends HomeStep {
  const HomeNeedsSeason(this.number);

  final int number;

  @override
  bool operator ==(Object other) =>
      other is HomeNeedsSeason && other.number == number;

  @override
  int get hashCode => Object.hash(HomeNeedsSeason, number);

  @override
  String toString() => 'HomeNeedsSeason($number)';
}

/// To [episode].
final class HomeGoesTo extends HomeStep {
  const HomeGoesTo(this.episode);

  final Episode episode;

  @override
  bool operator ==(Object other) =>
      other is HomeGoesTo && other.episode == episode;

  @override
  int get hashCode => Object.hash(HomeGoesTo, episode);

  /// Names the episode by its season and number, never by its address.
  @override
  String toString() => 'HomeGoesTo(S${episode.season} E${episode.episode})';
}

/// Nothing is left after it: the title is finished. Play starts it again then,
/// and Home must not.
final class HomeEnds extends HomeStep {
  const HomeEnds();

  @override
  String toString() => 'HomeEnds()';
}

/// Where the title's row in the history, [last], goes on to when a person has
/// marked episodes as watched by hand (plan 4E, 4E-R2). Home offers what that
/// row names, and must not offer what was just marked as seen.
///
/// When the episode it names is watched, it goes to the next one on the same
/// line that is left, as Play does, but aired or not, as when the player ends an
/// episode. [markOf] gives the marks as they are by now; the rest is
/// [seriesPlan]'s.
HomeStep homeAfterMarks({
  required List<PlanSeason> seasons,
  required HistoryEntry last,
  required EpisodeMark? Function(Episode episode) markOf,
  Map<String, EpisodeProgressEntry> points = const {},
  DubStatus? kind,
  bool Function(Episode episode)? passes,
}) => _Series(
  seasons,
  // Nobody asks what has aired.
  DateTime.utc(0),
  last,
  null,
  points,
  markOf,
  (_) => null,
  passes ?? (_) => false,
).homeStep(kind);

/// One question to [seriesPlan], and what it is asked of.
final class _Series {
  _Series(
    this.seasons,
    this.now,
    this.last,
    this.finished,
    this.points,
    this.markOf,
    this.watchedIn,
    this.passes,
  ) : regular = seasons.any((season) => season.number != 0)
          ? [
              for (final season in seasons)
                if (season.number != 0) season,
            ]
          : seasons;

  final List<PlanSeason> seasons;

  /// [seasons] without the Specials, unless they are all there is.
  final List<PlanSeason> regular;

  final DateTime now;
  final HistoryEntry? last;
  final HistoryEntry? finished;
  final Map<String, EpisodeProgressEntry> points;
  final EpisodeMark? Function(Episode episode) markOf;
  final int? Function(int season) watchedIn;
  final bool Function(Episode episode) passes;

  PlayPlan plan(
    DubStatus? chosen,
    ({int season, int episode})? card,
    int? from,
    ({int season, int episode})? asked,
  ) {
    if (asked != null) {
      if (_onlyThis(asked, chosen) case final plan?) return plan;
    }
    final all = seasons.expand((season) => season.episodes ?? <Episode>[]);
    final row = last;
    if (row != null) {
      if (_isToAskFor(row.season)) {
        return PlayNeedsSeason(
          row.season!,
          mayGoOn: _isFinished(_namedIn(row), row),
        );
      }
      if (episodeNamedBy(row, all, kind: chosen) case final named?) {
        final line = _lineOf(named, _saidBy(named) ?? chosen);
        if (!_isFinished(named, row)) {
          if (_isBegun(named)) return _play(named);
          // The player may have moved on to it before anybody knew what it is.
          if (_hasAired(named)) {
            return passes(named)
                ? _nextAfter(named, line, orPassed: false) ?? _play(named)
                : _play(named);
          }
        }
        return _nextAfter(named, line) ??
            _fromTheStart(line, _playedOutAt(named) == 0 ? null : named);
      }
    }
    if (row == null && card != null) {
      if (_onTheCard(card, all, chosen) case final plan?) return plan;
    }
    if (row == null && from != null) {
      if (_fromSeason(from, chosen) case final plan?) return plan;
    }
    return _byMarks(chosen);
  }

  /// The plan where the history says nothing: rules 3 and 4.
  PlayPlan _byMarks(DubStatus? chosen) {
    if (_lastWatchedIn(chosen) case (:final number, episodes: null)) {
      // With no season after it the page opens there, also when nothing is left
      // in it (`_fromTheStart`).
      return PlayNeedsSeason(number, mayGoOn: number != regular.last.number);
    }
    if (_lastWatched(chosen) case final watched?) {
      final line = _lineOf(watched, chosen ?? _saidBy(watched));
      return _nextAfter(watched, line) ?? _fromTheStart(line, null);
    }
    if (regular.isEmpty) return const PlayNothing();
    if (regular.first.episodes == null) {
      return PlayNeedsSeason(regular.first.number);
    }
    final all = _allOn((kind: chosen, copy: 0));
    if (all.isEmpty) return const PlayNothing();
    return _play(_firstOf(all.where(_hasAired)) ?? all.first);
  }

  // -- What the history names -------------------------------------------------

  /// Whether the title has season [number], and its episodes aren't here.
  bool _isToAskFor(int? number) => seasons.any(
    (season) => season.number == number && season.episodes == null,
  );

  /// The episode [row] names, as far as the row itself says.
  static Episode _namedIn(HistoryEntry row) => Episode(
    name: row.episodeTitle ?? '',
    url: row.lastEpisodeUrl ?? '',
    season: row.season ?? 0,
    episode: row.episode ?? 0,
  );

  /// Whether [named] is behind the person: by its mark when that is newer than
  /// [row], else by how far it was played. One the player moved on to has no such
  /// place from an earlier time (`rollForwardHistory`), and one that comes from
  /// another device names no link.
  bool _isFinished(Episode named, HistoryEntry row) => switch (markOf(named)) {
    final mark? when mark.atMs >= row.updatedAtMs => mark.watched,
    _ => _fractionOf(named) >= kCompletedFraction,
  };

  // -- What the page was opened by --------------------------------------------

  /// The episode that was [asked] for, watched or not, aired or not: of a Sub and a
  /// Dub the one that is shown. Null when the title has no such episode.
  PlayPlan? _onlyThis(({int season, int episode}) asked, DubStatus? chosen) {
    // As the page counts one that its provider gave no season.
    final number = asked.season > 0
        ? asked.season
        : seasons.any((season) => season.number == 0)
        ? 0
        : 1;
    if (_isToAskFor(number)) return PlayNeedsSeason(number);
    final episodes = seasons
        .firstWhereOrNull((season) => season.number == number)
        ?.episodes;
    if (episodes == null) return null;
    bool isIt(Episode episode) =>
        episode.hasNumber && episode.episode == asked.episode;
    final named =
        shownOf(episodes, chosen).firstWhereOrNull(isIt) ??
        episodes.firstWhereOrNull(isIt);
    return named == null ? null : _play(named);
  }

  /// The episode on the [card], or once it was watched what comes after it. Null
  /// when the title has no such episode.
  PlayPlan? _onTheCard(
    ({int season, int episode}) card,
    Iterable<Episode> all,
    DubStatus? chosen,
  ) {
    if (_isToAskFor(card.season)) {
      final named = Episode(
        name: '',
        url: '',
        season: card.season,
        episode: card.episode,
      );
      return PlayNeedsSeason(card.season, mayGoOn: _isWatched(named));
    }
    final named = all.firstWhereOrNull(
      (episode) =>
          episode.hasNumber &&
          episode.season == card.season &&
          episode.episode == card.episode,
    );
    if (named == null) return null;
    if (!_isWatched(named)) return _play(named);
    final line = _lineOf(named, chosen);
    return _nextAfter(named, line) ?? _fromTheStart(line, null);
  }

  /// The first left to watch from season [number] on; null when nothing is, or
  /// there is no such season. Where that hasn't aired, Play goes on as it would
  /// have anyway, and the page opens there all the same.
  PlayPlan? _fromSeason(int number, DubStatus? chosen) {
    for (final season in _along((kind: chosen, copy: 0), regular)) {
      if (season.number < number) continue;
      final episodes = season.episodes;
      if (episodes == null) {
        return PlayNeedsSeason(
          season.number,
          mayGoOn: watchedIn(season.number) != null,
        );
      }
      final left = episodes.whereNot(_isWatched);
      if (_firstOf(left.where(_hasAired)) case final first?) {
        return _play(first);
      }
      if (left.firstOrNull case final toCome?) {
        return switch (_byMarks(chosen)) {
          PlayThis(:final episode, :final resume) => PlayThis(
            episode,
            resume: resume,
            opensAt: toCome,
          ),
          PlayNeedsSeason(:final number) => PlayNeedsSeason(
            number,
            opensAt: toCome,
          ),
          final plan => plan,
        };
      }
    }
    return null;
  }

  // -- What comes after -------------------------------------------------------

  /// The first of [episodes] that isn't passed, else the first; null of none.
  Episode? _firstOf(Iterable<Episode> episodes) =>
      episodes.whereNot(passes).firstOrNull ?? episodes.firstOrNull;

  /// The first after [from] on its [line] that has aired and is left to watch,
  /// this time through; null when there is none. With only passed ones left it is
  /// the first of those, unless not even one of them is wanted ([orPassed]).
  PlayPlan? _nextAfter(Episode from, _Line line, {bool orPassed = true}) =>
      switch (_leftAfter(
        from,
        line,
        onlyIf: (episode) => _hasAired(episode) && !passes(episode),
      ) ??
      (orPassed ? _leftAfter(from, line, onlyIf: _hasAired) : null)) {
        null => null,
        (:final episode?, season: _) => _play(episode),
        (episode: null, :final season) => PlayNeedsSeason(
          season,
          mayGoOn: true,
        ),
      };

  /// What the history's row goes on to: see [homeAfterMarks].
  HomeStep homeStep(DubStatus? chosen) {
    final all = seasons.expand((season) => season.episodes ?? <Episode>[]);
    final named = episodeNamedBy(last!, all, kind: chosen);
    if (named == null || !_isWatched(named)) return const HomeStays();
    final line = _lineOf(named, _saidBy(named) ?? chosen);
    ({Episode? episode, int season})? leftAfter(Episode? from) =>
        _leftAfter(from, line, onlyIf: (episode) => !passes(episode)) ??
        _leftAfter(from, line, onlyIf: (_) => true);
    final isSpecial = !regular.any((season) => _holds(season, named));
    return switch (leftAfter(named) ??
        // After the Specials comes what is left of the series, as for Play.
        (isSpecial ? leftAfter(null) : null)) {
      (:final episode?, season: _) => HomeGoesTo(episode),
      (episode: null, :final season) => HomeNeedsSeason(season),
      null => const HomeEnds(),
    };
  }

  /// The first after [from] on its [line] that is left to watch, this time
  /// through, of those [onlyIf] lets pass; of the whole series when that is
  /// null. No episode when a season comes first that isn't here; null when
  /// nothing is left.
  ({Episode? episode, int season})? _leftAfter(
    Episode? from,
    _Line line, {
    required bool Function(Episode episode) onlyIf,
  }) {
    Episode? before;
    var passed = from == null;
    var since = 0;
    for (final season in _along(
      line,
      from == null ? regular : _seasonsAround(from),
    )) {
      final episodes = season.episodes;
      if (episodes == null) {
        if (passed) return (episode: null, season: season.number);
        before = null;
        continue;
      }
      for (final episode in episodes) {
        if (passed) {
          final watchedAt = _watchedAt(episode);
          final isLeft = watchedAt == null || watchedAt < since;
          if (isLeft && onlyIf(episode)) {
            return (episode: episode, season: season.number);
          }
        } else if (identical(episode, from)) {
          passed = true;
          since = _playedOutAt(before ?? episode);
        } else {
          before = episode;
        }
      }
    }
    return null;
  }

  /// The first unwatched on [line]; with all of it watched the one after
  /// [seenAgain], the one the player has just played once more, else the first.
  /// Of the seasons that aren't here the first alone is asked for, and only when
  /// nothing is left in those that are: nobody should wait for five answers to
  /// be offered the first episode.
  PlayPlan _fromTheStart(_Line line, Episode? seenAgain) {
    final all = _allOn(line);
    if (all.isEmpty) return const PlayNothing();
    final aired = all.where(_hasAired).toList();
    if (_firstOf(aired.whereNot(_isWatched)) case final left?) {
      return _play(left, opensAt: all.last);
    }
    final again = seenAgain == null
        ? -1
        : aired.indexWhere((episode) => identical(episode, seenAgain));
    if (again >= 0) {
      if (_firstOf(aired.skip(again + 1)) case final next?) return _play(next);
    }
    if (regular.firstOrNull case (:final number, episodes: null)) {
      return PlayNeedsSeason(number, opensAt: all.last);
    }
    return _play(_firstOf(aired) ?? all.first, opensAt: all.last);
  }

  /// The season something was watched in last, here or not; null when nothing
  /// was. Of two marked at one time it is the later one: whoever marks a whole
  /// series has seen it to its end.
  PlanSeason? _lastWatchedIn(DubStatus? chosen) {
    PlanSeason? found;
    var newest = 0;
    for (final season in regular) {
      final at = season.episodes == null
          ? watchedIn(season.number)
          : _shown(season, chosen).map(_watchedAt).nonNulls.maxOrNull;
      if (at == null || at < newest) continue;
      found = season;
      newest = at;
    }
    return found;
  }

  /// The last watched one of that season in the order of its list.
  Episode? _lastWatched(DubStatus? chosen) {
    final season = _lastWatchedIn(chosen);
    return season == null
        ? null
        : _shown(season, chosen).lastWhereOrNull(_isWatched);
  }

  /// The episodes of [season], those of the [chosen] kind when there is one.
  static Iterable<Episode> _shown(PlanSeason season, DubStatus? chosen) {
    final episodes = season.episodes ?? const <Episode>[];
    return chosen == null ? episodes : shownOf(episodes, chosen);
  }

  // -- The line a person watches along ----------------------------------------

  static DubStatus? _saidBy(Episode episode) =>
      episode.dubStatus == DubStatus.none ? null : episode.dubStatus;

  /// The entries [from] is one of: those shown for [kind], and its place among
  /// the ones that share its number, as "Episode 5 Hindi" and "Episode 5
  /// English" do. After the Hindi one comes "Episode 6 Hindi", not the English
  /// one.
  _Line _lineOf(Episode from, DubStatus? kind) {
    for (final season in seasons) {
      final shown = shownOf(season.episodes ?? const [], kind);
      var copy = 0;
      for (final episode in shown) {
        if (identical(episode, from)) return (kind: kind, copy: copy);
        if (_shareNumber(episode, from)) copy++;
      }
    }
    return (kind: kind, copy: 0);
  }

  List<Episode> _allOn(_Line line) => [
    for (final season in _along(line, regular)) ...?season.episodes,
  ];

  /// [seasons], each with the entries of it that are on [line].
  ///
  /// Dubs come out after the subs. Where a season has more subs than dubs, a
  /// later one that has subs alone isn't what follows its last dub: the dubs
  /// between are still to come. Where it has both to its end, it is.
  Iterable<PlanSeason> _along(_Line line, Iterable<PlanSeason> seasons) sync* {
    var isBehind = false;
    for (final season in seasons) {
      final episodes = season.episodes;
      if (episodes == null || episodes.isEmpty) {
        yield season;
        continue;
      }
      final hasBoth = kindIn(episodes, line.kind) != null;
      if (isBehind && !hasBoth && episodes.every(_isOtherThan(line.kind))) {
        continue;
      }
      final own = _oneOfEach(line, episodes).toList();
      isBehind |= hasBoth && own.last.episode < episodes.last.episode;
      yield (number: season.number, episodes: own);
    }
  }

  static bool Function(Episode) _isOtherThan(DubStatus? kind) =>
      (episode) => kind != null && (_saidBy(episode) ?? kind) != kind;

  /// One entry of [episodes] for each number, of those shown for [line]'s kind:
  /// its own, or the last there is when a number has fewer.
  Iterable<Episode> _oneOfEach(_Line line, List<Episode> episodes) sync* {
    Episode? held;
    var copy = 0;
    for (final episode in shownOf(episodes, line.kind)) {
      if (held == null || !_shareNumber(held, episode)) {
        if (held != null) yield held;
        held = episode;
        copy = 0;
      } else if (++copy <= line.copy) {
        held = episode;
      }
    }
    if (held != null) yield held;
  }

  static bool _shareNumber(Episode a, Episode b) =>
      a.episode > 0 && a.episode == b.episode && a.season == b.season;

  /// The seasons [from] is one of: the regular ones, or the Specials alone, as
  /// no season comes after those.
  Iterable<PlanSeason> _seasonsAround(Episode from) =>
      regular.any((season) => _holds(season, from))
      ? regular
      : seasons.where((season) => _holds(season, from));

  static bool _holds(PlanSeason season, Episode one) =>
      season.episodes?.any((episode) => identical(episode, one)) ?? false;

  // -- One episode ------------------------------------------------------------

  PlayThis _play(Episode episode, {Episode? opensAt}) {
    final (:positionMs, :durationMs, atMs: _) = placeIn(
      episode,
      last: last ?? finished,
      points: points,
    );
    return PlayThis(
      episode,
      resume: resumeAt(positionMs, durationMs),
      opensAt: identical(opensAt, episode) ? null : opensAt,
    );
  }

  EpisodePoint _placeIn(Episode episode) =>
      placeIn(episode, last: last, points: points);

  double _fractionOf(Episode episode) {
    final (:positionMs, :durationMs, atMs: _) = _placeIn(episode);
    return durationMs <= 0 ? 0 : positionMs / durationMs;
  }

  bool _isBegun(Episode episode) => _fractionOf(episode) >= kMinResumeFraction;

  bool _isWatched(Episode episode) => _watchedAt(episode) != null;

  /// When [episode] was watched, by its mark, else by how far it was played;
  /// null when it wasn't.
  int? _watchedAt(Episode episode) {
    if (markOf(episode) case final mark?) {
      return mark.watched ? mark.atMs : null;
    }
    if (_fractionOf(episode) < kCompletedFraction) return null;
    return points[episode.url]?.updatedAtMs ?? last?.updatedAtMs;
  }

  /// When the player last came to the end of [episode], by the place it left
  /// there, or 0. What a person has marked says nothing here.
  int _playedOutAt(Episode episode) => _fractionOf(episode) < kCompletedFraction
      ? 0
      : points[episode.url]?.updatedAtMs ?? last?.updatedAtMs ?? 0;

  bool _hasAired(Episode episode) => hasAired(episode, now);
}

/// See [_Series._lineOf].
typedef _Line = ({DubStatus? kind, int copy});
