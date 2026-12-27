import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, MultimediaItem, PlayerLaunch, StreamResult;
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadedCopy;
import 'package:skystream/common/extensions/sources_request.dart';
import 'package:skystream/common/extensions/stremio_play.dart'
    show SubtitleLanguageName;
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/metadata/title_ids.dart' show TitleIds;
import 'package:skystream/common/sources/source_link.dart' show SourceLink;
import 'package:skystream/features/title/application/provider_links.dart'
    show PickedLink;
import 'package:skystream/features/title/application/sources_view.dart'
    show SourcesPick;
import 'package:skystream/features/title/application/title_handover.dart'
    show HandedEpisodes;

/// [title]'s item as the player, the history and the trackers take it: as its
/// page loaded it, with [streamAddonUrl] when given, and with a series' type
/// when it has several episodes under a type that is neither a series' nor an
/// anime's (plan 4B, 4B-R2).
///
/// Plugins send such titles, as a film or as "other". The player keeps a place
/// for each episode of a series and of an anime alone. Any other type has one
/// place for the whole title, so its second episode would open where the first
/// was left; and a tracker would mark the film watched after one of them.
///
/// A series of one episode keeps its type, and a film its one place, also when
/// it was sent in several copies ([areCopiesOfOne]): as a series it would play
/// itself again when it ends, and the trackers would be told of a show.
///
/// A title that wasn't sent as a series loses its TMDB number as it becomes
/// one. TMDB counts films and shows apart, and nobody said that this number is a
/// show's, so the trackers could mark another title as watched in the person's
/// account. Its IMDb number says itself what it is, and
/// stays.
///
/// Whoever reads the title's progress for its page asks with this item too: one
/// with the plugin's type finds the one place alone.
MultimediaItem playedItemOf(LoadedTitle title, {String? streamAddonUrl}) {
  final item = title.item;
  final asSeries = switch (item.contentType) {
    MultimediaContentType.series || MultimediaContentType.anime => false,
    _ => titleKindOf(title) == TitleKind.series,
  };
  if (!asSeries && streamAddonUrl == null) return item;
  return item.copyWith(
    contentType: asSeries ? MultimediaContentType.series : null,
    streamAddonUrl: streamAddonUrl,
    keepTmdbId: !asSeries,
  );
}

/// The player's launch for [request], a provider's title's (plan 4A, Task 4A-4;
/// R1): the title ([playedItemOf]), stamped for the player, the episode
/// ([SourcesRequest.playedEpisode]), null for a film, and its address ([SourcesRequest.videoUrl]).
///
/// It holds no [PlayerLaunch.preloadedStreams], which is how the player knows
/// to ask for the links itself: the provider the item's stamp names, for that
/// address. It then ranks them by the viewer's quality setting and checks them
/// (contract 3).
///
/// With it go the [ids] found for a title that came without ([TitleIds]).
PlayerLaunch providerLaunchOf(SourcesRequest request, {TitleIds? ids}) =>
    PlayerLaunch(
      item: _withIds(request, ids),
      videoUrl: request.videoUrl,
      episode: request.playedEpisode,
    );

/// The player's launch for [pick], picked in [request]'s panel (plan 2J-9,
/// Ruling 2J-9):
/// - **`item`:** the title ([playedItemOf]), stamped for the player. A
///   Stremio source picked names its add-on as the item's `streamAddonUrl`
///   (the add-on's id, which is its address), so the player asks that add-on
///   for the next episode; any other source leaves it as it is. A TMDB series
///   has the episodes that are [handed] over (plan 4D, 4D-R15), and none
///   without them, as its page loads it;
/// - **`videoUrl`:** [SourcesRequest.videoUrl], the episode's address, or the
///   film's;
/// - **`episode`:** [SourcesRequest.playedEpisode], null for a film;
/// - **`preloadedStreams`:** the pick's links in their order, the picked one
///   first (4A-R10), or its debrid link ([SourcesPick.direct]) and then those.
///   [languageName] names their subtitles. The player opens the first, and
///   keeps the rest to fall back on and to list;
/// - **`isPicked`:** whether a person pressed that one ([SourcesPick.isPressed]);
/// - **`moreEpisodes`:** whether the series goes on after those that are
///   [handed] over.
///
/// With the item go the [ids] found for a title that came without.
///
/// A torrent stays right after its debrid link, so one that fails to open falls
/// back to the source the person picked, as the player's Retry, whose list keeps
/// the torrent second, does (the final review's M1).
PlayerLaunch launchOf(
  SourcesRequest request,
  SourcesPick pick, {
  HandedEpisodes? handed,
  TitleIds? ids,
  required SubtitleLanguageName languageName,
}) => PlayerLaunch(
  item: _withIds(
    request,
    ids,
    handed: handed,
    streamAddonUrl: addonUrlOf(pick.picked),
  ),
  videoUrl: request.videoUrl,
  episode: request.playedEpisode,
  preloadedStreams: List.unmodifiable([
    ?pick.direct,
    for (final link in pick.links)
      ?link.toStreamResult(languageName: languageName),
  ]),
  isPicked: pick.isPressed,
  moreEpisodes: handed?.moreEpisodes ?? false,
);

/// The launch that plays [picked], a link the person picked for another player,
/// in ours: that link first, then the others of the same answer, so that the
/// provider isn't asked twice.
PlayerLaunch linksLaunchOf(
  SourcesRequest request,
  PickedLink picked, {
  TitleIds? ids,
}) => PlayerLaunch(
  item: _withIds(request, ids),
  videoUrl: request.videoUrl,
  episode: request.playedEpisode,
  preloadedStreams: List.unmodifiable([
    picked.link,
    for (final link in picked.all.streams)
      if (!identical(link, picked.link) && link.url.trim().isNotEmpty) link,
  ]),
  isPicked: true,
);

/// The launch that plays [copy], what is saved of [request], called [sourceName]
/// (plan 4E, 4E-R10 and R11). It has the title's own address, as a play of its
/// links has, so the history and the marks go on where they were. And it has the
/// episodes that are [handed] over, and the add-on that the link was of, as
/// [launchOf] has them: the player goes on to the next one, and plays that one's
/// copy when it is saved too.
PlayerLaunch copyLaunchOf(
  SourcesRequest request,
  DownloadedCopy copy, {
  required String sourceName,
  HandedEpisodes? handed,
  TitleIds? ids,
}) => PlayerLaunch(
  item: _withIds(
    request,
    ids,
    handed: handed,
    streamAddonUrl: copy.streamAddonUrl,
  ),
  videoUrl: request.videoUrl,
  episode: request.playedEpisode,
  preloadedStreams: List.unmodifiable([
    StreamResult(
      url: copy.path,
      source: sourceName,
      providerName: '',
      subtitles: copy.subtitles.isEmpty ? null : copy.subtitles,
    ),
  ]),
  isSavedCopy: true,
  moreEpisodes: handed?.moreEpisodes ?? false,
);

/// The add-on that the player asks for the next episode after [link]: the one
/// that gave it, by its id, which is its address. Null for any other source's.
String? addonUrlOf(SourceLink link) => link.stremio?.addon.id;

/// The title of [request] as it is played, with [ids], and with the episodes
/// that are [handed] over.
MultimediaItem _withIds(
  SourcesRequest request,
  TitleIds? ids, {
  HandedEpisodes? handed,
  String? streamAddonUrl,
}) {
  final played = playedItemOf(request.title, streamAddonUrl: streamAddonUrl);
  final item = ids?.on(played, episode: request.episode) ?? played;
  return handed == null ? item : item.copyWith(episodes: handed.episodes);
}
