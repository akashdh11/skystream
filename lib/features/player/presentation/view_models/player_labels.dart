/// What the player's screen puts into words: the two lines of the top bar, the
/// startup view's episode, torrent and source rows, and the names on the ended
/// card.
///
/// Pure functions over what the screen already knows, so every one of them can
/// be tested without an engine or a tree.
library;

import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show MediaMetadata;

import '../../../../common/sources/source_row.dart' show SourceTier;
import '../../../../core/models/torrent_status.dart' show TorrentStatus;
import '../../../../core/utils/file_size_formatter.dart' show formatFileSize;
import '../../../../l10n/generated/app_localizations.dart';
import '../../domain/source_row_status.dart';
import '../../domain/stream_resolver.dart' show ProbeOutcome;
import '../../application/player_view_state.dart' show PlayerViewState;
import 'figure.dart';
import 'player_sources.dart' show linkFactsOf;
import 'startup_model.dart' show StartupRow;

/// Whether [item] plays as the episodes of a series, rather than as a film, a
/// live channel or anything else that plays as one video.
///
/// The content type decides, not the presence of an episode: plugins file a
/// film as a one-episode show, which printed "S1 E1 · Full Movie" over it -
/// in the startup view and in the top bar alike, so both ask this.
bool isEpisodicItem(MultimediaItem item) {
  final type = item.contentType;
  return type == MultimediaContentType.series ||
      type == MultimediaContentType.anime;
}

/// What the top bar's title says.
///
/// The whole of what is playing: the film's name, or the series with the
/// episode inside it. The bar gives the title one line and ellipsises it, so
/// the order is what survives a squeeze - the series first, because that is
/// what a viewer is checking they are in, then the numbering, then the
/// episode's own name, which is the part a phone loses and can afford to.
///
/// A picked torrent file, by its [torrentFileLabel], still wins outright: it is
/// the one case where the item's own title is not what is on screen.
String playerChromeTitle(
  AppLocalizations l10n, {
  required MultimediaItem item,
  required Episode? episode,
  String? torrentFileLabel,
}) {
  final (:title, :rest) = playerTitle(
    l10n,
    item: item,
    episode: episode,
    torrentFileLabel: torrentFileLabel,
  );
  return [title, ?rest].join(' · ');
}

/// [playerChromeTitle] in its two parts: the name of the film or the series, and
/// the episode, which is written quieter.
({String title, String? rest}) playerTitle(
  AppLocalizations l10n, {
  required MultimediaItem item,
  required Episode? episode,
  String? torrentFileLabel,
}) {
  if (torrentFileLabel != null) return (title: torrentFileLabel, rest: null);
  final title = item.title;
  final parts = episode == null || !isEpisodicItem(item)
      ? const <String>[]
      : _episodeParts(l10n, title, episode);
  return (title: title, rest: parts.isEmpty ? null : parts.join(' · '));
}

/// The numbering of [episode] and its own name, each only where it says
/// something beside the series' [title].
List<String> _episodeParts(
  AppLocalizations l10n,
  String title,
  Episode episode,
) {
  // Numbering only where the plugin actually populated it; a great many hand
  // back zeroes, and `S0 E0` is worse than nothing.
  final numbered = episode.season > 0 && episode.episode > 0
      ? l10n.playerSeasonEpisode(episode.season, episode.episode)
      : null;
  final name = episode.name.trim();
  // Dropped when it is the numbering again under another name, which is what
  // a list with no real episode titles hands back.
  final named = name.isNotEmpty && name != title && name != numbered;
  return [
    // A number that is only the place in the list stands in for a missing
    // name; beside one it says nothing, as in the list of episodes.
    if (numbered != null && (episode.hasNumber || !named)) numbered,
    if (named) name,
  ];
}

/// What the system's media controls show: the title with its poster, under it
/// the episode or the file picked out of a torrent, and whether there is an
/// episode to go to and a place to seek to.
MediaMetadata playerMediaMetadata(AppLocalizations l10n, PlayerViewState view) {
  final PlayerViewState(:item, :episode) = view;
  final line =
      view.torrentFileLabel ??
      (episode != null && isEpisodicItem(item)
          ? _episodeParts(l10n, item.title, episode).join(' · ')
          : '');
  final poster = Uri.tryParse(item.posterUrl);
  return MediaMetadata(
    title: item.title,
    subtitle: line.isEmpty ? null : line,
    artwork: poster != null && poster.scheme.startsWith('http') ? poster : null,
    hasNext: view.hasNext,
    hasPrevious: view.hasPrevious,
    canSeek: view.canSeek,
  );
}

/// What a card calls an episode: the ended card the one a viewer declined to
/// move on from, the up-next card the one that follows.
///
/// Never the series title while there is anything else to say: a plugin that
/// scraped its season list without episode names would otherwise claim the
/// whole series was finished on episode one. The numbers are written as the
/// panel's Episodes tab writes them, so the two read the same.
String episodeCardTitle(
  AppLocalizations l10n, {
  required MultimediaItem item,
  required Episode? episode,
}) {
  final name = episode?.name.trim() ?? '';
  if (name.isNotEmpty) return name;
  final season = episode?.season ?? 0;
  final number = episode?.episode ?? 0;
  if (season > 0 && number > 0) {
    return l10n.playerSeasonEpisode(season, number);
  }
  if (number > 0) return l10n.playerEpisodeNumber(number);
  // Nothing on the entry identifies it at all - no name and no numbers - so
  // the series title is the only name there is to print.
  return item.title;
}

/// `Next S2 E5`, `Next E5` where the season is unknown, or a plain `Next`
/// where the number is, or where it is only the place in the list and the
/// episode goes by its name.
String nextEpisodeButtonLabel(AppLocalizations l10n, Episode next) {
  if (!next.hasNumber && next.name.trim().isNotEmpty) return l10n.next;
  if (next.season > 0 && next.episode > 0) {
    return l10n.playEpisode(l10n.next, next.season, next.episode);
  }
  if (next.episode > 0) return l10n.playEpisodeOnly(l10n.next, next.episode);
  return l10n.next;
}

/// The line under "Preparing torrent…" (spec 5): peers connected out of
/// those known, the speed and what is loaded, from the 3 s status poll. All
/// three always, so the line doesn't jump about while metadata comes.
///
/// Null once there is a picture or nothing plays, and for anything that is no
/// torrent.
String? torrentPeersLine(
  AppLocalizations l10n, {
  required TorrentStatus? status,
  required bool attemptIsTorrent,
  required bool pictureUp,
  required bool failed,
}) {
  if (!attemptIsTorrent || pictureUp || failed || status == null) return null;
  return l10n.playerTorrentPeers(
    status.peers,
    status.totalPeers,
    figure(
      '${formatFileSize(status.downloadSpeed, fractionDigits: 1)}/s',
      l10n,
    ),
    figure(formatFileSize(status.loadedBytes, fractionDigits: 0), l10n),
  );
}

/// The startup view's list, a row for each of [sources].
///
/// [probes], [playedRows], [failedRows], [reasons] and [currentIndex] all go by a
/// source's place in [sources]. A reason is why a row would not play, in words.
List<StartupRow> startupRows({
  required List<StreamResult> sources,
  required Map<int, ProbeOutcome> probes,
  required Set<int> playedRows,
  required Set<int> failedRows,
  required int? currentIndex,
  required bool pictureUp,
  Map<int, String> reasons = const {},
}) => <StartupRow>[
  for (final (i, facts) in sources.map(linkFactsOf).indexed)
    StartupRow(
      label: facts.title,
      provider: facts.provider,
      detail: facts.detail,
      // A label that is nothing but the quality says it already.
      height: SourceTier.ofHeight(facts.height)?.label == facts.title
          ? null
          : facts.height,
      bytes: facts.bytes,
      seeders: facts.seeders,
      reachability: sourceReachabilityOf(
        sources[i],
        probes[i],
        hasPlayed: playedRows.contains(i),
      ),
      playState: sourcePlayStateOf(
        isCurrent: i == currentIndex,
        hasPicture: pictureUp,
        failed: failedRows.contains(i),
      ),
      wrong: reasons[i],
    ),
];
