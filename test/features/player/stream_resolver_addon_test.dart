/// A Stremio show in the player (Stremio direct play): the next episode's
/// links come from the add-on the show came from, asked by the episode's own
/// id and the type the add-on published it as - never from whatever provider
/// is active on Home, which is what an add-on item used to fall back to. A
/// retry's top torrent goes through debrid when it is set up.
///
/// Plan 2I (Task 2I-5; Rulings 2I-13 and 2I-23, B1 and I1): the names are the
/// registry's, over the Stremio runtime's types. Every address is synthetic,
/// and debrid's key is made up.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart'
    show ProviderListenable;
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        ExtensionId,
        ExtensionSystem,
        MultimediaContentType,
        MultimediaItem,
        StreamQualityTier,
        StreamResult;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallScope,
        ExtensionCancelled,
        HeightOrder,
        StremioManifest,
        StremioMeta;
import 'package:skystream/common/extensions/debrid_service.dart'
    show
        DebridAnswer,
        DebridCancelled,
        DebridConfig,
        DebridDirect,
        DebridLink,
        DebridNothing,
        DebridProgress,
        DebridProvider,
        DebridService,
        debridServiceProvider,
        debridSettingsProvider;
import 'package:skystream/core/utils/stream_quality_sorter.dart'
    show heightOrderOf, heightOrderProvider;
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/data/known_servers.dart';
import 'package:skystream/features/player/data/registry/addon_manifest.dart';
import 'package:skystream/features/player/data/registry/addon_meta.dart';
import 'package:skystream/features/player/data/registry/addon_playback_launcher.dart';
import 'package:skystream/features/player/data/registry/addon_repository.dart';
import 'package:skystream/features/player/data/registry/addon_stream_service.dart';
import 'package:skystream/features/player/data/registry/addon_stream_source.dart';
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/domain/episode_navigator.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import '../../app/support/test_preferences.dart' show testPreferences;

const _bridgeUrl = 'https://bridge.test/u/a/manifest.json';

/// A provider reader backed by a fixed table, so the resolver can be exercised
/// without a container. Reading anything not listed is a failure rather than a
/// null, which keeps the tests honest about what the resolver actually touches.
///
/// Keys match by `==`: Riverpod makes a provider's `.future` anew at each
/// access, and those compare equal (Rulings 2I-13 and 2I-23, I1). A plain
/// provider's `==` is its identity.
ProviderReader _readerOf(List<(Object, Object?)> entries) {
  return <T>(ProviderListenable<T> provider) {
    for (final (key, value) in entries) {
      if (key == provider) return value as T;
    }
    throw StateError('resolver read an unstubbed provider: $provider');
  };
}

final _bridge = ManagedAddon(
  id: ExtensionIds.stremio(_bridgeUrl),
  manifestUrl: _bridgeUrl,
  manifest: StremioManifest.parse({
    'id': 'com.bridge',
    'name': 'Bridge',
    'version': '1.0.0',
    'types': ['movie', 'series', 'other'],
    'idPrefixes': ['cnc:', 'tt'],
    'resources': ['catalog', 'meta', 'stream'],
  })!,
);

/// One of Bridge's links: its add-on, and what the link is.
AddonStreamSource _link({
  String? url,
  String? infoHash,
  String name = 'Auto',
  String? filename,
}) => AddonStreamSource(
  addon: ExtensionIds.stremio(_bridgeUrl),
  addonName: 'Bridge',
  manifestId: 'com.bridge',
  url: url,
  infoHash: infoHash,
  name: name,
  filename: filename,
);

/// Answers each ask of an add-on's own links with [links], and notes the
/// add-on, the request and the scope of each.
class _Service implements AddonStreamService {
  _Service(this.links);

  final List<AddonStreamSource> links;
  final asked = <AddonStreamRequest>[];
  final askedOf = <ManagedAddon>[];
  final scopes = <CallScope>[];
  final again = <bool>[];
  final personWaits = <bool>[];

  /// What an answer waits for, when a test says so.
  Future<void> Function(CallScope scope)? wait;

  @override
  Future<List<AddonStreamSource>> ownLinks(
    ManagedAddon addon,
    AddonStreamRequest request, {
    required CallScope scope,
    bool personWaiting = false,
    bool again = false,
  }) async {
    this.again.add(again);
    personWaits.add(personWaiting);
    asked.add(request);
    askedOf.add(addon);
    scopes.add(scope);
    await wait?.call(scope);
    return links;
  }
}

/// The provider active on Home: it must never be asked for an add-on item.
class _Active implements SkyStreamProvider {
  var asked = false;

  @override
  String get name => 'Home';

  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) async {
    asked = true;
    return const [
      StreamResult(url: 'https://wrong.test/x.mp4', source: 'Wrong'),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Debrid set up, with a made-up key.
const _debridOn = DebridConfig(
  provider: DebridProvider.realDebrid,
  apiKey: 'made-up-key',
);

/// A debrid service that answers each resolve with [link], and notes what it
/// was asked.
final class _Debrid extends Fake implements DebridService {
  _Debrid(this.link);

  final DebridLink link;
  final asked = <({String magnet, String? preferredFilename})>[];

  /// Whether each ask was for an episode's.
  final forEpisodes = <bool>[];

  /// Holds each answer back until it ends, or the ask is cancelled.
  Future<void>? held;

  @override
  Future<DebridLink?> resolveMagnet(
    String magnet, {
    String? preferredFilename,
  }) async {
    asked.add((magnet: magnet, preferredFilename: preferredFilename));
    return link;
  }

  @override
  Future<DebridAnswer> unrestrict(
    String magnet, {
    String? fileName,
    bool isEpisode = false,
    required CallScope scope,
    void Function(DebridProgress progress)? onStep,
  }) async {
    asked.add((magnet: magnet, preferredFilename: fileName));
    forEpisodes.add(isEpisode);
    if (held case final held?) await Future.any([held, scope.whenCancelled]);
    if (scope.isCancelled) return const DebridCancelled();
    return link.url.isEmpty ? const DebridNothing() : DebridDirect(link);
  }
}

final _cancelled = isA<StreamResolutionException>().having(
  (e) => e.failure,
  'failure',
  StreamResolutionFailure.cancelled,
);

MultimediaItem _show({String? addonUrl = _bridgeUrl}) => MultimediaItem(
  title: 'Money Heist',
  url: 'cnc:show',
  posterUrl: '',
  contentType: MultimediaContentType.series,
  provider: 'Bridge',
  source: kAddonItemSource,
  addonUrl: addonUrl,
  addonType: 'other',
  episodes: [
    Episode(name: 'One', url: 'cnc:s1e1', season: 1, episode: 1),
    Episode(name: 'Two', url: 'cnc:s1e2', season: 1, episode: 2),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Active active;
  late _Service service;

  /// Which height is best on this device; without it the highest is.
  HeightOrder? heights;

  late final KnownServers known;
  setUpAll(() async => known = KnownServers(await testPreferences()));

  List<(Object, Object?)> stubs({List<ManagedAddon>? installs}) => [
    (activeProviderProvider, active),
    (
      playerSettingsProvider,
      const AsyncValue<PlayerSettings>.data(PlayerSettings()),
    ),
    (watchHistoryProvider, const <HistoryItem>[]),
    (addonRepositoryProvider, AddonsState(addons: installs ?? [_bridge])),
    (addonStreamServiceProvider, service),
    (addonStreamConverterProvider, const AddonStreamConverter()),
    (heightOrderProvider, () async => heights),
    (knownServersProvider, known),
  ];

  setUp(() {
    heights = null;
    active = _Active();
    service = _Service([_link(url: 'https://cdn.test/e2.m3u8')]);
  });

  test("the next episode's links come from the show's add-on, asked by its "
      'own id as the type the add-on published', () async {
    final resolved = await resolvePlayback(
      read: _readerOf(stubs()),
      item: _show(),
      videoUrl: 'cnc:s1e2',
      scope: CallScope(),
      probeCandidates: 0,
    );

    expect(resolved.streams.first.url, 'https://cdn.test/e2.m3u8');
    expect(active.asked, isFalse);
    final asked = service.asked.first;
    expect(asked.videoId, 'cnc:s1e2');
    expect(asked.type, 'other');
    expect((asked.season, asked.episode), (1, 2));
  });

  // The add-on says them in no order at all.
  group('which of its links opens first', () {
    setUp(() {
      service = _Service([
        for (final said in ['720p', 'Film', '2160p', '1080p', '1440p', '480p'])
          _link(url: 'https://cdn.test/$said', name: said),
      ]);
    });

    Future<String> opened({StreamResult? playing}) async {
      final resolved = await resolvePlayback(
        read: _readerOf(stubs()),
        item: _show(),
        videoUrl: 'cnc:s1e2',
        playing: playing,
        scope: CallScope(),
        probeCandidates: 0,
      );
      return resolved.streams.map((link) => link.url.split('/').last).join(' ');
    }

    test('goes by the screen: what covers it, then more, then less, and one '
        'that says nothing after a known 720p', () async {
      heights = heightOrderOf(QualityPreference.automatic);
      expect(await opened(), '1080p 1440p 2160p 720p Film 480p');
      heights = heightOrderOf(
        QualityPreference.automatic,
        covering: StreamQualityTier.q4k,
      );
      expect(await opened(), '2160p 1440p 1080p 720p Film 480p');
    });

    test(
      'is never more than the device decodes, while there is another',
      () async {
        heights = heightOrderOf(
          QualityPreference.automatic,
          highest: StreamQualityTier.q1080,
        );
        expect(await opened(), '1080p 720p 480p Film 2160p 1440p');
      },
    );

    test('is the height that the person chose, or that mobile data has, then '
        'less', () async {
      heights = heightOrderOf(QualityPreference.q720);
      expect(await opened(), '720p 480p 1080p Film 2160p 1440p');
      heights = heightOrderOf(QualityPreference.q1080);
      expect(await opened(), '1080p 720p 480p Film 2160p 1440p');
    });

    test('is still what is closest to the one that played', () async {
      heights = heightOrderOf(QualityPreference.automatic);
      expect(
        await opened(
          playing: StreamResult(
            url: 'https://cdn.test/e1',
            source: '720p',
            providerName: 'Bridge',
            finder: ExtensionIds.stremio(_bridgeUrl),
            quality: 720,
          ),
        ),
        startsWith('720p '),
      );
    });
  });

  test('a link picked from another add-on goes on with that add-on, while '
      'the title still names the one that described it', () async {
    // Described by Cinemeta, which serves no links; the viewer played
    // Bridge's link from the sources sheet.
    final cinemeta = ManagedAddon(
      id: ExtensionIds.stremio('https://cinemeta.test/manifest.json'),
      manifestUrl: 'https://cinemeta.test/manifest.json',
      manifest: StremioManifest.parse({
        'id': 'com.linvo.cinemeta',
        'name': 'Cinemeta',
        'version': '1.0.0',
        'types': ['movie', 'series'],
        'idPrefixes': ['tt'],
        'resources': ['catalog', 'meta'],
      })!,
    );
    final resolved = await resolvePlayback(
      read: _readerOf(stubs(installs: [cinemeta, _bridge])),
      item: _show(addonUrl: cinemeta.manifestUrl)
          .copyWith(streamAddonUrl: _bridgeUrl),
      videoUrl: 'cnc:s1e2',
      scope: CallScope(),
      probeCandidates: 0,
    );

    expect(resolved.streams.first.url, 'https://cdn.test/e2.m3u8');
    expect(service.askedOf, [_bridge]);
    expect(service.asked.first.videoId, 'cnc:s1e2');
  });

  test('with its add-on gone there is nobody to ask: not the active '
      'provider', () async {
    await expectLater(
      resolvePlayback(
        read: _readerOf(stubs(installs: const [])),
        item: _show(),
        videoUrl: 'cnc:s1e2',
        scope: CallScope(),
        probeCandidates: 0,
      ),
      throwsA(
        isA<StreamResolutionException>().having(
          (e) => e.failure,
          'failure',
          StreamResolutionFailure.noProvider,
        ),
      ),
    );
    expect(active.asked, isFalse);
    expect(service.asked, isEmpty);
  });

  test('an add-on item names no plugin to wait on', () {
    expect(pluginFor(_readerOf(stubs()), _show(), 'cnc:s1e2'), isNull);
    expect(active.asked, isFalse);
  });

  test('the player finds the next episode of a show its add-on published '
      'as `other`', () {
    final item = StremioMeta.fromJson({
      'id': 'cnc:show',
      'type': 'other',
      'name': 'Money Heist',
      'videos': [
        {'id': 'cnc:s1e2', 'title': 'Two', 'season': 1, 'episode': 2},
        {'id': 'cnc:s1e1', 'title': 'One', 'season': 1, 'episode': 1},
      ],
    }).toMultimediaItem(addonUrl: _bridgeUrl, addonName: 'Bridge');
    final first = item.episodes!.first;
    expect(
      nextEpisodeFor(item: item, current: first, videoUrl: first.url).next?.url,
      'cnc:s1e2',
    );
  });

  test("a retry's top torrent goes through debrid when it is set up, and "
      'plays the direct link', () async {
    // A film the add-on plays: a retry asks it again, with no list handed in.
    final film = MultimediaItem(
      title: 'Spider-Man',
      url: 'cnc:film',
      posterUrl: '',
      provider: 'Bridge',
      source: kAddonItemSource,
      addonUrl: _bridgeUrl,
      addonType: 'other',
    );
    final torrent = _link(
      infoHash: '0123456789abcdef0123456789abcdef01234567',
      name: 'Bridge\n2160p',
      filename: 'Spider-Man.2160p.WEB.mkv',
    );
    final direct = _link(
      url: 'https://cdn.test/film-720p.m3u8',
      name: 'Bridge\n720p',
    );
    service = _Service([torrent, direct]);
    final debrid = _Debrid(
      const DebridLink(
        url: 'https://cdn.debrid.test/dl/Spider-Man.2160p.WEB.mkv',
        filename: 'Spider-Man.2160p.WEB.mkv',
        sizeBytes: 4123456789,
      ),
    );

    final resolved = await resolvePlayback(
      read: _readerOf([
        ...stubs(),
        (debridSettingsProvider.future, Future<DebridConfig>.value(_debridOn)),
        (debridServiceProvider, debrid),
      ]),
      item: film,
      videoUrl: film.url,
      scope: CallScope(),
      probeCandidates: 0,
    );

    expect(service.asked.single.contentId, 'cnc:film');
    expect(debrid.asked, [
      (magnet: torrent.magnetUri!, preferredFilename: torrent.filename),
    ]);
    expect(debrid.forEpisodes, [false]);
    // The debrid link plays; the torrent stays behind it, then the rest, as
    // v2's retry listed them.
    expect(resolved.index, 0);
    expect(
      resolved.selected.url,
      'https://cdn.debrid.test/dl/Spider-Man.2160p.WEB.mkv',
    );
    expect(resolved.streams.map((stream) => stream.url), [
      'https://cdn.debrid.test/dl/Spider-Man.2160p.WEB.mkv',
      torrent.magnetUri,
      direct.url,
    ]);
    expect(active.asked, isFalse);
  });

  group("of an add-on's links for the next episode", () {
    AddonStreamSource torrent(int height, String hash) => _link(
      infoHash: hash * 40,
      name: 'Bridge\n${height}p',
      filename: 'Money.Heist.S01E02.${height}p.mkv',
    );
    final best = torrent(2160, 'a');
    final closest = torrent(1080, 'b');
    final lower = _link(
      url: 'https://cdn.test/e2-720p.m3u8',
      name: 'Bridge\n720p',
    );
    const watched = StreamResult(
      url: 'https://cdn.test/e1-1080p.mkv',
      source: '1080p',
      quality: 1080,
      providerName: 'Bridge',
      finder: ExtensionId(ExtensionSystem.stremio, _bridgeUrl),
    );
    late _Debrid debrid;
    setUp(() {
      service = _Service([best, closest, lower]);
      debrid = _Debrid(
        const DebridLink(
          url: 'https://cdn.debrid.test/dl/e2.mkv',
          filename: 'e2.mkv',
          sizeBytes: 2123456789,
        ),
      );
    });

    Future<ResolvedPlayback> resolved({
      StreamResult? playing,
      CallScope? scope,
    }) => resolvePlayback(
      read: _readerOf([
        ...stubs(),
        (debridSettingsProvider.future, Future<DebridConfig>.value(_debridOn)),
        (debridServiceProvider, debrid),
      ]),
      item: _show(),
      videoUrl: 'cnc:s1e2',
      scope: scope ?? CallScope(),
      playing: playing,
      probeCandidates: 0,
    );

    // Asked for the add-on's own first, debrid starts a download on the
    // person's account for a link that nobody plays.
    test(
      'the closest to what was playing goes through debrid, and no other',
      () async {
        final playback = await resolved(playing: watched);

        expect(debrid.asked.map((ask) => ask.magnet), [closest.magnetUri]);
        expect(debrid.forEpisodes, [
          true,
        ], reason: 'a pack can hold a film larger than its episodes');
        expect(playback.index, 0);
        expect(playback.streams.map((stream) => stream.url), [
          'https://cdn.debrid.test/dl/e2.mkv',
          closest.magnetUri,
          lower.url,
          best.magnetUri,
        ]);
      },
    );

    // No connectivity here, which counts as mobile data.
    test(
      'after a 4K one the one the setting for mobile data allows does',
      () async {
        final playback = await resolved(
          playing: watched.copyWith(source: '2160p', quality: 2160),
        );

        expect(debrid.asked.map((ask) => ask.magnet), [closest.magnetUri]);
        expect(playback.streams.last.url, best.magnetUri);
      },
    );

    test(
      'with nothing playing the best one does, as its Play button would',
      () async {
        final playback = await resolved();

        expect(debrid.asked.map((ask) => ask.magnet), [best.magnetUri]);
        expect(playback.streams.map((stream) => stream.url), [
          'https://cdn.debrid.test/dl/e2.mkv',
          best.magnetUri,
          closest.magnetUri,
          lower.url,
        ]);
      },
    );

    test('Back ends the ask, and it is no "nothing found"', () async {
      service.wait = (scope) => scope.whenCancelled.then(
        (_) => throw const ExtensionCancelled(
          ExtensionId(ExtensionSystem.stremio, _bridgeUrl),
        ),
      );
      final scope = CallScope();
      final playback = resolved(scope: scope);
      expect(service.scopes, [same(scope)]);

      scope.cancel();
      await expectLater(playback, throwsA(_cancelled));
    });

    test('an answer that comes after Back costs nothing at debrid', () async {
      final answer = Completer<void>();
      service.wait = (_) => answer.future;
      final scope = CallScope();
      final playback = resolved(scope: scope);

      scope.cancel();
      answer.complete();
      await expectLater(playback, throwsA(_cancelled));
      expect(debrid.asked, isEmpty);
    });

    test('Back while debrid looks ends that ask too', () async {
      debrid.held = Completer<void>().future;
      final scope = CallScope();
      final playback = resolved(scope: scope);
      await pumpEventQueue();
      expect(debrid.asked, hasLength(1));

      scope.cancel();
      await expectLater(playback, throwsA(_cancelled));
    });
  });

  // The add-on ranks them, and each link that is asked may cost something.
  test("of an add-on's links the first is checked alone", () async {
    service = _Service([
      for (final name in ['a', 'b', 'c', 'd'])
        _link(url: 'https://cdn.test/$name.mkv', name: name),
    ]);
    final asked = <String>[];
    final playback = await http.runWithClient(
      () => resolvePlayback(
        read: _readerOf(stubs()),
        item: _show(),
        videoUrl: 'cnc:s1e2',
        scope: CallScope(),
      ),
      () => MockClient((request) async {
        asked.add(request.url.path);
        return http.Response('', 200);
      }),
    );
    expect(playback.index, 0);
    expect(asked, ['/a.mkv']);
  });

  group("reloadStreams, once a link's token has run out", () {
    StreamResult playing({
      String url = 'https://cdn.test/e2.m3u8?t=old',
      String finder = _bridgeUrl,
      ({String magnet, String? filename})? madeFrom,
    }) => StreamResult(
      url: url,
      source: 'Auto',
      providerName: 'Bridge',
      finder: ExtensionId(ExtensionSystem.stremio, finder),
      madeFrom: madeFrom,
    );
    Future<List<StreamResult>?> reload(
      StreamResult playing, {
      List<ManagedAddon>? installs,
      DebridService? debrid,
      bool quietly = false,
      CallScope? scope,
    }) => reloadStreams(
      read: _readerOf([
        ...stubs(installs: installs),
        if (debrid != null) (debridServiceProvider, debrid),
      ]),
      item: _show(),
      episode: null,
      videoUrl: 'cnc:s1e2',
      playing: playing,
      quietly: quietly,
      scope: scope ?? CallScope(),
    );

    // Nothing answers for debrid here: reading it would fail.
    test("asks the add-on for the episode's links, as they are, and debrid "
        'for none of them', () async {
      final torrent = _link(infoHash: 'a' * 40, name: '2160p');
      service = _Service([torrent, _link(url: 'https://cdn.test/e2.m3u8')]);
      final scope = CallScope();
      final links = await reload(playing(), scope: scope);

      expect(links!.map((link) => link.url), [
        torrent.magnetUri,
        'https://cdn.test/e2.m3u8',
      ]);
      expect(service.asked.single.videoId, 'cnc:s1e2');
      expect(service.again, [true], reason: 'a kept answer has run out too');
      expect(service.scopes, [same(scope)]);
      expect(active.asked, isFalse);

      // While the film still plays nothing comes up over it.
      await reload(playing(), quietly: true);
      expect(service.again, [true, true]);
      expect(service.personWaits, [true, false]);
    });

    test('asks the add-on that found the link, of the several in the list, and '
        'nobody once it is gone', () async {
      const otherUrl = 'https://other.test/manifest.json';
      final other = ManagedAddon(
        id: ExtensionIds.stremio(otherUrl),
        manifestUrl: otherUrl,
        manifest: _bridge.manifest,
      );
      await reload(playing(finder: otherUrl), installs: [_bridge, other]);
      expect(service.askedOf, [same(other)]);

      expect(await reload(playing(finder: otherUrl)), isNull);
      expect(service.askedOf, hasLength(1));
      expect(active.asked, isFalse);
    });

    test('asks debrid for what debrid made, by what it was made from, and no '
        'add-on', () async {
      final debrid = _Debrid(
        const DebridLink(
          url: 'https://cdn.debrid.test/dl/new/e2.mkv',
          filename: 'e2.mkv',
          sizeBytes: 2123456789,
        ),
      );
      final old = playing(
        url: 'https://cdn.debrid.test/dl/old/e2.mkv',
        madeFrom: (magnet: 'magnet:?xt=urn:btih:abc', filename: 'e2.mkv'),
      );
      final links = await reload(old, debrid: debrid);

      expect(debrid.asked, [
        (magnet: 'magnet:?xt=urn:btih:abc', preferredFilename: 'e2.mkv'),
      ]);
      expect(links!.single.url, 'https://cdn.debrid.test/dl/new/e2.mkv');
      expect(links.single.source, old.source);
      expect(links.single.madeFrom, old.madeFrom);
      expect(service.asked, isEmpty);

      final nothing = _Debrid(
        const DebridLink(url: '', filename: 'e2.mkv', sizeBytes: 0),
      );
      expect(await reload(old, debrid: nothing), isNull);
    });
  });
}
