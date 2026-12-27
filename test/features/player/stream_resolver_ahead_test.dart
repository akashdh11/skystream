/// The links of the next episode, asked for while this one still plays: what
/// is asked then, what is left for later, and what is made of the answer once
/// the episode plays.
library;

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart'
    show ProviderListenable;
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        MultimediaContentType,
        MultimediaItem,
        StreamResult,
        kTmdbItemSource;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/extensions/debrid_service.dart';
import 'package:skystream/common/sources/episode_links.dart';
import 'package:skystream/core/utils/stream_quality_sorter.dart'
    show heightOrderProvider;
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/data/known_servers.dart';
import 'package:skystream/features/player/data/registry/addon_meta.dart';
import 'package:skystream/features/player/data/registry/addon_playback_launcher.dart';
import 'package:skystream/features/player/data/registry/addon_repository.dart';
import 'package:skystream/features/player/data/registry/addon_stream_service.dart';
import 'package:skystream/features/player/data/registry/addon_stream_source.dart';
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import '../../app/support/test_preferences.dart' show testPreferences;
import '../../support/fake_episode_links.dart';
import 'stremio_fakes.dart';

/// Reads what [entries] has, and nothing else: whatever a test doesn't list is
/// not to be asked.
ProviderReader _readerOf(List<(Object, Object?)> entries) =>
    <T>(ProviderListenable<T> provider) {
      for (final (key, value) in entries) {
        if (key == provider) return value as T;
      }
      throw StateError('read an unstubbed provider: $provider');
    };

StreamResult _link(String name, int height) => StreamResult(
  url: 'https://cdn.test/$name',
  source: '${height}p',
  quality: height,
  providerName: 'Plugin',
);

final _next = Episode(name: 'Two', url: 'two', season: 1, episode: 2);

MultimediaItem _show({String? source, String? provider}) => MultimediaItem(
  title: 'Show',
  url: 'show',
  posterUrl: '',
  contentType: MultimediaContentType.series,
  provider: provider,
  source: source,
  addonUrl: source == kAddonItemSource ? kBridgeUrl : null,
  addonType: 'series',
  tmdbId: 1399,
  episodes: [
    Episode(name: 'One', url: 'one', season: 1, episode: 1),
    _next,
  ],
);

/// A provider that notes how it was asked.
class _Plugin extends SkyStreamProvider {
  _Plugin(this.answer);

  FutureOr<List<StreamResult>?> Function() answer;
  final asked = <String>[];

  @override
  String get name => 'Plugin';
  @override
  String get packageName => 'test.plugin';

  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) async {
    asked.add('now:$url');
    return (await answer())!;
  }

  @override
  Future<List<StreamResult>?> loadStreamsAhead(
    String url, {
    required CallScope scope,
  }) async {
    asked.add('ahead:$url');
    return answer();
  }
}

/// One that says nothing of asking ahead.
class _Older extends SkyStreamProvider {
  var asked = false;

  @override
  String get name => 'Older';
  @override
  String get packageName => 'test.older';

  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) async {
    asked = true;
    return [_link('a.mp4', 1080)];
  }
}

final class _Debrid extends Fake implements DebridService {
  final asked = <({String magnet, bool isEpisode})>[];

  @override
  Future<DebridAnswer> unrestrict(
    String magnet, {
    String? fileName,
    bool isEpisode = false,
    required CallScope scope,
    void Function(DebridProgress progress)? onStep,
  }) async {
    asked.add((magnet: magnet, isEpisode: isEpisode));
    return const DebridDirect(DebridLink(url: 'https://debrid.test/two.mkv'));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final settings = (
    playerSettingsProvider,
    const AsyncValue<PlayerSettings>.data(PlayerSettings()),
  );
  final history = (watchHistoryProvider, const <HistoryItem>[]);
  late final KnownServers known;
  setUpAll(() async => known = KnownServers(await testPreferences()));

  /// The links that were looked at, by their names, in order.
  late List<String> checked;
  setUp(() => checked = []);

  /// Runs [body] with every link a film but those in [dead].
  Future<T> online<T>(
    Future<T> Function() body, {
    Set<String> dead = const <String>{},
  }) => http.runWithClient(
    body,
    () => MockClient((request) async {
      final name = request.url.pathSegments.last;
      if (request.method == 'GET') checked.add(name);
      return http.Response('', dead.contains(name) ? 404 : 206);
    }),
  );

  Future<LinksAhead?> ahead(
    List<(Object, Object?)> bound, {
    MultimediaItem? item,
    String videoUrl = 'two',
    StreamResult? playing,
    CallScope? scope,
    void Function(LinksAhead links)? onLinks,
  }) => askAhead(
    read: _readerOf([...bound, (knownServersProvider, known)]),
    item: item ?? _show(),
    videoUrl: videoUrl,
    episode: _next,
    playing: playing,
    scope: scope ?? CallScope(),
    onLinks: onLinks,
  );

  Future<ResolvedPlayback> played(
    List<(Object, Object?)> bound,
    LinksAhead? ahead, {
    MultimediaItem? item,
    StreamResult? playing,
    void Function(int index, ProbeOutcome outcome)? onProbe,
  }) => resolvePlayback(
    read: _readerOf([...bound, (knownServersProvider, known)]),
    item: item ?? _show(),
    videoUrl: 'two',
    scope: CallScope(),
    episode: _next,
    playing: playing,
    ahead: ahead,
    onProbe: onProbe,
  );

  Future<StreamResult?> chosen(
    List<(Object, Object?)> bound,
    LinksAhead? ahead, {
    MultimediaItem? item,
    StreamResult? playing,
  }) => choiceAhead(
    ahead!,
    read: _readerOf(bound),
    item: item ?? _show(),
    playing: playing,
  );

  group("a provider's links", () {
    late _Plugin plugin;
    late List<(Object, Object?)> bound;
    setUp(() {
      plugin = _Plugin(
        () => [
          _link('a.mp4', 1080),
          _link('b.mp4', 1080),
          _link('c.mp4', 1080),
        ],
      );
      bound = [(activeProviderProvider, plugin), settings, history];
    });

    test('are asked for once and checked up to the first good one, which then '
        'opens without a word to anybody', () async {
      final answer = await online(() => ahead(bound), dead: {'a.mp4'});
      expect(plugin.asked, ['ahead:two']);
      expect(checked, ['a.mp4', 'b.mp4']);

      checked.clear();
      expect((await chosen(bound, answer))?.url, 'https://cdn.test/b.mp4');
      expect(checked, isEmpty);
      final probes = <int, ProbeOutcome>{};
      final resolved = await online(
        () => played(
          bound,
          answer,
          onProbe: (index, outcome) => probes[index] = outcome,
        ),
      );
      expect(resolved.selected.url, 'https://cdn.test/b.mp4');
      expect(resolved.askedAhead, answer!.askedAt);
      expect(probes.keys, [0, 1]);
      expect(probes[0], ProbeOutcome.gone);
      expect(probes[1]!.reached, isTrue);
      expect(plugin.asked, ['ahead:two']);
      expect(checked, isEmpty);
    });

    test('are put in order by the link that played last, and one that nobody '
        'looked at is checked', () async {
      plugin.answer = () => [_link('high.mp4', 1080), _link('low.mp4', 480)];
      final answer = await online(
        () => ahead(bound, playing: _link('one-high.mp4', 1080)),
      );
      expect(checked, ['high.mp4']);

      checked.clear();
      final low = _link('one-low.mp4', 480);
      expect(await chosen(bound, answer, playing: low), isNull);
      expect(checked, isEmpty);
      final resolved = await online(() => played(bound, answer, playing: low));
      expect(resolved.selected.url, 'https://cdn.test/low.mp4');
      expect(checked.first, 'low.mp4');
      expect(plugin.asked, ['ahead:two']);
    });

    test('are asked for once more when all are dead, when there are none, and '
        'when the ask fails', () async {
      expect(
        await online(() => ahead(bound), dead: {'a.mp4', 'b.mp4', 'c.mp4'}),
        isNull,
      );
      for (final answer in <FutureOr<List<StreamResult>?> Function()>[
        () => const [],
        () => throw StateError('the site is away'),
        () => throw const ExtensionScreenEnded(),
      ]) {
        plugin.answer = answer;
        expect(await online(() => ahead(bound)), isNull);
      }
    });

    test(
      'are there before the check is over, and what it finds out is added',
      () async {
        LinksAhead? early;
        final answer = await online(
          () => ahead(
            bound,
            onLinks: (links) {
              expect(checked, isEmpty);
              early = links;
            },
          ),
          dead: {'a.mp4'},
        );
        expect(early, same(answer));
      },
    );

    test('are looked at for half a minute, and then no more', () {
      plugin.answer = () => [
        for (var i = 0; i < 50; i++) _link('$i.mp4', 1080),
      ];
      // With settings the kind of network would be asked for, and that answer
      // doesn't come by this clock.
      final unsettled = [
        (activeProviderProvider, plugin),
        (playerSettingsProvider, const AsyncValue<PlayerSettings>.loading()),
        history,
      ];
      fakeAsync((async) {
        LinksAhead? answer;
        unawaited(
          http.runWithClient(
            () => ahead(unsettled).then((links) => answer = links),
            () => MockClient((request) async {
              if (request.method == 'GET') {
                checked.add(request.url.pathSegments.last);
              }
              await Future<void>.delayed(const Duration(seconds: 2));
              return http.Response('', 404);
            }),
          ),
        );
        async.elapse(const Duration(seconds: 29));
        expect(answer, isNull);
        async.elapse(const Duration(seconds: 2));
        // Nobody has looked at the rest, so one of them may play.
        expect(answer, isNotNull);
        final looked = checked.length;
        expect(looked, inInclusiveRange(2, 20));
        async.elapse(const Duration(minutes: 2));
        expect(checked, hasLength(looked));
      });
    });

    test('are not asked for ahead of a provider that has no way to', () async {
      final older = _Older();
      expect(
        await ahead([(activeProviderProvider, older), settings, history]),
        isNull,
      );
      expect(older.asked, isFalse);
    });

    test('are nothing to one who has left', () async {
      final scope = CallScope();
      final links = Completer<List<StreamResult>>();
      plugin.answer = () => links.future;
      final answer = online(() => ahead(bound, scope: scope));
      await pumpEventQueue();
      scope.cancel();
      links.complete([_link('a.mp4', 1080)]);
      expect(await answer, isNull);
      expect(checked, isEmpty);
    });

    test('nobody is asked for a file, or for a torrent that is the episode '
        'itself', () async {
      expect(await ahead([], videoUrl: '/films/two.mkv'), isNull);
      expect(await ahead([], videoUrl: 'magnet:?xt=urn:btih:two'), isNull);
      expect(await ahead([], videoUrl: ''), isNull);
    });
  });

  group("an add-on's links", () {
    late FakeStreamService service;
    late _Debrid debrid;
    late List<(Object, Object?)> bound;
    final item = _show(source: kAddonItemSource, provider: 'Bridge');
    setUp(() {
      service = FakeStreamService([
        AddonStreamSource(
          addon: ExtensionIds.stremio(kBridgeUrl),
          addonName: 'Bridge',
          manifestId: 'com.bridge',
          infoHash: 'a' * 40,
          name: '1080p',
        ),
      ]);
      debrid = _Debrid();
      bound = [
        (activeProviderProvider, null),
        settings,
        history,
        (addonRepositoryProvider, BridgeRepo().build()),
        (addonStreamServiceProvider, service),
        (addonStreamConverterProvider, const AddonStreamConverter()),
        (heightOrderProvider, () async => null),
      ];
    });

    // Asking debrid for one, or opening one of its links, can start a download
    // on the person's account.
    test('are asked for with nobody waiting, and no more: debrid and the '
        'check follow as the episode plays', () async {
      final answer = await online(() => ahead(bound, item: item));
      expect(service.asked.single.personWaiting, isFalse);
      expect(await chosen(bound, answer, item: item), isNull);
      expect(checked, isEmpty);

      final resolved = await online(
        () => played(
          [
            ...bound,
            (
              debridSettingsProvider.future,
              Future<DebridConfig>.value(
                const DebridConfig(
                  provider: DebridProvider.realDebrid,
                  apiKey: 'made-up-key',
                ),
              ),
            ),
            (debridServiceProvider, debrid),
          ],
          answer,
          item: item,
        ),
      );
      expect(debrid.asked.single.isEpisode, isTrue);
      expect(resolved.selected.url, 'https://debrid.test/two.mkv');
      expect(resolved.askedAhead, isNotNull);
      expect(checked, ['two.mkv']);
      expect(service.asked, hasLength(1));
    });
  });

  group('what is found for a TMDB title', () {
    final item = _show(source: kTmdbItemSource);
    final watched = _link('one.mp4', 1080);
    late FakeEpisodeLinks links;
    late List<(Object, Object?)> bound;
    setUp(() {
      links = FakeEpisodeLinks([_link('a.mp4', 1080), _link('b.mp4', 480)]);
      bound = [
        (episodeLinksProvider, links),
        (activeProviderProvider, null),
        settings,
        history,
      ];
    });

    test('is asked for ahead, unchecked, and used as it came', () async {
      final answer = await online(
        () => ahead(bound, item: item, playing: watched),
      );
      expect(await chosen(bound, answer, item: item, playing: watched), isNull);
      expect(await chosen(bound, answer, item: item), isNull);
      expect(links.calls.single.ahead, isTrue);
      expect(checked, isEmpty);

      final resolved = await online(
        () => played(bound, answer, item: item, playing: watched),
      );
      expect(resolved.selected.url, 'https://cdn.test/a.mp4');
      expect(checked, ['a.mp4']);
      expect(links.calls, hasLength(1));
    });

    test('is asked for again once another link plays', () async {
      final answer = await ahead(bound, item: item, playing: watched);
      final resolved = await online(
        () => played(
          bound,
          answer,
          item: item,
          playing: _link('one-low.mp4', 480),
        ),
      );
      expect(resolved.selected.url, 'https://cdn.test/b.mp4');
      expect(resolved.askedAhead, isNull);
      expect(links.calls.map((call) => call.ahead), [true, false]);
    });

    test('is asked for again when a torrent came first: debrid may have '
        'it', () async {
      links.onFind = (_, _) => [
        const StreamResult(url: 'magnet:?xt=urn:btih:two', source: 'Torrent'),
      ];
      expect(await ahead(bound, item: item), isNull);
    });
  });
}
