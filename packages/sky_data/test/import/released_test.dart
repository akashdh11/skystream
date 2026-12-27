// The importer over files that released versions wrote with their own code
// (released/README.md): what each of them becomes, field by field, and that the
// files stay as they are to the byte.
//
// The other tests here write their boxes themselves, with our idea of v2's
// shapes. These can't share a mistake with it.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart';

const int _now = 1750000000000;
const String _site = 'https://sample.example.test';
const String _alpha = 'com.example.alpha';
const String _repository = 'https://repo-one.example.test/repo.json';

/// The address of over 255 characters, which v2 kept under a shorter key.
final String _long = '$_site/watch?v=${'a1' * 140}';

/// Settings that all three releases had, as they were chosen.
const Map<String, Object> _settings = {
  'theme_mode': 'light',
  'language': 'kn',
  'active_provider_id': _alpha,
  'home_category_filter': 'movies',
  'watch_history_enabled': true,
  'player_gesture_left': 'volume',
  'player_gesture_right': 'brightness',
  'player_double_tap': false,
  'player_swipe_seek': true,
  'player_seek_duration': 15,
  'player_default_resize': 'Zoom',
  'player_sub_size': 30.0,
  'player_sub_color': 0xFFFFEB3B,
  'player_sub_bg': 0x80000000,
};

const Map<String, Object> _settingsSince27 = {
  ..._settings,
  'sidebar_expanded': false,
  'default_home_screen': '/library',
  'explore_language': 'hi',
  'github_proxy_enabled': true,
  'introdb_integration_enabled': false,
  'animeskip_integration_enabled': true,
  'player_mobile_quality': 'q720',
  'player_wifi_quality': 'q1080',
  'player_quality_filter_mode': 'prefer',
  'player_show_pip': false,
  'player_sub_bold': true,
  'episode_sort_ascending': false,
  'player_os_user': 'made-up-user',
};

/// When each of a release's rows was written, in milliseconds after the second
/// [_wrote]. Read out of the boxes without our own reader.
typedef _Times = ({
  int film,
  int long,
  List<int> episodes,
  int anime,
  int savedFilm,
  int savedEpisode,
});

/// The second in which all three were written, on 2026-12-24.
const int _wrote = 1798143496000;

/// What is asked of each release's data.
const List<_Release> _releases = [
  _Release(
    'v2.0.0',
    settings: _settings,
    animeEpisodes: false,
    times: (
      film: 126,
      long: 132,
      episodes: [137, 137, 138],
      anime: 139,
      savedFilm: 153,
      savedEpisode: 154,
    ),
  ),
  _Release(
    'v2.7.6',
    settings: {
      ..._settingsSince27,
      'player_show_remaining': true,
      // Nothing reads these three any more, v2.9.0 neither. The importer keeps
      // what it doesn't know rather than losing it.
      'player_default_speed': 1.25,
      'player_sub_pos': 90.0,
      'player_sub_edge_type': 2,
    },
    secrets: {'trakt_access_token', 'player_os_pass'},
    ownKeys: {'player_os_key', 'player_subdl_key'},
    marks: true,
    times: (
      film: 122,
      long: 127,
      episodes: [132, 133, 134],
      anime: 135,
      savedFilm: 153,
      savedEpisode: 154,
    ),
  ),
  _Release(
    'v2.9.0',
    settings: {
      ..._settingsSince27,
      'player_max_volume': 150,
      'player_buffer_override_mb': 64,
      'player_audio_language': 'hi',
      'player_sub_raise': 4.0,
      'player_subdl_email': 'made-up@mail.example.test',
      'download_concurrency': 2,
      'download_chunks': 4,
      'download_directory': '/storage/emulated/0/Films',
      'declined_update_tag': 'v2.9.9',
    },
    secrets: {'trakt_access_token'},
    marks: true,
    searches: ['made-up one', 'ಎರಡು'],
    pluginRepository: _repository,
    seen: true,
    removedRepositories: ['https://gone.example.test/repo.json'],
    times: (
      film: 164,
      long: 169,
      episodes: [173, 174, 175],
      anime: 176,
      savedFilm: 200,
      savedEpisode: 202,
    ),
  ),
];

final class _Release {
  const _Release(
    this.tag, {
    required this.settings,
    required this.times,
    this.secrets = const {},
    this.ownKeys = const {},
    this.marks = false,
    this.searches = const [],
    this.pluginRepository,
    this.seen = false,
    this.animeEpisodes = true,
    this.removedRepositories = const [],
  });

  final String tag;
  final Map<String, Object> settings;

  final _Times times;

  /// The names whose value lay in the settings box in the clear and moves to
  /// the secure store.
  final Set<String> secrets;

  /// The person's own keys for two subtitle services, which stay settings.
  final Set<String> ownKeys;
  final bool marks;
  final List<String> searches;
  final String? pluginRepository;
  final bool seen;
  final bool animeEpisodes;
  final List<String> removedRepositories;
}

class _Legacy implements LegacyPrefsSource {
  const _Legacy(this.values);
  final Map<String, Object?> values;

  @override
  Future<Object?> get(String key) async => values[key];
}

class _Secure implements SecureStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// Whether [box], a Hive file, holds the text [value] under [key], whole: the
/// bytes as Hive writes them, each text after its length. So a value is compared
/// without our own reader, and without being printed.
bool _holds(List<int> box, String key, Object? value) {
  if (value is! String) return false;
  final text = utf8.encode(value);
  final entry = [
    ...[1, key.length, ...ascii.encode(key)],
    ...[4, text.length & 0xff, text.length >> 8, 0, 0, ...text],
  ];
  return latin1.decode(box).contains(latin1.decode(entry));
}

/// Each file below [dir] with its bytes.
Map<String, String> _bytes(Directory dir) => {
  for (final file in dir.listSync(recursive: true).whereType<File>())
    p.relative(file.path, from: dir.path): base64.encode(
      file.readAsBytesSync(),
    ),
};

void main() {
  for (final release in _releases) {
    group(release.tag, () {
      late Directory dir;
      late AppDatabase db;
      late Preferences prefs;
      late _Secure secure;
      late ImportReport report;
      late Map<String, String> before;

      setUp(() async {
        // A copy: were the importer to write there, it isn't into the repo.
        final from = Directory('test/import/released/${release.tag}');
        dir = Directory.systemTemp.createTempSync('sky_data_released_');
        addTearDown(() => dir.deleteSync(recursive: true));
        for (final MapEntry(:key, :value) in _bytes(from).entries) {
          File(p.join(dir.path, key))
            ..createSync(recursive: true)
            ..writeAsBytesSync(base64.decode(value));
        }
        before = _bytes(dir);
        SharedPreferencesAsyncPlatform.instance =
            InMemorySharedPreferencesAsync.empty();
        prefs = await Preferences.open();
        db = AppDatabase.memory();
        addTearDown(db.close);
        secure = _Secure();
        report = await V2Importer(
          db: db,
          prefs: prefs,
          copies: SecretCopies.among(prefs),
          secure: secure,
          v2Directory: Directory(p.join(dir.path, 'support')),
          legacyPrefs: _Legacy(
            (jsonDecode(
              File(p.join(dir.path, 'prefs.json')).readAsStringSync(),
            ) as Map).cast(),
          ),
          clock: () => DateTime.fromMillisecondsSinceEpoch(_now),
        ).run();
      });

      test('everything is read, and the files stay as they are', () {
        expect(report.verified, isTrue);
        expect(
          {
            for (final step in ImportStep.values)
              step.name: report.steps[step]?.outcome,
          },
          {for (final step in ImportStep.values) step.name: BoxReadOutcome.ok},
        );
        expect(_bytes(dir), before);
      });

      test(
        'history: each title with its place, the removed one gone',
        () async {
          final store = HistoryStore(db);
          final times = release.times;
          final titles = await store.recent();
          expect(
            [for (final t in titles) (t.titleUrl, t.updatedAtMs - _wrote)],
            [
              ('$_site/anime/1', times.anime),
              ('$_site/series/1', times.episodes.last),
              (_long, times.long),
              ('$_site/film/1', times.film),
            ],
            reason: 'the order of Continue Watching, by the times v2 wrote',
          );
          expect(
            {
              for (final t in titles)
                t.titleUrl: (t.title, t.positionMs, t.durationMs, t.provider),
            },
            {
              '$_site/film/1': ('Made-up Film', 1200000, 5400000, _alpha),
              _long: ('ಕಲ್ಪಿತ Film', 60000, 6000000, _alpha),
              '$_site/series/1': ('Made-up Series', 600000, 2580000, _alpha),
              '$_site/anime/1': ('Made-up Anime', 300000, 1440000, _alpha),
            },
          );
          final film = await store.title('$_site/film/1');
          expect(
            (
              film!.posterUrl,
              film.bannerUrl,
              film.description,
              film.lastStreamUrl,
            ),
            (
              '$_site/p/1.jpg',
              '$_site/b/1.jpg',
              'Not a real film.',
              'https://cdn.example.test/film-1.m3u8',
            ),
          );

          final series = await store.title('$_site/series/1');
          expect(
            (
              series!.contentType,
              series.lastEpisodeUrl,
              series.season,
              series.episode,
              series.episodeTitle,
            ),
            ('series', '$_site/series/1/e/3', 1, 3, 'Episode 3'),
          );
          expect(
            {
              for (final e in await store.episodesOf('$_site/series/1'))
                e.episodeUrl: (
                  e.season,
                  e.episode,
                  e.positionMs,
                  e.durationMs,
                  e.updatedAtMs - _wrote,
                ),
            },
            {
              '$_site/series/1/e/1': (
                1,
                1,
                2570000,
                2580000,
                times.episodes[0],
              ),
              '$_site/series/1/e/2': (
                1,
                2,
                2570000,
                2580000,
                times.episodes[1],
              ),
              '$_site/series/1/e/3': (1, 3, 600000, 2580000, times.episodes[2]),
            },
          );
          // v2.0.0 kept an episode's own place for a series alone. An anime's
          // stood in the title's row, which names the episode.
          final anime = await store.title('$_site/anime/1');
          expect(anime!.lastEpisodeUrl, '$_site/anime/1/e/1');
          expect(
            (await store.episode('$_site/anime/1/e/1'))?.positionMs,
            release.animeEpisodes ? 300000 : null,
          );
        },
      );

      test('bookmarks: each with its kind, the removed one gone', () async {
        expect(
          {
            for (final b in await BookmarkStore(db).all())
              b.url: (b.title, b.contentType, b.posterUrl, b.provider),
          },
          {
            '$_site/film/1': (
              'Made-up Film',
              'movie',
              '$_site/p/1.jpg',
              _alpha,
            ),
            _long: ('ಕಲ್ಪಿತ Film', 'movie', '$_site/p/2.jpg', _alpha),
            '$_site/series/1': (
              'Made-up Series',
              'series',
              '$_site/p/3.jpg',
              _alpha,
            ),
            '$_site/anime/1': (
              'Made-up Anime',
              'anime',
              '$_site/p/4.jpg',
              _alpha,
            ),
            '$_site/live/1': (
              'Made-up Channel',
              'livestream',
              '$_site/p/5.jpg',
              _alpha,
            ),
          },
        );
      });

      test('downloads: the film, and the episode of its series', () async {
        expect(
          {
            for (final d in await DownloadRecordStore(db).all())
              d.taskId: (
                d.title.url,
                d.title.title,
                d.episode?.url,
                d.episode?.season,
                d.episode?.episode,
                d.createdAtMs - _wrote,
              ),
          },
          {
            'task-film': (
              '$_site/film/1',
              'Made-up Film',
              null,
              null,
              null,
              release.times.savedFilm,
            ),
            'task-episode': (
              '$_site/series/1',
              'Made-up Series',
              '$_site/series/1/e/1',
              1,
              1,
              release.times.savedEpisode,
            ),
          },
        );
      });

      test('settings: each value in its own type, nothing else', () async {
        expect({
          for (final name in release.settings.keys) name: prefs.peekRaw(name),
        }, release.settings);
        expect(prefs.peekRaw('player_sub_size'), isA<double>());
        // A quality that nobody chose isn't chosen by the import either: such
        // an app follows its screen and its device.
        for (final quality in [
          'player_wifi_quality',
          'player_mobile_quality',
          'player_quality_filter_mode',
        ]) {
          expect(
            prefs.containsRaw(quality),
            release.settings.containsKey(quality),
            reason: quality,
          );
        }
        // Each of the three had hardware decoding switched off, a way round
        // faults of v2's player: v3 begins with Auto.
        expect(
          report.steps[ImportStep.settings]!.notes,
          contains('skipped (chosen for v2\'s player, not taken over): 1'),
        );
        for (final old in [
          'player_hw_dec',
          'player_readahead',
          'player_preferred',
          'title_position',
          ...release.secrets,
        ]) {
          expect(prefs.containsRaw(old), isFalse, reason: old);
        }
        // v2 kept these two outside its settings box, and nobody had switched
        // either off.
        expect(prefs.peek(PrefKeys.cloudStreamEnabled), isTrue);
        expect(prefs.peek(PrefKeys.nuvioEnabled), isTrue);
        final v3Own = {
          PrefKeys.v2ImportVersion.name,
          PrefKeys.v2ImportInterruptedLaunches.name,
          PrefKeys.v2SettingsBrought.name,
          PrefKeys.cloudStreamEnabled.name,
          PrefKeys.nuvioEnabled.name,
        };
        expect(prefs.names.difference(v3Own), {
          ...release.settings.keys,
          ...release.ownKeys,
          'custom_base_url_$_alpha',
        }, reason: 'nothing else is written');

        // Whole, and by name: a failure here never prints a value.
        final box = File(p.join(dir.path, 'support', 'settings_box.hive'))
            .readAsBytesSync();
        expect(secure.values.keys.toSet(), release.secrets);
        // v2 had it from 2.7 on. Titles stand below their posters here.
        expect(
          _holds(box, 'title_position', 'below'),
          release.settings.containsKey('default_home_screen'),
        );
        for (final name in release.secrets) {
          expect(_holds(box, name, secure.values[name]), isTrue, reason: name);
        }
        for (final name in release.ownKeys) {
          expect(_holds(box, name, prefs.peekRaw(name)), isTrue, reason: name);
        }
        expect(await SearchHistoryStore(db).recent(), release.searches);
        final marks = EpisodeWatchStore(db);
        expect([
          await marks.get('0' * 64),
          await marks.get('1' * 64),
        ], release.marks ? [true, false] : [null, null]);
      });

      test('extensions: the repository, the installed one with its mirror, and '
          'what it had saved', () async {
        final repositories = await ExtensionRepositoryStore(db)
            .list(ExtensionSystem.skystream);
        expect(
          {for (final r in repositories) r.url: r.state},
          {
            _repository: ExtensionRepository.activeState,
            for (final gone in release.removedRepositories)
              removedAddressOf(gone): ExtensionRepository.removedState,
          },
        );

        final plugins = await ExtensionPluginStore(db)
            .list(ExtensionSystem.skystream);
        expect(
          [
            for (final e in plugins)
              (
                e.id,
                e.name,
                e.installedVersion,
                e.enabled,
                e.customBaseUrl,
                e.repositoryUrl,
              ),
          ],
          [
            (
              const ExtensionId(ExtensionSystem.skystream, _alpha),
              'Alpha Sample',
              '3',
              true,
              'https://mirror.example.test',
              release.pluginRepository,
            ),
          ],
        );
        expect(plugins.single.seenAt, release.seen ? isNotNull : anything);
        expect(await ExtensionDataStore(db).get('$_alpha:region'), 'north');
      });
    });
  }
}
