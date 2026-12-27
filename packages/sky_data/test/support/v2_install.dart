import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaContentType, MultimediaItem;
import 'package:sky_data/sky_data.dart';

import 'hive_fixtures.dart';
import 'v2_downloads.dart';

/// An install of v2 with something in every box, in v2's own preferences, among
/// the files of its downloader and in the folders of its extensions: enough to
/// put a row into every table that the import writes. All of it is made up.
///
/// The parts hang together as a person's do, so that what one step brings is
/// what a later one needs: a film lies in the folder that the settings name, an
/// extension has a website address among the settings, and another one has a
/// storage that has to move once the extension is there.
///
/// The import never writes here, so several of them can read the same install.
class V2Install implements LegacyPrefsSource {
  V2Install._(this._root);

  final Directory _root;

  /// Where v2 kept its boxes, its extensions and its downloader's records.
  Directory get support => Directory(p.join(_root.path, 'dev.spike.dl/files'));

  /// The folder for downloads that the person had chosen, and v2's own.
  String get chosenFolder => p.join(_root.path, 'Card');
  String get usualFolder => p.join(_root.path, 'Download');

  /// Where the film [id] lies in [folder].
  static String pathIn(String folder, String id) =>
      p.join(folder, 'Skystream', id, '$id.mkv');

  /// One that v2 never had, for v3 to choose. It is there, and empty.
  String get otherFolder => p.join(_root.path, 'Other');

  static const alpha = 'com.a.one';

  /// An extension whose storage v2 kept under a name that another one's
  /// preferences can have.
  static const beta = 'com.b-two';
  static const betaStorageInV2 = 'com_b_two::';
  static const repository = 'https://repo-a.test/index.json';
  static const cloudRepository = 'https://cloud.test/repo.json';
  static const cloudPlugin = 'Alpha';

  /// The title with episodes, and one of them.
  static const series = 'https://site.test/title/0';
  static const episode = '$series/e1';
  static const bookmark = 'https://site.test/library/0';

  /// The searches, the last one first, and the episodes' marks, the first one
  /// first.
  static const searches = ['newest', 'older', 'oldest'];
  static const marks = ['mark-a', 'mark-b', 'mark-c'];

  /// The downloads, by the ids of their tasks: one in [chosenFolder], one in
  /// [usualFolder], one that isn't finished, and an episode.
  static const inChosen = 'in-chosen', inUsual = 'in-usual';
  static const unfinished = 'unfinished', ofSeries = 'of-series';

  /// The settings, as `settings_box` has them.
  late final Map<String, Object> settings = {
    'theme_mode': 'dark',
    'language': 'kn',
    'active_provider_id': alpha,
    'player_seek_duration': 15,
    'player_sub_size': 30.0,
    'watch_history_enabled': true,
    'download_directory': chosenFolder,
    'custom_base_url_$alpha': 'https://custom.test/',
    'a_list_of_a_later_release': ['one', 'two'],
  };

  /// The sign-ins.
  static final Map<String, String> secrets = {
    for (final name in SecureKeys.v2) name: 'made-up $name',
  };

  /// The settings of the extensions, by the names they have in v3. v2 kept them
  /// among its own preferences.
  static final Map<String, Object> extensionSettings = {
    PrefKeys.cloudStreamEnabled.name: false,
    PrefKeys.cloudStreamHomeProvider.name: 'cs3:made-up',
    PrefKeys.nuvioEnabled.name: false,
    PrefKeys.nuvioTmdbApiKey.name: 'made-up',
  };

  static final Map<String, Object> _preferences = {
    'cloudstream_enabled_v1': false,
    'cloudstream_home_provider_v1': 'cs3:made-up',
    'nuvio_enabled_v1': false,
    'nuvio_tmdb_api_key': 'made-up',
    'extension_repo_urls': [repository, 'https://repo-b.test/index.json'],
    'extension_collections': jsonEncode({
      'https://collection.test/index.json': [repository],
    }),
    'extension_removed_repo_urls': ['https://repo-gone.test/index.json'],
    'extension_seen_plugins': jsonEncode({
      repository: [alpha, 'com.c.seen'],
    }),
    'cloudstream_repos_v1': [
      jsonEncode({'url': cloudRepository, 'name': 'Cloud'}),
    ],
    'cloudstream_removed_repos_v1': ['https://cloud-gone.test/repo.json'],
    'nuvio_repos_v1': [
      jsonEncode({
        'manifestUrl': 'https://nuvio.test/manifest.json',
        'addedAt': '2024-01-02T03:04:05Z',
        'disabled': ['scraper-a'],
        'enabledOverrides': ['scraper-b'],
      }),
    ],
    'nuvio_scraper_settings_scraper-a': '{"quality":"made up"}',
    'stremio_addons_v2': [
      jsonEncode({
        'manifestUrl': 'https://addon.test/manifest.json',
        'enabled': false,
        'addedAt': '2024-02-03T04:05:06Z',
      }),
    ],
  };

  @override
  Future<Object?> get(String key) async => _preferences[key];

  /// Where v2's downloads are, as the app says it: in the folder that the
  /// settings [prefs] name, if they do, and in v2's own.
  V2DownloadFolders foldersFor(Preferences prefs) => androidFolders(
    data: p.dirname(support.path),
    downloads: [?prefs.peek(PrefKeys.downloadDirectory), usualFolder],
  );

  /// The film [id], as v2 had it in its box.
  static MultimediaItem film(String id, {String poster = ''}) => MultimediaItem(
    title: id,
    url: 'https://films.example/watch/$id',
    posterUrl: poster,
    contentType: MultimediaContentType.movie,
  );

  /// Writes one into [root], which is empty.
  static Future<V2Install> write(Directory root) async {
    final install = V2Install._(root);
    await install._write();
    return install;
  }

  Future<void> _write() async {
    support.createSync(recursive: true);
    Directory(otherFolder).createSync();
    await writeHiveBox(support, 'settings_box', {
      ...settings,
      ...secrets,
      'search_history': searches,
      'episode_watch_overrides_v1': jsonEncode({
        for (final mark in marks) mark: true,
      }),
      'tracking_sync_outbox_v1': '[{"made":"up"}]',
    });
    await writeHiveBox(support, 'history_box', {
      for (var i = 0; i < 3; i++) 'https://site.test/title/$i': historyRow(i),
      for (var e = 1; e < 4; e++)
        'EP_$series/e$e': {
          ...historyRow(0),
          'lastEpisodeUrl': '$series/e$e',
          'episode': e,
        },
    });
    await writeHiveBox(support, 'library_box', {
      for (var i = 0; i < 3; i++)
        'key-$i': libraryRow('https://site.test/library/$i'),
    });
    await writeHiveBox(support, 'extension_data_box', {
      '$alpha:server': 'one',
      '$alpha:quality': 'hd',
      '${betaStorageInV2}token': 'made-up',
      'nuvio:made-up': 'x',
    });
    await _writeDownloads();
    _writeExtensions();
  }

  Future<void> _writeDownloads() async {
    await writeHiveBox(support, 'download_metadata_box', {
      for (final id in [inChosen, inUsual, unfinished]) id: v2BoxRow(film(id)),
      ofSeries: v2BoxRow(
        MultimediaItem(
          title: 'Series',
          url: 'https://films.example/watch/series',
          posterUrl: '',
          contentType: MultimediaContentType.series,
        ),
        episode: Episode(
          name: 'The first',
          url: 'https://films.example/watch/series/1',
          season: 1,
          episode: 1,
        ),
      ),
    });
    v2File(pathIn(chosenFolder, inChosen), length: 1234);
    v2File(pathIn(usualFolder, inUsual));
    final part = p.join(_root.path, 'dev.spike.dl', 'cache', v2Part(-7));
    v2File(part, length: 300);
    final task = v2Task(unfinished, path: pathIn(usualFolder, unfinished));
    writeV2Files(
      androidFolders(data: p.dirname(support.path)),
      records: [v2Record(task, V2TaskStatus.paused)],
      resumeFiles: [v2ResumeEntry(task, data: part, start: 300, eTag: '"e"')],
    );
  }

  void _writeExtensions() {
    void write(String path, Object json) =>
        File(p.join(support.path, 'extensions', path))
          ..createSync(recursive: true)
          ..writeAsStringSync(jsonEncode(json));
    for (final (name, from) in [(alpha, repository), (beta, null)]) {
      write('plugin/$name/meta.json', {
        'packageName': name,
        'name': 'Of v2',
        'version': 3,
        'repositoryUrl': ?from,
      });
    }
    write('cloudstream/Alpha.cs3', 'made up');
    write('cloudstream/installed.json', [
      {
        'repositoryUrl': cloudRepository,
        'file': 'Alpha.cs3',
        'info': {
          'internalName': cloudPlugin,
          'name': 'Alpha plugin',
          'url': 'https://cloud.test/alpha.cs3',
          'version': 4,
        },
        'loadError': 'made up',
        'loadErrorVersion': '2.9.0',
      },
    ]);
  }
}
