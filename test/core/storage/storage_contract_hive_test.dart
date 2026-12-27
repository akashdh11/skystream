/// The v2 storage contract held against v2's own backend, Hive, and the parts
/// of that contract only Hive can show.
///
/// [HiveHarness] opens `V2StorageService` the way the app does: path_provider
/// answers with a directory of the test's own, `V2StorageService().init()` opens
/// the five boxes there, and the secure store is an empty in-memory one.
/// `init()` points Hive at that directory itself, so the harness does not.
///
/// The second group reads the boxes. It records the layout the v2 importer
/// reads and the neutral suite does not look at: the key every row is filed
/// under, the fields of a row, and what two removals leave in a box (a title's
/// episode rows, and the null a home category leaves). What the public API
/// already forces, such as a key being gone after `setString(key, null)`, is
/// left to the neutral suite. A backend that keeps the same answers in another
/// shape does not have to match any of it.
///
/// The third group is the episode marks `V2StorageService` keeps decoded. Hive
/// holds them as one JSON string, which the service reads once and then answers
/// from, so a write that does not come through its marks methods has to make it
/// read again. A backend with a row for each mark has no such cache.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/core/storage/episode_watch_repository.dart';
import 'package:skystream/core/storage/storage_service.dart';

import '../../data/v2_fixtures.dart';
import '../../support/storage_preferences.dart';
import '../../support/v2/v2_storage_service.dart';
import 'contract/support.dart' show sampleItem, stretchUrl;
import 'storage_contract.dart';

/// A real `V2StorageService` over real Hive boxes in a directory of its own.
class HiveHarness implements StorageHarness {
  HiveHarness._(this._directory, this.storage, this.container);

  final Directory _directory;

  @override
  final V2StorageService storage;

  @override
  final ProviderContainer container;

  static Future<HiveHarness> open() async {
    final directory = Directory.systemTemp.createTempSync('storage_contract_');
    try {
      V2Fixture.mockPathProvider(directory);
      final storage = V2StorageService();
      await storage.init();
      // The suite installs one too, before it calls `open`; the tests below
      // open the harness themselves and need it.
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
      final container = ProviderContainer(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          preferencesProvider.overrideWithValue(StoragePreferences(storage)),
        ],
      );
      return HiveHarness._(directory, storage, container);
    } catch (_) {
      // A half-open backend would hand its boxes to the next test.
      await Hive.close();
      if (directory.existsSync()) directory.deleteSync(recursive: true);
      rethrow;
    }
  }

  @override
  Future<void> close() async {
    container.dispose();
    await Hive.close();
    if (_directory.existsSync()) _directory.deleteSync(recursive: true);
  }
}

String _md5(String text) => md5.convert(utf8.encode(text)).toString();

Box<dynamic> _box(String name) => Hive.box<dynamic>(name);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  runStorageContract('hive', HiveHarness.open);

  group('v2 on disk', () {
    late HiveHarness h;

    setUp(() async {
      h = await HiveHarness.open();
    });
    tearDown(() async {
      await h.close();
    });

    V2StorageService storage() => h.storage;

    test('a title is filed under its URL and an episode under EP_ and its '
        'URL, both holding the same 21 fields', () async {
      final show = sampleItem(
        'https://series.example.test/show/700',
        type: MultimediaContentType.series,
      );
      const episodeUrl = 'https://series.example.test/show/700/watch/1';
      await storage().saveProgress(
        show,
        500,
        1000,
        lastStreamUrl: 'https://cdn.example.test/hls/700/index.m3u8',
        lastEpisodeUrl: episodeUrl,
        season: 1,
        episode: 1,
      );
      await storage().saveProgress(
        sampleItem('https://films.example.test/movie/701'),
        5,
        10,
      );

      final history = _box(V2StorageService.kHistoryBox);
      expect(
        history.keys,
        unorderedEquals([
          show.url,
          'EP_$episodeUrl',
          'https://films.example.test/movie/701',
        ]),
      );
      final title = Map<String, dynamic>.from(history.get(show.url) as Map);
      final episode = Map<String, dynamic>.from(
        history.get('EP_$episodeUrl') as Map,
      );
      expect(title, hasLength(21));
      expect(episode, title, reason: 'the very same row is filed twice');
    });

    for (final length in [250, 251, 300]) {
      test('a $length-character URL is filed under '
          '${length > 250 ? 'its md5' : 'itself'}', () async {
        final showUrl = stretchUrl(
          'https://series.example.test/show/long',
          length,
        );
        final episodeUrl = stretchUrl(
          'https://series.example.test/show/long/watch/1',
          length,
        );
        await storage().saveProgress(
          sampleItem(showUrl, type: MultimediaContentType.series),
          500,
          1000,
          lastEpisodeUrl: episodeUrl,
          season: 1,
          episode: 1,
        );
        await storage().addToLibrary(sampleItem(showUrl));

        final showKey = length > 250 ? _md5(showUrl) : showUrl;
        final episodeKey = length > 250 ? _md5(episodeUrl) : episodeUrl;
        expect(
          _box(V2StorageService.kHistoryBox).keys,
          unorderedEquals([showKey, 'EP_$episodeKey']),
        );
        expect(_box(V2StorageService.kLibraryBox).keys, [showKey]);
        expect(
          (_box(V2StorageService.kHistoryBox).get(showKey) as Map)['url'],
          showUrl,
          reason: 'the row keeps the whole URL',
        );
      });
    }

    test(
      'removeFromHistory deletes the EP_ rows whose url is the title\'s',
      () async {
        const a = 'https://series.example.test/show/710';
        const b = 'https://series.example.test/show/711';
        for (final (url, episodes) in [(a, 2), (b, 1)]) {
          for (var n = 1; n <= episodes; n++) {
            await storage().saveProgress(
              sampleItem(url, type: MultimediaContentType.series),
              n * 10,
              100,
              lastEpisodeUrl: '$url/watch/$n',
              season: 1,
              episode: n,
            );
          }
        }
        expect(_box(V2StorageService.kHistoryBox).keys, hasLength(5));

        await storage().removeFromHistory(a);

        expect(
          _box(V2StorageService.kHistoryBox).keys,
          unorderedEquals([b, 'EP_$b/watch/1']),
        );
      },
    );

    test('a library row holds seven fields under the URL', () async {
      const url = 'https://films.example.test/library/720';
      await storage().addToLibrary(
        sampleItem(
          url,
          title: 'Saved 720',
          type: MultimediaContentType.anime,
          description: 'A description.',
          provider: 'Sample Source A',
        ),
      );

      final row = Map<String, dynamic>.from(
        _box(V2StorageService.kLibraryBox).get(url) as Map,
      );
      expect(
        row.keys,
        unorderedEquals([
          'title',
          'url',
          'posterUrl',
          'bannerUrl',
          'description',
          'type',
          'provider',
        ]),
      );
      expect(row['type'], 'anime');
    });

    test('a library row with only contentType, or neither, is still read', () async {
      // Rows an older build wrote: the reader takes `type`, then `contentType`,
      // then a movie.
      const older = 'https://films.example.test/library/721';
      const bare = 'https://films.example.test/library/722';
      await _box(
        V2StorageService.kLibraryBox,
      ).put(older, {'title': 'Older', 'url': older, 'contentType': 'series'});
      await _box(V2StorageService.kLibraryBox)
          .put(bare, {'title': 'Bare', 'url': bare});

      final byUrl = {for (final i in storage().getLibraryItems()) i.url: i};
      expect(byUrl[older]?.contentType, MultimediaContentType.series);
      expect(byUrl[bare]?.contentType, MultimediaContentType.movie);
      expect(byUrl[bare]?.posterUrl, '');
    });

    test(
      'the settings box holds the none-chosen sentinel as a string',
      () async {
        await storage().setActiveProviderId(null);

        expect(
          _box(V2StorageService.kSettingsBox).get('active_provider_id'),
          '__NONE__',
        );
      },
    );

    test('setHomeCategory(null) leaves a key holding null, which a v2 box '
        'can therefore carry', () async {
      final box = _box(V2StorageService.kSettingsBox);
      await storage().setHomeCategory('series');
      await storage().setHomeCategory(null);

      expect(box.containsKey('home_category_filter'), isTrue);
      expect(box.get('home_category_filter'), isNull);
      expect(storage().getHomeCategory(), isNull);
    });

    test(
      'a download is item, episode and timestamp under its task id',
      () async {
        final item = MultimediaItem(
          title: 'Series 730',
          url: 'https://series.example.test/download/730',
          posterUrl: 'https://img.example.test/730.jpg',
          contentType: MultimediaContentType.series,
          tags: const ['Drama'],
          episodes: [
            Episode(
              name: 'Episode 1',
              url: 'https://series.example.test/download/730/1',
              season: 1,
              episode: 1,
            ),
          ],
        );
        await storage().saveDownloadMetadata(
          '3173094402',
          item,
          episode: item.episodes!.single,
        );
        await storage().saveDownloadMetadata('3173094403', item);

        final box = _box(V2StorageService.kDownloadMetadataBox);
        final withEpisode = Map<String, dynamic>.from(
          box.get('3173094402') as Map,
        );
        expect(
          withEpisode.keys,
          unorderedEquals(['item', 'episode', 'timestamp']),
        );
        expect(withEpisode['timestamp'], isA<int>());
        expect(
          withEpisode['item'],
          item.toJson(),
          reason: 'the whole item is stored',
        );
        expect(withEpisode['episode'], item.episodes!.single.toJson());
        expect(
          Map<String, dynamic>.from(box.get('3173094403') as Map)['episode'],
          isNull,
        );

        await storage().removeDownloadMetadata('3173094402');
        expect(box.containsKey('3173094402'), isFalse);
      },
    );

    test('episode marks are one JSON map in the settings box, keyed by a '
        'sha256 of the title and the episode', () async {
      const main = 'https://series.example.test/show/740';
      final numbered = Episode(
        name: 'Episode 2',
        url: '$main/watch/2',
        season: 1,
        episode: 2,
        dubStatus: DubStatus.dubbed,
      );
      final unnumbered = Episode(name: 'Special', url: '$main/watch/special');
      final repository = h.container.read(episodeWatchRepositoryProvider);
      await repository.setWatched(main, numbered, true);
      await repository.setWatched(main, unnumbered, false);

      final stored = jsonDecode(
        _box(V2StorageService.kSettingsBox).get('episode_watch_overrides_v1')
            as String,
      );
      expect(stored, {
        sha256.convert(utf8.encode('$main|1:2:dubbed')).toString(): true,
        sha256
                .convert(utf8.encode('$main|$main/watch/special:Special:none'))
                .toString():
            false,
      });
    });

    test('the Hive backend still writes v2\'s JSON string', () async {
      await storage().setEpisodeWatchOverrides({'k1': true});

      expect(jsonDecode(storage().getString('episode_watch_overrides_v1')!), {
        'k1': true,
      });
    });
  });

  group('the episode marks V2StorageService keeps decoded', () {
    const key = 'episode_watch_overrides_v1';
    late HiveHarness h;

    setUp(() async {
      h = await HiveHarness.open();
    });
    tearDown(() async {
      await h.close();
    });

    V2StorageService storage() => h.storage;

    test('a mark can be read as soon as its write is issued, and is kept '
        'once it lands', () async {
      final write = storage().setEpisodeWatchOverrides({'k1': true});
      expect(
        storage().getEpisodeWatchOverride('k1'),
        isTrue,
        reason: 'the marks change as the write is issued, as in v2',
      );

      await write;
      expect(_box(V2StorageService.kSettingsBox).get(key), '{"k1":true}');
      expect(storage().getEpisodeWatchOverride('k1'), isTrue);
    });

    test('with writes overlapping, every mark issued is readable while the '
        'others land', () async {
      final first = storage().setEpisodeWatchOverrides({'k1': true});
      final second = storage().setEpisodeWatchOverrides({'k2': true});

      // The first has landed. The second is still being written, and its mark
      // must not go missing from the answers in the meantime.
      await first;
      expect(storage().getEpisodeWatchOverride('k1'), isTrue);
      expect(storage().getEpisodeWatchOverride('k2'), isTrue);

      await second;
      expect(storage().getEpisodeWatchOverride('k1'), isTrue);
      expect(storage().getEpisodeWatchOverride('k2'), isTrue);
      expect(
        jsonDecode(_box(V2StorageService.kSettingsBox).get(key) as String),
        {'k1': true, 'k2': true},
      );
    });

    test('they are decoded once, and a write to another key leaves them '
        'alone', () async {
      final box = _box(V2StorageService.kSettingsBox);
      await box.put(key, jsonEncode({'k1': true}));
      expect(storage().getEpisodeWatchOverride('k1'), isTrue);

      // A write behind the service's back goes unseen: the marks were decoded
      // by the read above, and nothing has asked for them to be read again.
      await box.put(key, jsonEncode({'k1': false}));
      expect(storage().getEpisodeWatchOverride('k1'), isTrue);

      await storage().setString('some_other_key', 'a value');
      await storage().remove('some_other_key');
      expect(storage().getEpisodeWatchOverride('k1'), isTrue);
    });

    test('they stay decoded across their own writes', () async {
      await storage().setEpisodeWatchOverrides({'k1': true});
      await storage().setEpisodeWatchOverrides({'k2': false});

      // A write behind the service's back goes unseen: the marks it holds are
      // not decoded again after a write of its own.
      await _box(V2StorageService.kSettingsBox)
          .put(key, jsonEncode({'k1': false, 'k2': true}));
      expect(storage().getEpisodeWatchOverride('k1'), isTrue);
      expect(storage().getEpisodeWatchOverride('k2'), isFalse);
    });

    test('a setString of their key is read back, not shadowed', () async {
      await storage().setEpisodeWatchOverrides({'k1': true});

      await storage().setString(key, jsonEncode({'k1': false, 'k2': true}));

      expect(storage().getEpisodeWatchOverride('k1'), isFalse);
      expect(storage().getEpisodeWatchOverride('k2'), isTrue);
    });

    for (final (how, write, landed)
        in <(String, Future<void> Function(V2StorageService), bool?)>[
          (
            'setString',
            (service) => service.setString(key, jsonEncode({'k1': false})),
            false,
          ),
          (
            'setString with null',
            (service) => service.setString(key, null),
            null,
          ),
          ('remove', (service) => service.remove(key), null),
        ]) {
      test('a $how of their key is read back as soon as it is issued, as the '
          'box answers it', () async {
        await storage().setEpisodeWatchOverrides({'k1': true});

        final pending = write(storage());
        // Hive answers with the new value from the moment `put` or `delete` is
        // called, and the marks must not say anything else while the write is
        // in flight.
        final raw = storage().getString(key);
        final inTheBox = raw == null ? null : (jsonDecode(raw) as Map)['k1'];
        expect(
          storage().getEpisodeWatchOverride('k1'),
          inTheBox,
          reason: 'the marks agree with the box while the write is in flight',
        );
        await pending;

        expect(storage().getEpisodeWatchOverride('k1'), landed);
      });
    }

    for (final (how, drop)
        in <(String, Future<void> Function(V2StorageService))>[
          ('remove', (service) => service.remove(key)),
          ('setString with null', (service) => service.setString(key, null)),
        ]) {
      test('$how takes them with their key, and a later write does not '
          'bring them back', () async {
        await storage().setEpisodeWatchOverrides({'k1': true});

        await drop(storage());
        expect(storage().getEpisodeWatchOverride('k1'), isNull);
        expect(_box(V2StorageService.kSettingsBox).containsKey(key), isFalse);

        await storage().setEpisodeWatchOverrides({'k2': false});
        expect(storage().getEpisodeWatchOverride('k1'), isNull);
        expect(storage().getEpisodeWatchOverride('k2'), isFalse);
      });
    }

    // What a key holds that v2 cannot read is no mark, as v2's repository
    // read it, and a write after it starts the marks over.
    for (final (what, stored) in <(String, String)>[
      ('an empty string', ''),
      ('malformed JSON', '{"k1": tru'),
      ('a JSON list', '[true, false]'),
      ('a JSON string', '"k1"'),
    ]) {
      test('$what is no marks', () async {
        await _box(V2StorageService.kSettingsBox).put(key, stored);
        expect(storage().getEpisodeWatchOverride('k1'), isNull);

        await storage().setEpisodeWatchOverrides({'k1': true});
        expect(storage().getEpisodeWatchOverride('k1'), isTrue);
        expect(jsonDecode(storage().getString(key)!), {
          'k1': true,
        }, reason: 'the unreadable value is replaced whole');
      });
    }

    test(
      'a value that is not true reads as unwatched, as v2 read it',
      () async {
        await _box(V2StorageService.kSettingsBox).put(
          key,
          jsonEncode({
            'yes': true,
            'no': false,
            'text': 'true',
            'number': 1,
            'nothing': null,
          }),
        );

        expect(storage().getEpisodeWatchOverride('yes'), isTrue);
        expect(storage().getEpisodeWatchOverride('no'), isFalse);
        expect(storage().getEpisodeWatchOverride('text'), isFalse);
        expect(storage().getEpisodeWatchOverride('number'), isFalse);
        expect(storage().getEpisodeWatchOverride('nothing'), isFalse);
        expect(storage().getEpisodeWatchOverride('absent'), isNull);
      },
    );
  });
}
