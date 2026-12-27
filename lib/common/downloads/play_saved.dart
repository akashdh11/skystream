/// What the player is opened with for a saved film or episode (plan 5A, R14),
/// and what another maker's player is handed for it (plan 5D, R16).
library;

import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaItem, PlayerLaunch, StreamResult, resumablePosition;
import 'package:sky_data/sky_data.dart' show DownloadRecord, HistoryStore;
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadedCopy;
import 'package:skystream/common/playback/external_call.dart'
    show ExternalVideo;

/// Plays [copy], the saved copy of [record], and asks no network: the file is
/// the one link the player gets, called [sourceName] (`l10n.downloaded`).
/// Whoever opens it does so through `AppNavigator.openPlayer`.
///
/// Everything else is what the title's page would say, so that the position in
/// the film is one and the same:
/// - **The title** is the one that was saved, and its address is the download's
///   title id: the title's own address, or for one that v2 saved from a TMDB
///   page the key that history knows it by today.
/// - **An episode without an address** gets one from that id, its season and its
///   number, which is `tmdbEpisodeKey` for a TMDB title. So do the others in the
///   list, or the player couldn't tell them apart. One without a number of its
///   own keeps none, since its download is known by that (`downloadKeyOf`).
/// - **What is played** is the episode's address. For a film it is the address
///   of the one entry its provider listed, else the title's.
PlayerLaunch launchOfSaved(
  DownloadRecord record,
  DownloadedCopy copy, {
  required String sourceName,
}) {
  final titleId = record.key.title;
  final saved = record.title.toItem();
  final listed = [
    for (final entry in saved.episodes ?? const <Episode>[])
      record.key.episode == null ? entry : withAddressIn(titleId, entry),
  ];
  final item = saved.copyWith(
    url: titleId,
    episodes: listed.isEmpty ? null : listed,
  );
  // One saved without its episode is a series whose list has no other.
  final episode = switch (record.episode) {
    _ when record.key.episode == null => null,
    final own? => withAddressIn(titleId, own.toEpisode()),
    null => listed.singleOrNull,
  };
  return PlayerLaunch(
    item: item,
    videoUrl: episode?.url ?? _addressOfFilm(item),
    episode: episode,
    preloadedStreams: [
      StreamResult(
        url: copy.path,
        source: sourceName,
        providerName: '',
        subtitles: copy.subtitles.isEmpty ? null : copy.subtitles,
      ),
    ],
    isSavedCopy: true,
  );
}

/// What another player is handed for [launch], a launch of [launchOfSaved]: the
/// file, to go on [at] a place. Such a player takes no subtitles, so it shows
/// those that are in the file or that it finds beside it.
ExternalVideo videoOfSaved(PlayerLaunch launch, {Duration? at}) =>
    ExternalVideo(
      address: launch.preloadedStreams!.single.url,
      title: _nameOf(launch),
      at: at,
    );

/// "Glass Harbor · S1 E4", as the title's page has it: an entry without a number
/// of its own, or in no season, is called by its name.
String _nameOf(PlayerLaunch launch) {
  final title = launch.item.title.trim();
  final episode = launch.episode;
  if (episode == null) return title;
  final name = episode.hasNumber && episode.season > 0
      ? 'S${episode.season} E${episode.episode}'
      : episode.name.trim();
  return [title, name].where((it) => it.isNotEmpty).join(' · ');
}

/// Where [history] says that [launch], a launch of [launchOfSaved], goes on, or
/// null for the start. The app's own player finds the place itself, by the same
/// rule: a film's is on the title's row; an episode's on its own, else on the
/// title's when that was saved on this very episode. A finished title has one too.
Future<Duration?> placeOfSaved(
  PlayerLaunch launch,
  HistoryStore history,
) async {
  final episode = launch.episode;
  if (episode != null && episode.url.isNotEmpty) {
    if (await history.episode(episode.url) case final own?) {
      return _placeAt(own.positionMs, own.durationMs);
    }
  }
  final last = (await history.anyTitle(launch.item.url))?.entry;
  if (last == null) return null;
  final isIts =
      episode == null ||
      episode.url.isNotEmpty && last.lastEpisodeUrl == episode.url ||
      episode.hasNumber &&
          last.season == episode.season &&
          last.episode == episode.episode;
  return isIts ? _placeAt(last.positionMs, last.durationMs) : null;
}

Duration? _placeAt(int positionMs, int durationMs) => resumablePosition(
  position: Duration(milliseconds: positionMs),
  duration: Duration(milliseconds: durationMs),
);

String _addressOfFilm(MultimediaItem film) {
  final entry = film.episodes?.singleOrNull;
  return entry == null || entry.url.isEmpty ? film.url : entry.url;
}

/// [entry] of the title that is saved as [titleId], with an address of its own
/// ([launchOfSaved]).
Episode withAddressIn(String titleId, Episode entry) =>
    entry.url.isNotEmpty || !entry.hasNumber
    ? entry
    : Episode(
        name: entry.name,
        url: '$titleId:${entry.season}:${entry.episode}',
        season: entry.season,
        episode: entry.episode,
        description: entry.description,
        posterUrl: entry.posterUrl,
        rating: entry.rating,
        runtime: entry.runtime,
        airDate: entry.airDate,
        dubStatus: entry.dubStatus,
      );
