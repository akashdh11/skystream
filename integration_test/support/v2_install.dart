/// Released v2's install, for plan 3D's upgrade suite (Task 3D-9, Ruling
/// 3D-21): `integration_test/home/home_upgrade_test.dart` starts the app on
/// it, on a fresh install, and the app's v2 import brings it in.
///
/// [writeV2Install] writes v2's Hive boxes through v2's own `V2StorageService`,
/// in the folder path_provider gives as the app's support folder, where v2
/// kept them and the import reads them: on a device, the preview flavor's
/// own; in a host test, the temporary folder the test points path_provider
/// at. Then it writes the one key of v2's legacy SharedPreferences that
/// Home's choice needs. A host test,
/// `test/integration_support/v2_install_test.dart`, imports the result with
/// the real importer.
///
/// Every row is made up, its addresses on `.invalid` hosts: no real site,
/// provider, add-on or title.
library;

import 'package:hive_flutter/hive_flutter.dart' show Hive;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, MultimediaItem;

import '../../test/support/v2/v2_storage_service.dart';

/// The key of v2's legacy SharedPreferences that named Home's CloudStream
/// provider, as v2's `CloudStreamRepository` named it.
const _cloudStreamHomeProvider = 'cloudstream_home_provider_v1';

/// Writes released v2's install as v2 wrote it, and answers the keys the
/// import must bring, the titles' and the episodes' history keys and the
/// bookmarks' addresses, and the note: the CloudStream provider v2 named for
/// Home.
///
/// Through v2's `V2StorageService().init()`, with Hive closed before, so that
/// no box left open takes the writes into another folder:
/// - four history titles: a provider's film, stamped
///   `sample.provider.alpha`; its sub-provider's series, stamped
///   `sample.provider.alpha::sub1`, with two episodes played; an add-on's
///   film, `tt0000003`, from `https://addon.invalid/manifest.json`, stamped
///   with the add-on's name, as v2 stamped one; and v2's AniList anime,
///   `anilist:21`, source `anilist`, the AniList id in `tmdbId` and stamped
///   `Unknown`, as v2's player stamped a title of no provider, played with
///   no episode named, so it has no episode row;
/// - three bookmarks: the film, the series and the add-on's film;
/// - Home's choice cleared, `setActiveProviderId(null)`, which v2 stores as
///   `'__NONE__'`.
///
/// Then, with Hive closed again, the note in v2's legacy SharedPreferences,
/// `cloudstream_home_provider_v1`: v2 cleared the choice when Home showed a
/// CloudStream provider, and named the provider there.
Future<
  ({
    List<String> titles,
    List<String> episodes,
    List<String> bookmarks,
    String note,
  })
>
writeV2Install() async {
  const note = 'cs3:0123456789/SamplePlugin/Sample Provider';
  const episodes = [
    'https://sample.invalid/title/series/episode/1',
    'https://sample.invalid/title/series/episode/2',
  ];
  final film = MultimediaItem(
    title: 'Sample Film',
    url: 'https://sample.invalid/title/film',
    posterUrl: 'https://sample.invalid/poster/film.jpg',
    provider: 'sample.provider.alpha',
  );
  final series = MultimediaItem(
    title: 'Sample Series',
    url: 'https://sample.invalid/title/series',
    posterUrl: 'https://sample.invalid/poster/series.jpg',
    contentType: MultimediaContentType.series,
    provider: 'sample.provider.alpha::sub1',
  );
  final addonFilm = MultimediaItem(
    title: 'Sample Add-on Film',
    url: 'tt0000003',
    posterUrl: 'https://addon.invalid/poster/tt0000003.jpg',
    provider: 'Sample Add-on',
    imdbId: 'tt0000003',
    source: 'addon',
    addonUrl: 'https://addon.invalid/manifest.json',
    addonType: 'movie',
  );
  final anime = MultimediaItem(
    title: 'Sample Anime',
    url: 'anilist:21',
    posterUrl: 'https://anilist.invalid/poster/21.jpg',
    contentType: MultimediaContentType.anime,
    provider: 'Unknown',
    tmdbId: 21,
    source: 'anilist',
  );

  await Hive.close();
  try {
    final storage = V2StorageService();
    await storage.init();
    await storage.saveProgress(film, 1200000, 5400000);
    await storage.saveProgress(
      series,
      2575000,
      2580000,
      lastEpisodeUrl: episodes[0],
      season: 1,
      episode: 1,
      episodeTitle: 'Episode 1',
    );
    await storage.saveProgress(
      series,
      900000,
      2580000,
      lastEpisodeUrl: episodes[1],
      season: 1,
      episode: 2,
      episodeTitle: 'Episode 2',
    );
    await storage.saveProgress(addonFilm, 600000, 6000000);
    await storage.saveProgress(anime, 300000, 1440000);
    await storage.addToLibrary(film);
    await storage.addToLibrary(series);
    await storage.addToLibrary(addonFilm);
    await storage.setActiveProviderId(null);
  } finally {
    await Hive.close();
  }

  final legacy = await SharedPreferences.getInstance();
  await legacy.setString(_cloudStreamHomeProvider, note);
  return (
    titles: [film.url, series.url, addonFilm.url, anime.url],
    episodes: episodes,
    bookmarks: [film.url, series.url, addonFilm.url],
    note: note,
  );
}
