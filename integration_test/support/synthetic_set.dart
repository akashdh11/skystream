/// The synthetic extensions the suites and the memory run size at will (plan
/// 2K, Task 2K-2; Rulings 2K-9 and 2K-18), each served by a test's own
/// [TestHttpServer]:
/// - [SyntheticSkyStream]: SkyStream packages, batch by batch, each batch a
///   count, a script size and a number of sub-providers;
/// - [SyntheticStremio]: Stremio add-ons, each a search catalog whose answers
///   are sized and held;
/// - [SyntheticNuvio]: a Nuvio manifest of scrapers;
/// - [CloudStreamCopies]: a CloudStream listing of copies of one fixture,
///   each under its own name and address, then plugins listed as given.
///
/// None is anyone's extension (the owner's rule, DMCA): every manifest and
/// script is a Dart string here, their host is the test server's loopback
/// address, and the CloudStream copies serve the bytes their caller hands
/// them, which the suites take from SkyStream's own fixture
/// (`SkyStreamTest.cs3`).
///
/// Each serves under a folder of its own (`/synthetic/sky/`,
/// `/synthetic/stremio/`, `/synthetic/nuvio/`, `/synthetic/cs/`), so one of
/// each can share a server. SkyStream's site is plan 2D-14's, at the server's
/// root, as the JS pool suite serves it.
///
/// **Own posters** (plan 3G, Ruling 3G-109), off unless asked: SkyStream's
/// `ownPosters` gives each package a site of its own and a run of posters of
/// its own, and Stremio's `firstPoster` gives each add-on a run from there,
/// so that a set's titles share no poster address and none wraps at 40, as
/// Search's memory check needs to overfill TV-low's image cache.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' show Archive, ArchiveFile, ZipEncoder;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart'
    show SkyStreamPluginSource, StremioAddress;
import 'package:sky_test/sky_test.dart' show TestHttpServer;

import 'local_http.dart' show answerJson;

/// One group of synthetic SkyStream packages: [count] of them, each script
/// padded to [scriptBytes] (null: plan 2D-14's script as it is), each
/// declaring [subProviders] sub-providers (0: one provider).
final class SkyStreamBatch {
  const SkyStreamBatch({
    required this.count,
    this.scriptBytes,
    this.subProviders = 0,
  });

  /// How many packages the batch holds.
  final int count;

  /// The UTF-8 length each package's script is padded to, or null for plan
  /// 2D-14's script as it is.
  final int? scriptBytes;

  /// How many sub-providers each package declares, `sub0` and on, or 0 for
  /// one provider, the package's own.
  final int subProviders;
}

/// A synthetic package's plugin.json: plan 2D-14's, with [subProviders]
/// declared as `providers`, each with [baseUrl] as its own.
///
/// Plan 2D-14's names the package [packageName] `Synthetic`, at version 1,
/// with [baseUrl] when it is given. Each of [subProviders] is a
/// sub-provider's id, and the one at place k in the list is named
/// `<packageName> sub <k>`.
Map<String, Object?> syntheticManifest(
  String packageName, {
  String? baseUrl,
  List<String> subProviders = const [],
}) => {
  'packageName': packageName,
  'name': 'Synthetic',
  'version': 1,
  'baseUrl': ?baseUrl,
  if (subProviders.isNotEmpty)
    'providers': [
      for (final (k, id) in subProviders.indexed)
        {'id': id, 'name': '$packageName sub $k', 'baseUrl': ?baseUrl},
    ],
};

/// Synthetic SkyStream packages on a [TestHttpServer], batch by batch
/// ([SkyStreamBatch]), every one plan 2D-14's plugin: its exports ask the
/// site at their base URL, [site], with `http_get`, and build their answers
/// from the JSON it serves, as a real plugin builds them from a site's pages.
///
/// **The site** is plan 2D-14's, at the server's root, its answers as they
/// were at the defaults:
/// - `/api/home`: the sections `Popular`, a movie and a series, and `New`, an
///   anime; or, with `homeSections` given, the sections `Section 1` to
///   `Section <homeSections>`, each of `homeItems` titles `Home <s>.<i>` at
///   `/title/home/<s>/<i>` (`s` and `i` from 1), each a movie. Each takes the
///   poster `<posters>/poster/<((s - 1) * homeItems + (i - 1)) % 40>.png`
///   when `posters` is given, so the first title's is `0.png` (plan 3D,
///   M14), or its own run's with `ownPosters` (below), and the banner
///   `<backdrops>/backdrop/<((s - 1) * homeItems + (i - 1)) % backdropCount>.png`
///   when `backdrops` is given, by the count of backdrops served there (plan
///   3E, M14), which the script takes for its item's `bannerUrl`;
/// - `/api/search?q=<q>`: the title `Found <q>` at `/title/found`; or, with
///   `searchItems` above 1, that many, `Found <q> <i>` at `/title/found/<i>`.
///   Each takes the poster `<posters>/poster/<i % 40>.png` when `posters` is
///   given, or its own run's with `ownPosters`, which the script takes for
///   its item's. The answer comes after `searchHold`;
/// - `/title/series`: the series, with two episodes;
/// - `/api/streams?u=<title>`: one stream, at `/media<title's path>.m3u8`.
///
/// **Own posters** (plan 3G, Ruling 3G-109): with `ownPosters`, off unless
/// given, one site can't tell which package asks it, so each package has a
/// site of its own on the server, plan 2D-14's under
/// `/synthetic/sky/site/<NN>`, its two digits the package's ([siteOf]), and
/// none at the root. Package k's titles then take posters from a run of its
/// own, `<posters>/poster/<k × run + j>.png`, its home's title j (`(s - 1) ×
/// homeItems + (i - 1)`) and its search's (`i`), the run the most one package
/// names, never wrapped at 40. [posterCount] says how many that is in all.
///
/// **The packages** are `dev.skystream.test.synthetic00` and on, batch by
/// batch ([packages]), each `Synthetic` at version 1 ([syntheticManifest]).
/// Each is a [source] to register straight, as the JS pool suite registers
/// them, and a SkyStream repository offers them all, in `TemplateRepository`'s
/// shape ([repositoryUrl]), which declares itself
/// `dev.skystream.test.syntheticrepo`:
/// - `/synthetic/sky/repo.json`, whose one plugin list is
/// - `/synthetic/sky/plugins.json`, which offers each package at version 1
///   from
/// - `/synthetic/sky/<package>.sky`, its archive of its `plugin.json` and
///   `plugin.js`, zipped at its first ask.
///
/// **A stem** (plan 3G, Task 3G-17), `synthetic` unless given, names them:
/// with another, the packages are `dev.skystream.test.<stem>00` and on, and
/// the repository declares itself `dev.skystream.test.<stem>repo`, so a
/// second set, on a server of its own, installs beside the first, sharing no
/// plugin and no repository with it, as Search's device suite serves the one
/// package that fails by design beside `SearchSteps`' five.
///
/// **Searches that fail** (plan 3G's final wave), none unless [serve] is
/// told: each site, the one every package shares or, with [ownPosters], each
/// package's own, answers its first `failSearches` searches 503, before any
/// hold, and each later one as it always does. The script throws on a status
/// but 200, so each of those searches fails with the plugin's error, as
/// Search's device suite has its one package fail its first search and
/// answer the chip's Retry with titles.
///
/// **What it keeps:** each padded script, one for a size, and each archive,
/// from its first ask until [dropCaches]. An archive is stamped with a fixed
/// time, so one built again is the same bytes.
final class SyntheticSkyStream {
  SyntheticSkyStream._(
    this.site,
    this._batches,
    this._batchOf, {
    required this.ownPosters,
    required int run,
    required String stem,
  }) : _run = run,
       _repositoryId = 'dev.skystream.test.${stem}repo',
       packages = List.unmodifiable([
         for (var i = 0; i < _batchOf.length; i++)
           'dev.skystream.test.$stem${_two(i)}',
       ]);

  /// Serves [batches]' packages on [server], and plan 2D-14's site they ask,
  /// its search answering [searchItems] titles after [searchHold], with
  /// posters from [posters], `PosterServer`'s base, when it is given. Its
  /// home answers [homeSections] sections of [homeItems] titles each, with
  /// posters from [posters] too, when [homeSections] is given, else the two
  /// sections it always answered (plan 3D, Task 3D-9). Each of those titles
  /// takes a banner from [backdrops], `PosterServer`'s base, when it is
  /// given: one of the [backdropCount] backdrops served there, 7 unless
  /// given, the hero's slides (plan 3E, M14). With [ownPosters], off unless
  /// given, each package answers from a site of its own, with posters of its
  /// own (plan 3G, Ruling 3G-109; the class says how). [stem], `synthetic`
  /// unless given, names the packages and the repository (plan 3G, Task
  /// 3G-17; the class says how). With [failSearches], 0 unless given, each
  /// site answers its first [failSearches] searches 503 (plan 3G's final
  /// wave; the class says how).
  ///
  /// A batch's `scriptBytes` below the script's own size with the shortest
  /// pad, `var _pad = '';`, is an [ArgumentError]: no padded script fits. A
  /// [backdropCount] below 1 with [backdrops] given is a [RangeError]: there
  /// is no backdrop to take a banner from. A [stem] that is not lower-case
  /// letters alone is an [ArgumentError]: a package's name takes it as it is.
  /// A negative [failSearches] is a [RangeError].
  static SyntheticSkyStream serve(
    TestHttpServer server, {
    required List<SkyStreamBatch> batches,
    String? posters,
    int searchItems = 1,
    Duration searchHold = Duration.zero,
    int? homeSections,
    int homeItems = 2,
    String? backdrops,
    int backdropCount = 7,
    bool ownPosters = false,
    String stem = 'synthetic',
    int failSearches = 0,
  }) {
    if (!RegExp(r'^[a-z]+$').hasMatch(stem)) {
      throw ArgumentError.value(stem, 'stem', 'is not lower-case letters');
    }
    for (final batch in batches) {
      RangeError.checkNotNegative(batch.count, 'count');
      RangeError.checkNotNegative(batch.subProviders, 'subProviders');
      final bytes = batch.scriptBytes;
      if (bytes != null && bytes < _smallestPadded) {
        throw ArgumentError.value(
          bytes,
          'scriptBytes',
          "is below the script's own $_scriptBytes B with the shortest pad, "
              '$_smallestPadded B',
        );
      }
    }
    RangeError.checkNotNegative(searchItems, 'searchItems');
    if (homeSections != null) {
      RangeError.checkNotNegative(homeSections, 'homeSections');
    }
    RangeError.checkNotNegative(homeItems, 'homeItems');
    RangeError.checkNotNegative(failSearches, 'failSearches');
    if (backdrops != null && backdropCount < 1) {
      throw RangeError.range(backdropCount, 1, null, 'backdropCount');
    }
    // The most posters one package's answers name: its run.
    final home = homeSections == null ? 0 : homeSections * homeItems;
    final run = searchItems > home ? searchItems : home;
    final sky = SyntheticSkyStream._(
      _siteOf(server),
      List.unmodifiable(batches),
      List.unmodifiable([
        for (final (b, batch) in batches.indexed)
          for (var i = 0; i < batch.count; i++) b,
      ]),
      ownPosters: ownPosters,
      run: run,
      stem: stem,
    );
    void serveSite(String path, String? Function(int i) posterOf) =>
        sky._serveSite(
          server,
          path: path,
          posterOf: posterOf,
          searchItems: searchItems,
          searchHold: searchHold,
          homeSections: homeSections,
          homeItems: homeItems,
          backdrops: backdrops,
          backdropCount: backdropCount,
          failSearches: failSearches,
        );
    if (ownPosters) {
      for (var k = 0; k < sky.packages.length; k++) {
        serveSite(
          _sitePathOf(k),
          (i) => posters == null ? null : '$posters/poster/${k * run + i}.png',
        );
      }
    } else {
      serveSite(
        '',
        (i) => posters == null ? null : '$posters/poster/${i % 40}.png',
      );
    }
    sky._serveRepository(server);
    return sky;
  }

  /// The server's address, with no path: every package's base URL, unless
  /// [ownPosters] gives each a site of its own ([siteOf]).
  final String site;

  /// Whether each package answers from a site of its own, with a run of
  /// posters of its own (plan 3G, Ruling 3G-109): off unless [serve] is told.
  final bool ownPosters;

  /// The most posters one package's answers name: its search's titles or its
  /// home's, whichever are more.
  final int _run;

  /// What the repository declares itself: `dev.skystream.test.<stem>repo`.
  final String _repositoryId;

  /// The packages, `dev.skystream.test.synthetic00` and on, batch by batch,
  /// or `dev.skystream.test.<stem>00` and on with another stem.
  final List<String> packages;

  final List<SkyStreamBatch> _batches;

  /// The place in [_batches] of each package's batch, by its place in
  /// [packages].
  final List<int> _batchOf;

  /// The padded scripts built, by their size.
  final _scripts = <int, String>{};

  /// The archives built, by their package's place in [packages].
  final _archives = <int, Uint8List>{};

  /// The plugin of package [index].
  ExtensionId plugin(int index) => ExtensionIds.skyStream(packages[index]);

  /// Package [index]'s base URL, which its manifest names and its plugin
  /// asks: [site], every package's, or with [ownPosters] a site of its own,
  /// `<site>/synthetic/sky/site/<NN>`.
  String siteOf(int index) => ownPosters ? '$site${_sitePathOf(index)}' : site;

  /// How many posters the packages' answers name, from poster 0: with
  /// [ownPosters], a run for each package, the most one package names; else
  /// at most 40, which every package shares. A poster server draws at least
  /// that many, or a title's poster is a 404.
  int get posterCount =>
      ownPosters ? packages.length * _run : (_run < 40 ? _run : 40);

  /// Package [index] as the runtime registers it, to register straight, as
  /// the JS pool does: its manifest and script, as its archive holds them.
  SkyStreamPluginSource source(int index) => SkyStreamPluginSource(
    packageName: packages[index],
    version: 1,
    manifest: _pluginJsonOf(index),
    script: _scriptOf(index),
  );

  /// The repository that offers every package, as a person adds it, for a
  /// catalog install.
  String get repositoryUrl => '$site/synthetic/sky/repo.json';

  /// The providers the packages serve: one each, or their sub-providers,
  /// which a package serves alone, never its own beside them
  /// (`SkyStreamRuntime.register`).
  int get sections => _batches.fold<int>(
    0,
    (sum, batch) =>
        sum + batch.count * (batch.subProviders == 0 ? 1 : batch.subProviders),
  );

  /// Forgets the scripts and archives built so far, once an install is done,
  /// so they sit in no measured heap; a later ask builds the same bytes again
  /// (Ruling 2K-30, M15).
  void dropCaches() {
    _scripts.clear();
    _archives.clear();
  }

  /// How many padded scripts and archives are kept now, for tests.
  @visibleForTesting
  ({int scripts, int archives}) get debugCached =>
      (scripts: _scripts.length, archives: _archives.length);

  /// Package [index]'s batch.
  SkyStreamBatch _batchAt(int index) => _batches[_batchOf[index]];

  /// Package [index]'s `plugin.json`.
  Map<String, Object?> _pluginJsonOf(int index) => syntheticManifest(
    packages[index],
    baseUrl: siteOf(index),
    subProviders: [
      for (var k = 0; k < _batchAt(index).subProviders; k++) 'sub$k',
    ],
  );

  /// Package [index]'s `plugin.js`: plan 2D-14's script, padded when its
  /// batch says so.
  String _scriptOf(int index) {
    final bytes = _batchAt(index).scriptBytes;
    if (bytes == null) return _skyStreamScript;
    return _scripts[bytes] ??= _padded(bytes);
  }

  /// Package [index]'s `.sky`: its `plugin.json` and its `plugin.js`, zipped,
  /// as `TemplateRepository` zips the template, but stamped [_archiveTime].
  Uint8List _archiveOf(int index) =>
      _archives[index] ??= ZipEncoder().encodeBytes(
        Archive()
          ..add(
            ArchiveFile.string('plugin.json', jsonEncode(_pluginJsonOf(index))),
          )
          ..add(ArchiveFile.string('plugin.js', _scriptOf(index))),
        modified: _archiveTime,
      );

  /// The UTF-8 length of plan 2D-14's script.
  static final int _scriptBytes = utf8.encode(_skyStreamScript).length;

  /// The smallest padded script: plan 2D-14's, with an empty pad.
  static final int _smallestPadded =
      _scriptBytes + _padOpen.length + _padClose.length;

  /// Plan 2D-14's script, ended by its pad, `var _pad = '…';`, of as many
  /// `x`s as make its UTF-8 length [bytes].
  static String _padded(int bytes) =>
      '$_skyStreamScript$_padOpen${'x' * (bytes - _smallestPadded)}$_padClose';

  /// Where package [index]'s own site is on the server, with [ownPosters].
  static String _sitePathOf(int index) => '/synthetic/sky/site/${_two(index)}';

  /// Serves plan 2D-14's site at [path] on [server], the root when it is
  /// empty, its titles' posters from [posterOf], by their place in their
  /// answer, its first [failSearches] searches answered 503.
  void _serveSite(
    TestHttpServer server, {
    required String path,
    required String? Function(int i) posterOf,
    required int searchItems,
    required Duration searchHold,
    required int? homeSections,
    required int homeItems,
    required String? backdrops,
    required int backdropCount,
    required int failSearches,
  }) {
    // The searches this site was asked, so its first failSearches fail.
    var searches = 0;
    Map<String, Object?> entry(
      String title,
      String titlePath,
      String type, {
      String? poster,
      String? banner,
    }) => {
      'title': title,
      'path': titlePath,
      'type': type,
      'poster': ?poster,
      'banner': ?banner,
    };

    // By the count of backdrops served, so every banner is one (M14).
    String? bannerOf(int i) => backdrops == null
        ? null
        : '$backdrops/backdrop/${i % backdropCount}.png';

    server
      ..route(
        '$path/api/home',
        (request) => answerJson(request, {
          'sections': homeSections == null
              ? {
                  'Popular': [
                    entry('Synthetic Movie', '/title/movie', 'movie'),
                    entry('Synthetic Series', '/title/series', 'series'),
                  ],
                  'New': [entry('Synthetic Anime', '/title/anime', 'anime')],
                }
              : {
                  for (var s = 1; s <= homeSections; s++)
                    'Section $s': [
                      for (var i = 1; i <= homeItems; i++)
                        entry(
                          'Home $s.$i',
                          '/title/home/$s/$i',
                          'movie',
                          poster: posterOf((s - 1) * homeItems + (i - 1)),
                          banner: bannerOf((s - 1) * homeItems + (i - 1)),
                        ),
                    ],
                },
        }),
      )
      ..route('$path/api/search', (request) async {
        if (searches++ < failSearches) {
          request.response.statusCode = HttpStatus.serviceUnavailable;
          await request.response.close();
          return;
        }
        if (searchHold > Duration.zero) {
          await Future<void>.delayed(searchHold);
        }
        final query = request.uri.queryParameters['q'];
        await answerJson(request, {
          'results': [
            if (searchItems == 1)
              entry(
                'Found $query',
                '/title/found',
                'movie',
                poster: posterOf(0),
              )
            else
              for (var i = 0; i < searchItems; i++)
                entry(
                  'Found $query $i',
                  '/title/found/$i',
                  'movie',
                  poster: posterOf(i),
                ),
          ],
        });
      })
      ..route(
        '$path/title/series',
        (request) => answerJson(request, {
          'title': 'Synthetic Series',
          'episodes': [
            {
              'name': 'Episode 1',
              'path': '/watch/1',
              'season': 1,
              'episode': 1,
            },
            {
              'name': 'Episode 2',
              'path': '/watch/2',
              'season': 1,
              'episode': 2,
            },
          ],
        }),
      )
      ..route('$path/api/streams', (request) {
        // The stream names the title it was asked for, by its path on the
        // site.
        final asked = Uri.parse(request.uri.queryParameters['u'] ?? '').path;
        final title = asked.startsWith(path)
            ? asked.substring(path.length)
            : asked;
        return answerJson(request, {
          'streams': [
            {
              'path': '/media$title.m3u8',
              'source': 'Synthetic 1080p',
              'quality': 1080,
            },
          ],
        });
      });
  }

  void _serveRepository(TestHttpServer server) {
    server
      ..route(
        '/synthetic/sky/repo.json',
        (request) => answerJson(request, {
          'name': 'Synthetic SkyStream',
          'packageName': _repositoryId,
          'pluginLists': ['$site/synthetic/sky/plugins.json'],
        }),
      )
      ..route(
        '/synthetic/sky/plugins.json',
        (request) => answerJson(request, [
          for (final package in packages)
            {
              'packageName': package,
              'name': 'Synthetic',
              'version': 1,
              'url': '$site/synthetic/sky/$package.sky',
            },
        ]),
      );
    for (var index = 0; index < packages.length; index++) {
      server.route('/synthetic/sky/${packages[index]}.sky', (request) async {
        request.response.headers.contentType = ContentType(
          'application',
          'zip',
        );
        request.response.add(_archiveOf(index));
        await request.response.close();
      });
    }
  }
}

/// Synthetic Stremio add-ons on a [TestHttpServer], each at
/// `<site>/synthetic/stremio/<n>/manifest.json` ([addons]):
/// - its manifest declares a `movie` catalog `search` that requires the
///   `search` extra, and claims its own titles' ids alone (`idPrefixes`);
/// - its answer to [serve]'s `query`, at that exact path (the server routes
///   exact paths), is `searchItems` metas, `Synthetic film <i>`, each with a
///   poster, `<posters>/poster/<i % 40>.png` when `posters` is given, after
///   `searchHold`; or, with `firstPoster`, add-on n's own run,
///   `<posters>/poster/<firstPoster + n × searchItems + i>.png`, never
///   wrapped at 40 (plan 3G, Ruling 3G-109);
/// - each title's meta, and its one stream, are answered too.
///
/// **The ids** are `synthetic<n>:<i>`, under add-on n's prefix
/// `synthetic<n>:`, whose colon ends the number, so `synthetic1:` claims no
/// title of `synthetic10:`. No rule reads one as an IMDb or TMDB id:
/// - a meta falls back to Cinemeta only for a `tt` id
///   (`StremioRuntime._metaSources`), so a title's meta asks its add-on
///   alone;
/// - a meta's IMDb id is its `tt` id, and its TMDB id a `tmdb:` id's
///   (`StremioMeta`), so a title has neither, and Nuvio, which joins a
///   title's sources on one (`nuvioRequestOf`), never looks an IMDb id up at
///   TMDB (`NuvioRuntime._resolveId`).
///
/// Such an id is opaque to a streams fan-out (`hasOpaqueContentId`): given a
/// title and no IMDb id, the fan-out looks the IMDb id up at Cinemeta first
/// (`StremioRuntime.resolveImdbId`). The app's own sources panel always sends
/// the title, so its streams reach Cinemeta. A request that must reach no
/// host but the test server's takes one of two ways around it: `streams`
/// with no title, or `ownLinks`, which asks the add-on by its own ids with no
/// title.
final class SyntheticStremio {
  SyntheticStremio._(this.addons);

  /// Serves [count] add-ons on [server], each answering [query] with
  /// [searchItems] metas after [searchHold], their posters from [posters],
  /// `PosterServer`'s base, when it is given: each add-on's a run of its own
  /// from [firstPoster], when that is given too, else shared and wrapped at
  /// 40.
  static SyntheticStremio serve(
    TestHttpServer server, {
    required int count,
    required String query,
    String? posters,
    int? firstPoster,
    int searchItems = 40,
    Duration searchHold = Duration.zero,
  }) {
    RangeError.checkNotNegative(count, 'count');
    RangeError.checkNotNegative(searchItems, 'searchItems');
    if (firstPoster != null) {
      RangeError.checkNotNegative(firstPoster, 'firstPoster');
    }
    final site = _siteOf(server);
    final addons = <String>[];
    for (var n = 0; n < count; n++) {
      final base = '$site/synthetic/stremio/$n';
      final manifestUrl = '$base/manifest.json';
      addons.add(manifestUrl);
      // Where the runtime asks for one of the add-on's resources.
      String path(
        String resource,
        String id, [
        Map<String, String> extra = const {},
      ]) => StremioAddress.resourceUrl(
        manifestUrl,
        resource: resource,
        type: 'movie',
        id: id,
        extra: extra,
      ).path;
      final films = [
        for (var i = 0; i < searchItems; i++)
          {
            'id': _filmId(n, i),
            'type': 'movie',
            'name': 'Synthetic film $i',
            'poster': posters == null
                ? '$base/poster/$i.png'
                : firstPoster == null
                ? '$posters/poster/${i % 40}.png'
                : '$posters/poster/${firstPoster + n * searchItems + i}.png',
          },
      ];
      server
        ..route(
          Uri.parse(manifestUrl).path,
          (request) => answerJson(request, {
            'id': 'test.skystream.synthetic$n',
            'name': 'Synthetic $n',
            'version': '1.0.0',
            'resources': ['catalog', 'meta', 'stream'],
            'types': ['movie'],
            'idPrefixes': [_filmPrefix(n)],
            'catalogs': [
              {
                'type': 'movie',
                'id': 'search',
                'name': 'Search',
                // A catalog for searching alone: nothing asks it unsearched.
                'extra': [
                  {'name': 'search', 'isRequired': true},
                ],
              },
            ],
          }),
        )
        ..route(path('catalog', 'search', {'search': query}), (request) async {
          if (searchHold > Duration.zero) {
            await Future<void>.delayed(searchHold);
          }
          await answerJson(request, {'metas': films});
        });
      for (final (i, film) in films.indexed) {
        final id = film['id']!;
        server
          ..route(
            path('meta', id),
            (request) => answerJson(request, {'meta': film}),
          )
          ..route(
            path('stream', id),
            (request) => answerJson(request, {
              'streams': [
                {
                  'url': '$base/media/$i.m3u8',
                  'name': 'Synthetic $n',
                  'title': 'Synthetic film $i',
                },
              ],
            }),
          );
      }
    }
    return SyntheticStremio._(List.unmodifiable(addons));
  }

  /// The add-ons' addresses, as a person adds them.
  final List<String> addons;

  /// The ids add-on [n] claims: its titles' ids start so, and no other
  /// add-on's do.
  static String _filmPrefix(int n) => 'synthetic$n:';

  /// Add-on [n]'s title [i].
  static String _filmId(int n, int i) => '${_filmPrefix(n)}$i';
}

/// A synthetic Nuvio manifest on a [TestHttpServer], at
/// `<site>/synthetic/nuvio/manifest.json` ([manifestUrl]), listing scrapers
/// `synthetic00` and on ([scrapers]). Each scraper's code, a Dart string,
/// is at `/synthetic/nuvio/<id>.js`, and answers one stream, which it asks
/// `/synthetic/nuvio/streams` for, by its id and the title's.
final class SyntheticNuvio {
  SyntheticNuvio._(this.manifestUrl, this.scrapers);

  /// Serves a manifest of [count] scrapers on [server].
  static SyntheticNuvio serve(TestHttpServer server, {required int count}) {
    RangeError.checkNotNegative(count, 'count');
    final site = _siteOf(server);
    final scrapers = [for (var i = 0; i < count; i++) 'synthetic${_two(i)}'];
    server
      ..route(
        '/synthetic/nuvio/manifest.json',
        (request) => answerJson(request, {
          'name': 'Synthetic Scrapers',
          'version': '1.0.0',
          'scrapers': [
            for (final (i, id) in scrapers.indexed)
              {
                'id': id,
                'name': 'Synthetic ${_two(i)}',
                'version': '1.0.0',
                'filename': '$id.js',
                'supportedTypes': ['movie', 'tv'],
              },
          ],
        }),
      )
      ..route('/synthetic/nuvio/streams', (request) {
        final scraper = request.uri.queryParameters['scraper'] ?? '';
        final id = request.uri.queryParameters['id'] ?? '';
        return answerJson(request, {
          'streams': [
            {
              'url': '$site/synthetic/nuvio/media/$scraper/$id.m3u8',
              'name': 'Synthetic $scraper',
              'title': 'Synthetic stream $id',
            },
          ],
        });
      });
    for (final id in scrapers) {
      final code = _scraperCode(site, id);
      server.route('/synthetic/nuvio/$id.js', (request) async {
        request.response.headers.contentType = ContentType(
          'application',
          'javascript',
          charset: 'utf-8',
        );
        request.response.write(code);
        await request.response.close();
      });
    }
    return SyntheticNuvio._(
      '$site/synthetic/nuvio/manifest.json',
      List.unmodifiable(scrapers),
    );
  }

  /// The manifest's address, as a person adds it.
  final String manifestUrl;

  /// The scrapers' ids, `synthetic00` and on.
  final List<String> scrapers;

  /// Scraper [scraper]'s code: it asks the server at [site] for its stream,
  /// by its own id and the title's, and answers it.
  static String _scraperCode(String site, String scraper) =>
      '''
module.exports = {
  getStreams: async function (tmdbId, mediaType, season, episode) {
    var r = await fetch('$site/synthetic/nuvio/streams?scraper=$scraper&id=' +
      encodeURIComponent(tmdbId));
    var json = await r.json();
    return json.streams.map(function (s) {
      return { url: s.url, name: s.name, title: s.title };
    });
  }
};
''';
}

/// A CloudStream plugin a listing names.
final class CloudStreamListed {
  const CloudStreamListed({
    required this.internalName,
    required this.version,
    required this.url,
    this.name,
  });

  /// The plugin's internal name, which its id and its file are made of.
  final String internalName;

  /// The version the listing offers.
  final int version;

  /// Where its `.cs3` file is.
  final String url;

  /// What the listing calls it, or null for its internal name.
  final String? name;
}

/// A CloudStream repository on a [TestHttpServer], at
/// `<site>/synthetic/cs/repo.json` ([repositoryUrl]), whose one plugin list,
/// `/synthetic/cs/plugins.json`, names:
/// - [serve]'s `count` copies of its `fixture`: copy `SkyStreamTest<NN>`, at
///   version 1, at `/synthetic/cs/SkyStreamTest<NN>.cs3`, which serves the
///   fixture's bytes. Each copy is a plugin of its own, under its own
///   internal name, id, address and file;
/// - then `also`'s plugins, as given.
///
/// Copies share their class names, and the engine tells a stack's plugin by
/// its classes. So no two copies' code may run at once where a crash would
/// be put down to one of them. The copies' rule (Ruling 2K-9):
/// - search60 runs only on the low class, where the CloudStream lane admits
///   one call at a time;
/// - off the low class, it fails at once, naming this rule;
/// - a CloudStream failure is counted, never put down to a copy.
final class CloudStreamCopies {
  CloudStreamCopies._(this.repositoryUrl, this.internalNames);

  /// [count] copies of [fixture] (required when [count] > 0), then [also].
  static CloudStreamCopies serve(
    TestHttpServer server, {
    required int count,
    Uint8List? fixture,
    List<CloudStreamListed> also = const [],
  }) {
    RangeError.checkNotNegative(count, 'count');
    if (count > 0 && fixture == null) {
      throw ArgumentError.value(
        fixture,
        'fixture',
        "is needed for $count copies: they serve the fixture's bytes",
      );
    }
    final site = _siteOf(server);
    final copies = [
      for (var i = 0; i < count; i++)
        CloudStreamListed(
          internalName: 'SkyStreamTest${_two(i)}',
          version: 1,
          url: '$site/synthetic/cs/SkyStreamTest${_two(i)}.cs3',
        ),
    ];
    final listed = [...copies, ...also];
    server
      ..route(
        '/synthetic/cs/repo.json',
        (request) => answerJson(request, {
          'name': 'Synthetic CloudStream',
          'pluginLists': ['$site/synthetic/cs/plugins.json'],
        }),
      )
      ..route(
        '/synthetic/cs/plugins.json',
        (request) => answerJson(request, [
          for (final plugin in listed)
            {
              'internalName': plugin.internalName,
              'name': ?plugin.name,
              'url': plugin.url,
              'version': plugin.version,
            },
        ]),
      );
    for (final copy in copies) {
      server.route('/synthetic/cs/${copy.internalName}.cs3', (request) async {
        request.response.headers.contentType = ContentType.binary;
        request.response.add(fixture!);
        await request.response.close();
      });
    }
    return CloudStreamCopies._(
      '$site/synthetic/cs/repo.json',
      List.unmodifiable([for (final plugin in listed) plugin.internalName]),
    );
  }

  /// The repository's address, as a person adds it.
  final String repositoryUrl;

  /// The internal names it lists: `SkyStreamTest00` and on, then `also`'s.
  final List<String> internalNames;
}

/// The time every SkyStream archive is stamped with: a fixed one, so an
/// archive built again after [SyntheticSkyStream.dropCaches] is the same
/// bytes.
final _archiveTime = DateTime.utc(2026, 11, 21);

/// The start and the end of a padded script's pad, `var _pad = '…';`.
const _padOpen = "var _pad = '";
const _padClose = "';";

/// [server]'s address, with no path.
String _siteOf(TestHttpServer server) =>
    'http://${server.base.host}:${server.base.port}';

/// [i] in two digits at least, as the packages, scrapers and copies are
/// numbered.
String _two(int i) => i.toString().padLeft(2, '0');

/// The synthetic plugin (plan 2D-14): each export asks the test server with
/// `http_get` and builds its answer from the JSON the server gives, as a real
/// plugin builds one from a site's pages. An entry's `poster`, when the site
/// gives one, is its item's poster; else its old address (plan 2K-2). Its
/// `banner`, when the site gives one, is its item's banner, and with none the
/// item has none (plan 3E, M14).
const _skyStreamScript = r'''
function api(path) {
  return http_get(manifest.baseUrl + path, { 'X-Synthetic': 'yes' })
    .then(function (res) {
      if (res.status !== 200) throw new Error('status ' + res.status);
      return JSON.parse(res.body);
    });
}
function item(entry) {
  return new MultimediaItem({
    title: entry.title,
    url: manifest.baseUrl + entry.path,
    posterUrl: entry.poster || manifest.baseUrl + entry.path + '/poster.png',
    bannerUrl: entry.banner,
    type: entry.type
  });
}
function failed(code, error) {
  return { success: false, errorCode: code, message: String(error) };
}
async function getHome(cb) {
  try {
    var json = await api('/api/home');
    var data = {};
    Object.keys(json.sections).forEach(function (name) {
      data[name] = json.sections[name].map(item);
    });
    cb({ success: true, data: data });
  } catch (e) {
    cb(failed('HOME_ERROR', e));
  }
}
async function search(query, cb) {
  try {
    var json = await api('/api/search?q=' + encodeURIComponent(query));
    cb({ success: true, data: json.results.map(item) });
  } catch (e) {
    cb(failed('SEARCH_ERROR', e));
  }
}
async function load(url, cb) {
  try {
    var res = await http_get(url, { 'X-Synthetic': 'yes' });
    var json = JSON.parse(res.body);
    cb({ success: true, data: new MultimediaItem({
      title: json.title,
      url: url,
      posterUrl: url + '/poster.png',
      type: 'series',
      episodes: json.episodes.map(function (e) {
        return new Episode({
          name: e.name,
          url: manifest.baseUrl + e.path,
          season: e.season,
          episode: e.episode
        });
      })
    }) });
  } catch (e) {
    cb(failed('LOAD_ERROR', e));
  }
}
async function loadStreams(url, cb) {
  try {
    var json = await api('/api/streams?u=' + encodeURIComponent(url));
    cb({ success: true, data: json.streams.map(function (s) {
      return new StreamResult({
        url: manifest.baseUrl + s.path,
        source: s.source,
        quality: s.quality,
        headers: { Referer: manifest.baseUrl + '/' }
      });
    }) });
  } catch (e) {
    cb(failed('STREAM_ERROR', e));
  }
}
''';
