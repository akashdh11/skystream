import 'dart:async';

import 'package:flutter/services.dart';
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
        StreamResult,
        kTmdbItemSource;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, ExtensionCancelled;
import 'package:skystream/common/device/screen_quality.dart'
    show deviceQualityProvider;
import 'package:skystream/common/extensions/failure_reason.dart'
    show ExtensionProblem;
import 'package:skystream/common/sources/episode_links.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/data/known_servers.dart';
import 'package:skystream/features/player/data/proxy/server_habit.dart';
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import '../../app/support/test_preferences.dart' show testPreferences;
import '../../support/fake_episode_links.dart';

/// A provider reader backed by a fixed table, so the resolver can be exercised
/// without a container. Reading anything not listed is a failure rather than a
/// null, which keeps the tests honest about what the resolver actually touches.
///
/// Keys match by `==`: Riverpod makes a provider's `.notifier` anew at each
/// access, and those compare equal (Ruling 2I-13). A plain provider's `==` is
/// its identity.
ProviderReader readerOf(List<(Object, Object?)> entries) {
  return <T>(ProviderListenable<T> provider) {
    for (final (key, value) in entries) {
      if (key == provider) return value as T;
    }
    throw StateError('resolver read an unstubbed provider: $provider');
  };
}

MultimediaItem itemWith({String? provider}) => MultimediaItem(
  title: 'Test Movie',
  url: 'https://example.com/title/1',
  posterUrl: '',
  provider: provider,
);

StreamResult streamAt(String url, String source) =>
    StreamResult(url: url, source: source, providerName: 'Plugin');

/// A plugin that hands back a fixed list. The interface is small enough to
/// satisfy outright, which keeps the fake honest about what the resolver calls.
class FakePlugin extends SkyStreamProvider {
  FakePlugin(this.streams);

  final List<StreamResult> streams;

  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) async => streams;

  @override
  String get packageName => 'com.skystream.fake';
  @override
  String get name => 'Fake';
  @override
  String? get checkSource => null;
}

/// A provider whose links went to its own full-screen screen (a game).
class _ScreenPlugin extends FakePlugin {
  _ScreenPlugin() : super(const []);

  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) async => throw const ExtensionScreenEnded();
}

/// Who gives up in these tests.
const _pluginId = ExtensionId(ExtensionSystem.skystream, 'com.skystream.fake');

/// A provider that answers when, and as, a test says. It notes the scope of
/// each ask.
class _SlowPlugin extends FakePlugin {
  _SlowPlugin(this.answer) : super(const []);

  final Future<List<StreamResult>> Function(CallScope scope) answer;
  final asked = <CallScope>[];

  /// Those of them that nobody waits for.
  final ahead = <CallScope>[];

  @override
  Future<List<StreamResult>?> loadStreamsAhead(
    String url, {
    required CallScope scope,
  }) {
    ahead.add(scope);
    return answer(scope);
  }

  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) {
    asked.add(scope);
    return answer(scope);
  }
}

/// A history that remembers the link a title was last watched on.
class _LastLink extends Fake implements HistoryRepository {
  _LastLink(this.url);

  final String? url;

  @override
  String? getLastStreamUrl(String url) => this.url;
}

Matcher _failure(StreamResolutionFailure failure) =>
    isA<StreamResolutionException>().having(
      (e) => e.failure,
      'failure',
      failure,
    );
final Matcher _cancelled = _failure(StreamResolutionFailure.cancelled);

/// The registry over a fixed list, as the player's tests subclass it.
class _Serving extends ExtensionManager {
  _Serving(this.providers);

  final List<SkyStreamProvider> providers;

  @override
  List<SkyStreamProvider> build() => providers;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final defaults = <(Object, Object?)>[
    (activeProviderProvider, null),
    (
      playerSettingsProvider,
      const AsyncValue<PlayerSettings>.data(PlayerSettings()),
    ),
    (watchHistoryProvider, const <HistoryItem>[]),
    (
      deviceQualityProvider,
      () async => (covering: StreamQualityTier.q1080, highest: null),
    ),
  ];
  late final KnownServers known;
  setUpAll(() async {
    known = KnownServers(await testPreferences());
    defaults.add((knownServersProvider, known));
  });

  // On Windows a share on the network plays for such a link alone.
  test('a link is typed when the developer page opened the player with it', () {
    final found = [streamAt('https://cdn.example/720.mp4', '720p')];
    for (final (provider, sources, typed) in [
      ('Remote', null, true),
      // An extension that calls itself so.
      ('Remote', found, false),
      ('com.test.plugin', null, false),
      ('Local', null, false),
      (null, null, false),
    ]) {
      expect(
        isTypedLink(itemWith(provider: provider), sources),
        typed,
        reason: '$provider, ${sources?.length} sources',
      );
    }
  });

  /// [defaults], and a provider that answers with [links]. Nobody has ranked
  /// them yet, so they are checked three at a time from the start.
  ProviderReader providing(List<StreamResult> links) =>
      readerOf([(activeProviderProvider, FakePlugin(links)), ...defaults]);

  group('resolvePlayback', () {
    // The bug this whole file exists for: PlayerLaunch.videoUrl is a plugin
    // resolution token, and plugins are free to make it a JSON array. Phase 5
    // called Uri.parse on it and threw FormatException before playback began.
    test('a videoUrl that is not a URI resolves via the streams', () async {
      const token =
          '[{"source":"https://cdn.example/480.mp4","quality":"480p"},'
          '{"source":"https://cdn.example/720.mp4","quality":"720p"}]';

      final resolved = await resolvePlayback(
        read: readerOf(defaults),
        item: itemWith(),
        videoUrl: token,
        scope: CallScope(),
        preloadedStreams: [
          streamAt('https://cdn.example/480.mp4', '480p'),
          streamAt('https://cdn.example/720.mp4', '720p'),
        ],
        probeCandidates: 0,
      );

      expect(resolved.streams, hasLength(2));
      expect(resolved.selected.url, isNot(token));
      expect(Uri.parse(resolved.selected.url).hasScheme, isTrue);
    });

    test('local playback needs no provider and no plugin call', () async {
      final resolved = await resolvePlayback(
        read: readerOf(defaults),
        item: itemWith(provider: 'Local'),
        videoUrl: '/Users/me/Movies/movie.mkv',
        scope: CallScope(),
        probeCandidates: 0,
      );

      expect(resolved.streams, hasLength(1));
      expect(resolved.selected.url, '/Users/me/Movies/movie.mkv');
      expect(resolved.selected.source, 'Video');
    });

    test(
      'a torrent resolves to a torrent stream rather than a plugin call',
      () async {
        final resolved = await resolvePlayback(
          read: readerOf(defaults),
          item: itemWith(),
          videoUrl: 'magnet:?xt=urn:btih:abc',
          scope: CallScope(),
          probeCandidates: 0,
        );

        expect(resolved.selected.source, 'Torrent');
      },
    );

    test('no provider and nothing preloaded fails with a message', () async {
      expect(
        () => resolvePlayback(
          read: readerOf(defaults),
          item: itemWith(),
          videoUrl: 'https://example.com/episode/1',
          scope: CallScope(),
          probeCandidates: 0,
        ),
        throwsA(
          isA<StreamResolutionException>().having(
            (e) => e.message,
            'message',
            'No provider selected.',
          ),
        ),
      );
    });

    test(
      'with no active provider, a stamp no provider serves ends noProvider',
      () async {
        // The registry serves another plugin, which would answer: a stamp it
        // doesn't serve never plays its links (Ruling 2I-4).
        final other = FakePlugin([
          streamAt('https://cdn.example/other.mp4', 'Other'),
        ]);
        await expectLater(
          resolvePlayback(
            read: readerOf([
              (extensionManagerProvider.notifier, _Serving([other])),
              ...defaults,
            ]),
            item: itemWith(provider: 'com.test.gone'),
            videoUrl: 'https://example.com/episode/1',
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
      },
    );

    test("a Play an extension's full-screen window took fails as extensionScreen, for the player to leave quietly", () async {
      expect(
        () => resolvePlayback(
          read: readerOf([
            (activeProviderProvider, _ScreenPlugin()),
            ...defaults,
          ]),
          item: itemWith(),
          videoUrl: 'https://example.com/episode/1',
          scope: CallScope(),
          probeCandidates: 0,
        ),
        throwsA(
          isA<StreamResolutionException>().having(
            (e) => e.failure,
            'failure',
            StreamResolutionFailure.extensionScreen,
          ),
        ),
      );
    });
  });

  // Both source sheets put the tapped row first and hand the whole list over.
  // Ranking that list again opens whatever the settings prefer instead of what
  // the viewer pressed.
  group('a hand-picked source', () {
    List<StreamResult> tapped720Beneath1080() => [
      streamAt('https://cdn.example/720.mp4', '720p · 1.2 GB · 40 seeds'),
      streamAt('https://cdn.example/1080.mp4', '1080p · 2.4 GB · 12 seeds'),
    ];

    ProviderReader readerWith(
      PlayerSettings settings, {
      List<HistoryItem> history = const [],
    }) => readerOf([
      (playerSettingsProvider, AsyncValue<PlayerSettings>.data(settings)),
      (watchHistoryProvider, history),
      ...defaults,
    ]);

    test('opens the tapped source, not the preferred tier', () async {
      final resolved = await resolvePlayback(
        read: readerWith(const PlayerSettings()),
        item: itemWith(),
        videoUrl: 'https://example.com/episode/1',
        scope: CallScope(),
        preloadedStreams: tapped720Beneath1080(),
        probeCandidates: 0,
      );

      expect(resolved.index, 0);
      expect(resolved.selected.url, 'https://cdn.example/720.mp4');
    });

    // atOrAbove used to drop the tapped row out of the list altogether, so it
    // was not even reachable from the player's Sources tab afterwards.
    test('is not filtered out of its own candidate list', () async {
      final resolved = await resolvePlayback(
        read: readerWith(
          const PlayerSettings(qualityFilterMode: QualityFilterMode.atOrAbove),
        ),
        item: itemWith(),
        videoUrl: 'https://example.com/episode/1',
        scope: CallScope(),
        preloadedStreams: tapped720Beneath1080(),
        probeCandidates: 0,
      );

      expect(resolved.streams.map((s) => s.url), [
        'https://cdn.example/720.mp4',
        'https://cdn.example/1080.mp4',
      ]);
      expect(resolved.qualityFilteredFallback, isFalse);
    });

    // Resuming on the last working source is for a list the resolver picked
    // from. A tap is more recent evidence than the last thing watched.
    test('outranks the source watch history remembers', () async {
      final resolved = await resolvePlayback(
        read: readerWith(
          const PlayerSettings(
            wifiQuality: QualityPreference.any,
            mobileQuality: QualityPreference.any,
          ),
          history: [
            HistoryItem(
              item: itemWith(),
              position: 60,
              duration: 3600,
              lastStreamUrl: 'https://cdn.example/1080.mp4',
              timestamp: 0,
            ),
          ],
        ),
        item: itemWith(),
        videoUrl: 'https://example.com/episode/1',
        scope: CallScope(),
        preloadedStreams: tapped720Beneath1080(),
        probeCandidates: 0,
      );

      expect(resolved.selected.url, 'https://cdn.example/720.mp4');
    });
  });

  // Ethernet-connected televisions and desktops are core targets, and asking
  // for Wi-Fi specifically served every one of them the mobile-data
  // preference.
  group('the network the preference is chosen for', () {
    const channel = MethodChannel('dev.fluttercommunity.plus/connectivity');

    void connectedVia(String transport) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (call) async => call.method == 'check' ? <String>[transport] : null,
          );
    }

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    Future<String> sourceOpenedOn(String transport) async {
      connectedVia(transport);
      final resolved = await resolvePlayback(
        read: readerOf([
          (
            activeProviderProvider,
            FakePlugin([
              streamAt('https://cdn.example/1080.mp4', '1080p'),
              streamAt('https://cdn.example/480.mp4', '480p'),
            ]),
          ),
          (
            playerSettingsProvider,
            const AsyncValue<PlayerSettings>.data(
              PlayerSettings(
                wifiQuality: QualityPreference.q480,
                mobileQuality: QualityPreference.q1080,
              ),
            ),
          ),
          (watchHistoryProvider, const <HistoryItem>[]),
        ]),
        item: itemWith(),
        videoUrl: 'https://example.com/episode/1',
        scope: CallScope(),
        probeCandidates: 0,
      );
      return resolved.selected.source;
    }

    test('a wired link takes the unmetered preference', () async {
      expect(await sourceOpenedOn('ethernet'), '480p');
    });

    test('wi-fi takes the unmetered preference', () async {
      expect(await sourceOpenedOn('wifi'), '480p');
    });

    test('cellular takes the mobile preference', () async {
      expect(await sourceOpenedOn('mobile'), '1080p');
    });

    // The links closest to what was playing come first, which is what the
    // viewer wants for as long as they are where they were.
    group('and the next episode', () {
      StreamResult link(String name, int? height) => StreamResult(
        url: 'https://cdn.example/$name-$height.mkv',
        source: height == null ? 'Server 1' : '${height}p',
        providerName: name,
        quality: height,
      );
      final next = [
        for (final height in [2160, 1080, 480]) ...[
          link('Beta', height),
          link('Alpha', height),
        ],
      ];

      Future<List<String>> orderOn(
        String transport, {
        required int? playing,
        required int? asked,
        QualityPreference mobile = QualityPreference.q1080,
        QualityPreference wifi = QualityPreference.q1080,
      }) async {
        connectedVia(transport);
        final resolved = await resolvePlayback(
          read: readerOf([
            (activeProviderProvider, FakePlugin(next)),
            (
              playerSettingsProvider,
              AsyncValue<PlayerSettings>.data(
                PlayerSettings(mobileQuality: mobile, wifiQuality: wifi),
              ),
            ),
            (historyRepositoryProvider, _LastLink(null)),
          ]),
          item: itemWith(),
          videoUrl: 'https://example.com/episode/2',
          scope: CallScope(),
          playing: link('Alpha', playing),
          playingAsked: asked,
          probeCandidates: 0,
        );
        return [
          for (final stream in resolved.streams)
            '${stream.providerName} ${stream.quality}',
        ];
      }

      test(
        'of a 4K one is no higher on mobile data than its setting',
        () async {
          final order = await orderOn('mobile', playing: 2160, asked: 2160);
          expect(order.first, 'Alpha 1080');
          expect(order.skip(4), unorderedEquals(['Alpha 2160', 'Beta 2160']));

          expect(
            (await orderOn(
              'mobile',
              playing: 1080,
              asked: 1080,
              mobile: QualityPreference.q480,
            )).first,
            'Alpha 480',
          );
        },
      );

      // The failover goes down this list too.
      test('of one that names no height is no higher there either', () async {
        final order = await orderOn('mobile', playing: null, asked: 1080);
        expect(order.first, 'Alpha 1080');
        expect(order.skip(4), unorderedEquals(['Alpha 2160', 'Beta 2160']));
      });

      test(
        'of one that was opened on mobile data goes back up at home',
        () async {
          final order = await orderOn(
            'wifi',
            playing: 480,
            asked: 480,
            mobile: QualityPreference.q480,
          );
          expect(order.first, 'Alpha 1080');
        },
      );

      test(
        'keeps the height that was picked by hand on the same network',
        () async {
          expect(
            (await orderOn('wifi', playing: 480, asked: 1080)).first,
            'Alpha 480',
          );
        },
      );
    });
  });

  // The probe is a parallel race that used to surface nothing at all while it
  // ran, so a five-source title spent the whole health check behind one
  // undifferentiated spinner. These callbacks are what the player narrates.
  group('probe reporting', () {
    /// A bare path is healthy without a socket; a schemeless token is refused
    /// without one either. Between them the whole probe runs offline.
    List<StreamResult> candidatesWithHealthyMiddle() => [
      streamAt('nothing-here-a', '1080p'),
      streamAt('/sources/b.mkv', '720p'),
      streamAt('nothing-here-c', '480p'),
    ];

    test('one whose server takes no browsers is not passed over, and its '
        'server is remembered', () async {
      ProbeOutcome? found;
      final resolved = await http.runWithClient(
        () => resolvePlayback(
          read: providing([
            streamAt('https://picky.test/a.mkv', '1080p'),
            streamAt('https://cdn.test/b.mkv', '720p'),
          ]),
          item: itemWith(),
          videoUrl: 'https://example.com/episode/1',
          scope: CallScope(),
          onProbe: (index, outcome) => index == 0 ? found = outcome : null,
        ),
        () => MockClient((request) async {
          final isRefused =
              request.url.host == 'picky.test' &&
              request.headers['User-Agent']!.contains('Mozilla/');
          return http.Response('', isRefused ? 403 : 206);
        }),
      );
      expect(resolved.selected.url, 'https://picky.test/a.mkv');
      expect(found, ProbeOutcome.healthy);
      expect(known.habitOfNames('picky.test:443'), ServerHabit.refusesBrowsers);
      expect(known.habitOfNames('cdn.test:443'), isNull);
    });

    test('every candidate is announced before any of them settles', () async {
      final events = <String>[];
      List<StreamResult>? candidates;

      final resolved = await resolvePlayback(
        read: providing(candidatesWithHealthyMiddle()),
        item: itemWith(),
        videoUrl: 'https://example.com/episode/1',
        scope: CallScope(),
        probeCandidates: 3,
        onCandidates: (streams) {
          candidates = streams;
          events.add('candidates:${streams.length}');
        },
        onProbe: (index, outcome) => events.add('$index:${outcome.name}'),
      );

      expect(candidates, hasLength(3));
      // The order matters as much as the contents: the list has to be known
      // before an index into it means anything, and the dispatch order is the
      // failover order.
      expect(events.take(4).toList(), <String>[
        'candidates:3',
        '0:trying',
        '1:trying',
        '2:trying',
      ]);

      final healthy = candidates!.indexWhere((s) => s.url == '/sources/b.mkv');
      expect(events, contains('$healthy:healthy'));
      for (var i = 0; i < candidates!.length; i++) {
        if (i == healthy) continue;
        expect(events, contains('$i:unhealthy'));
      }
      expect(resolved.index, healthy);
    });

    test(
      'the candidate list is reported even when nothing is probed',
      () async {
        List<StreamResult>? candidates;
        await resolvePlayback(
          read: readerOf(defaults),
          item: itemWith(provider: 'Local'),
          videoUrl: '/Users/me/Movies/movie.mkv',
          scope: CallScope(),
          probeCandidates: 0,
          onCandidates: (streams) => candidates = streams,
        );

        expect(
          candidates,
          hasLength(1),
          reason: 'a direct stream is still a source the viewer can be shown',
        );
      },
    );

    // A row picked from the source list while the check runs is a choice the
    // viewer made: the race ends on it, even on a row the check would have
    // passed over.
    test('a row picked during the check ends it on exactly that row', () async {
      final settled = <int>[];
      final resolved = await resolvePlayback(
        read: readerOf(defaults),
        item: itemWith(),
        videoUrl: 'https://example.com/episode/1',
        scope: CallScope(),
        preloadedStreams: candidatesWithHealthyMiddle(),
        probeCandidates: 3,
        onProbe: (index, outcome) {
          if (outcome != ProbeOutcome.trying) settled.add(index);
        },
        pick: Future<int>.value(2),
      );

      expect(
        resolved.index,
        2,
        reason: 'the check would have opened 1; the viewer asked for 2',
      );
      expect(
        settled,
        isNotEmpty,
        reason: 'the probes in flight still report what they find',
      );
    });
  });

  // The check used to look at the top three and stop. A dead one among them
  // was never replaced, and three dead ones opened the first of them anyway -
  // up to 25 s of stall - before failover walked the rest one at a time.
  group('the rolling check', () {
    StreamResult at(String name) =>
        StreamResult(url: 'https://cdn.test/$name.mkv', source: name);

    /// Answers each candidate by name: [dead] ones refuse both of the probe's
    /// requests, [held] ones wait on their completer and then answer, and
    /// everything else answers at once.
    MockClient answering({
      Set<String> dead = const <String>{},
      Map<String, Completer<void>> held = const <String, Completer<void>>{},
    }) => MockClient((request) async {
      final name = request.url.pathSegments.last.replaceAll('.mkv', '');
      await held[name]?.future;
      if (dead.contains(name)) {
        if (request.method == 'HEAD') return http.Response('', 404);
        throw http.ClientException('refused', request.url);
      }
      return http.Response('', 200);
    });

    Future<void> drain() async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    test('a candidate found dead is replaced by the next in line', () async {
      final b = Completer<void>();
      final dispatched = <int>[];
      await http.runWithClient(() async {
        final resolving = resolvePlayback(
          read: readerOf(defaults),
          item: itemWith(),
          videoUrl: 'https://example.com/episode/1',
          scope: CallScope(),
          preloadedStreams: [at('a'), at('b'), at('c'), at('d')],
          onProbe: (index, outcome) {
            if (outcome == ProbeOutcome.trying) dispatched.add(index);
          },
        );
        await drain();
        expect(
          dispatched,
          contains(3),
          reason: 'a is dead, so d is checked in its place',
        );

        b.complete();
        final resolved = await resolving;
        expect(resolved.index, 1, reason: 'b answers, and it outranks c and d');
      }, () => answering(dead: {'a'}, held: {'b': b}));
    });

    test('when the first three are dead, the next three are checked and the '
        'first reachable opens', () async {
      final dispatched = <int>[];
      final resolved = await http.runWithClient(
        () => resolvePlayback(
          read: readerOf(defaults),
          item: itemWith(),
          videoUrl: 'https://example.com/episode/1',
          scope: CallScope(),
          preloadedStreams: [
            at('a'),
            at('b'),
            at('c'),
            at('d'),
            at('e'),
            at('f'),
          ],
          onProbe: (index, outcome) {
            if (outcome == ProbeOutcome.trying) dispatched.add(index);
          },
        ),
        () => answering(dead: {'a', 'b', 'c', 'd'}),
      );

      expect(dispatched, containsAll(<int>[3, 4]));
      expect(resolved.index, 4, reason: 'e is the first that answers');
    });

    // The check is wrong about slow hosts, so all of them failing it is not
    // proof that none will play.
    test(
      'when every candidate is dead, the preferred one opens anyway',
      () async {
        final resolved = await http.runWithClient(
          () => resolvePlayback(
            read: readerOf(defaults),
            item: itemWith(),
            videoUrl: 'https://example.com/episode/1',
            scope: CallScope(),
            preloadedStreams: [at('a'), at('b'), at('c'), at('d')],
          ),
          () => answering(dead: {'a', 'b', 'c', 'd'}),
        );

        expect(resolved.index, 0);
      },
    );

    // The check ends as soon as the best link is known, and links still being
    // checked answer after it. One of those found dead used to leave its slot
    // empty, so the list showed three verdicts and then nothing.
    test(
      'a link found dead after the check settled is still replaced',
      () async {
        final b = Completer<void>();
        final dispatched = <int>[];
        await http.runWithClient(() async {
          final resolved = await resolvePlayback(
            read: providing([at('a'), at('b'), at('c'), at('d')]),
            item: itemWith(),
            videoUrl: 'https://example.com/episode/1',
            scope: CallScope(),
            onProbe: (index, outcome) {
              if (outcome == ProbeOutcome.trying) dispatched.add(index);
            },
          );
          expect(resolved.index, 0, reason: 'a answered first');
          expect(dispatched, isNot(contains(3)));

          b.complete();
          await drain();
          expect(
            dispatched,
            contains(3),
            reason: 'b died, so d takes its place',
          );
        }, () => answering(dead: {'b'}, held: {'b': b}));
      },
    );

    test('and nothing more is checked once the caller abandons it', () async {
      final b = Completer<void>();
      final abandon = Completer<void>();
      final dispatched = <int>[];
      await http.runWithClient(() async {
        await resolvePlayback(
          read: providing([at('a'), at('b'), at('c'), at('d')]),
          item: itemWith(),
          videoUrl: 'https://example.com/episode/1',
          scope: CallScope(),
          onProbe: (index, outcome) {
            if (outcome == ProbeOutcome.trying) dispatched.add(index);
          },
          abandon: abandon.future,
        );
        abandon.complete();
        await drain();

        b.complete();
        await drain();
        expect(dispatched, isNot(contains(3)));
      }, () => answering(dead: {'b'}, held: {'b': b}));
    });

    test('a web page is passed over like a dead link', () async {
      final outcomes = <int, ProbeOutcome>{};
      final resolved = await http.runWithClient(
        () => resolvePlayback(
          read: readerOf(defaults),
          item: itemWith(),
          videoUrl: 'https://example.com/episode/1',
          scope: CallScope(),
          preloadedStreams: [at('a'), at('b')],
          onProbe: (index, outcome) => outcomes[index] = outcome,
        ),
        () => MockClient((request) async {
          if (request.url.path.endsWith('/a.mkv')) {
            return http.Response(
              '<!doctype html><html><body>Link Generator</body></html>',
              200,
              headers: {'content-type': 'text/html'},
            );
          }
          return http.Response(
            'x',
            206,
            headers: {'content-range': 'bytes 0-0/10'},
          );
        }),
      );

      expect(resolved.index, 1);
      expect(outcomes[0], ProbeOutcome.notVideo);
    });

    // Fifty dead links at up to six seconds a batch is minutes of spinner.
    test('the time limit opens the best found so far', () async {
      final slow = Completer<void>();
      final resolved = await http.runWithClient(
        () => resolvePlayback(
          read: providing([at('a'), at('b')]),
          item: itemWith(),
          videoUrl: 'https://example.com/episode/1',
          scope: CallScope(),
          probeBudget: const Duration(milliseconds: 50),
        ),
        () => answering(held: {'a': slow}),
      );

      expect(
        resolved.index,
        1,
        reason: 'a has not answered, b has - no longer worth waiting on a',
      );
    });

    test('and the preferred one when nothing has answered', () async {
      final slow = Completer<void>();
      final resolved = await http.runWithClient(
        () => resolvePlayback(
          read: readerOf(defaults),
          item: itemWith(),
          videoUrl: 'https://example.com/episode/1',
          scope: CallScope(),
          preloadedStreams: [at('a'), at('b')],
          probeBudget: const Duration(milliseconds: 50),
        ),
        () => answering(held: {'a': slow, 'b': slow}),
      );

      expect(resolved.index, 0);
    });

    /// A media server's answer to the check's ranged GET, for a file of
    /// [bytes].
    MockClient serving(int bytes) => MockClient(
      (request) async => http.Response(
        'x',
        206,
        headers: {
          'content-type': 'video/x-matroska',
          'content-range': 'bytes 0-0/$bytes',
        },
      ),
    );

    // A lone candidate has nothing to be chosen over, but its check reads the
    // file's size, which the buffer rule sizes the first open from (spec
    // 1.2). It ran alongside the open, and the plan, made a few milliseconds
    // in, never saw it: a 4K file got the 1080p guess (P1 Part 5 research C,
    // section 1).
    test("a lone candidate's check answers before it opens, with the file's "
        'size', () async {
      final events = <String>[];
      final resolved = await http.runWithClient(
        () => resolvePlayback(
          read: readerOf(defaults),
          item: itemWith(),
          videoUrl: 'https://example.com/episode/1',
          scope: CallScope(),
          preloadedStreams: [at('lone')],
          onProbe: (index, outcome) => events.add('$index:${outcome.name}'),
        ),
        () => serving(4294967296),
      );

      expect(resolved.index, 0);
      expect(events, <String>['0:trying', '0:healthy']);
      expect(probedSizeOf(at('lone').url), 4294967296);
    });

    // The QoE suite opens most of its rows this way, memory-4k among them.
    test('so is a link opened on its own', () async {
      const link = 'https://cdn.test/direct.mkv';
      final events = <String>[];
      final resolved = await http.runWithClient(
        () => resolvePlayback(
          read: readerOf(defaults),
          item: itemWith(provider: 'Remote'),
          videoUrl: link,
          scope: CallScope(),
          onProbe: (index, outcome) => events.add('$index:${outcome.name}'),
        ),
        () => serving(7340032000),
      );

      expect(resolved.selected.url, link);
      expect(events, <String>['0:trying', '0:healthy']);
      expect(probedSizeOf(link), 7340032000);
    });

    test('but not a torrent or a file on this device', () async {
      final events = <String>[];
      for (final (provider, link) in [
        (null, 'magnet:?xt=urn:btih:abc'),
        ('Local', '/Users/me/Movies/a.mkv'),
      ]) {
        await resolvePlayback(
          read: readerOf(defaults),
          item: itemWith(provider: provider),
          videoUrl: link,
          scope: CallScope(),
          onProbe: (index, outcome) => events.add('$index:${outcome.name}'),
        );
      }

      expect(events, isEmpty);
    });

    testWidgets('one whose check never answers opens after a second', (
      tester,
    ) async {
      final silent = Completer<void>();
      ResolvedPlayback? resolved;
      await http.runWithClient(() async {
        unawaited(
          resolvePlayback(
            read: readerOf(defaults),
            item: itemWith(),
            videoUrl: 'https://example.com/episode/1',
            scope: CallScope(),
            preloadedStreams: [at('silent')],
          ).then((value) => resolved = value),
        );
        await tester.pump(kSingleProbeWait - const Duration(milliseconds: 1));
        expect(resolved, isNull, reason: 'its check is still out');

        await tester.pump(const Duration(milliseconds: 1));
        expect(resolved?.index, 0);
        // The check's own timeouts run out: its GET's, then its HEAD's.
        await tester.pump(kCheckTimeout * 2);
      }, () => answering(held: {'silent': silent}));
    });

    testWidgets('one refused, or answered with no size, opens at once with '
        'none, and the plan reads its label', (tester) async {
      for (final name in ['refused', 'unsized']) {
        ResolvedPlayback? resolved;
        await http.runWithClient(
          () async {
            unawaited(
              resolvePlayback(
                read: readerOf(defaults),
                item: itemWith(),
                videoUrl: 'https://example.com/episode/1',
                scope: CallScope(),
                preloadedStreams: [at(name)],
              ).then((value) => resolved = value),
            );
            await tester.pump();
          },
          () => MockClient((request) async {
            if (request.url.path == '/refused.mkv') {
              return http.Response('', 403);
            }
            return http.Response(
              'x',
              200,
              headers: {'content-type': 'video/mp4'},
            );
          }),
        );

        expect(resolved?.index, 0, reason: name);
        expect(probedSizeOf(at(name).url), isNull, reason: name);
      }
    });
  });

  // The sheets and the title pages put the link that is to open first, and an
  // add-on ranks its own. Asking a debrid link can start a download on the
  // person's account, so the others are left alone while the first may play.
  group('the check of a ranked list', () {
    /// Who was sent the check's ranged GET, in order.
    late List<String> asked;
    setUp(() => asked = <String>[]);

    StreamResult at(String name) =>
        StreamResult(url: 'https://ranked.test/$name', source: name);

    /// Every link can be sought in, but the [dead], which refuse, those
    /// [fromStart], whose server ignores byte ranges, and the [silent], which
    /// never answer. A [held] one waits for its completer first.
    MockClient links({
      Set<String> dead = const <String>{},
      Set<String> fromStart = const <String>{},
      Set<String> silent = const <String>{},
      Map<String, Completer<void>> held = const <String, Completer<void>>{},
    }) => MockClient((request) async {
      final name = request.url.pathSegments.last;
      if (request.method == 'GET') asked.add(name);
      if (silent.contains(name)) await Completer<void>().future;
      await held[name]?.future;
      if (dead.contains(name)) return http.Response('', 404);
      final whole = fromStart.contains(name);
      return http.Response(
        'x',
        whole ? 200 : 206,
        headers: {
          'content-type': 'video/mp4',
          if (!whole) 'content-range': 'bytes 0-1023/1048576',
        },
      );
    });

    /// What opens of [names], handed over in that order.
    Future<ResolvedPlayback> opened(
      List<String> names, {
      bool Function()? resumes,
      Future<int>? pick,
      CallScope? scope,
    }) => resolvePlayback(
      read: readerOf(defaults),
      item: itemWith(),
      videoUrl: 'https://example.com/episode/1',
      scope: scope ?? CallScope(),
      preloadedStreams: [for (final name in names) at(name)],
      resumes: resumes,
      pick: pick,
    );

    Future<void> drain() async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    test('asks the first alone, and nobody else once it answers', () async {
      await http.runWithClient(() async {
        final resolved = await opened(['a', 'b', 'c', 'd']);
        await drain();
        expect(resolved.index, 0);
        expect(asked, ['a']);
      }, links);
    });

    test('asks three of the others at once when the first is dead', () async {
      await http.runWithClient(() async {
        final resolved = await opened(['a', 'b', 'c', 'd', 'e']);
        await drain();
        expect(resolved.index, 1);
        expect(asked, ['a', 'b', 'c', 'd']);
      }, () => links(dead: {'a'}));
    });

    // The source list of a provider is filled up in the background. Here each
    // link that is asked may cost the person something.
    test('and asks for no more once it knows which one opens', () async {
      final c = Completer<void>();
      await http.runWithClient(() async {
        final resolved = await opened(['a', 'b', 'c', 'd', 'e']);
        expect(resolved.index, 1);
        c.complete();
        await drain();
        expect(asked, isNot(contains('e')), reason: 'c died, but b plays');
      }, () => links(dead: {'a', 'c'}, held: {'c': c}));
    });

    testWidgets('two silent hosts before a good one leave it time to open', (
      tester,
    ) async {
      ResolvedPlayback? resolved;
      await http.runWithClient(() async {
        unawaited(opened(['a', 'b', 'c']).then((value) => resolved = value));
        await tester.pump(kCheckTimeout);
        expect(asked, ['a'], reason: 'it may still answer the plain request');
        await tester.pump(kCheckTimeout);
        expect(asked, ['a', 'b', 'c']);
        expect(resolved, isNull, reason: 'b is the better one, and still out');

        await tester.pump(kProbeBudget - kCheckTimeout * 2);
        expect(resolved?.index, 2);
        // b's own timeouts run out.
        await tester.pump(kCheckTimeout * 2);
      }, () => links(silent: {'a', 'b'}));
    });

    testWidgets('when the time is up and nothing has answered, the first that '
        'is not known to be dead opens', (tester) async {
      ResolvedPlayback? resolved;
      await http.runWithClient(() async {
        unawaited(
          opened(['a', 'b', 'c', 'd']).then((value) => resolved = value),
        );
        // a had its two requests; the other three are still out.
        await tester.pump(kCheckTimeout);
        await tester.pump(kCheckTimeout);
        await tester.pump(
          kProbeBudget - kCheckTimeout * 2 - const Duration(milliseconds: 1),
        );
        expect(resolved, isNull);
        await tester.pump(const Duration(milliseconds: 1));
        expect(resolved?.index, 1);
        await tester.pump(kCheckTimeout * 2);
      }, () => links(silent: {'a', 'b', 'c', 'd'}));
    });

    testWidgets("so it is of a provider's list", (tester) async {
      // The quality setting is asked for by network, and only a stand-in
      // answers in a widget test.
      const network = MethodChannel('dev.fluttercommunity.plus/connectivity');
      final messenger = tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(network, (_) async => <String>['wifi']);
      addTearDown(() => messenger.setMockMethodCallHandler(network, null));
      ResolvedPlayback? resolved;
      await http.runWithClient(() async {
        unawaited(
          resolvePlayback(
            read: providing([
              for (final name in ['a', 'b', 'c', 'd', 'e', 'f']) at(name),
            ]),
            item: itemWith(),
            videoUrl: 'https://example.com/episode/1',
            scope: CallScope(),
          ).then((value) => resolved = value),
        );
        await tester.pump(kCheckTimeout);
        await tester.pump(kCheckTimeout);
        expect(asked, ['a', 'b', 'c', 'd', 'e', 'f']);
        await tester.pump(kProbeBudget - kCheckTimeout * 2);
        expect(resolved?.index, 3, reason: 'the first three had their time');
        await tester.pump(kCheckTimeout * 2);
      }, () => links(silent: {'a', 'b', 'c', 'd', 'e', 'f'}));
    });

    // A file whose server ignores byte ranges can only start over.
    test('with a place to resume, one that plays only from its start gives '
        'way to the next that can seek', () async {
      await http.runWithClient(() async {
        final resolved = await opened([
          'a', 'b', 'c', 'd', 'e', //
        ], resumes: () => true);
        await drain();
        expect(resolved.index, 2);
        expect(asked, ['a', 'b', 'c', 'd']);
      }, () => links(fromStart: {'a', 'b'}));
    });

    test('and opens from its start when none of the next three can', () async {
      await http.runWithClient(() async {
        final resolved = await opened([
          'a', 'b', 'c', 'd', 'e', //
        ], resumes: () => true);
        await drain();
        expect(resolved.index, 0);
        expect(asked, ['a', 'b', 'c', 'd']);
      }, () => links(fromStart: {'a', 'b', 'c', 'd'}));
    });

    test('a dead one among those three is replaced', () async {
      await http.runWithClient(() async {
        final resolved = await opened([
          'a', 'b', 'c', 'd', 'e', 'f', //
        ], resumes: () => true);
        await drain();
        expect(resolved.index, 4, reason: 'the first that can seek');
        expect(asked, ['a', 'b', 'c', 'd', 'e']);
      }, () => links(fromStart: {'a', 'b', 'd'}, dead: {'c'}));
    });

    test('with no place to resume it opens', () async {
      for (final resumes in [() => false, null]) {
        asked.clear();
        await http.runWithClient(() async {
          final resolved = await opened(['a', 'b'], resumes: resumes);
          await drain();
          expect(resolved.index, 0);
          expect(asked, ['a']);
        }, () => links(fromStart: {'a'}));
      }
    });

    test('a place found while the first is asked counts too', () async {
      var resumes = false;
      final answers = Completer<void>();
      await http.runWithClient(() async {
        final resolving = opened(['a', 'b'], resumes: () => resumes);
        await drain();
        expect(asked, ['a']);

        resumes = true;
        answers.complete();
        expect((await resolving).index, 1);
      }, () => links(fromStart: {'a'}, held: {'a': answers}));
    });

    test('the viewer who picks a row waits for nobody', () async {
      await http.runWithClient(() async {
        final resolved = await opened([
          'a', 'b', 'c', //
        ], pick: Future.value(2));
        await drain();
        expect(resolved.index, 2);
        expect(asked, ['a']);
      }, () => links(held: {'a': Completer<void>()}));
    });

    test('Back ends it, and nobody else is asked', () async {
      final a = Completer<void>();
      final scope = CallScope();
      await http.runWithClient(() async {
        final resolving = opened(['a', 'b', 'c'], scope: scope);
        await drain();
        expect(asked, ['a']);

        scope.cancel();
        await expectLater(resolving, throwsA(_cancelled));
        a.complete();
        await drain();
        expect(asked, ['a'], reason: 'a is dead, and nobody waits for b');
      }, () => links(dead: {'a'}, held: {'a': a}));
    });
  });

  // The sources of a title's page and the player's own list: who may be
  // reordered, and by what.
  group('the order of the list', () {
    const settings = PlayerSettings(
      wifiQuality: QualityPreference.q480,
      mobileQuality: QualityPreference.q480,
      qualityFilterMode: QualityFilterMode.atOrBelow,
    );
    List<StreamResult> mixed() => [
      streamAt('https://cdn.example/1080.mp4', '1080p'),
      streamAt('https://cdn.example/360.mp4', '360p'),
      streamAt('https://cdn.example/480.mp4', '480p'),
      streamAt('https://cdn.example/auto.mp4', 'Server'),
    ];
    List<(Object, Object?)> under480() => [
      (playerSettingsProvider, const AsyncValue<PlayerSettings>.data(settings)),
      ...defaults,
    ];

    test("a provider's follows the quality setting, and three of it are "
        'checked at once', () async {
      final trying = <String>[];
      late List<StreamResult> shown;
      final resolved = await http.runWithClient(
        () => resolvePlayback(
          read: readerOf([
            (activeProviderProvider, FakePlugin(mixed())),
            ...under480(),
          ]),
          item: itemWith(),
          videoUrl: 'https://example.com/episode/1',
          scope: CallScope(),
          onCandidates: (streams) => shown = streams,
          onProbe: (index, outcome) {
            if (outcome == ProbeOutcome.trying) trying.add(shown[index].source);
          },
        ),
        () => MockClient((_) async => http.Response('', 200)),
      );

      expect(resolved.streams.map((s) => s.source), ['480p', '360p', 'Server']);
      expect(resolved.selected.source, '480p');
      expect(trying, ['480p', '360p', 'Server']);
    });

    test(
      'one that was handed over stays as it is, whatever the setting',
      () async {
        final handed = mixed();
        final resolved = await resolvePlayback(
          read: readerOf(under480()),
          item: itemWith(),
          videoUrl: 'https://example.com/episode/1',
          scope: CallScope(),
          preloadedStreams: handed,
          // Even while another episode was playing: whoever handed the list
          // over has weighed that.
          playing: streamAt('https://cdn.example/e1.mp4', '480p'),
          probeCandidates: 0,
        );

        expect(resolved.streams, handed);
        expect(resolved.index, 0);
      },
    );

    /// The next episode's links, as the provider gives them.
    const next = <StreamResult>[
      StreamResult(
        url: 'https://cdn.example/a-1080.mp4',
        source: '1080p',
        providerName: 'Alpha',
      ),
      StreamResult(
        url: 'https://cdn.example/b-720.mp4',
        source: '720p',
        providerName: 'Beta',
      ),
      StreamResult(
        url: 'https://cdn.example/a-720-1.mp4',
        source: '720p',
        providerName: 'Alpha',
      ),
      StreamResult(
        url: 'https://cdn.example/a-720-2.mp4',
        source: '720p',
        providerName: 'Alpha',
      ),
    ];
    final series = MultimediaItem(
      title: 'Show',
      url: 'https://example.com/show',
      posterUrl: '',
      contentType: MultimediaContentType.series,
    );
    Future<ResolvedPlayback> nextEpisode({
      StreamResult? playing,
      String? remembered,
    }) => resolvePlayback(
      read: readerOf([
        (activeProviderProvider, FakePlugin(next)),
        (historyRepositoryProvider, _LastLink(remembered)),
        ...defaults,
      ]),
      item: series,
      videoUrl: 'https://example.com/show/2',
      scope: CallScope(),
      playing: playing,
      probeCandidates: 0,
    );

    test('a film goes on with the source it was left on', () async {
      final resolved = await resolvePlayback(
        read: readerOf([
          (activeProviderProvider, FakePlugin(next)),
          (historyRepositoryProvider, _LastLink(next.last.url)),
          ...defaults,
        ]),
        item: itemWith(),
        videoUrl: 'https://example.com/film',
        scope: CallScope(),
        probeCandidates: 0,
      );
      expect(resolved.selected.url, next.last.url);
    });

    // The remembered source compares addresses, and every episode has its
    // own, so it never found the source it promises to keep.
    test("the next episode of a provider's series goes on with the same source "
        'at the same height, not with the best one', () async {
      final resolved = await nextEpisode(
        playing: const StreamResult(
          url: 'https://cdn.example/episode-1.mp4',
          source: '720p',
          providerName: 'Alpha',
        ),
        remembered: 'https://cdn.example/episode-1.mp4',
      );

      expect(resolved.selected.url, 'https://cdn.example/a-720-1.mp4');
      expect(resolved.streams.map((s) => '${s.providerName} ${s.source}'), [
        'Alpha 720p', 'Alpha 720p', 'Beta 720p', 'Alpha 1080p', //
      ]);
    });

    // Retry, in the middle of that episode.
    test('and the very link it was on is found again', () async {
      final resolved = await nextEpisode(
        playing: next.last,
        remembered: next.last.url,
      );
      expect(resolved.selected.url, next.last.url);
    });

    test('the first episode opens the best one', () async {
      final resolved = await nextEpisode();
      expect(resolved.selected.url, 'https://cdn.example/a-1080.mp4');
    });
  });

  // It has no provider and no add-on of its own to ask.
  group('a TMDB title', () {
    MultimediaItem title({int? tmdbId = 1399}) => MultimediaItem(
      title: 'Show',
      url: 'tmdb:tv:1399',
      posterUrl: '',
      contentType: MultimediaContentType.series,
      source: kTmdbItemSource,
      tmdbId: tmdbId,
    );
    final episode = Episode(
      name: 'Two',
      url: 'tmdb:tv:1399:1:2',
      season: 1,
      episode: 2,
    );
    List<StreamResult> found() => [
      streamAt('https://cdn.example/4k.mp4', '2160p'),
      streamAt('https://cdn.example/480.mp4', '480p'),
      streamAt('https://cdn.example/1080.mp4', '1080p'),
    ];
    Future<ResolvedPlayback> resolved(
      List<(Object, Object?)> bound, {
      MultimediaItem? item,
      StreamResult? playing,
      List<StreamResult>? handed,
      CallScope? scope,
    }) => resolvePlayback(
      read: readerOf([...bound, ...defaults]),
      item: item ?? title(),
      videoUrl: episode.url,
      scope: scope ?? CallScope(),
      episode: episode,
      playing: playing,
      preloadedStreams: handed,
      probeCandidates: 0,
    );

    test('asks for the links of its episode, by what was playing, with no '
        'plugin installed', () async {
      final links = FakeEpisodeLinks(found());
      final scope = CallScope();
      final item = title();
      final playing = streamAt('https://cdn.example/e1.mp4', '1080p');

      final playback = await resolved(
        [(episodeLinksProvider, links)],
        item: item,
        playing: playing,
        scope: scope,
      );

      expect(links.calls, [
        (
          item: item,
          episode: episode,
          playing: playing,
          ahead: false,
          again: false,
          scope: scope,
        ),
      ]);
      expect(playback.selected.source, '1080p');
    });

    // No connectivity here, which counts as mobile data.
    test('and on mobile data by no more than its setting', () async {
      final links = FakeEpisodeLinks(found());
      final playback = await resolved([
        (episodeLinksProvider, links),
      ], playing: streamAt('https://cdn.example/e1.mp4', '2160p'));

      expect(links.calls.single.playing?.quality, 1080);
      expect(playback.selected.source, '1080p');
    });

    test('takes their order as it is, whatever the setting', () async {
      final links = FakeEpisodeLinks(found());
      final playback = await resolved([(episodeLinksProvider, links)]);
      expect(playback.streams.map((s) => s.source), ['2160p', '480p', '1080p']);
      expect(playback.index, 0);
    });

    test('checks the first of them alone', () async {
      final asked = <String>[];
      final playback = await http.runWithClient(
        () => resolvePlayback(
          read: readerOf([
            (episodeLinksProvider, FakeEpisodeLinks(found())),
            ...defaults,
          ]),
          item: title(),
          videoUrl: episode.url,
          scope: CallScope(),
          episode: episode,
        ),
        () => MockClient((request) async {
          asked.add(request.url.path);
          return http.Response('', 200);
        }),
      );
      expect(playback.index, 0);
      expect(asked, ['/4k.mp4']);
    });

    test('with a list handed over, nobody is asked', () async {
      // Nothing is bound, and reading what is not is an error here.
      final playback = await resolved(const [], handed: found());
      expect(playback.selected.source, '2160p');
    });

    test('one without ids has no links', () async {
      await expectLater(
        resolved([
          (episodeLinksProvider, FakeEpisodeLinks(found())),
        ], item: title(tmdbId: null)),
        throwsA(_failure(StreamResolutionFailure.noStreams)),
      );
    });

    test('and nobody is named as the one it waits for', () {
      final home = FakePlugin(const []);
      SkyStreamProvider? waitedFor(EpisodeLinks? links) => pluginFor(
        readerOf([
          (episodeLinksProvider, links),
          (activeProviderProvider, home),
          ...defaults,
        ]),
        title(),
        episode.url,
      );
      expect(waitedFor(FakeEpisodeLinks()), isNull);
      expect(waitedFor(null), same(home), reason: 'as before there were any');
    });

    test('while the app has no way to find any, it is as it was', () async {
      final home = FakePlugin([streamAt('https://cdn.example/p.mp4', 'P')]);
      final playback = await resolved([
        (episodeLinksProvider, null),
        (activeProviderProvider, home),
      ]);
      expect(playback.selected.source, 'P');
      await expectLater(
        resolved([(episodeLinksProvider, null)]),
        throwsA(_failure(StreamResolutionFailure.noProvider)),
      );
    });

    test('Back ends the ask', () async {
      final links = FakeEpisodeLinks()
        ..onFind = (_, _) => Completer<List<StreamResult>>().future;
      final scope = CallScope();
      final playback = resolved([(episodeLinksProvider, links)], scope: scope);
      scope.cancel();
      await expectLater(playback, throwsA(_cancelled));
    });
  });

  // Back, and a newer resolve, cancel the scope: nobody waits any more.
  group('a cancelled scope', () {
    Future<ResolvedPlayback> asking(
      SkyStreamProvider plugin,
      CallScope scope,
    ) => resolvePlayback(
      read: readerOf([(activeProviderProvider, plugin), ...defaults]),
      item: itemWith(),
      videoUrl: 'https://example.com/episode/1',
      scope: scope,
    );

    test("ends the provider's ask, and the answer is cancelled", () async {
      final scope = CallScope();
      final plugin = _SlowPlugin((scope) async {
        await scope.whenCancelled;
        throw const ExtensionCancelled(_pluginId);
      });
      final resolving = asking(plugin, scope);
      expect(plugin.asked, [same(scope)]);

      // Twice, as Back and then the player's own end do.
      scope
        ..cancel()
        ..cancel();
      await expectLater(resolving, throwsA(_cancelled));
    });

    test(
      'drops what a provider answers after it, and checks nothing',
      () async {
        final scope = CallScope();
        final answer = Completer<List<StreamResult>>();
        final requests = <Uri>[];
        final shown = <List<StreamResult>>[];
        await http.runWithClient(
          () async {
            final resolving = resolvePlayback(
              read: readerOf([
                (activeProviderProvider, _SlowPlugin((_) => answer.future)),
                ...defaults,
              ]),
              item: itemWith(),
              videoUrl: 'https://example.com/episode/1',
              scope: scope,
              onCandidates: shown.add,
            );
            scope.cancel();
            answer.complete([streamAt('https://cdn.example/late.mp4', 'Late')]);
            await expectLater(resolving, throwsA(_cancelled));
          },
          () => MockClient((request) async {
            requests.add(request.url);
            return http.Response('', 200);
          }),
        );
        expect(shown, isEmpty);
        expect(requests, isEmpty);
      },
    );

    // A runtime that closes, or no longer serves the provider, ends its calls
    // the same way. Somebody still waits for this one.
    test('is not what a runtime that gave up says', () async {
      final plugin = _SlowPlugin(
        (_) async => throw const ExtensionCancelled(_pluginId),
      );
      await expectLater(
        asking(plugin, CallScope()),
        throwsA(
          isA<StreamResolutionException>()
              .having(
                (e) => e.failure,
                'failure',
                StreamResolutionFailure.loadFailed,
              )
              .having((e) => e.problem, 'problem', ExtensionProblem.cutShort),
        ),
      );
    });
  });

  // A saved copy is handed over as the one link, while the title keeps its own
  // address: that is what its history is kept under.
  test(
    'a saved copy plays, though the address of its title is a torrent',
    () async {
      const copy = StreamResult(url: '/downloads/two.mkv', source: 'Video');
      final resolved = await resolvePlayback(
        read: readerOf(defaults),
        item: itemWith(),
        videoUrl: 'magnet:?xt=urn:btih:abc',
        scope: CallScope(),
        preloadedStreams: const [copy],
      );
      expect(resolved.streams, [copy]);
    },
  );

  // The same check the race runs, for one source on its own: a link opened
  // outside the top three is checked while it opens.
  group('isReachable', () {
    const stream = StreamResult(url: 'https://cdn.test/a.mkv', source: 'A');

    test('is true for a source that answers', () async {
      final ok = await http.runWithClient(
        () => isReachable(stream),
        () => MockClient((_) async => http.Response('', 200)),
      );
      expect(ok, isTrue);
    });

    test('is false for one that refuses both requests', () async {
      final ok = await http.runWithClient(
        () => isReachable(stream),
        () => MockClient((request) async {
          if (request.method == 'HEAD') return http.Response('', 404);
          throw http.ClientException('refused', request.url);
        }),
      );
      expect(ok, isFalse);
    });

    test('is false for one that answers with a web page', () async {
      final ok = await http.runWithClient(
        () => isReachable(stream),
        () => MockClient(
          (_) async => http.Response(
            '<!DOCTYPE html><html><head></head></html>',
            200,
            headers: {'content-type': 'text/html'},
          ),
        ),
      );
      expect(ok, isFalse);
    });
  });

  // The check reads what answered, not only that something did. PodCloud's
  // 10Gbps buttons answer 200 with a link generator - a web page whose script
  // sends a browser on to the file - and a server that ignores byte ranges
  // plays a file only from its start: no seeking, and no resuming.
  group('what the check finds', () {
    const file = StreamResult(url: 'https://cdn.test/a.mkv', source: 'A');

    Future<ProbeOutcome> probe(
      StreamResult stream,
      Future<http.Response> Function(http.Request request) answer,
    ) =>
        http.runWithClient(() => probeSource(stream), () => MockClient(answer));

    test('a web page is not a video', () async {
      final outcome = await probe(
        file,
        (_) async => http.Response(
          '<!DOCTYPE html>\n<html lang="en"><head><title>PodCloud - Link '
          'Generator</title></head><body></body></html>',
          200,
          headers: {'content-type': 'text/html; charset=UTF-8'},
        ),
      );
      expect(outcome, ProbeOutcome.notVideo);
    });

    test('a playlist a script serves as a web page is a playlist', () async {
      final outcome = await probe(
        const StreamResult(url: 'https://cdn.test/live.php?id=7', source: 'A'),
        (_) async => http.Response(
          '#EXTM3U\n#EXT-X-VERSION:3\n#EXTINF:10,\nseg0.ts\n',
          200,
          headers: {'content-type': 'text/html; charset=UTF-8'},
        ),
      );
      expect(outcome, ProbeOutcome.healthy);
    });

    test('a file served in ranges can be sought in', () async {
      final outcome = await probe(
        file,
        (_) async => http.Response(
          'x',
          206,
          headers: {
            'content-type': 'video/x-matroska',
            'content-range': 'bytes 0-0/19986728180',
          },
        ),
      );
      expect(outcome, ProbeOutcome.healthy);
    });

    test(
      'a file whose server ignores ranges plays only from the start',
      () async {
        // video-downloads.googleusercontent.com: 200 and the whole file from
        // byte 0, whatever range is asked for.
        final outcome = await probe(
          file,
          (_) async => http.Response(
            'the first bytes of the file',
            200,
            headers: {'content-type': 'video/mkv'},
          ),
        );
        expect(outcome, ProbeOutcome.unseekable);
        // An extension's interceptor may ask in another way.
        final asked = await probe(
          StreamResult(url: file.url, source: 'A', interceptorHandle: 'h'),
          (_) async =>
              http.Response('x', 200, headers: {'content-type': 'video/mkv'}),
        );
        expect(asked, ProbeOutcome.healthy);
      },
    );

    // The buffer rule sizes a file from its length over its runtime (spec
    // 1.2), and the check is the one request that sees the length.
    test(
      'the size a ranged answer gives is kept for the buffer rule',
      () async {
        const sized = StreamResult(
          url: 'https://cdn.test/sized.mkv',
          source: 'A',
        );
        await probe(
          sized,
          (_) async => http.Response(
            'x',
            206,
            headers: {
              'content-type': 'video/x-matroska',
              'content-range': 'bytes 0-0/19986728180',
            },
          ),
        );
        expect(probedSizeOf(sized.url), 19986728180);
      },
    );

    test('so is the length of a server that sends the whole file', () async {
      const whole = StreamResult(
        url: 'https://cdn.test/whole.mkv',
        source: 'A',
      );
      await probe(
        whole,
        (_) async => http.Response(
          'the first bytes of the file',
          200,
          headers: {
            'content-type': 'video/mkv',
            'content-length': '7340032000',
          },
        ),
      );
      expect(probedSizeOf(whole.url), 7340032000);
    });

    test(
      'the middle is asked for with no end, as the length tells it',
      () async {
        const unknown = StreamResult(
          url: 'https://cdn.test/no-length.mkv',
          source: 'A',
          headers: {'Referer': 'https://site.test/', 'Range': 'bytes=0-'},
        );
        const sized = StreamResult(
          url: 'https://cdn.test/length.mkv',
          source: 'A',
        );
        await probe(
          sized,
          (_) async => http.Response(
            'the first bytes of the file',
            200,
            headers: {
              'content-type': 'video/mkv',
              'content-length': '7340032000',
            },
          ),
        );
        final asked = <String>[];
        Future<bool?> middle(StreamResult stream, int? status) =>
            http.runWithClient(
              () => sendsMiddle(stream),
              () => MockClient((request) async {
                asked.add('${request.headers['Range']}');
                expect(request.headers['Referer'], stream.headers?['Referer']);
                if (status == null) throw http.ClientException('gone');
                return http.Response('x', status);
              }),
            );
        expect(await middle(unknown, 206), isTrue);
        expect(await middle(sized, 206), isTrue);
        expect(await middle(sized, 200), isFalse);
        expect(await middle(sized, 416), isFalse);
        // Neither says anything of the file.
        expect(await middle(sized, null), isNull);
        expect(await middle(sized, 503), isNull);
        expect(asked, [
          'bytes=1048576-',
          for (var i = 0; i < 5; i++) 'bytes=3670016000-',
        ]);
      },
    );

    test('a web page or a playlist leaves no size', () async {
      const page = StreamResult(url: 'https://cdn.test/page.mkv', source: 'A');
      await probe(
        page,
        (_) async => http.Response(
          '<!DOCTYPE html><html></html>',
          200,
          headers: {'content-type': 'text/html', 'content-length': '28'},
        ),
      );
      const list = StreamResult(
        url: 'https://cdn.test/sized.m3u8',
        source: 'A',
      );
      await probe(
        list,
        (_) async => http.Response(
          '#EXTM3U\n',
          200,
          headers: {
            'content-type': 'application/vnd.apple.mpegurl',
            'content-length': '8',
          },
        ),
      );
      expect((probedSizeOf(page.url), probedSizeOf(list.url)), (null, null));
    });

    test('a range with an unknown total says nothing', () {
      expect(fileSizeFromHeaders(206, {'content-range': 'bytes 0-0/*'}), null);
      expect(fileSizeFromHeaders(206, {'content-length': '1'}), null);
    });

    test('a playlist needs no ranges to be sought in', () async {
      final outcome = await probe(
        const StreamResult(url: 'https://cdn.test/a.m3u8', source: 'A'),
        (_) async => http.Response(
          '#EXTM3U\n',
          200,
          headers: {'content-type': 'application/vnd.apple.mpegurl'},
        ),
      );
      expect(outcome, ProbeOutcome.healthy);
    });

    test('a server that refuses the ranged request is asked plainly', () async {
      final outcome = await probe(file, (request) async {
        if (request.method == 'GET') {
          throw http.ClientException('reset', request.url);
        }
        return http.Response('', 200, headers: {'content-type': 'video/mp4'});
      });
      expect(outcome, ProbeOutcome.healthy);
    });
  });

  // The startup view names the plugin it is waiting on, and has to know when
  // there is none: a local file or a direct link is never handed to one.
  group('pluginFor', () {
    test('is the plugin resolution would ask', () {
      final plugin = FakePlugin(const []);
      final reader = readerOf([(activeProviderProvider, plugin), ...defaults]);

      expect(
        pluginFor(reader, itemWith(), 'https://example.com/episode/1'),
        same(plugin),
      );
    });

    test('is nobody for a local file or a torrent', () {
      final reader = readerOf(defaults);
      expect(
        pluginFor(reader, itemWith(provider: 'Local'), '/movies/a.mkv'),
        isNull,
      );
      expect(pluginFor(reader, itemWith(), 'magnet:?xt=urn:btih:abc'), isNull);
    });
  });

  test('a film or a show is known by its entry in a film database', () {
    MultimediaItem itemOf(
      MultimediaContentType type, {
      int? tmdbId,
      String? imdbId,
      int? year = 2026,
      Map<String, String>? syncData,
      List<Episode>? episodes,
    }) => MultimediaItem(
      title: 'T',
      year: year,
      url: 'https://example.com/t',
      posterUrl: '',
      contentType: type,
      tmdbId: tmdbId,
      imdbId: imdbId,
      syncData: syncData,
      episodes: episodes,
    );
    const known = [
      MultimediaContentType.movie,
      MultimediaContentType.series,
      MultimediaContentType.anime,
    ];
    for (final type in MultimediaContentType.values) {
      for (final item in [
        itemOf(type, tmdbId: 7),
        itemOf(type, imdbId: 'tt0000007'),
        itemOf(type, syncData: {'mal': '7'}),
        itemOf(type, syncData: {'anilist': '7'}),
      ]) {
        expect(isFilmByEntry(item), known.contains(type), reason: '$type');
      }
      for (final item in [
        itemOf(type),
        // What some extensions send where they have none.
        itemOf(type, tmdbId: 0, imdbId: ''),
        itemOf(type, syncData: {'mal': '', 'anilist': '0', 'other': '7'}),
        // A channel has no year, and may have a film's id by its name.
        itemOf(type, tmdbId: 7, imdbId: 'tt0000007', year: null),
        itemOf(
          type,
          episodes: [Episode(name: 'Server 1', url: 'https://a/1')],
        ),
      ]) {
        expect(isFilmByEntry(item), isFalse, reason: '$type');
      }
    }
  });

  group('isLiveSource', () {
    MultimediaItem itemOf(MultimediaContentType type) => MultimediaItem(
      title: 'T',
      url: 'https://example.com/t',
      posterUrl: '',
      contentType: type,
    );

    test('a livestream item is live whatever the url looks like', () {
      expect(
        isLiveSource(
          itemOf(MultimediaContentType.livestream),
          'https://cdn.example/channel.m3u8',
        ),
        isTrue,
      );
    });

    test('live protocols are live even on a movie item', () {
      for (final url in const [
        'rtmp://a/b',
        'rtsp://a/b',
        'mms://a/b',
        'udp://a/b',
        'rtp://a/b',
      ]) {
        expect(
          isLiveSource(itemOf(MultimediaContentType.movie), url),
          isTrue,
          reason: url,
        );
      }
    });

    test('a plain http movie is not live', () {
      expect(
        isLiveSource(itemOf(MultimediaContentType.movie), 'https://a/b.mp4'),
        isFalse,
      );
    });

    // However the item is labelled, these are files and seek normally.
    test('torrents and local files are never live', () {
      final live = itemOf(MultimediaContentType.livestream);
      expect(isLiveSource(live, 'magnet:?xt=urn:btih:abc'), isFalse);
      expect(isLiveSource(live, 'https://a/b.torrent'), isFalse);
      expect(isLiveSource(live, '/Users/me/Movies/a.mkv'), isFalse);
    });

    test('an empty url falls back to the content type', () {
      expect(
        isLiveSource(itemOf(MultimediaContentType.livestream), ''),
        isTrue,
      );
      expect(isLiveSource(itemOf(MultimediaContentType.movie), ''), isFalse);
    });

    // Plugins routinely type an IPTV channel as `movie`, and believing them
    // costs live caching, the reconnect loop and a sane progress record.
    test('iptv url shapes are live even on a movie item', () {
      for (final url in const [
        'https://portal.example/live/user/pass/1234.m3u8',
        'https://portal.example/iptv/channel/9.ts',
        'https://edge.example/hls/stream.m3u8',
        'https://edge.example/app/chunklist_w1234567.m3u8',
        'https://portal.example/get.php?username=u&password=p&type=m3u8',
        'https://portal.example/get.php?username=u&password=p&output=m3u8',
      ]) {
        expect(
          isLiveSource(itemOf(MultimediaContentType.movie), url),
          isTrue,
          reason: url,
        );
      }
    });

    test('the url shapes are matched case-insensitively', () {
      expect(
        isLiveSource(
          itemOf(MultimediaContentType.movie),
          'https://Portal.example/LIVE/user/pass/1234.M3U8',
        ),
        isTrue,
      );
    });

    // The whole point of keeping the patterns narrow: an on-demand HLS ladder
    // is also .m3u8, and calling it live would break seeking and resume.
    test('ordinary hls vod stays vod', () {
      for (final url in const [
        'https://cdn.example/movies/inception/master.m3u8',
        'https://cdn.example/assets/1234/index.m3u8',
        'https://cdn.example/assets/1234/playlist.m3u8',
        'https://cdn.example/assets/1234/720p/prog_index.m3u8',
        'https://cdn.example/title.m3u8',
        'https://cdn.example/deliver.mp4?output=mp4',
      ]) {
        expect(
          isLiveSource(itemOf(MultimediaContentType.movie), url),
          isFalse,
          reason: url,
        );
      }
    });

    // A URL that names itself on-demand beats a shape we only guessed at:
    // Xtream serves VOD from /movie/ and /series/, and Wowza cuts on-demand
    // HLS into chunklists under /vod/.
    test('an explicit vod path outranks a live-looking url shape', () {
      for (final url in const [
        'https://host/vod/_definst_/mp4:a.mp4/chunklist_w1.m3u8',
        'https://portal.example/movie/user/pass/4567.mkv',
        'https://portal.example/series/user/pass/8910.mp4',
        'https://cdn.example/vod/hls/stream.m3u8',
      ]) {
        expect(
          isLiveSource(itemOf(MultimediaContentType.movie), url),
          isFalse,
          reason: url,
        );
      }
    });

    // The veto is a tie-breaker between guesses, not a licence to override the
    // plugin's own metadata.
    test('an explicit vod path does not override a livestream item', () {
      expect(
        isLiveSource(
          itemOf(MultimediaContentType.livestream),
          'https://cdn.example/vod/hls/stream.m3u8',
        ),
        isTrue,
      );
    });

    test('a local iptv-looking path is still vod', () {
      expect(
        isLiveSource(
          itemOf(MultimediaContentType.movie),
          '/Users/me/Movies/live/a.m3u8',
        ),
        isFalse,
      );
    });
  });

  group('isTorrentSource', () {
    StreamResult s(String url, String source) =>
        StreamResult(url: url, source: source);

    test('magnet links and .torrent files need the torrent service', () {
      expect(isTorrentSource(s('magnet:?xt=urn:btih:abc', 'Torrent')), isTrue);
      expect(isTorrentSource(s('https://a/b.torrent', 'Torrent')), isTrue);
    });

    test('an ordinary http stream does not', () {
      expect(isTorrentSource(s('https://cdn.example/a.mp4', '1080p')), isFalse);
    });

    // A bare absolute path is normally a local file; only a torrent-sourced
    // one is a seeded file the service already knows about.
    test('a bare path counts only when the source says Torrent', () {
      expect(isTorrentSource(s('/downloads/movie.mkv', 'Torrent')), isTrue);
      expect(isTorrentSource(s('/Users/me/Movies/a.mkv', 'Video')), isFalse);
    });
  });

  group('isUncheckableSource', () {
    // Asked for over HTTP, a saved copy would be called unreachable.
    test('covers a file on this device, however its address is written', () {
      for (final url in const [
        '/storage/emulated/0/Download/a.mkv',
        'file:///Users/me/Movies/a.mkv',
        r'C:\Users\me\Videos\a.mkv',
        'D:/Videos/a.mkv',
      ]) {
        expect(
          isUncheckableSource(StreamResult(url: url, source: 'Video')),
          isTrue,
          reason: url,
        );
      }
    });

    test("covers a file TorrServer serves from a torrent it holds", () {
      // A pack file the viewer picked: its loopback address answers only
      // while that torrent is loaded, and a dead desktop server would read as
      // a network wait of five minutes.
      expect(
        isUncheckableSource(
          const StreamResult(
            url: 'http://127.0.0.1:8090/stream?link=abc&index=2&play',
            source: 'Torrent (S01E02.mkv)',
          ),
        ),
        isTrue,
      );
      expect(
        isUncheckableSource(
          const StreamResult(
            url: 'http://192.168.1.5:8090/stream?link=abc&index=2',
            source: 'LAN',
          ),
        ),
        isFalse,
        reason: "another machine's server is a server like any other",
      );
    });

    test('covers a file on this device, however its system writes the '
        'path', () {
      for (final path in [
        '/storage/emulated/0/Download/Skystream/A/A.mp4',
        r'D:\Downloads\Skystream\A\A.mp4',
        'E:/Skystream/A/A.mp4',
        'file:///Users/me/Downloads/Skystream/A/A.mp4',
      ]) {
        expect(
          isUncheckableSource(StreamResult(url: path, source: 'Downloaded')),
          isTrue,
          reason: path,
        );
      }
    });

    // Library opens a saved film this way (plan 5A, R14). Its path read as an
    // address of the scheme `d`, was asked for, and came out as unreachable.
    test('so a film saved on Windows opens without a check of its '
        'address', () async {
      const path = r'D:\Downloads\Skystream\A\A.mp4';
      final asked = <Uri>[];
      final events = <String>[];
      final resolved = await http.runWithClient(
        () => resolvePlayback(
          read: readerOf(defaults),
          item: itemWith(),
          videoUrl: 'https://example.com/title/1',
          preloadedStreams: const [
            StreamResult(url: path, source: 'Downloaded', providerName: ''),
          ],
          scope: CallScope(),
          onProbe: (index, outcome) => events.add('$index:${outcome.name}'),
        ),
        () => MockClient((request) async {
          asked.add(request.url);
          return http.Response('', 404);
        }),
      );
      expect(resolved.selected.url, path);
      expect(asked, isEmpty);
      expect(events, ['0:trying', '0:healthy']);
    });
  });

  group("reloadStreams, once a link's token has run out", () {
    const page = 'https://example.com/episode/1';
    final playing = streamAt('https://cdn.example/a.m3u8?t=old', 'A');

    Future<List<StreamResult>?> reload(
      List<(Object, Object?)> bound, {
      MultimediaItem? item,
      Episode? episode,
      String videoUrl = page,
      StreamResult? of,
      bool quietly = false,
      CallScope? scope,
    }) => reloadStreams(
      read: readerOf(bound),
      item: item ?? itemWith(),
      episode: episode,
      videoUrl: videoUrl,
      playing: of ?? playing,
      quietly: quietly,
      scope: scope ?? CallScope(),
    );

    test('asks the provider again, on the scope of the one who waits', () async {
      final fresh = [
        streamAt('https://cdn.example/b.m3u8?t=new', '480p'),
        streamAt('https://cdn.example/a.m3u8?t=new', '2160p'),
      ];
      final plugin = _SlowPlugin((_) async => fresh);
      final scope = CallScope();
      // Neither the settings nor the history are read: its order says nothing.
      final links = await reload([
        (activeProviderProvider, plugin),
      ], scope: scope);
      expect(links, same(fresh));
      expect(plugin.asked, [same(scope)]);
    });

    test(
      'asks it quietly while the film still plays, and gets nothing from one '
      'that cannot promise that',
      () async {
        final fresh = [streamAt('https://cdn.example/a.m3u8?t=new', '2160p')];
        final plugin = _SlowPlugin((_) async => fresh);
        final scope = CallScope();
        final links = await reload(
          [(activeProviderProvider, plugin)],
          quietly: true,
          scope: scope,
        );
        expect(links, same(fresh));
        expect(plugin.ahead, [same(scope)]);
        expect(plugin.asked, isEmpty);

        final other = FakePlugin(fresh);
        expect(
          await reload([(activeProviderProvider, other)], quietly: true),
          isNull,
        );
      },
    );

    test('lets through what the provider throws', () async {
      final plugin = _SlowPlugin((_) async => throw StateError('site down'));
      await expectLater(
        reload([(activeProviderProvider, plugin)]),
        throwsStateError,
      );
    });

    test('asks for the episode of a TMDB title by what was playing', () async {
      final links = FakeEpisodeLinks([
        streamAt('https://cdn.example/a.m3u8?t=new', 'A'),
      ]);
      final item = MultimediaItem(
        title: 'Show',
        url: 'tmdb:tv:1399',
        posterUrl: '',
        source: kTmdbItemSource,
        tmdbId: 1399,
      );
      final episode = Episode(
        name: 'Two',
        url: 'tmdb:tv:1399:1:2',
        season: 1,
        episode: 2,
      );
      final scope = CallScope();
      final fresh = await reload(
        [(episodeLinksProvider, links)],
        item: item,
        episode: episode,
        videoUrl: episode.url,
        scope: scope,
      );
      expect(fresh!.single.url, 'https://cdn.example/a.m3u8?t=new');
      await reload(
        [(episodeLinksProvider, links)],
        item: item,
        episode: episode,
        videoUrl: episode.url,
        quietly: true,
        scope: scope,
      );
      expect(links.calls, [
        for (final quietly in [false, true])
          (
            item: item,
            episode: episode,
            playing: playing,
            ahead: quietly,
            again: true,
            scope: scope,
          ),
      ]);
    });

    test('asks nobody for what has no provider behind it', () async {
      final plugin = _SlowPlugin((_) async => [playing]);
      final bound = <(Object, Object?)>[(activeProviderProvider, plugin)];
      expect(
        await reload(
          bound,
          item: itemWith(provider: 'Remote'),
          videoUrl: playing.url,
        ),
        isNull,
        reason: 'a link opened on its own',
      );
      expect(
        await reload(bound, of: streamAt('/Users/me/film.mkv', 'File')),
        isNull,
      );
      expect(
        await reload(bound, of: streamAt('magnet:?xt=urn:btih:abc', 'Torrent')),
        isNull,
      );
      expect(await reload(bound, videoUrl: ''), isNull);
      expect(plugin.asked, isEmpty);

      expect(
        await reload([(activeProviderProvider, null)]),
        isNull,
        reason: 'nobody is installed',
      );
      expect(
        await reload([
          ...bound,
          (extensionManagerProvider.notifier, _Serving(const [])),
        ], item: itemWith(provider: 'Gone')),
        isNull,
        reason: "another provider's links are no mirrors of these",
      );
      expect(plugin.asked, isEmpty);
    });
  });
}
