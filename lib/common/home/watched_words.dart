/// What is said of a title that was watched: on its card in Home's Continue
/// watching and in Library's History, in the card's menu, and to a screen
/// reader.
library;

import 'dart:ui' show TextDirection;

import 'package:intl/intl.dart' show Bidi;
import 'package:sky_core/sky_core.dart' show MultimediaContentType;
import 'package:sky_data/sky_data.dart' show HistoryEntry;
import 'package:skystream/common/l10n/own_direction.dart'
    show keptInOwnDirection;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What joins the parts of a line: a separator, not a word (Ruling 3E-15).
const String _dot = ' · ';

/// What joins a card's title to the line after it in its screen-reader name: a
/// separator, as the kit's own names join their parts (Ruling 3E-50).
const String _comma = ', ';

/// A minute, in milliseconds.
const int _minuteMs = 60000;

/// Whether [row] is a live channel's, as the player writes one.
bool isLiveRow(HistoryEntry row) =>
    row.contentType == MultimediaContentType.livestream.name;

/// Whether [row] is a series' or an anime's, whose episode it may store.
bool isEpisodicRow(HistoryEntry row) =>
    row.contentType == MultimediaContentType.series.name ||
    row.contentType == MultimediaContentType.anime.name;

/// How much of [row] has been watched, for its card's bar: its position over
/// its duration while the duration is above 0, and none at 0 (HOME-21) or on
/// a live row (R3-28).
double? watchedPart(HistoryEntry row) {
  if (isLiveRow(row) || row.durationMs <= 0) return null;
  return row.positionMs / row.durationMs;
}

/// The caption under [row]'s title (R3-29): "Live channel · Lumen" on a live
/// row, with the name of its [provider] when it has one (HOME-14); "S1 E4 · The
/// Lighthouse" when its episode is stored, the episode's title when it has
/// one (HOME-20); else its time left, "23 min left" (HOME-21), or none. An
/// episode without a number, a channel's video say, goes by its title alone.
///
/// With [timeLeft] an episode's time left stands between the two, "S1 E4 · 23
/// min left · The Lighthouse": the end is what a card cuts, and the title tells
/// least (plan 3I, decision 20). Home's card is wide enough for it.
///
/// A title that is [finished] has no time left. [elsewhere] is how much of it
/// another device has seen, where that is newer than [row], and counts for the
/// time left.
String? watchedCaption(
  HistoryEntry row,
  AppLocalizations l10n, {
  String? provider,
  double? elsewhere,
  bool finished = false,
  bool timeLeft = false,
}) {
  if (isLiveRow(row)) return [l10n.homeLiveChannel, ?provider].join(_dot);
  final episode = _episodeOf(row, l10n);
  final left = finished ? null : _timeLeftOf(row, l10n, elsewhere);
  final title = _episodeTitleOf(row);
  if (episode == null && title == null) return left;
  return [?episode, if (timeLeft) ?left, ?title].join(_dot);
}

/// The line under [row]'s title in its card's menu (HOME-20 to HOME-22): "S1 E4
/// · The Lighthouse · 23 min left · Orbit", its episode and the episode's
/// title when stored, its time left unless it is [finished], and the name of
/// its [provider], each part hidden when absent; null when every part is.
/// [elsewhere] is [watchedCaption]'s.
String? watchedAbout(
  HistoryEntry row,
  AppLocalizations l10n, {
  String? provider,
  double? elsewhere,
  bool finished = false,
}) {
  final parts = [
    ?_episodeOf(row, l10n),
    if (_episodeTitleOf(row) case final title?) _asItIsRead(title, l10n),
    if (!finished) ?_timeLeftOf(row, l10n, elsewhere),
    if (provider != null) _asItIsRead(provider, l10n),
  ];
  return parts.isEmpty ? null : parts.join(_dot);
}

/// What a screen reader calls [row]'s card (Ruling 3E-50): a row that isn't
/// live is its title, then its menu's line ([watchedAbout]), "Glass Harbor, S1
/// E4 · The Lighthouse · 23 min left · Orbit", so the time left and the
/// provider's tag, which the art's bar and badges don't say, are heard too.
/// Null for a live row, and for a row with no such line: the kit then names the
/// card by its title and caption. [elsewhere] is [watchedCaption]'s.
String? watchedName(
  HistoryEntry row,
  AppLocalizations l10n, {
  String? provider,
  double? elsewhere,
}) {
  if (isLiveRow(row)) return null;
  final about = watchedAbout(
    row,
    l10n,
    provider: provider,
    elsewhere: elsewhere,
  );
  return about == null ? null : '${row.title}$_comma$about';
}

/// [row]'s episode, "S1 E4", when a series or anime row stores its season
/// and number (HOME-20), or "E4" when it stores the number alone, as a
/// provider that leaves the season out has it written (Ruling 3E-50); else
/// null. Season 0, episode 0 is an entry without a number, and "S0 E0" would
/// tell nothing.
String? _episodeOf(HistoryEntry row, AppLocalizations l10n) {
  final season = row.season, episode = row.episode;
  if (!isEpisodicRow(row) || episode == null) return null;
  if (episode == 0 && (season ?? 0) == 0) return null;
  return season == null
      ? l10n.playerEpisodeNumber(episode)
      : l10n.playerSeasonEpisode(season, episode);
}

/// The title of [row]'s episode, when a series or anime row stores one.
String? _episodeTitleOf(HistoryEntry row) =>
    isEpisodicRow(row) && row.episode != null ? _given(row.episodeTitle) : null;

/// [row]'s time left, "23 min left", in whole minutes, a part minute counted
/// whole; null at a duration of 0, past its end, and on a live row
/// (HOME-21, R3-28). It stands in English where the page's language has none,
/// and is read in its own direction then. [elsewhere] takes the position's place.
String? _timeLeftOf(
  HistoryEntry row,
  AppLocalizations l10n,
  double? elsewhere,
) {
  if (isLiveRow(row) || row.durationMs <= 0) return null;
  final position = elsewhere == null
      ? row.positionMs
      : row.durationMs * elsewhere;
  final left = row.durationMs - position;
  if (left <= 0) return null;
  return _asItIsRead(l10n.homeMinutesLeft((left / _minuteMs).ceil()), l10n);
}

/// [text] in its own direction, in a line of a page in [l10n]'s language.
String _asItIsRead(String text, AppLocalizations l10n) => keptInOwnDirection(
  text,
  page: Bidi.isRtlLanguage(l10n.localeName)
      ? TextDirection.rtl
      : TextDirection.ltr,
);

/// [text], or null for none: a blank one is none.
String? _given(String? text) =>
    text == null || text.trim().isEmpty ? null : text;
