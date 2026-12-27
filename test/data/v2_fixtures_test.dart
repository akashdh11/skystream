// Writing the three big shapes in setUpAll takes seconds, and more on a busy
// machine: the default 30 seconds is too close.
@Timeout(Duration(minutes: 2))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_test/sky_test.dart';

import '../support/v2/v2_storage_service.dart';
import 'v2_fixtures.dart';

const List<String> _boxNames = [
  'library_box',
  'settings_box',
  'extension_data_box',
  'download_metadata_box',
  'history_box',
];

/// The seven settings keys that no v2 code reads any more.
const List<String> _deadKeys = [
  'player_readahead',
  'player_hdr_mode',
  'player_hdr_compute_peak',
  'player_hdr_target_peak',
  'player_tone_map',
  'player_inverse_tone_map',
  'player_network_buffer_mb',
];

void main() {
  late Directory dir;

  // The big shapes are written once for the file and copied for each test: a
  // write takes a second or two, because v2 puts each row with an await of its
  // own. The small ones are written in the test.
  final templates = <V2Shape, V2Template>{};
  late DateTime templatesWrittenFrom;
  late DateTime templatesWrittenTo;

  setUpAll(() async {
    templatesWrittenFrom = DateTime.now();
    for (final shape in [
      V2Shape.largeHistory,
      V2Shape.everything,
      V2Shape.partlyCorrupt,
    ]) {
      templates[shape] = await V2Template.write(shape);
    }
    templatesWrittenTo = DateTime.now();
  });

  tearDownAll(() {
    for (final template in templates.values) {
      template.delete();
    }
  });

  setUp(() {
    dir = Directory.systemTemp.createTempSync('v2_fixture_');
  });

  tearDown(() async {
    V2Fixture.restorePathProvider();
    try {
      await Hive.close();
    } finally {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    }
  });

  /// A directory of its own for a test that needs a second one.
  Directory another() {
    final other = Directory.systemTemp.createTempSync('v2_fixture_other_');
    addTearDown(() {
      if (other.existsSync()) other.deleteSync(recursive: true);
    });
    return other;
  }

  /// v2's own `V2StorageService` over the directory path_provider points at.
  Future<V2StorageService> openV2() async {
    final storage = V2StorageService();
    await storage.init();
    return storage;
  }

  File boxFile(String name, [Directory? inDir]) =>
      File('${(inDir ?? dir).path}/$name.hive');

  /// The key v2 gives a URL in its history and library boxes.
  String keyOf(String url) =>
      url.length <= 250 ? url : md5.convert(utf8.encode(url)).toString();

  test('v2 reads back what the fixture wrote', () async {
    final f = await V2Fixture.write(dir, V2Shape.everything);
    final storage = V2StorageService();
    await storage.init(); // same mocked directory
    expect(storage.getWatchHistory(), hasLength(f.expect.titles));
    expect(storage.getLibraryItems(), hasLength(f.expect.bookmarks));
    expect(storage.getDownloadConcurrency(), f.expect.downloadConcurrency);
    expect(
      storage.getEpisodePosition(f.expect.sampleEpisodeUrl),
      f.expect.sampleEpisodePosition,
    );
    await Hive.close();
  });

  group('largeHistory', () {
    test('is 5,000 rows: 195 movies, 300 series, 5 other titles, 4,499 episode '
        'rows and an orphan', () async {
      final f = await templates[V2Shape.largeHistory]!.copyTo(dir);
      await openV2();
      final box = Hive.box<dynamic>('history_box');

      expect(box.length, 5000);
      final rows = {
        for (final key in box.keys.cast<String>())
          key: Map<String, dynamic>.from(box.get(key) as Map),
      };
      final titleRows = rows.entries
          .where((e) => !e.key.startsWith('EP_'))
          .toList();
      final episodeRows = rows.entries
          .where((e) => e.key.startsWith('EP_'))
          .toList();
      expect(titleRows, hasLength(500));
      expect(episodeRows, hasLength(4500));
      expect(
        titleRows.where((e) => e.value['contentType'] == 'movie'),
        hasLength(195),
      );
      expect(
        titleRows.where(
          (e) =>
              e.value['contentType'] == 'series' ||
              e.value['contentType'] == 'anime',
        ),
        hasLength(300),
      );
      expect(
        titleRows.where((e) => e.value['contentType'] == 'anime'),
        isNotEmpty,
        reason: 'v2 saves an episode row for anime too',
      );
      expect(
        titleRows.where((e) => e.value['contentType'] == 'other'),
        hasLength(5),
      );

      // Some rows lack what a provider did not give: the stream was not
      // resolved yet, the episode has no title or picture of its own.
      for (final field in [
        'lastStreamUrl',
        'episodeTitle',
        'episodePosterUrl',
      ]) {
        expect(
          episodeRows.where((e) => e.value[field] == null),
          isNotEmpty,
          reason: field,
        );
        expect(episodeRows.where((e) => e.value[field] != null), isNotEmpty);
      }

      // Every row is the 21 fields v2's saveProgress writes.
      const fields = {
        'title',
        'url',
        'posterUrl',
        'bannerUrl',
        'description',
        'contentType',
        'provider',
        'tmdbId',
        'imdbId',
        'source',
        'addonUrl',
        'addonType',
        'position',
        'duration',
        'lastStreamUrl',
        'lastEpisodeUrl',
        'season',
        'episode',
        'episodeTitle',
        'episodePosterUrl',
        'timestamp',
      };
      for (final row in rows.values) {
        expect(row.keys.toSet(), fields);
      }

      // One episode row has no title row: v2 deleted the title, not the
      // episode.
      final titleUrls = {for (final e in titleRows) e.value['url']};
      final orphans = episodeRows
          .where((e) => !titleUrls.contains(e.value['url']))
          .toList();
      expect(orphans, hasLength(1));
      final orphanTitle = orphans.single.value['url'] as String;
      expect(box.containsKey(orphanTitle), isFalse);
      expect(f.expect.allTitleUrls, isNot(contains(orphanTitle)));
      expect(
        f.expect.allEpisodes.where((e) => e.titleUrl == orphanTitle),
        hasLength(1),
      );

      expect(f.expect.titles, 500);
      expect(f.expect.episodes, 4500);
      expect(f.expect.bookmarks, 0);
      expect(f.expect.taskIds, isEmpty);
    });

    test(
      'has ten URLs over 250 characters, which v2 keys by their md5, and two '
      'of exactly 250, which it does not',
      () async {
        final f = await templates[V2Shape.largeHistory]!.copyTo(dir);
        await openV2();
        final box = Hive.box<dynamic>('history_box');

        final urls = {
          ...f.expect.allTitleUrls,
          ...f.expect.allEpisodes.map((e) => e.url),
        };
        final long = urls.where((u) => u.length > 250).toList();
        expect(long, hasLength(10));
        expect(
          f.expect.allTitleUrls.where((u) => u.length > 250),
          isNotEmpty,
          reason: 'a title under a long URL',
        );
        expect(
          f.expect.allEpisodes.where((e) => e.url.length > 250),
          isNotEmpty,
          reason: 'an episode under a long URL',
        );
        for (final url in long) {
          final hashed = md5.convert(utf8.encode(url)).toString();
          final inBox =
              box.containsKey(hashed) || box.containsKey('EP_$hashed');
          expect(inBox, isTrue, reason: 'the md5 of ${url.length} characters');
          expect(box.containsKey(url) || box.containsKey('EP_$url'), isFalse);
        }
        final edge = urls.where((u) => u.length == 250).toList();
        expect(edge, hasLength(2));
        for (final url in edge) {
          expect(box.containsKey(url) || box.containsKey('EP_$url'), isTrue);
        }
        // Hive refuses a key over 255 characters, and every key fits.
        expect(
          box.keys.cast<String>().map((k) => k.length),
          everyElement(lessThanOrEqualTo(255)),
        );
      },
    );

    test('is what V2Expect says, row by row', () async {
      final f = await templates[V2Shape.largeHistory]!.copyTo(dir);
      final storage = await openV2();
      final box = Hive.box<dynamic>('history_box');

      final history = storage.getWatchHistory();
      expect(history, hasLength(f.expect.titles));
      expect(
        history.map((row) => row['url']).toList()..sort(),
        [...f.expect.allTitleUrls]..sort(),
      );
      expect(f.expect.allTitleUrls.toSet(), hasLength(f.expect.titles));
      expect(f.expect.allEpisodes, hasLength(f.expect.episodes));
      expect(
        f.expect.allEpisodes.map((e) => e.url).toSet(),
        hasLength(f.expect.episodes),
        reason: 'an episode URL is one row',
      );
      for (final e in f.expect.allEpisodes) {
        final row = box.get('EP_${keyOf(e.url)}') as Map;
        expect(row['url'], e.titleUrl);
        expect(row['lastEpisodeUrl'], e.url);
        expect(row['season'], e.season);
        expect(row['episode'], e.episode);
        expect(storage.getEpisodePosition(e.url), greaterThan(0));
      }
      for (final url in f.expect.allTitleUrls) {
        expect(storage.getDuration(url), greaterThan(0), reason: url);
      }
      // Twelve series come from a provider that numbers no episode. v2's player
      // saves such an episode as season 0, episode 0 (Episode's defaults): ten
      // series are so, and two were saved with no numbers at all.
      final zeroed = f.expect.allEpisodes
          .where((e) => e.season == 0 && e.episode == 0)
          .toList();
      final nulled = f.expect.allEpisodes
          .where((e) => e.season == null && e.episode == null)
          .toList();
      expect({for (final e in zeroed) e.titleUrl}, hasLength(10));
      expect({for (final e in nulled) e.titleUrl}, hasLength(2));
      expect(
        f.expect.allEpisodes.where((e) => (e.season ?? 0) > 0),
        isNotEmpty,
        reason: 'the rest are numbered',
      );
      expect(
        f.expect.allEpisodes.where(
          (e) => (e.season == null) != (e.episode == null),
        ),
        isEmpty,
        reason: 'a row has both numbers or neither',
      );
    });

    test('has a sample episode whose position is not its title row\'s', () async {
      final f = await templates[V2Shape.largeHistory]!.copyTo(dir);
      final storage = await openV2();

      final sample = f.expect.allEpisodes.singleWhere(
        (e) => e.url == f.expect.sampleEpisodeUrl,
      );
      expect(f.expect.sampleEpisodePosition, greaterThan(0));
      expect(
        storage.getEpisodePosition(sample.url),
        f.expect.sampleEpisodePosition,
      );
      // The title row has moved on to a later episode, so a read that fell back
      // to it would answer something else.
      expect(
        storage.getPosition(sample.titleUrl),
        isNot(f.expect.sampleEpisodePosition),
      );
      expect(storage.getLastEpisodeUrl(sample.titleUrl), isNot(sample.url));
      expect(
        storage.getEpisodePosition(
          sample.url,
          mainUrl: sample.titleUrl,
          season: sample.season,
          episode: sample.episode,
        ),
        f.expect.sampleEpisodePosition,
        reason: 'its own row answers before the title row is asked',
      );
    });

    test('has probes of v2\'s title-row fallback: the ones whose numbers match the '
        'title row read it, the rest read 0', () async {
      final f = await templates[V2Shape.largeHistory]!.copyTo(dir);
      final storage = await openV2();
      final box = Hive.box<dynamic>('history_box');
      final titles = {
        for (final row in storage.getWatchHistory()) row['url'] as String: row,
      };

      // What v2's recorder saves for content that is not a series: the season
      // and episode of what was played, and no episode URL, so a title row and
      // no episode row.
      final others = titles.values
          .where((row) => row['contentType'] == 'other')
          .toList();
      expect(others, hasLength(5));
      for (final row in others) {
        expect(row['season'], isNotNull);
        expect(row['episode'], isNotNull);
        expect(row['lastEpisodeUrl'], isNull);
        expect(row['position'], greaterThan(0));
        expect(row['duration'], greaterThan(0));
        expect(
          box.keys.cast<String>().where(
            (k) =>
                k.startsWith('EP_') && (box.get(k) as Map)['url'] == row['url'],
          ),
          isEmpty,
          reason: 'no episode row for ${row['url']}',
        );
      }

      var matching = 0;
      var mismatching = 0;
      for (final probe in f.expect.fallbackProbes) {
        final title = titles[probe.titleUrl]!;
        expect(box.containsKey('EP_${keyOf(probe.url)}'), isFalse);
        final position = storage.getEpisodePosition(
          probe.url,
          mainUrl: probe.titleUrl,
          season: probe.season,
          episode: probe.episode,
        );
        final duration = storage.getEpisodeDuration(
          probe.url,
          mainUrl: probe.titleUrl,
          season: probe.season,
          episode: probe.episode,
        );
        final sameNumbers =
            probe.season != null &&
            probe.episode != null &&
            title['season'] == probe.season &&
            title['episode'] == probe.episode;
        if (sameNumbers) {
          matching++;
          expect(position, title['position'], reason: probe.url);
          expect(duration, title['duration'], reason: probe.url);
          expect(position, greaterThan(0));
          expect(duration, greaterThan(0));
        } else {
          mismatching++;
          expect(position, 0, reason: probe.url);
          expect(duration, 0, reason: probe.url);
        }
        // Without the numbers there is no fallback, whatever the title row.
        expect(storage.getEpisodePosition(probe.url), 0);
        expect(storage.getEpisodeDuration(probe.url), 0);
        expect(
          storage.getEpisodePosition(probe.url, mainUrl: probe.titleUrl),
          0,
        );
      }
      // Five other titles each have a probe that matches and two that do not,
      // and one has an unnumbered probe that does not either. Of series: the
      // one on its last episode has a match and a mismatch, the one that
      // numbers none a match, and the one saved with none a mismatch.
      expect(f.expect.fallbackProbes, hasLength(20));
      expect(f.expect.fallbackProbes.map((p) => p.url).toSet(), hasLength(20));
      expect(matching, 7);
      expect(mismatching, 13);
    });

    test(
      'is stamped with the time it was written: v2 reads the clock',
      () async {
        await templates[V2Shape.largeHistory]!.copyTo(dir);
        final storage = await openV2();

        final stamps = [
          for (final row in storage.getWatchHistory()) row['timestamp'] as int,
        ];
        expect(
          stamps,
          everyElement(
            inInclusiveRange(
              templatesWrittenFrom.millisecondsSinceEpoch,
              templatesWrittenTo.millisecondsSinceEpoch,
            ),
          ),
        );
      },
    );
  });

  group('bookmarks', () {
    test(
      'is 120 bookmarks, three of them under URLs over 250 characters',
      () async {
        final f = await V2Fixture.write(dir, V2Shape.bookmarks);
        final storage = await openV2();
        final box = Hive.box<dynamic>('library_box');

        final items = storage.getLibraryItems();
        expect(f.expect.bookmarks, 120);
        expect(items, hasLength(120));
        expect(items.map((i) => i.url).toSet(), hasLength(120));
        expect(items.where((i) => i.url.length > 250), hasLength(3));
        for (final item in items) {
          expect(box.containsKey(keyOf(item.url)), isTrue);
        }
        expect(
          box.keys.cast<String>().where((k) => !k.contains('/')),
          hasLength(3),
          reason: 'the three long ones are keyed by their md5',
        );
        expect(items.map((i) => i.contentType).toSet(), {
          MultimediaContentType.movie,
          MultimediaContentType.series,
          MultimediaContentType.anime,
        });
        expect(f.expect.titles, 0);
        expect(f.expect.episodes, 0);
        expect(f.expect.allTitleUrls, isEmpty);
        expect(f.expect.downloadConcurrency, 3, reason: 'v2\'s default');
      },
    );
  });

  group('downloads', () {
    test('is 40 records over 12 titles, each with the whole item', () async {
      final before = DateTime.now().millisecondsSinceEpoch;
      final f = await V2Fixture.write(dir, V2Shape.downloads);
      final after = DateTime.now().millisecondsSinceEpoch;
      final storage = await openV2();

      expect(f.expect.taskIds, hasLength(40));
      expect(f.expect.taskIds.toSet(), hasLength(40));
      final byTitle = <String, List<MultimediaItem>>{};
      final episodeCountsByTitle = <String, Set<int>>{};
      final pairs = <String>[];
      for (final id in f.expect.taskIds) {
        final record = await storage.getDownloadMetadata(id);
        expect(record, isNotNull, reason: id);
        expect(
          record!['timestamp'],
          isA<int>().having(
            (t) => t,
            'in the write',
            inInclusiveRange(before, after),
          ),
        );
        // Read as v2's downloads list read a record
        // (`downloads_provider.dart` at f5523ae0).
        final item = MultimediaItem.fromJson(
          Map<String, dynamic>.from(record['item'] as Map),
        );
        final episodeJson = record['episode'];
        final episode = episodeJson == null
            ? null
            : Episode.fromJson(Map<String, dynamic>.from(episodeJson as Map));

        expect(item.cast, isNotEmpty);
        expect(
          item.cast!.any((a) => a.voiceActor != null),
          item.contentType == MultimediaContentType.anime,
        );
        expect(item.trailers, isNotEmpty);
        expect(item.streams, isNotEmpty);
        expect(
          item.streams!.any((s) => s.subtitles?.isNotEmpty ?? false),
          isTrue,
        );
        expect(item.streams!.any((s) => s.drmKey != null), isTrue);
        expect(item.recommendations, isNotEmpty);
        expect(item.headers, isNotEmpty);
        expect(item.syncData, isNotEmpty);
        expect(item.tags, isNotEmpty);
        if (item.contentType == MultimediaContentType.movie) {
          expect(episode, isNull);
          expect(item.episodes, anyOf(isNull, isEmpty));
        } else {
          expect(item.seasonNames, isNotEmpty);
          expect(episode, isNotNull);
          expect(item.episodes, isNotEmpty);
          expect(item.episodes, contains(episode));
          pairs.add('${item.url} ${episode!.url}');
        }
        byTitle.putIfAbsent(item.url, () => []).add(item);
        episodeCountsByTitle
            .putIfAbsent(item.url, () => {})
            .add(item.episodes?.length ?? 0);
      }

      expect(byTitle, hasLength(12));
      expect(
        byTitle.values.map((items) => items.length).toList()..sort(),
        [1, 1, 1, 9, 6, 5, 4, 4, 3, 2, 2, 2]..sort(),
      );
      expect(
        byTitle.values.where(
          (items) => items.first.contentType == MultimediaContentType.movie,
        ),
        hasLength(3),
      );
      expect(
        episodeCountsByTitle.values.where((counts) => counts.length > 1),
        hasLength(1),
        reason: 'one show gained a season between two of its downloads',
      );
      expect(
        pairs.length - pairs.toSet().length,
        1,
        reason: 'one episode downloaded twice',
      );
    });
  });

  group('settings', () {
    test('writes every PrefKeys key but v3\'s own with a value that is not '
        'the default', () async {
      await V2Fixture.write(dir, V2Shape.settings);
      final storage = await openV2();

      // v3's own keys are preferences that settings_box never held: the
      // importer's four markers, whether the install has started before,
      // start-up's last device facts (Ruling P1), the four extension
      // switches, which v2 kept in its legacy SharedPreferences, whether
      // Stremio's Cinemeta helps, which v2 never asked (plan 6G, 6G-R7), the
      // name of the provider Home shows (plan 3D, Ruling 3D-9), whether Home
      // last showed the synced row (plan 3H, Ruling 3H-10), Explore's mode and
      // Anime mode's title language (plan 3F, Ruling 3F-8), DNS over HTTPS,
      // which v2 kept in its legacy SharedPreferences (plan 6B, Ruling 6B-R11),
      // what the new player and its engines keep, which v2 never asked (plans
      // NP-08 and NP-07), the last look for a newer version with what it found
      // (plan 6F), debrid's mark (plan 6G, R14), the phone remote's switch,
      // the sync's two notes (batch 1), and Discord's switch (batch 2).
      final v3Own = {
        PrefKeys.v2ImportVersion.name,
        PrefKeys.v2ImportInterruptedLaunches.name,
        PrefKeys.v2SettingsBrought.name,
        PrefKeys.v2ImportTold.name,
        PrefKeys.hasLaunched.name,
        PrefKeys.openProfile.name,
        PrefKeys.profilesToErase.name,
        PrefKeys.lastDeviceIsTv.name,
        PrefKeys.lastDeviceIsDesktopOs.name,
        PrefKeys.lastDeviceTotalRamMb.name,
        PrefKeys.cloudStreamEnabled.name,
        PrefKeys.nuvioEnabled.name,
        PrefKeys.cloudStreamHomeProvider.name,
        PrefKeys.nuvioTmdbApiKey.name,
        PrefKeys.stremioCinemetaHelps.name,
        PrefKeys.activeProviderName.name,
        PrefKeys.homeSyncedRowShown.name,
        PrefKeys.exploreMode.name,
        PrefKeys.exploreAnimeTitleLanguage.name,
        PrefKeys.dohEnabled.name,
        PrefKeys.dohProvider.name,
        PrefKeys.dohCustomUrl.name,
        PrefKeys.debridMark.name,
        PrefKeys.phoneRemote.name,
        PrefKeys.discordStatus.name,
        PrefKeys.playerAutoplayNext.name,
        PrefKeys.playerAudioDelays.name,
        PrefKeys.playerKnownServers.name,
        PrefKeys.playerKnownChannels.name,
        PrefKeys.playerSubtitleSearchLanguages.name,
        PrefKeys.playerStyledSubtitlesMine.name,
        PrefKeys.playerSubtitleLanguage.name,
        PrefKeys.playerSeekPictures.name,
        PrefKeys.playerStatsOverlay.name,
        PrefKeys.updateCheckedAt.name,
        PrefKeys.updateFoundTag.name,
        PrefKeys.syncState.name,
        PrefKeys.syncServer.name,
        PrefKeys.extensionsWanted.name,
        PrefKeys.playerBufferSeconds.name,
        PrefKeys.playerDecoderMode.name,
        PrefKeys.playerAudioPassthrough.name,
        PrefKeys.playerToneMapping.name,
        PrefKeys.playerDeinterlace.name,
        PrefKeys.playerNightMode.name,
        PrefKeys.playerBackgroundAudio.name,
        PrefKeys.partyName.name,
        PrefKeys.skipFiller.name,
        PrefKeys.forYou.name,
        PrefKeys.forYouNot.name,
      };
      final keys = PrefKeys.all
          .where((key) => !v3Own.contains(key.name))
          .toList();
      expect(keys, hasLength(58));
      for (final key in keys) {
        final value = storage.getPlayerSetting<Object>(key.name);
        expect(value, isNotNull, reason: key.name);
        expect(value, isNot(key.defaultValue), reason: key.name);
      }

      // Nothing else is in the box but what the shape lists: v2's own
      // sub-stores, the custom base URLs, the tokens, v2.9.1's switch for a part
      // of its player that is gone, where its titles stand, and the dead keys.
      final box = Hive.box<dynamic>('settings_box');
      expect(box.keys.cast<String>().toSet(), {
        ...keys.map((key) => key.name),
        'custom_base_url_com.example.alpha',
        'custom_base_url_com.example.beta',
        'custom_base_url_com.example.gamma',
        'search_history',
        'episode_watch_overrides_v1',
        'tracking_sync_outbox_v1',
        'trakt_access_token',
        'simkl_access_token',
        'mal_access_token',
        'anilist_access_token',
        'dev_use_loader',
        'title_position',
        ..._deadKeys,
      });
      for (final name in v3Own) {
        expect(box.containsKey(name), isFalse, reason: name);
      }
    });

    test('writes the typed settings through v2\'s setters and V2Expect names them', () async {
      final f = await V2Fixture.write(dir, V2Shape.settings);
      final storage = await openV2();

      expect(storage.getThemeMode(), 'dark');
      expect(storage.getDownloadConcurrency(), 7);
      expect(f.expect.downloadConcurrency, 7);
      expect(storage.getDownloadChunks(), 4);
      expect(storage.getActiveProviderId(), 'sample.provider.alpha');
      // A ProviderType name: v2 reads any other word back as no filter.
      expect(storage.getHomeCategory(), 'series');
      expect(
        storage.getCustomBaseUrl('com.example.beta'),
        'https://beta.example.test:8443/api',
      );
      expect(storage.isWatchHistoryEnabled(), isFalse);
      expect(storage.getString('tmdb_api_key'), isNotEmpty);

      // The 37 player_* keys, episode_sort_ascending and the three custom base
      // URLs: what getPlayerSetting reads by name, and not the dead keys.
      expect(f.expect.playerKeys, hasLength(41));
      expect(
        f.expect.playerKeys.where((k) => k.startsWith('player_')),
        hasLength(37),
      );
      expect(f.expect.playerKeys, contains('episode_sort_ascending'));
      expect(
        f.expect.playerKeys.where((k) => k.startsWith('custom_base_url_')),
        hasLength(3),
      );
      expect(f.expect.playerKeys.toSet(), hasLength(41));
      for (final key in f.expect.playerKeys) {
        expect(storage.getPlayerSetting<Object>(key), isNotNull, reason: key);
        expect(_deadKeys, isNot(contains(key)));
      }
    });

    test('writes the search history as v2\'s provider writes it', () async {
      await V2Fixture.write(dir, V2Shape.settings);
      final history = (await openV2()).getSearchHistory();

      // 64 queries were typed, two more in other cases, and one of spaces.
      // Newest first; a repeat moves to the front with the casing just typed;
      // 50 are kept.
      expect(history, [
        'FIXTURE query 55',
        'fixture QUERY 40',
        for (var i = 64; i >= 15; i--)
          if (i != 55 && i != 40) 'Fixture query $i',
      ]);
      expect(history, hasLength(50));
      expect(history, everyElement(predicate<String>((q) => q == q.trim())));
      expect(
        history.map((q) => q.toLowerCase()).toSet(),
        hasLength(50),
        reason: 'no two differ only in case',
      );
    });

    test(
      'writes 300 episode-watch marks through setManyWatched, watched and not',
      () async {
        final f = await V2Fixture.write(dir, V2Shape.settings);
        final storage = await openV2();

        final marks = jsonDecode(
          storage.getString('episode_watch_overrides_v1')!,
        ) as Map<String, dynamic>;
        expect(marks, hasLength(300));
        expect(f.expect.overrideKeys, marks.keys.toList());
        expect(f.expect.overrideKeys.toSet(), hasLength(300));
        expect(marks.values.where((v) => v == true), hasLength(200));
        expect(marks.values.where((v) => v == false), hasLength(100));
        expect(
          marks.keys,
          everyElement(matches(RegExp(r'^[0-9a-f]{64}$'))),
          reason: 'sha256 keys',
        );
      },
    );

    test('writes a tracking outbox of four entries, as v2 kept them', () async {
      await V2Fixture.write(dir, V2Shape.settings);
      final storage = await openV2();

      final rows = [
        for (final row in jsonDecode(
          storage.getString('tracking_sync_outbox_v1')!,
        ) as List<dynamic>)
          row as Map<String, dynamic>,
      ];
      expect(rows.map((row) => row['op']), [
        'markWatched',
        'scrobbleStop',
        'markWatched',
        'scrobbleStop',
      ]);
      expect(rows.map((row) => row['key']).toSet(), hasLength(4));
      for (final row in rows) {
        expect(
          row.keys,
          unorderedEquals([
            'key',
            'op',
            'progress',
            'at',
            'attempts',
            'next',
            'delivered',
            'item',
            if (row['episode'] != null) 'episode',
          ]),
        );
        expect(
          (row['item'] as Map).keys,
          unorderedEquals([
            'title',
            'url',
            'type',
            'tmdbId',
            'imdbId',
            'syncData',
          ]),
        );
      }
      final film = rows[2];
      expect(film['episode'], isNull);
      expect((film['item'] as Map)['type'], 'movie');
    });

    test('writes four legacy plaintext tokens, the Trakt one named', () async {
      final f = await V2Fixture.write(dir, V2Shape.settings);
      final storage = await openV2();

      for (final key in [
        'trakt_access_token',
        'simkl_access_token',
        'mal_access_token',
        'anilist_access_token',
      ]) {
        expect(storage.getString(key), isNotEmpty, reason: key);
      }
      expect(f.expect.plaintextTrakt, isNotEmpty);
      expect(storage.getString('trakt_access_token'), f.expect.plaintextTrakt);
      expect(
        storage.getString('mal_access_token'),
        isNot(f.expect.plaintextTrakt),
      );
    });

    test('writes the seven dead keys, which v2 no longer reads', () async {
      await V2Fixture.write(dir, V2Shape.settings);
      final storage = await openV2();

      for (final key in _deadKeys) {
        expect(storage.getPlayerSetting<Object>(key), isNotNull, reason: key);
      }
      expect(_deadKeys, hasLength(7));
    });

    test('writes plugin data under every key form v2 uses', () async {
      final f = await V2Fixture.write(dir, V2Shape.settings);
      final storage = await openV2();

      expect(f.expect.extensionKeys, hasLength(11));
      expect(f.expect.extensionKeys.toSet(), hasLength(11));
      for (final key in f.expect.extensionKeys) {
        expect(storage.getExtensionData(key), isNotNull, reason: key);
      }
      final keys = f.expect.extensionKeys;
      expect(keys.where((k) => k.contains('::')), hasLength(5));
      expect(
        keys.where((k) => !k.contains('::') && k.contains(':')),
        hasLength(5),
      );
      expect(keys.where((k) => k.contains('_provider_enabled_')), hasLength(2));
      expect(keys.where((k) => !k.contains(':')), ['legacy_flat_key']);
      expect(storage.getExtensionData('com_example_alpha::empty'), '');
      expect(
        storage.getExtensionData('com_example_alpha::catalog_cache')!.length,
        greaterThan(16 * 1024),
      );
    });
  });

  group('empty and unused installs', () {
    test('emptyInstall is an empty directory', () async {
      final f = await V2Fixture.write(dir, V2Shape.emptyInstall);

      expect(dir.existsSync(), isTrue);
      expect(dir.listSync(), isEmpty);
      expect(await fingerprint(dir), isEmpty);
      expect(f.expect.titles, 0);
      expect(f.expect.episodes, 0);
      expect(f.expect.bookmarks, 0);
      expect(f.expect.downloadConcurrency, 3);
      expect(f.expect.sampleEpisodeUrl, '');
      expect(f.expect.plaintextTrakt, isNull);
      expect(f.expect.allTitleUrls, isEmpty);
      expect(f.expect.taskIds, isEmpty);
      expect(f.expect.fallbackProbes, isEmpty);
    });

    test('emptyInstall creates the directory when it is not there', () async {
      final missing = Directory('${dir.path}/not/yet');

      await V2Fixture.write(missing, V2Shape.emptyInstall);

      expect(missing.existsSync(), isTrue);
    });

    test('unusedInstall is the five boxes, empty', () async {
      final f = await V2Fixture.write(dir, V2Shape.unusedInstall);

      for (final name in _boxNames) {
        expect(boxFile(name).existsSync(), isTrue, reason: name);
        expect(boxFile(name).lengthSync(), 0, reason: name);
      }
      final storage = await openV2();
      expect(storage.getWatchHistory(), isEmpty);
      expect(storage.getLibraryItems(), isEmpty);
      expect(storage.getSearchHistory(), isEmpty);
      expect(f.expect.titles, 0);
      expect(f.expect.bookmarks, 0);
      expect(f.expect.sampleEpisodeUrl, '');
    });
  });

  group('partlyCorrupt', () {
    /// The keys a box holds after [frames] are replayed in order: a put adds
    /// its key and a frame with no value removes it.
    Set<String> replay(Uint8List bytes, Iterable<HiveFrame> frames) {
      final live = <String>{};
      for (final frame in frames) {
        final key = hiveFrameKey(bytes, frame);
        expect(key, isA<String>(), reason: 'v2 keys its boxes by strings');
        if (hiveFrameHasValue(bytes, frame)) {
          live.add(key as String);
        } else {
          live.remove(key);
        }
      }
      return live;
    }

    test('garbles history frame 1,200 and leaves its length', () async {
      await templates[V2Shape.partlyCorrupt]!.copyTo(dir);

      final bytes = boxFile('history_box').readAsBytesSync();
      final frames = hiveFrames(bytes);
      expect(
        frames.last.offset + frames.last.length,
        bytes.length,
        reason: 'every length field is whole, so the file walks to its end',
      );
      expect(frames.length, greaterThan(1200));
      expect(
        [
          for (var i = 0; i < frames.length; i++)
            if (!hiveFrameIsIntact(bytes, frames[i])) i,
        ],
        [1200],
      );
    });

    test('tears the tail of the library box', () async {
      final f = await templates[V2Shape.partlyCorrupt]!.copyTo(dir);

      final bytes = boxFile('library_box').readAsBytesSync();
      final frames = hiveFrames(bytes);
      expect(frames, hasLength(120 - 1));
      expect(f.expect.bookmarks, 119);
      expect(
        frames.last.offset + frames.last.length,
        lessThan(bytes.length),
        reason: 'what is left of the last frame follows the last whole one',
      );
      expect(frames.every((frame) => hiveFrameIsIntact(bytes, frame)), isTrue);
    });

    test(
      'adds one history_box.hive.corrupt-<ms> file and nothing else',
      () async {
        await templates[V2Shape.partlyCorrupt]!.copyTo(dir);

        final names = [
          for (final file in dir.listSync().whereType<File>())
            file.uri.pathSegments.last,
        ]..sort();
        expect(names.where((n) => n.contains('.corrupt-')), hasLength(1));
        expect(
          names.singleWhere((n) => n.contains('.corrupt-')),
          matches(RegExp(r'^history_box\.hive\.corrupt-\d+$')),
        );
        expect(names, [
          'download_metadata_box.hive',
          'download_metadata_box.lock',
          'extension_data_box.hive',
          'extension_data_box.lock',
          'history_box.hive',
          'history_box.hive.corrupt-1700000000000',
          'history_box.lock',
          'library_box.hive',
          'library_box.lock',
          'settings_box.hive',
          'settings_box.lock',
        ]);
      },
    );

    test('leaves the other three boxes whole', () async {
      await templates[V2Shape.partlyCorrupt]!.copyTo(dir);

      for (final name in [
        'settings_box',
        'extension_data_box',
        'download_metadata_box',
      ]) {
        final bytes = boxFile(name).readAsBytesSync();
        final frames = hiveFrames(bytes);
        expect(frames, isNotEmpty, reason: name);
        expect(frames.last.offset + frames.last.length, bytes.length);
        expect(
          frames.every((frame) => hiveFrameIsIntact(bytes, frame)),
          isTrue,
        );
      }
    });

    test('still starts v2, whose Hive cuts each damaged box where the damage '
        'is', () async {
      await templates[V2Shape.partlyCorrupt]!.copyTo(dir);
      final bytes = boxFile('history_box').readAsBytesSync();
      final before = replay(bytes, hiveFrames(bytes).take(1200));

      // Hive reports its crash recovery with print.
      final printed = <String>[];
      final storage = await runZoned(
        openV2,
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, line) => printed.add(line),
        ),
      );

      expect(
        printed.where((line) => line.contains('Recovering corrupted box')),
        hasLength(2),
        reason: 'the history box and the library box',
      );
      // Everything from frame 1,200 on is gone from v2's view: this is what the
      // importer's salvage improves on.
      expect(
        storage.getWatchHistory(),
        hasLength(before.where((k) => !k.startsWith('EP_')).length),
      );
      expect(Hive.box<dynamic>('history_box').length, before.length);
      expect(before.length, lessThan(5000));
      expect(storage.getLibraryItems(), hasLength(119));
      expect(storage.getDownloadConcurrency(), 7);
    });

    test('expects what the whole frames hold: one episode row less', () async {
      final f = await templates[V2Shape.partlyCorrupt]!.copyTo(dir);

      // Replay the frames that pass their checksum, the way a reader that
      // skips a bad frame does, and count what is left.
      final bytes = boxFile('history_box').readAsBytesSync();
      final live = replay(bytes, [
        for (final frame in hiveFrames(bytes))
          if (hiveFrameIsIntact(bytes, frame)) frame,
      ]);

      expect(
        live.where((k) => !k.startsWith('EP_')),
        hasLength(f.expect.titles),
      );
      expect(
        live.where((k) => k.startsWith('EP_')),
        hasLength(f.expect.episodes),
      );
      expect(f.expect.titles, 500);
      expect(f.expect.episodes, 4499);
      expect(f.expect.allTitleUrls, hasLength(500));
      expect(f.expect.allEpisodes, hasLength(4499));
      // Frame 1,200 is the first episode of series 71, as it was when the
      // history was checked by hand: the row the damage costs.
      final clean = {
        for (final e in templates[V2Shape.largeHistory]!.expect.allEpisodes)
          e.url,
      };
      final left = {for (final e in f.expect.allEpisodes) e.url};
      expect(clean.difference(left), {
        'https://series.example.test/show/071/watch/00',
      });
      expect(left.difference(clean), isEmpty);
      expect(
        f.expect.fallbackProbes,
        hasLength(20),
        reason: 'no title was lost',
      );
      for (final e in f.expect.allEpisodes) {
        expect(live, contains('EP_${keyOf(e.url)}'));
      }
      for (final url in f.expect.allTitleUrls) {
        expect(live, contains(keyOf(url)));
      }
      expect(live, contains('EP_${keyOf(f.expect.sampleEpisodeUrl)}'));
      // Everything else about the install is as it was.
      expect(f.expect.taskIds, hasLength(40));
      expect(f.expect.overrideKeys, hasLength(300));
      expect(f.expect.plaintextTrakt, isNotEmpty);
      expect(f.expect.downloadConcurrency, 7);
    });
  });

  group('everything', () {
    test('is the four shapes together', () async {
      final everything = templates[V2Shape.everything]!.expect;
      final history = templates[V2Shape.largeHistory]!.expect;
      final bookmarks = (await V2Fixture.write(
        another(),
        V2Shape.bookmarks,
      )).expect;
      final downloads = (await V2Fixture.write(
        another(),
        V2Shape.downloads,
      )).expect;
      final settings = (await V2Fixture.write(
        another(),
        V2Shape.settings,
      )).expect;

      expect(everything.titles, history.titles);
      expect(everything.episodes, history.episodes);
      expect(everything.allTitleUrls, history.allTitleUrls);
      expect(everything.allEpisodes, history.allEpisodes);
      expect(everything.fallbackProbes, history.fallbackProbes);
      expect(everything.sampleEpisodeUrl, history.sampleEpisodeUrl);
      expect(everything.sampleEpisodePosition, history.sampleEpisodePosition);
      expect(everything.bookmarks, bookmarks.bookmarks);
      expect(everything.taskIds, downloads.taskIds);
      expect(everything.downloadConcurrency, settings.downloadConcurrency);
      expect(everything.plaintextTrakt, settings.plaintextTrakt);
      expect(everything.playerKeys, settings.playerKeys);
      expect(everything.extensionKeys, settings.extensionKeys);
      expect(everything.overrideKeys, settings.overrideKeys);
    });

    test('reads back through v2 box by box', () async {
      final f = await templates[V2Shape.everything]!.copyTo(dir);
      final storage = await openV2();

      expect(Hive.box<dynamic>('history_box').length, 5000);
      expect(
        Hive.box<dynamic>('history_box').length,
        f.expect.titles + f.expect.episodes,
      );
      expect(Hive.box<dynamic>('library_box').length, 120);
      expect(Hive.box<dynamic>('download_metadata_box').length, 40);
      expect(Hive.box<dynamic>('settings_box').length, 77);
      expect(Hive.box<dynamic>('extension_data_box').length, 11);
      expect(storage.getWatchHistory(), hasLength(f.expect.titles));
      expect(storage.getLibraryItems(), hasLength(f.expect.bookmarks));
      for (final id in f.expect.taskIds) {
        expect(await storage.getDownloadMetadata(id), isNotNull);
      }
    });

    test('names no host but *.example.test', () async {
      await templates[V2Shape.everything]!.copyTo(dir);
      await openV2();

      final urls = <String>{};
      final url = RegExp(
        r'''[a-z][a-z0-9+.-]*://[^\s"'<>]+''',
        caseSensitive: false,
      );
      void walk(Object? value) {
        switch (value) {
          case String():
            urls.addAll(url.allMatches(value).map((m) => m.group(0)!));
          case Map():
            for (final entry in value.entries) {
              walk(entry.key);
              walk(entry.value);
            }
          case Iterable():
            value.forEach(walk);
        }
      }

      for (final name in _boxNames) {
        final box = Hive.box<dynamic>(name);
        for (final key in box.keys) {
          walk(key);
          walk(box.get(key));
        }
      }

      expect(urls.length, greaterThan(1000));
      final hosts = {for (final u in urls) Uri.parse(u).host};
      expect(hosts.where((h) => !h.endsWith('.example.test')), isEmpty);
      expect({for (final u in urls) Uri.parse(u).scheme}, {'http', 'https'});
    });
  });

  group('extension state', () {
    test('leaves only the extension folders in the directory, and every '
        'address on an example.test host', () async {
      await V2Fixture.write(dir, V2Shape.unusedInstall);
      final boxesBefore = {
        for (final e in dir.listSync())
          e.uri.pathSegments.where((s) => s.isNotEmpty).last,
      };

      await V2ExtensionFixture.write(dir);

      final after = {
        for (final e in dir.listSync())
          e.uri.pathSegments.where((s) => s.isNotEmpty).last,
      };
      expect(after.difference(boxesBefore), {'extensions'});
      expect(
        {
          for (final e in Directory('${dir.path}/extensions').listSync())
            e.uri.pathSegments.where((s) => s.isNotEmpty).last,
        },
        {'plugin', 'cloudstream'},
      );

      final texts = <String>[
        for (final e in dir.listSync(recursive: true))
          if (e is File && e.path.contains('extensions'))
            if (!e.path.endsWith('.cs3')) e.readAsStringSync(),
        for (final value in (await V2ExtensionFixture.snapshot()).values)
          ...switch (value) {
            final List<Object?> l => l.map((e) => '$e'),
            final other => ['$other'],
          },
      ];
      final url = RegExp(r'https?://[^/\s"\\?#]+');
      final hosts = {
        for (final t in texts)
          for (final m in url.allMatches(t)) Uri.parse(m.group(0)!).host,
      };
      expect(hosts, isNotEmpty);
      expect(hosts.where((h) => !h.endsWith('.example.test')), isEmpty);
    });

    test('a second write starts from an empty store', () async {
      await V2ExtensionFixture.write(dir);
      final first = await V2ExtensionFixture.snapshot();
      final again = another();

      await V2ExtensionFixture.write(again);

      final second = await V2ExtensionFixture.snapshot();
      expect(second.keys.toSet(), first.keys.toSet());
      expect(
        (await getApplicationSupportDirectory()).path,
        again.path,
        reason: 'the plugins went where path_provider pointed',
      );
      expect(
        Directory('${again.path}/extensions/plugin').listSync(),
        hasLength(3),
      );
    });
  });

  group('isolation', () {
    test('write closes Hive, leaves a lock beside each box and the mock on the directory', () async {
      await V2Fixture.write(dir, V2Shape.unusedInstall);

      for (final name in _boxNames) {
        expect(Hive.isBoxOpen(name), isFalse, reason: name);
        expect(
          File('${dir.path}/$name.lock').existsSync(),
          isTrue,
          reason: 'the lock a killed app leaves',
        );
      }
      expect((await getApplicationSupportDirectory()).path, dir.path);
    });

    test('mockPathProvider takes the mock away itself when the test ends', () async {
      // Registered before the mock, so it runs after the restore that
      // mockPathProvider registers, and before the tearDown above, which would
      // restore as well.
      addTearDown(() async {
        await expectLater(
          getApplicationSupportDirectory(),
          throwsA(isA<MissingPluginException>()),
          reason: 'a test that forgot restorePathProvider cannot leak the mock',
        );
      });

      V2Fixture.mockPathProvider(dir);

      expect((await getApplicationSupportDirectory()).path, dir.path);
    });

    test('mockPathProvider outside a test registers nothing and does not throw', () async {
      // Zone.root has no running test, so addTearDown has nowhere to register.
      Zone.root.run(() => V2Fixture.mockPathProvider(dir));

      expect((await getApplicationSupportDirectory()).path, dir.path);
      V2Fixture.restorePathProvider();
    });

    test('restorePathProvider takes the mock away', () async {
      await V2Fixture.write(dir, V2Shape.emptyInstall);
      V2Fixture.restorePathProvider();

      await expectLater(
        getApplicationSupportDirectory(),
        throwsA(isA<MissingPluginException>()),
      );
    });

    test(
      'a second write does not land in boxes the first test left open',
      () async {
        final first = another();
        await V2Fixture.write(first, V2Shape.bookmarks);
        final storage = await openV2(); // v2 holds first's boxes open
        expect(storage.getLibraryItems(), hasLength(120));

        await V2Fixture.write(dir, V2Shape.downloads);

        expect(boxFile('library_box').lengthSync(), 0);
        expect(boxFile('download_metadata_box').lengthSync(), greaterThan(0));
        expect(boxFile('download_metadata_box', first).lengthSync(), 0);
        expect(Hive.isBoxOpen('library_box'), isFalse);
      },
    );

    test(
      'a template copy is the test\'s own and leaves path_provider on it',
      () async {
        final template = await V2Template.write(V2Shape.bookmarks);
        addTearDown(template.delete);
        await expectLater(
          getApplicationSupportDirectory(),
          throwsA(isA<MissingPluginException>()),
          reason: 'writing a template leaves no mock',
        );

        final copy = another();
        final f1 = await template.copyTo(dir);
        final f2 = await template.copyTo(copy);

        expect((await getApplicationSupportDirectory()).path, copy.path);
        expect(f1.expect.bookmarks, 120);
        expect(f2.expect.bookmarks, template.expect.bookmarks);
        // Changing one copy leaves the other, and the template, as they were.
        final original = boxFile('library_box', copy).readAsBytesSync();
        expect(boxFile('library_box').readAsBytesSync(), original);
        boxFile('library_box').writeAsBytesSync(const [0]);
        expect(boxFile('library_box', copy).readAsBytesSync(), original);
        final third = another();
        await template.copyTo(third);
        expect(boxFile('library_box', third).readAsBytesSync(), original);
      },
    );
  });
}
