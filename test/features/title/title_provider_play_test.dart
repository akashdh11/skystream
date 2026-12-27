// Plan 4A (Task 4A-4; R1; contract 3's last paragraph): a provider's title on
// the host, from its page to its links and its history. The page loads it
// through the app's own title service and plays it as its Play or its
// episode's row does; the launch, which holds no links, goes to the player's
// own resolver and registry, over the same runtimes, and to the player's own
// recorder, imported and unchanged. So a change on either side that would
// leave the player asking no provider, or another one, or for another address,
// or keeping the play under another key, fails here.
//
// Every kind of title a provider has, for both systems: a film at its own
// address and one listed as an episode, a torrent's film, a series, one of a
// single episode, a film in several parts, a live channel, one with entries,
// and a sub-provider's title.
//
// - SkyStream's plugin is a script on a real pool: its code runs in a worker
//   isolate on the host QuickJS library (LIBQUICKJSC_TEST_PATH, which
//   tool/check.sh sets).
// - CloudStream's runs on the real runtime over a FakeCs3Engine.
//
// Every address is synthetic.
@Timeout(Duration(seconds: 60))
library;

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        DeviceFacts,
        ExtensionId,
        ExtensionSystem,
        PlayerLaunch,
        ProviderTitle,
        TitleTarget;
import 'package:sky_data/sky_data.dart'
    show AppDatabase, ExtensionDataStore, ListedTitlesStore;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallScope,
        CloudStreamPluginSource,
        CloudStreamProviderInfo,
        CloudStreamTokens,
        SkyStreamPluginSource;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show jsPoolProvider, skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/listed_titles.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show searchableProvidersProvider;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/title_kind.dart' show TitleKind;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart'
    show ResolvedPlayback, resolvePlayback;
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_view_state.dart';

import '../../app/support/test_cloudstream.dart' show testCloudStreamRuntime;
import '../../app/support/test_js_pool.dart'
    show testJsPool, testSkyStreamRuntime;
import '../../app/support/test_preferences.dart' show testPreferences;
import '../../support/fake_cs3_engine.dart' show FakeCs3Engine;
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/page_support.dart' show HeldPage;
import 'support/play_fakes.dart' show NoPrompts, recordPlay;
import 'support/sources_fakes.dart' show csPlugin, skyPlugin;
import 'support/title_fakes.dart' show csEntry, skyEntry, viewOf;

/// A phone with 4 GB: the middle class.
const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// A SkyStream plugin with a sub-provider, `anime`; [skyPlugin] has its base
/// provider alone.
const _subsPlugin = ExtensionId(ExtensionSystem.skystream, 'com.example.subs');

/// Both SkyStream plugins' code: a title of each kind, by its address, and one
/// link for whatever it is asked, at an address that says which provider was
/// asked, and for what.
const _script = '''
var titles = {
  'https://site.test/film': { title: 'A Film', type: 'movie' },
  'https://site.test/listed': { title: 'A Listed Film', type: 'movie',
    episodes: [{ name: 'Film', url: 'https://site.test/play/listed',
      season: 1, episode: 1 }] },
  'https://site.test/series': { title: 'A Series', type: 'series',
    episodes: [
      { name: 'One', url: 'https://site.test/play/s1e1', season: 1, episode: 1 },
      { name: 'Two', url: 'https://site.test/play/s1e2', season: 1, episode: 2 }
    ] },
  'https://site.test/short': { title: 'A Short Series', type: 'series',
    episodes: [{ name: 'Only', url: 'https://site.test/play/only',
      season: 1, episode: 1 }] },
  'https://site.test/parts': { title: 'A Film in Parts', type: 'movie',
    episodes: [
      { name: 'One', url: 'https://site.test/play/p1', season: 1, episode: 1 },
      { name: 'Two', url: 'https://site.test/play/p2', season: 1, episode: 2 }
    ] },
  'https://site.test/moved': { title: 'A Moved Film', type: 'movie',
    url: 'https://site.test/moved/details' },
  'https://site.test/channel': { title: 'A Channel', type: 'livestream' },
  'https://site.test/entries': { title: 'A Channel, Twice',
    type: 'livestream',
    episodes: [
      { name: 'HD', url: 'https://site.test/play/hd' },
      { name: 'SD', url: 'https://site.test/play/sd' }
    ] }
};
function load(url, cb) { cb({ success: true, data: titles[url] }); }
function loadStreams(url, cb) {
  cb({ success: true, data: [{
    url: 'https://cdn.test/' + (manifest.providerId || 'base') +
      '.m3u8?for=' + encodeURIComponent(url),
    source: 'Auto'
  }] });
}
''';

/// The link [_script] answers [provider] with when it is asked for [address].
String _linkOf(String provider, String address) =>
    'https://cdn.test/$provider.m3u8?for=${Uri.encodeComponent(address)}';

/// One test's app: the title pages, the player's registry, and the runtimes
/// they share.
final class _App {
  _App(this.container, this.engine, this.navigator);

  final ProviderContainer container;
  final FakeCs3Engine engine;
  final FakeNavigator navigator;

  /// Opens [target]'s page, and plays its title as the page does once it has
  /// loaded: the film's Play, or the row at [row] of the season shown. The
  /// CloudStream engine answers the load with [title], when given. Gives what
  /// the player was opened with.
  Future<PlayerLaunch> play(
    TitleTarget target, {
    int row = 0,
    Map<String, Object?>? title,
  }) async {
    final page = HeldPage(container, TitlePageKey(target, 'the route'));
    if (title != null) {
      await engine.until(() => engine.requestsOf('load').isNotEmpty);
      engine.requestsOf('load').single.answer(title);
    }
    // It shows once the stores have said what was watched.
    await engine.until(() => page.shelf != null);
    final shelf = page.shelf!;
    await page.launch.playProvider(
      SourcesRequest(
        title: (page.load as TitleLoaded).title,
        episode: shelf.kind == TitleKind.series ? shelf.episodes[row] : null,
      ),
      prompts: const NoPrompts(),
    );
    final launch = navigator.launches.single;
    expect(launch.preloadedStreams, isNull);
    return launch;
  }

  /// What the player makes of [launch]: its own resolver over its own registry,
  /// checking no link.
  Future<ResolvedPlayback> resolve(PlayerLaunch launch) => resolvePlayback(
    read: container.read,
    item: launch.item,
    videoUrl: launch.videoUrl,
    preloadedStreams: launch.preloadedStreams,
    probeCandidates: 0,
    scope: CallScope(),
  );
}

/// The app over the rigs' runtimes, with both systems' plugins of these cases
/// registered and listed.
///
/// After the test the runtimes close and then the pool they stand on, so their
/// workers have stopped before the container and the database go.
Future<_App> _app() async {
  final engine = FakeCs3Engine()..held.addAll(['load', 'loadLinks']);
  addTearDown(engine.close);
  final db = AppDatabase.memory();
  addTearDown(db.close);
  final navigator = FakeNavigator();
  final container = ProviderContainer(
    overrides: [
      deviceFactsProvider.overrideWithValue(_phone),
      preferencesProvider.overrideWithValue(await testPreferences()),
      listedTitlesStoreProvider.overrideWithValue(ListedTitlesStore(db)),
      jsPoolProvider.overrideWith(
        (ref) => testJsPool(ref, data: ExtensionDataStore(db)),
      ),
      skyStreamRuntimeProvider.overrideWith(testSkyStreamRuntime),
      cloudStreamRuntimeProvider.overrideWith(
        (ref) => testCloudStreamRuntime(
          ref,
          startEngine: () => Cs3Client.start(
            dataDir: '/data/support/extensions/cloudstream/engine',
          ),
        ),
      ),
      searchableProvidersProvider.overrideWith(
        (ref) => Stream.value(
          viewOf([
            skyEntry(skyPlugin.id),
            skyEntry(_subsPlugin.id, sub: 'anime'),
            csEntry('Alpha', provider: 'Alpha'),
          ]),
        ),
      ),
      appNavigatorProvider.overrideWithValue(navigator),
    ],
  );
  addTearDown(() async {
    await container.read(skyStreamRuntimeProvider).close();
    await container.read(cloudStreamRuntimeProvider).close();
    await container.read(jsPoolProvider).close();
    container.dispose();
  });
  for (final (plugin, providers) in [
    (skyPlugin, null),
    (
      _subsPlugin,
      [
        {'id': 'anime', 'name': 'Anime'},
      ],
    ),
  ]) {
    await container
        .read(skyStreamRuntimeProvider)
        .register(
          SkyStreamPluginSource(
            packageName: plugin.id,
            version: 1,
            manifest: {
              'packageName': plugin.id,
              'name': plugin.id,
              'baseUrl': 'https://site.test',
              'providers': ?providers,
            },
            script: _script,
          ),
        );
  }
  container
      .read(cloudStreamRuntimeProvider)
      .register(
        const CloudStreamPluginSource(
          id: csPlugin,
          name: 'Alpha',
          version: '1',
          repositoryUrl: 'https://repo.test/plugins.json',
          filePath: '/data/support/extensions/cloudstream/plugins/Alpha.cs3',
          providers: [CloudStreamProviderInfo(name: 'Alpha')],
        ),
      );
  return _App(container, engine, navigator);
}

void main() {
  for (final (what, address, sub, row, videoUrl, episodeRow, season, episode)
      in <(String, String, String?, int, String, String?, int?, int?)>[
        (
          'a film',
          'https://site.test/film',
          null,
          0,
          'https://site.test/film',
          null,
          null,
          null,
        ),
        (
          'a film listed as one episode',
          'https://site.test/listed',
          null,
          0,
          'https://site.test/play/listed',
          null,
          null,
          null,
        ),
        (
          'an episode',
          'https://site.test/series',
          null,
          1,
          'https://site.test/play/s1e2',
          'https://site.test/play/s1e2',
          1,
          2,
        ),
        // Shown as a film, since it lists one episode. The player still gets it
        // as that episode, and keeps its row by its address and its number: the
        // second one is to find that this one was seen.
        (
          'a series of one episode',
          'https://site.test/short',
          null,
          0,
          'https://site.test/play/only',
          'https://site.test/play/only',
          1,
          1,
        ),
        // It goes to the player as a series (plan 4B, 4B-R2), so each part has
        // a row of its own.
        (
          'a part of a film',
          'https://site.test/parts',
          null,
          1,
          'https://site.test/play/p2',
          'https://site.test/play/p2',
          1,
          2,
        ),
        (
          'a live channel',
          'https://site.test/channel',
          null,
          0,
          'https://site.test/channel',
          null,
          null,
          null,
        ),
        // It has no episodes: its Play opens the first of its entries.
        (
          'a live channel with entries',
          'https://site.test/entries',
          null,
          0,
          'https://site.test/play/hd',
          null,
          null,
          null,
        ),
        (
          "a sub-provider's episode",
          'https://site.test/series',
          'anime',
          0,
          'https://site.test/play/s1e1',
          'https://site.test/play/s1e1',
          1,
          1,
        ),
      ]) {
    test("SkyStream, $what: the player asks the title's own provider for it, "
        "and keeps the play under the title's address", () async {
      final app = await _app();
      final plugin = sub == null ? skyPlugin : _subsPlugin;
      final launch = await app.play(
        ProviderTitle(plugin, address, provider: sub),
        row: row,
      );
      expect(launch.videoUrl, videoUrl);
      expect(
        (await app.resolve(launch)).selected.url,
        _linkOf(sub ?? 'base', videoUrl),
      );

      final written = recordPlay(launch);
      expect(written.item!.url, address);
      expect(
        written.item!.provider,
        sub == null ? plugin.id : '${plugin.id}::$sub',
      );
      expect(written.lastEpisodeUrl, episodeRow);
      expect(written.season, season);
      expect(written.episode, episode);
    });
  }

  const address = 'https://alpha.test/title';
  for (final (what, title, row, data, keepsEpisode, season, episode)
      in <(String, Map<String, Object?>, int, String, bool, int?, int?)>[
        (
          'a film',
          {'name': 'Glass Harbor', 'type': 'Movie', 'dataUrl': 'film-data'},
          0,
          'film-data',
          false,
          null,
          null,
        ),
        (
          'an episode',
          {
            'name': 'Glass Harbor',
            'type': 'TvSeries',
            'episodes': [
              {'name': 'One', 'season': 1, 'episode': 1, 'data': 'one-data'},
              {'name': 'Two', 'season': 1, 'episode': 2, 'data': 'two-data'},
            ],
          },
          1,
          'two-data',
          true,
          1,
          2,
        ),
        (
          'a series of one episode',
          {
            'name': 'Glass Harbor',
            'type': 'TvSeries',
            'episodes': [
              {'name': 'Only', 'season': 1, 'episode': 1, 'data': 'only-data'},
            ],
          },
          0,
          'only-data',
          true,
          1,
          1,
        ),
        (
          'a live channel',
          {'name': 'Channel', 'type': 'Live', 'dataUrl': 'live-data'},
          0,
          'live-data',
          false,
          null,
          null,
        ),
        (
          'a live channel with entries',
          {
            'name': 'Channel',
            'type': 'Live',
            'episodes': [
              {'name': 'HD', 'data': 'hd-data'},
              {'name': 'SD', 'data': 'sd-data'},
            ],
          },
          0,
          'hd-data',
          false,
          null,
          null,
        ),
      ]) {
    test("CloudStream, $what: the player asks the title's own provider for it, "
        "and keeps the play under the title's address", () async {
      final app = await _app();
      final launch = await app.play(
        const ProviderTitle(csPlugin, address, provider: 'Alpha'),
        row: row,
        title: title,
      );
      final token = CloudStreamTokens.episode(data);
      expect(launch.videoUrl, token);
      final resolving = app.resolve(launch);
      await app.engine.until(
        () => app.engine.requestsOf('loadLinks').isNotEmpty,
      );
      final asked = app.engine.requestsOf('loadLinks').single;
      expect(asked.params['provider'], 'Alpha');
      expect(asked.params['data'], data);
      asked.answer({
        'links': [
          {'url': 'https://alpha.test/v.m3u8', 'name': 'Server'},
        ],
      });
      expect((await resolving).selected.url, 'https://alpha.test/v.m3u8');

      final written = recordPlay(launch);
      expect(written.item!.url, address);
      expect(written.item!.provider, 'cs3:${csPlugin.id}/Alpha');
      expect(written.lastEpisodeUrl, keepsEpisode ? token : isNull);
      expect(written.season, season);
      expect(written.episode, episode);
    });
  }

  test("CloudStream, a torrent's film: the player gets the torrent from the "
      "title's own provider, with no link asked of the plugin", () async {
    const magnet = 'magnet:?xt=urn:btih:synthetic';
    final app = await _app();
    final launch = await app.play(
      const ProviderTitle(csPlugin, address, provider: 'Alpha'),
      title: {'name': 'Glass Harbor', 'type': 'Torrent', 'magnet': magnet},
    );
    expect(launch.videoUrl, CloudStreamTokens.torrent(magnet));
    final link = (await app.resolve(launch)).selected;
    expect(link.url, magnet);
    expect(link.providerName, 'Alpha');
    expect(app.engine.requestsOf('loadLinks'), isEmpty);
    expect(recordPlay(launch).item!.url, address);
  });

  test("SkyStream, a film whose details name another address: the play is kept "
      "under theirs, and the listing's title is known by it", () async {
    const listed = ProviderTitle(skyPlugin, 'https://site.test/moved');
    const own = 'https://site.test/moved/details';
    final app = await _app();
    final launch = await app.play(listed);
    expect(recordPlay(launch).item!.url, own);
    // It is written beside the play, which doesn't wait for it.
    await app.container.read(listedTitlesProvider.notifier).note(listed, '');
    final titles = await app.container.read(listedTitlesProvider.future);
    expect(
      listedAs(listed, const ProviderTitle(skyPlugin, own), titles),
      isTrue,
    );
  });
}
