import 'package:clock/clock.dart' show clock;
import 'package:flutter/foundation.dart' show immutable;
import 'package:intl/intl.dart' show DateFormat;
import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:sky_core/sky_core.dart';

import '../../../../common/extensions/air_time.dart' show airTimeHere;
import '../../../../l10n/generated/app_localizations.dart';
import '../../../title/title.dart' show episodeNameOf;
import '../../application/panel_data.dart' show EpisodeProgress;
import 'player_panel_model.dart';

/// What a row of the Episodes tab asks for: that [episode] plays.
@immutable
final class PickEpisode {
  const PickEpisode(this.episode, {required this.playing});

  final Episode episode;

  /// Whether it plays already, so that there is nothing to do for it.
  final bool playing;

  @override
  bool operator ==(Object other) =>
      other is PickEpisode &&
      other.episode == episode &&
      other.playing == playing;

  @override
  int get hashCode => Object.hash(episode, playing);
}

/// The season [episode] counts in: its own. One without is a special, season 0,
/// where the title [hasSpecials], else its provider named none and it counts in
/// the first. The title page has the same rule (`seasonNumberOf`).
int seasonOf(Episode episode, {required bool hasSpecials}) =>
    switch (episode.season) {
      final own when own > 0 => own,
      _ => hasSpecials ? 0 : 1,
    };

/// The seasons of [episodes], ascending, with the specials last.
List<int> seasonsOf(List<Episode> episodes, {required bool hasSpecials}) {
  final seasons = {
    for (final episode in episodes) seasonOf(episode, hasSpecials: hasSpecials),
  };
  final specials = seasons.remove(0);
  return [...seasons.toList()..sort(), if (specials) 0];
}

/// The season the tab opens on: that of the episode that plays, else the first.
int seasonToOpen(
  List<Episode> episodes,
  Episode? playing, {
  required bool hasSpecials,
}) => playing != null && episodes.contains(playing)
    ? seasonOf(playing, hasSpecials: hasSpecials)
    : seasonsOf(episodes, hasSpecials: hasSpecials).firstOrNull ?? 1;

/// The rows of [season], in the order that "next" goes through them.
///
/// How far each was seen is not in them: that costs a look into the store for
/// each, so it is asked for as a row is drawn, and [seenEpisode] puts it in.
PanelContent<PickEpisode> episodesContent(
  List<Episode> episodes, {
  required int season,
  required bool hasSpecials,
  required Episode? playing,
  required AppLocalizations l10n,
}) {
  final there = [
    for (final episode in episodes)
      if (seasonOf(episode, hasSpecials: hasSpecials) == season) episode,
  ];
  if (there.isEmpty) {
    return PanelContent([
      PanelSection(
        blank: PanelBlank.empty(l10n.noEpisodesFound, icon: NfIcons.film),
      ),
    ]);
  }
  final date = DateFormat.yMMMd(l10n.localeName);
  // A dubbed and a subbed copy of one episode share its number.
  final seen = <int, int>{};
  return PanelContent([
    PanelSection(
      rows: [
        for (final episode in there)
          _rowOf(
            episode,
            id: switch (seen.update(
              episode.episode,
              (n) => n + 1,
              ifAbsent: () => 1,
            )) {
              1 => '$season-${episode.episode}',
              final copy => '$season-${episode.episode}-$copy',
            },
            playing: episode == playing,
            date: date,
            l10n: l10n,
          ),
      ],
    ),
  ]);
}

PanelEpisode<PickEpisode> _rowOf(
  Episode episode, {
  required String id,
  required bool playing,
  required DateFormat date,
  required AppLocalizations l10n,
}) {
  final still = episode.posterUrl?.trim() ?? '';
  final (day: aired, :isToCome) = _airedOn(episode, date, l10n);
  final line = [
    if (isToCome) ?aired,
    if (episode.runtime case final minutes? when minutes > 0)
      l10n.playerRuntimeMinutes(minutes),
  ].join(' · ');
  return PanelEpisode(
    id: id,
    does: PickEpisode(episode, playing: playing),
    title: episodeRowTitle(episode, l10n),
    line: line.isEmpty ? null : line,
    aired: isToCome ? null : aired,
    still: still.isEmpty ? null : still,
    playing: playing,
    tags: [
      if (playing) PanelTag(l10n.playing, tone: PanelTagTone.now),
      ...switch (episode.dubStatus) {
        DubStatus.dubbed => [PanelTag(l10n.dub)],
        DubStatus.subbed => [PanelTag(l10n.sub)],
        DubStatus.none => const [],
      },
    ],
  );
}

/// What a row calls [episode], as its title's page does: "3. Whiteout", or "Episode
/// 3" where it has no name but that. The seasons stand over the rows. A number that
/// is only its place in the list stands in for a missing name, and beside none.
String episodeRowTitle(Episode episode, AppLocalizations l10n) {
  final number = episode.episode;
  final name = episodeNameOf(episode);
  if (number <= 0) return name ?? l10n.unknown;
  if (name == null) return l10n.titleEpisodeNumber(number);
  return episode.hasNumber ? '$number. $name' : name;
}

/// The day it aired, in the person's language and by this device's clock, and
/// "Airs" before the day of one that isn't out yet, as its title page says. A
/// provider's own words for it stay as they are where they are no date.
({String? day, bool isToCome}) _airedOn(
  Episode episode,
  DateFormat date,
  AppLocalizations l10n,
) {
  final words = episode.airDate?.trim() ?? '';
  final day = episode.airedAt ?? DateTime.tryParse(words);
  if (day == null) return (day: words.isEmpty ? null : words, isToCome: false);
  final at = airTimeHere(day);
  final said = date.format(at);
  final isToCome = at.isAfter(clock.now());
  return (day: isToCome ? l10n.episodeAirsOn(said) : said, isToCome: isToCome);
}

/// [row] with what is known of how far its episode was seen.
///
/// - What was seen to its end has a full bar on a dimmed picture, and says so where
///   that is all there is to go by.
/// - What was begun has a bar, and the minutes that are left in the place of its
///   length, from where it is gone on with to where it starts over
///   ([kMinResumeFraction], [kStartsOverFraction]).
/// - What is stored of the episode that plays is older than what is on the screen,
///   so it has its bar and its minutes from [now], where the film is. That it was
///   seen before stays true.
PanelEpisode<PickEpisode> seenEpisode(
  PanelEpisode<PickEpisode> row,
  EpisodeProgress progress,
  AppLocalizations l10n, {
  ({Duration position, Duration duration})? now,
}) {
  final watched = progress.watched;
  final minutes = row.does?.episode.runtime ?? 0;
  final (double fraction, int length) = switch (now) {
    (:final position, :final duration)
        when row.playing && duration > Duration.zero =>
      (position.inMilliseconds / duration.inMilliseconds, duration.inMinutes),
    _ when row.playing => (0, 0),
    _ => (watched ? 0 : progress.fraction, minutes),
  };
  final begun =
      fraction >= kMinResumeFraction && fraction < kStartsOverFraction;
  if (!watched && !begun) return row;
  final left = (length * (1 - fraction)).ceil();
  return PanelEpisode(
    id: row.id,
    does: row.does,
    title: row.title,
    line: begun && left > 0 ? l10n.homeMinutesLeft(left) : row.line,
    aired: row.aired,
    still: row.still,
    playing: row.playing,
    watched: watched && !row.playing,
    progress: begun ? fraction : null,
    tags: [...row.tags, if (watched) PanelTag(l10n.watched, isOnPicture: true)],
  );
}
