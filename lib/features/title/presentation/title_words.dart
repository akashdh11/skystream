/// What a title page says of its Play and of an episode (plans 4B and 4C;
/// 4C-R5). Made when what it is made of changes, never in a build.
library;

import 'package:flutter/foundation.dart' show Unicode;
import 'package:intl/intl.dart' show Bidi, DateFormat;
import 'package:sky_core/sky_core.dart' show Episode, SeasonName;
import 'package:sky_data/sky_data.dart' show EpisodeKind;
import 'package:skystream/common/extensions/title_facts.dart' show SeasonFacts;
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/l10n/clock_text.dart';
import 'package:skystream/features/title/application/title_seasons.dart'
    show seasonNumberOf;
import 'package:skystream/features/title/domain/air_date.dart';
import 'package:skystream/features/title/domain/episode_names.dart'
    show episodeNameOf;
import 'package:skystream/features/title/domain/episode_scores.dart'
    show hasScore;
import 'package:skystream/features/title/domain/episode_shelf.dart';
import 'package:skystream/features/title/domain/episode_standing.dart';
import 'package:skystream/features/title/domain/next_airing.dart';
import 'package:skystream/features/title/domain/play_plan.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

const String _dot = ' · ';

/// [parts] in one line. Where people read from right to left each part with
/// Latin letters keeps its own direction: a language the app isn't translated
/// into says "30 min left" in English, which would read "min left 30".
String _dotted(List<String> parts, AppLocalizations l10n) =>
    (Bidi.isRtlLanguage(l10n.localeName)
            ? parts.map(
                (part) => Bidi.hasAnyLtr(part)
                    ? '${Unicode.FSI}$part${Unicode.PDI}'
                    : part,
              )
            : parts)
        .join(_dot);

/// What Play says for [plan]: "Play", or "Resume" where the player goes on in
/// it, and which episode, "Resume S1 E4".
///
/// [season] is the number the page shows the episode's season under, 0 for the
/// Specials: "Resume Special 4". It is null in a title of one season, where the
/// episode's number is enough. An episode without a number gives none.
String playTextOf(PlayThis plan, AppLocalizations l10n, {int? season}) {
  final word = plan.resume == null ? l10n.play : l10n.resume;
  final number = plan.episode?.episode ?? 0;
  if (number <= 0) return word;
  return switch (season) {
    null => l10n.playEpisodeOnly(word, number),
    0 => l10n.titlePlaySpecial(word, number),
    _ => l10n.playEpisode(word, season, number),
  };
}

/// [episode]'s number in season [season] ([seasonNumberOf]), "S1 E4", or
/// "Special 4" in the Specials.
String episodeNumberOf(Episode episode, AppLocalizations l10n, int season) =>
    season == 0
    ? l10n.titleSpecialNumber(episode.episode)
    : l10n.playerSeasonEpisode(season, episode.episode);

/// How much is left of what [at] goes on in, "23 min left", a part minute
/// counted whole.
String leftTextOf(ResumeAt at, AppLocalizations l10n) =>
    _minutesLeft(at.left.inMilliseconds, l10n);

/// The same where there is no room for more, beside a bar: "23 min".
String shortLeftTextOf(ResumeAt at, AppLocalizations l10n) =>
    l10n.playerRuntimeMinutes(_minutesIn(at.left.inMilliseconds));

/// How far the person is in what [at] goes on in, for a screen reader: "58%
/// watched, 23 minutes left".
String spokenProgressOf(ResumeAt at, AppLocalizations l10n) => [
  l10n.percentWatched((at.fraction * 100).round()),
  l10n.titleSpokenMinutesLeft(_minutesIn(at.left.inMilliseconds)),
].join(', ');

String _minutesLeft(int ms, AppLocalizations l10n) =>
    l10n.homeMinutesLeft(_minutesIn(ms));

/// The minutes in [ms], a part one counted whole.
int _minutesIn(int ms) => (ms / Duration.millisecondsPerMinute).ceil();

/// How long a film of [minutes] is: "48 min", "2 h 14 min".
String runtimeTextOf(int minutes, AppLocalizations l10n) {
  final hours = minutes ~/ Duration.minutesPerHour;
  final rest = minutes % Duration.minutesPerHour;
  return [
    if (hours > 0) l10n.titleHours(hours),
    if (rest > 0) l10n.playerRuntimeMinutes(rest),
  ].join(' ');
}

/// What [episode] is called on the page: its name with its number ahead of it,
/// "12. The Lighthouse", or "Episode 12" when it has no name but that. One
/// without a number is called by its name alone.
String episodeTitleOf(Episode episode, AppLocalizations l10n) {
  final number = episode.episode;
  final name = episodeNameOf(episode);
  if (number <= 0) return name ?? l10n.titleEpisodeNoName;
  return name == null ? l10n.titleEpisodeNumber(number) : '$number. $name';
}

/// What a download of [episode] of [title] is called in its dialogs: "Glass Harbor
/// · S1 E4 · The Lighthouse". A film goes by its title, and with the name of the
/// copy where it was sent in several.
String downloadNameOf(
  LoadedTitle title,
  Episode? episode,
  AppLocalizations l10n,
) {
  final isSeries = titleKindOf(title) == TitleKind.series;
  final named = isSeries || sourcesOf(title).isNotEmpty ? episode : null;
  final name = named == null ? null : episodeNameOf(named);
  return _dotted([
    title.item.title,
    if (isSeries && episode != null)
      if (episode.hasNumber)
        l10n.playerSeasonEpisode(
          seasonNumberOf(title, episode),
          episode.episode,
        )
      else if (name == null)
        l10n.titleEpisodeNoName,
    ?name,
  ], l10n);
}

/// What is known of [episode], "★ 8.4 · 52 min · Aug 7, 2026": what was sent
/// and no more, or null when nothing was. A day that is still to come isn't
/// here: [statusTextOf] says it. [score] is TMDB's, for one that came without. One of
/// a [kind] has a tag before them, and goes without its day.
String? episodeFactsOf(
  Episode episode,
  AppLocalizations l10n, {
  required DateTime now,
  double? score,
  EpisodeKind? kind,
}) {
  final rating = _scoreOf(episode, score), runtime = episode.runtime;
  final at = airsAt(episode);
  final parts = [
    if (rating != null) l10n.exploreRated(rating.toStringAsFixed(1)),
    if (runtime != null && runtime > 0) l10n.playerRuntimeMinutes(runtime),
    if (kind == null && at != null && !at.isAfter(now)) dayTextOf(at, l10n),
  ];
  return parts.isEmpty ? null : _dotted(parts, l10n);
}

/// "Filler" or "Recap": what the tag before those facts says (batch 2, part D).
String kindTextOf(EpisodeKind kind, AppLocalizations l10n) => switch (kind) {
  EpisodeKind.filler => l10n.titleFiller,
  EpisodeKind.recap => l10n.titleRecap,
};

/// The score to show of [episode]: its own, else [score], TMDB's.
double? _scoreOf(Episode episode, double? score) =>
    hasScore(episode) ? episode.rating : score;

/// What an episode's card says of how it stands with the person, "21 min
/// left", or null when there is nothing to say.
String? statusTextOf(EpisodeStanding standing, AppLocalizations l10n) =>
    switch (standing) {
      EpisodeUntouched() => null,
      EpisodeUpcoming(:final at) => l10n.episodeAirsOn(dayTextOf(at, l10n)),
      EpisodeUnderWay(:final positionMs, :final durationMs) => _minutesLeft(
        durationMs - positionMs,
        l10n,
      ),
      EpisodeWatched() => l10n.watched,
      EpisodeLastWatched() => l10n.lastWatched,
    };

/// All that an episode's card says, as a screen reader is to say it: "Episode
/// 12, The Lighthouse, Watching, 21 minutes left, Rated 8.4, 52 minutes, August
/// 7, 2026". The same words as the card's, with nothing in short, and how it
/// stands before what it is.
String spokenEpisodeOf(
  Episode episode,
  EpisodeStanding standing,
  AppLocalizations l10n, {
  required DateTime now,
  double? score,
  EpisodeKind? kind,
}) {
  final number = episode.episode;
  final own = episodeNameOf(episode);
  final rating = _scoreOf(episode, score), runtime = episode.runtime;
  final at = airsAt(episode);
  return [
    if (number > 0) l10n.titleEpisodeNumber(number),
    if (own != null) own else if (number <= 0) l10n.titleEpisodeNoName,
    ...switch (standing) {
      EpisodeUntouched() => const <String>[],
      EpisodeUpcoming(:final at) => [
        l10n.episodeAirsOn(_spokenDayOf(at, l10n)),
      ],
      EpisodeUnderWay(:final positionMs, :final durationMs) => [
        l10n.watching,
        l10n.titleSpokenMinutesLeft(_minutesIn(durationMs - positionMs)),
      ],
      EpisodeWatched() => [l10n.watched],
      EpisodeLastWatched() => [l10n.lastWatched],
    },
    if (kind != null) kindTextOf(kind, l10n),
    if (rating != null) l10n.titleSpokenRating(rating.toStringAsFixed(1)),
    if (runtime != null && runtime > 0) l10n.titleSpokenMinutes(runtime),
    if (kind == null && at != null && !at.isAfter(now)) _spokenDayOf(at, l10n),
  ].join(', ');
}

/// What the chip of each season of [numbers] says, by its number: "Season 2:
/// Floodline", the name alone where that says as much ("Season 2", "Specials"),
/// or "Season 2" where it has none.
///
/// [sent] are the names a provider sent, which may count its seasons otherwise
/// ([SeasonName.displaySeason]): one that sent a name and no number of its own
/// means the name alone. [facts] are TMDB's, for what a provider left out.
Map<int, String> seasonTextsOf(
  Iterable<int> numbers,
  AppLocalizations l10n, {
  Iterable<SeasonName> sent = const [],
  Iterable<SeasonFacts> facts = const [],
}) {
  final own = {for (final season in sent) season.season: season};
  final known = {for (final season in facts) season.number: season.name};
  return {
    for (final number in numbers)
      number: _seasonTextOf(number, own[number], known[number], l10n),
  };
}

String _seasonTextOf(
  int number,
  SeasonName? own,
  String? known,
  AppLocalizations l10n,
) {
  final sent = own?.name?.trim() ?? '';
  final name = sent.isEmpty ? known?.trim() ?? '' : sent;
  final shown = own?.displaySeason ?? number;
  final plain = shown == 0 ? l10n.seasonSpecials : l10n.seasonWithNumber(shown);
  // What English calls a season that has no name of its own.
  final isPlain = switch (name.toLowerCase()) {
    '' => true,
    'specials' => shown == 0,
    final it => it == 'season $shown',
  };
  if (isPlain) return plain;
  final saysAll =
      shown == 0 ||
      (sent.isNotEmpty && own?.displaySeason == null) ||
      RegExp('(?<![0-9])0*$shown(?![0-9])').hasMatch(name);
  return saysAll ? name : l10n.seasonNumberAndName(shown, name);
}

String _spokenDayOf(DateTime day, AppLocalizations l10n) =>
    DateFormat.yMMMMd(l10n.localeName).format(day);

/// The numbers of [range]'s episodes, "21–40", or "61" of one. In a page that
/// goes from right to left they keep their own direction.
String rangeTextOf(EpisodeRange range, AppLocalizations l10n) {
  final EpisodeRange(:from, :to) = range;
  if (from == to) return '$from';
  return Bidi.isRtlLanguage(l10n.localeName)
      ? '${Unicode.FSI}$from–$to${Unicode.PDI}'
      : '$from–$to';
}

/// The numbers of [range]'s episodes as a screen reader is to say them,
/// "Episodes 21 to 40", or "Episode 61" of one.
String spokenRangeOf(EpisodeRange range, AppLocalizations l10n) =>
    range.from == range.to
    ? l10n.titleEpisodeNumber(range.from)
    : l10n.titleSpokenRange(range.from, range.to);

/// What the button that opens [range] says, "Episodes 21–40" or "Episode 61".
String openRangeTextOf(EpisodeRange range, AppLocalizations l10n) =>
    range.from == range.to
    ? l10n.titleEpisodeNumber(range.from)
    : l10n.titleEpisodesInRange(rangeTextOf(range, l10n));

/// [day] as a date in the page's language, "Aug 7, 2026".
String dayTextOf(DateTime day, AppLocalizations l10n) =>
    DateFormat.yMMMd(l10n.localeName).format(day);

/// Which episode [next] is, "Episode 1 of Season 2", as far as it was sent.
String _nextName(NextEpisode next, AppLocalizations l10n) => switch ((
  next.episode,
  next.season,
)) {
  (null, _) => l10n.titleNextEpisode,
  (final number?, null) => l10n.titleEpisodeNumber(number),
  (final number?, final season?) => l10n.titleEpisodeOfSeason(number, season),
};

/// What the page says of [next] at [now]: "Episode 9 airs in" over "2 days
/// 14 h", with the day and the time it airs beside it, "Fri · 21:00" within
/// the week, else "Jan 16 · 21:00". Once its time has come: "Episode 9" over
/// "Airing now".
///
/// [use24Hours] is the device's own setting, which the language alone doesn't
/// tell.
({String label, String time, String date}) airingTextOf(
  NextEpisode next,
  AppLocalizations l10n, {
  required DateTime now,
  required bool use24Hours,
}) {
  final (:days, :hours, :minutes) = timeLeftUntil(next.at, now);
  final name = _nextName(next, l10n);
  final isOn = days == 0 && hours == 0 && minutes == 0;
  final locale = l10n.localeName;
  final isThisWeek = next.at.difference(now) < const Duration(days: 6);
  final day = isThisWeek ? DateFormat.E(locale) : DateFormat.MMMd(locale);
  return (
    label: isOn ? name : l10n.titleAirsIn(name),
    time: isOn
        ? l10n.titleAiringNow
        : [
            if (days > 0) l10n.titleDays(days),
            if (hours > 0) l10n.titleHours(hours),
            if (minutes > 0) l10n.playerRuntimeMinutes(minutes),
          ].join(' '),
    date: [
      day.format(next.at),
      clockTextOf(next.at, locale, use24Hours: use24Hours),
    ].join(_dot),
  );
}
