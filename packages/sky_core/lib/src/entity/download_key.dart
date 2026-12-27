/// What a download is known by (phase 4, contract 2).
library;

import '../navigation/title_keys.dart' show titleKeyOf;
import '../navigation/title_target.dart' show TmdbTitle;
import 'multimedia_item.dart';
import 'tmdb_kind.dart';

/// The key of [item]'s download, or of its [episode]'s: one film or episode
/// has one key, whoever asks: the title's page, the player or the library. The
/// import gives a download that v2 made the key of [v2DownloadKeyOf].
///
/// Give the episode whenever there is one; how a page shows the title makes no
/// difference:
///
/// - **A film has no episode.** A provider often lists the film itself as its
///   one entry, and v2 saved that entry with the download. It is left out,
///   given or not: its address can be another at each load.
/// - **A series of one episode keeps that episode's key,** though the page
///   shows it as a film. Asked without an episode, the only one listed counts,
///   so the download is still found when a second one comes out.
/// - **A title typed as a film that lists several entries is a series** whose
///   provider gave no type: each entry has its own key. While it lists only
///   one, nothing tells it from a film, so a download made then is not found
///   once a second one comes out.
///
/// **`title`** is the title's address, which is the key that history and
/// bookmarks use. An item without one, as v2's downloads from TMDB pages are,
/// goes by its TMDB key: `tmdb:movie:<id>`, which is the same title's address
/// now. One that v2 made from an AniList page (`anilist` is its
/// [MultimediaItem.source]) goes by its name instead, which no page asks for:
/// only the library offers it. Where v2 knew no TMDB id, it kept the AniList
/// number as one, and it counted a later season as season 1, so its key could
/// bring up another title's file, or another season's.
///
/// **`episode`** is null for a film. A saved copy plays before any link, so no
/// two entries of a list may share one:
///
/// - `season:episode:dub` for an entry with a number, so it is still the same
///   one when its address or its name changes. The season is the provider's own
///   number: 0 stays 0, where the page says 1.
/// - with `:name` behind it where the list has another entry with the same
///   three, as a list with a row for each language has.
/// - `address:name:dub` for one without a number, also when the app counted one
///   for it ([Episode.numberIsPlace]): the next time its place can be another's.
///
/// It looks through the item's whole list, so ask for the entries on the screen,
/// and for all of a long series with [downloadKeysOf].
({String title, String? episode}) downloadKeyOf(
  MultimediaItem item, [
  Episode? episode,
]) => _keyOf(item, episode, isV2: false);

/// The [downloadKeyOf] of every entry that [item] lists, in the order of its
/// list, which it looks through only twice.
List<({String title, String? episode})> downloadKeysOf(MultimediaItem item) {
  final listed = item.episodes ?? const <Episode>[];
  if (listed.length <= 1) {
    return [for (final episode in listed) downloadKeyOf(item, episode)];
  }
  final title = _titleKeyOf(item);
  final named = <(int, int, DubStatus), String>{};
  final needName = <(int, int, DubStatus)>{};
  for (final episode in listed) {
    if (!episode.hasNumber) continue;
    final place = _placeOf(episode);
    if (named.putIfAbsent(place, () => episode.name) != episode.name) {
      needName.add(place);
    }
  }
  return [
    for (final episode in listed)
      (
        title: title,
        episode: _textOf(
          episode,
          needsName: needName.contains(_placeOf(episode)),
        ),
      ),
  ];
}

/// The key of a download that v2 made of [item], or of its [episode]: that of
/// [downloadKeyOf], but the name is always behind the number of an entry from a
/// CloudStream source (`season:number:dub:name`).
///
/// Where such a source gave an entry no number, v2 counted one, and its row
/// doesn't say so. So a special can have been saved as number 13, and by that
/// number alone the page's real episode 13 would find it and play the wrong
/// file. An entry of v2's whose number was its own is still found, by its
/// number and its name together (`downloadRowFor` in `sky_data`).
({String title, String? episode}) v2DownloadKeyOf(
  MultimediaItem item, [
  Episode? episode,
]) => _keyOf(item, episode, isV2: true);

({String title, String? episode}) _keyOf(
  MultimediaItem item,
  Episode? episode, {
  required bool isV2,
}) {
  final listed = item.episodes ?? const <Episode>[];
  final isFilm =
      item.contentType == MultimediaContentType.movie && listed.length <= 1;
  final entry = isFilm
      ? null
      : episode ?? (listed.length == 1 ? listed.single : null);
  return (
    title: _titleKeyOf(item),
    episode: entry == null ? null : _episodeKeyOf(entry, listed, isV2: isV2),
  );
}

/// The [MultimediaItem.source] v2 gave a title opened from AniList.
const String _aniListSource = 'anilist';

/// What the address of an entry from a CloudStream source starts with. It is
/// `CloudStreamTokens`' in `sky_extensions`
/// (`lib/src/cloudstream/cloudstream_ids.dart`), which can't be imported here.
const String _cloudStreamEntry = 'cs3data:';

String _titleKeyOf(MultimediaItem item) {
  if (item.url.isNotEmpty) return item.url;
  if (item.source == _aniListSource) return item.title;
  final kind = item.contentType == MultimediaContentType.movie
      ? TmdbKind.movie
      : TmdbKind.tv;
  final tmdbId = item.tmdbId;
  final key = tmdbId == null ? null : titleKeyOf(TmdbTitle(kind, tmdbId));
  // An item with neither still has a name, so two such aren't one download.
  return key ?? item.title;
}

String _episodeKeyOf(
  Episode episode,
  List<Episode> listed, {
  required bool isV2,
}) {
  final needsName =
      episode.hasNumber &&
      (isV2 && episode.url.startsWith(_cloudStreamEntry) ||
          listed.any(
            (other) =>
                other.episode == episode.episode &&
                other.season == episode.season &&
                other.dubStatus == episode.dubStatus &&
                other.name != episode.name &&
                other.hasNumber,
          ));
  return _textOf(episode, needsName: needsName);
}

/// What two entries of one list have to differ in for their numbers to tell them
/// apart.
(int, int, DubStatus) _placeOf(Episode episode) =>
    (episode.season, episode.episode, episode.dubStatus);

/// The key of [episode], with its name behind its number where that alone isn't
/// enough.
String _textOf(Episode episode, {required bool needsName}) {
  final Episode(:url, :name, :season, episode: number) = episode;
  final dub = episode.dubStatus.name;
  if (!episode.hasNumber) return '$url:$name:$dub';
  return '$season:$number:$dub${needsName ? ':$name' : ''}';
}
