import 'package:clock/clock.dart' show clock;
import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:sky_data/sky_data.dart' show EpisodeKind;
import 'package:skystream/common/playback/filler_marks.dart' show FillerMarks;
import 'package:skystream/features/title/application/title_selection.dart'
    show TitleSelection;
import 'package:skystream/features/title/application/title_shelf.dart'
    show TitleShelfState;
import 'package:skystream/features/title/application/title_watch.dart'
    show TitleWatchState;
import 'package:skystream/features/title/domain/episode_names.dart'
    show EpisodeNames;
import 'package:skystream/features/title/domain/episode_scores.dart'
    show EpisodeScores;
import 'package:skystream/features/title/domain/episode_standing.dart';
import 'package:skystream/features/title/domain/play_plan.dart';
import 'package:skystream/features/title/presentation/title_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The line under an episode's title: "Filler" or "Recap" as a tag ([kindTextOf]), and
/// its facts, "★ 8.4 · 52 min · Aug 7, 2026" ([episodeFactsOf]). Null for either that
/// there is none of.
typedef EpisodeFacts = ({String? tag, String? facts});

/// All that a title page shows of one episode, in the page's language (plan 4C,
/// 4C-R5): made when something of it changes, never as its card is built.
@immutable
final class EpisodeLook {
  const EpisodeLook({
    required this.episode,
    required this.shown,
    required this.title,
    required this.spoken,
    required this.standing,
    this.tag,
    this.facts,
    this.atFirst,
    this.titleAtFirst,
    this.status,
    this.text,
    this.isPlays = false,
    this.isWaiting = false,
    this.isTicked,
  });

  /// The episode itself, as the title sent it: what a press plays.
  final Episode episode;

  /// The same with what was found for it where it came without a name or a picture
  /// (`EpisodeNames`): whose words and picture are shown.
  final Episode shown;

  /// "12. The Lighthouse" ([episodeTitleOf]).
  final String title;

  /// What a screen reader says of it, all in one ([spokenEpisodeOf]).
  final String spoken;

  /// How it stands with the person.
  final EpisodeStanding standing;

  /// The line under its title: see [EpisodeFacts].
  final String? tag;
  final String? facts;

  /// What its card had in that line at first, where TMDB's score or the tag has come
  /// to it since; else null. The card makes room for what came late only within what
  /// it is.
  final EpisodeFacts? atFirst;

  /// The same of [title], where a name has come since; else null.
  final String? titleAtFirst;

  /// [standing] in words, "21 min left" ([statusTextOf]), or null.
  /// While the person waits for something it is that: "Loading Season 2…".
  final String? status;

  /// What happens in it, or null when its provider didn't say.
  final String? text;

  /// Whether it is the one the page's Play plays.
  final bool isPlays;

  /// Whether [status] says what the person waits for.
  final bool isWaiting;

  /// Whether it is ticked, while the person selects episodes, else null.
  final bool? isTicked;

  /// Whether it is out.
  bool get isOut => standing is! EpisodeUpcoming;

  /// Its [episode] has to be the very same one: two that are equal by their
  /// address and number can have different pictures.
  @override
  bool operator ==(Object other) =>
      other is EpisodeLook &&
      identical(other.episode, episode) &&
      identical(other.shown, shown) &&
      other.title == title &&
      other.spoken == spoken &&
      other.standing == standing &&
      other.tag == tag &&
      other.facts == facts &&
      other.atFirst == atFirst &&
      other.titleAtFirst == titleAtFirst &&
      other.status == status &&
      other.text == text &&
      other.isPlays == isPlays &&
      other.isWaiting == isWaiting &&
      other.isTicked == isTicked;

  @override
  int get hashCode => Object.hash(
    identityHashCode(episode),
    identityHashCode(shown),
    title,
    spoken,
    standing,
    tag,
    facts,
    atFirst,
    titleAtFirst,
    status,
    text,
    isPlays,
    isWaiting,
    isTicked,
  );
}

/// What a person waits for who asked something of [episode], in words.
typedef EpisodeWait = ({Episode episode, String words});

/// How the episodes that [shelf] shows look at [now], by what was [watched], by
/// what Play plays, by what the person [waits] for, and by what they have
/// [ticked], while they select. [scores] are TMDB's, for those that came without,
/// [fillers] says which are no part of the story, and [names] has names and pictures
/// for those that were sent without.
///
/// Those that look as they did in [before], the last ones, are the very same
/// values, so that a card is built again only when it shows something else; and
/// with nothing changed at all, so is the list.
List<EpisodeLook> episodeLooksOf(
  TitleShelfState shelf, {
  required TitleWatchState? watched,
  required PlayPlan? plan,
  required AppLocalizations l10n,
  required DateTime now,
  EpisodeWait? waits,
  TitleSelection? ticked,
  EpisodeScores scores = const {},
  FillerMarks fillers = FillerMarks.none,
  EpisodeNames names = EpisodeNames.none,
  List<EpisodeLook> before = const [],
}) {
  final played = plan is PlayThis ? plan.episode : null;
  final known = Map<Episode, EpisodeLook>.identity();
  for (final look in before) {
    known[look.episode] = look;
  }
  final looks = [
    for (final episode in shelf.episodes)
      switch (_lookOf(
        episode,
        shown: names.of(episode),
        watched: watched,
        isPlays: identical(episode, played),
        waitsFor: identical(episode, waits?.episode) ? waits?.words : null,
        isTicked: ticked?.has(episode),
        score: scores[episode.episode],
        kind: fillers.of(episode),
        l10n: l10n,
        now: now,
        before: known[episode],
      )) {
        final look when look == known[episode] => known[episode]!,
        final look => look,
      },
  ];
  final isSame =
      looks.length == before.length &&
      looks.indexed.every((entry) => identical(before[entry.$1], entry.$2));
  return isSame ? before : List.unmodifiable(looks);
}

/// The looks of the episodes that one place shows, kept from build to build
/// ([episodeLooksOf]): they are made again when the shelf, what was watched, what
/// Play plays, what is waited for or ticked, the scores, the marks, the names or the
/// language has changed.
final class KeptEpisodeLooks {
  List<EpisodeLook> _looks = const [];
  Object? _madeOf;

  List<EpisodeLook> of(
    TitleShelfState shelf, {
    required TitleWatchState? watched,
    required PlayPlan? plan,
    required AppLocalizations l10n,
    required EpisodeScores scores,
    required FillerMarks fillers,
    required EpisodeNames names,
    EpisodeWait? waits,
    TitleSelection? ticked,
  }) {
    final of = (
      shelf,
      watched,
      plan,
      l10n,
      scores,
      fillers,
      names,
      waits,
      ticked,
    );
    if (_madeOf == of) return _looks;
    _madeOf = of;
    return _looks = episodeLooksOf(
      shelf,
      watched: watched,
      plan: plan,
      l10n: l10n,
      now: clock.now(),
      waits: waits,
      ticked: ticked,
      scores: scores,
      fillers: fillers,
      names: names,
      before: _looks,
    );
  }
}

EpisodeLook _lookOf(
  Episode episode, {
  required Episode shown,
  required TitleWatchState? watched,
  required bool isPlays,
  required String? waitsFor,
  required bool? isTicked,
  required double? score,
  required EpisodeKind? kind,
  required AppLocalizations l10n,
  required DateTime now,
  required EpisodeLook? before,
}) {
  final standing = standingOf(
    episode,
    now: now,
    mark: watched?.markOf(episode),
    point: watched?.placeOf(episode),
    isLast: watched?.wasLastAt(episode) ?? false,
  );
  final text = episode.description?.trim() ?? '';
  final spoken = spokenEpisodeOf(
    shown,
    standing,
    l10n,
    now: now,
    score: score,
    kind: kind,
  );
  EpisodeFacts factsWith({double? score, EpisodeKind? kind}) => (
    tag: kind == null ? null : kindTextOf(kind, l10n),
    facts: episodeFactsOf(episode, l10n, now: now, score: score, kind: kind),
  );
  final (:tag, :facts) = factsWith(score: score, kind: kind);
  // Whether the card is there already, and hadn't the score or the tag then. Anything
  // else that it says otherwise now is another reason to be another card.
  final first = before == null
      ? null
      : before.atFirst ?? (tag: before.tag, facts: before.facts);
  final isLate =
      first != null &&
      first != (tag: tag, facts: facts) &&
      (first == factsWith() ||
          first == factsWith(score: score) ||
          first == factsWith(kind: kind));
  final title = episodeTitleOf(shown, l10n);
  // What it was called before the name came.
  final titleBefore = before == null || identical(shown, episode)
      ? null
      : before.titleAtFirst ?? before.title;
  return EpisodeLook(
    episode: episode,
    shown: shown,
    title: title,
    spoken: waitsFor == null ? spoken : '$waitsFor, $spoken',
    standing: standing,
    tag: tag,
    facts: facts,
    atFirst: isLate ? first : null,
    titleAtFirst: titleBefore == title ? null : titleBefore,
    status: waitsFor ?? statusTextOf(standing, l10n),
    text: text.isEmpty ? null : text,
    isPlays: isPlays,
    isWaiting: waitsFor != null,
    isTicked: isTicked,
  );
}
