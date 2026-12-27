/// How a source reaches the engine: straight, through the app's proxy, or not
/// at all; and what the proxy gets back.
library;

import 'dart:async';

import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:sky_core/sky_core.dart';
import 'package:sky_net/sky_net.dart' show DohResolver, DohSettings;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/net/net_providers.dart'
    show dohResolverProvider;
import 'package:skystream/core/services/local_proxy_service.dart';
import 'package:skystream/features/player/application/interceptor_hold_provider.dart';
import 'package:skystream/features/player/application/link_reload_provider.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/playlist_fetch.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/data/proxy/proxy_gateway.dart';
import 'package:skystream/features/player/data/proxy/proxy_providers.dart';
import 'package:skystream/features/player/domain/qoe_log.dart';
import 'package:skystream/features/player/domain/source_check.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../support/recording_gateways.dart';
import '../vlc_screen_harness.dart';

const _inPart = StreamResult(url: 'https://a.test/periods.mpd', source: 'A');
const _whole = StreamResult(url: 'https://b.test/film.m3u8', source: 'B');
const _other = StreamResult(url: 'https://c.test/film.mp4', source: 'C');

const _openInPart = 'open:https://a.test/periods.mpd';
const _openWhole = 'open:https://b.test/film.m3u8';
const _openOther = 'open:https://c.test/film.mp4';
const _openPlain = 'open:https://c.test/x.mp4';

/// The first of these needs the proxy, on an engine that sends two headers.
const _first = StreamResult(
  url: 'https://a.test/x.mp4',
  source: 'A',
  headers: {'Cookie': 'a=1'},
);
const _second = StreamResult(
  url: 'https://b.test/x.mp4',
  source: 'B',
  headers: {'Cookie': 'b=1'},
);
const _plain = StreamResult(url: 'https://c.test/x.mp4', source: 'C');

/// An advertisement, the film, and another advertisement.
const _threePeriods = '''
<?xml version="1.0"?>
<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" type="static">
  <Period id="1" duration="PT30S"/>
  <Period id="2" duration="PT90M"/>
  <Period id="3" duration="PT30S"/>
</MPD>''';

final _twoHeaders = FakePlayerEngine.everything.copyWith(
  headers: HeaderSupport.userAgentAndReferer,
);
final _onePeriod = FakePlayerEngine.everything.copyWith(dashMultiPeriod: false);

void main() {
  late FakePlayerEngine engine;
  late RecordingGateway gateway;

  setUp(() {
    installEngineMocks();
    gateway = RecordingGateway();
  });
  tearDown(removeEngineMocks);

  /// The screen on an engine with [capabilities], and [sources] to play.
  /// Whatever address a manifest is asked for at, [manifest] is there.
  Future<void> open(
    WidgetTester tester,
    List<StreamResult> sources, {
    EngineCapabilities capabilities = FakePlayerEngine.everything,
    String? manifest,
    String? Function()? manifestNow,
    Future<CheckResult> Function(StreamResult) check = goneCheck,
    void Function(FakePlayerEngine engine)? before,
    List<Override> overrides = const <Override>[],
  }) {
    engine = FakePlayerEngine(capabilities: capabilities);
    before?.call(engine);
    return pumpPlayerOn(
      tester,
      engine,
      preloadedStreams: sources,
      overrides: [
        sourceCheckProvider.overrideWithValue(check),
        playlistTextProvider.overrideWithValue(
          (_, _) async => manifestNow == null ? manifest : manifestNow(),
        ),
        proxyGatewayProvider.overrideWithValue(gateway),
        ...overrides,
      ],
    );
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  /// What the engine opened, by the path the gateway gave it.
  List<String> wrapped() => [
    for (final call in opens(engine)) call.split('9000').last.split('@').first,
  ];

  testWidgets(
    'an engine that sends every header gets the real address, cookie and all',
    variant: texturePlatform,
    (tester) async {
      engine = FakePlayerEngine();
      await pumpPlayerOn(
        tester,
        engine,
        preloadedStreams: const [
          StreamResult(
            url: 'https://a.test/live.m3u8',
            source: 'A',
            headers: {'Cookie': 'sid=1', 'Referer': 'https://a.test/'},
          ),
        ],
      );
      final source = engine.lastSource! as RemoteSource;
      expect(source.uri, Uri.parse('https://a.test/live.m3u8'));
      expect(source.headers['Cookie'], 'sid=1');
      expect(source.mediaType, MediaType.hls);
      await leave(tester);
    },
  );

  testWidgets(
    'a mirror the engine cannot play is skipped, and the next one opens',
    variant: texturePlatform,
    (tester) async {
      await open(tester, const [
        _inPart,
        _whole,
      ], capabilities: FakePlayerEngine.everything.copyWith(dash: false));
      expect(opens(engine), ['$_openWhole@0']);
      expect(playerHooks(tester).debugPanelData.value.failedSources, {0});
      await leave(tester);
    },
  );

  testWidgets(
    'an engine with ClearKey gets every key a link brings, and one with '
    'Widevine the licence server',
    variant: texturePlatform,
    (tester) async {
      String hex(int digit) => '$digit' * 32;
      await open(tester, [
        StreamResult(
          url: 'https://a.test/film.mpd',
          source: 'A',
          drmKey: '${hex(1)}:${hex(3)},${hex(2)}:${hex(4)}',
        ),
        const StreamResult(
          url: 'https://b.test/film.mpd',
          source: 'B',
          licenseUrl: 'https://l.test/widevine',
        ),
      ]);
      final clear = engine.lastSource! as RemoteSource;
      expect(clear.clearKeys, {hex(1): hex(3), hex(2): hex(4)});
      expect(clear.uri, Uri.parse('https://a.test/film.mpd'));
      engine.fail(FailureKind.source);
      await settle(tester);
      final widevine = engine.lastSource! as RemoteSource;
      expect(widevine.licenseUri, Uri.parse('https://l.test/widevine'));
      expect(gateway.asked, isEmpty);
      await leave(tester);
    },
  );

  testWidgets(
    'a link that says Widevine goes to the engine with its licence server, '
    'whatever that is called',
    variant: texturePlatform,
    (tester) async {
      await open(tester, const [
        StreamResult(
          url: 'https://a.test/film.mpd',
          source: 'A',
          licenseUrl: 'https://l.test/get',
          drmKind: DrmKind.widevine,
        ),
        _other,
      ]);
      expect(opens(engine), ['open:https://a.test/film.mpd@0']);
      final source = engine.lastSource! as RemoteSource;
      expect(source.drm, DrmScheme.widevine);
      expect(source.licenseUri, Uri.parse('https://l.test/get'));
      await leave(tester);
    },
  );

  group('a mirror of which only a part plays', () {
    testWidgets(
      'waits until every other has failed',
      variant: texturePlatform,
      (tester) async {
        await open(
          tester,
          const [_inPart, _whole, _other],
          capabilities: _onePeriod,
          manifest: _threePeriods,
        );
        expect(opens(engine), ['$_openWhole@0']);
        await firstFrame(tester, engine);
        expect(
          playerHooks(tester).debugPanelData.value.failedSources,
          isEmpty,
          reason: 'it still plays when picked',
        );
        engine.fail(FailureKind.source);
        await settle(tester);
        expect(opens(engine).last, startsWith('$_openOther@'));
        expect(playerHooks(tester).debugPanelData.value.failedSources, {1});
        engine.fail(FailureKind.source);
        await settle(tester);
        expect(opens(engine).last, startsWith('$_openInPart@'));
        expect(opens(engine), hasLength(3));
        final panel = playerHooks(tester).debugPanelData.value;
        expect(panel.failedSources, {1, 2});

        // Nor is it the last resort twice.
        engine.fail(FailureKind.source);
        await settle(tester);
        expect(opens(engine), hasLength(3));
        await leave(tester);
      },
    );

    testWidgets(
      'opens at once when it is the only one',
      variant: texturePlatform,
      (tester) async {
        await open(
          tester,
          const [_inPart],
          capabilities: _onePeriod,
          manifest: _threePeriods,
        );
        expect(opens(engine), ['$_openInPart@0']);
        await leave(tester);
      },
    );

    testWidgets(
      'opens at once when the viewer picks it while the mirrors are checked',
      variant: texturePlatform,
      (tester) async {
        await http.runWithClient(
          () => open(
            tester,
            const [_whole, _inPart],
            capabilities: _onePeriod,
            manifest: _threePeriods,
          ),
          () => MockClient((_) => Completer<http.Response>().future),
        );
        expect(opens(engine), isEmpty);
        playerHooks(tester).debugSession.pickFromStartup(1);
        await settle(tester);
        expect(opens(engine), ['$_openInPart@0']);
        await leave(tester);
        // The checks' own time is up.
        await tester.pump(const Duration(seconds: 10));
      },
    );

    testWidgets(
      'opens at once when the viewer picks it, and again when it fails',
      variant: texturePlatform,
      (tester) async {
        await open(
          tester,
          const [_whole, _inPart],
          capabilities: _onePeriod,
          manifest: _threePeriods,
          check: answeringCheck,
        );
        await firstFrame(tester, engine);
        playerHooks(tester).debugPickSource(1);
        await settle(tester);
        expect(opens(engine).last, startsWith('$_openInPart@'));
        await firstFrame(tester, engine);
        final before = opens(engine).length;
        engine.fail(FailureKind.network);
        await tester.pump(const Duration(seconds: 2));
        await settle(tester);
        expect(opens(engine), hasLength(before + 1));
        expect(opens(engine).last, startsWith('$_openInPart@'));
        await leave(tester);
      },
    );

    testWidgets(
      'opens again at once when it has played, whatever its manifest says now',
      variant: texturePlatform,
      (tester) async {
        String? manifest;
        await open(
          tester,
          const [_inPart, _whole],
          capabilities: _onePeriod,
          manifestNow: () => manifest,
          check: answeringCheck,
        );
        expect(opens(engine), ['$_openInPart@0']);
        await firstFrame(tester, engine);
        manifest = _threePeriods;
        engine.fail(FailureKind.network);
        await tester.pump(const Duration(seconds: 2));
        await settle(tester);
        expect(opens(engine), hasLength(2));
        expect(opens(engine).last, startsWith('$_openInPart@'));
        await leave(tester);
      },
    );

    testWidgets(
      'and that was put off is not kept as the last resort of the next run',
      variant: texturePlatform,
      (tester) async {
        String? manifest = _threePeriods;
        await open(
          tester,
          const [_inPart, _whole],
          capabilities: _onePeriod,
          manifestNow: () => manifest,
        );
        expect(opens(engine), ['$_openWhole@0']);
        await firstFrame(tester, engine);
        manifest = null;
        playerHooks(tester).debugSession.startOver();
        await settle(tester);
        expect(opens(engine).last, startsWith('$_openInPart@'));
        for (var i = 0; i < 3; i++) {
          engine.fail(FailureKind.source);
          await settle(tester);
        }
        expect(opens(engine), hasLength(3));
        expect(opens(engine).last, startsWith('$_openWhole@'));
        await leave(tester);
      },
    );

    testWidgets(
      'and that the viewer picked waits for its turn again in the next run',
      variant: texturePlatform,
      (tester) async {
        await open(
          tester,
          const [_inPart, _whole],
          capabilities: _onePeriod,
          manifest: _threePeriods,
          check: answeringCheck,
        );
        await firstFrame(tester, engine);
        playerHooks(tester).debugPickSource(0);
        await settle(tester);
        expect(opens(engine).last, startsWith('$_openInPart@'));
        await firstFrame(tester, engine);
        playerHooks(tester).debugSession.startOver();
        await settle(tester);
        expect(opens(engine), hasLength(3));
        expect(opens(engine).last, startsWith('$_openWhole@'));
        await leave(tester);
      },
    );
  });

  testWidgets(
    'a proxied source is let go once the next one is open, and at the end',
    variant: texturePlatform,
    (tester) async {
      await open(tester, const [_first, _second], capabilities: _twoHeaders);
      await firstFrame(tester, engine);
      expect(gateway.asked, ['wrap:headers']);

      // Until the engine has taken the next one it may play the last.
      final taken = Completer<void>();
      engine
        ..onOpen = (() => taken.future)
        ..fail(FailureKind.source);
      await settle(tester);
      expect(wrapped(), ['/headers/1', '/headers/2']);
      expect(gateway.out, hasLength(2));
      taken.complete();
      await tester.pump();
      expect(gateway.asked, ['wrap:headers', 'wrap:headers', 'release']);
      expect(gateway.out.single.path, '/headers/2');

      await leave(tester);
      expect(engine.isDisposed, isTrue);
      expect(gateway.out, isEmpty);
    },
  );

  testWidgets(
    'a proxied source is let go once one is open that needs no proxy',
    variant: texturePlatform,
    (tester) async {
      await open(tester, const [_first, _plain], capabilities: _twoHeaders);
      await firstFrame(tester, engine);
      engine.fail(FailureKind.source);
      await settle(tester);
      expect(opens(engine).last, startsWith('open:https://c.test/x.mp4@'));
      expect(gateway.asked, ['wrap:headers', 'release']);
      await leave(tester);
      expect(gateway.asked, hasLength(2));
    },
  );

  for (final (moment, hold) in [
    (
      'before the engine had it',
      (FakePlayerEngine engine, Future<void> later) {
        engine.onConfigure = () {
          engine.onConfigure = null;
          return later;
        };
      },
    ),
    (
      'while the engine took it',
      (FakePlayerEngine engine, Future<void> later) {
        engine.onOpen = () {
          engine.onOpen = null;
          return later;
        };
      },
    ),
  ]) {
    testWidgets(
      'one that a pick overtook $moment is let go, and the picked one stays',
      variant: texturePlatform,
      (tester) async {
        final later = Completer<void>();
        await open(
          tester,
          const [_first, _second],
          capabilities: _twoHeaders,
          before: (engine) => hold(engine, later.future),
        );
        playerHooks(tester).debugPickSource(1);
        await settle(tester);
        expect(wrapped().last, '/headers/2');
        later.complete();
        await settle(tester);
        expect(gateway.out.single.path, '/headers/2');
        await leave(tester);
        expect(gateway.out, isEmpty);
      },
    );
  }

  testWidgets(
    'one that was never opened is let go at once, not with the next open',
    variant: texturePlatform,
    (tester) async {
      final setUp = Completer<void>();
      final taken = Completer<void>();
      await open(
        tester,
        const [_first, _second],
        capabilities: _twoHeaders,
        before: (engine) => engine
          ..onConfigure = () {
            engine.onConfigure = null;
            return setUp.future;
          }
          ..onOpen = () => taken.future,
      );
      playerHooks(tester).debugPickSource(1);
      await settle(tester);
      expect(wrapped(), ['/headers/2']);
      expect(gateway.out, hasLength(2));
      setUp.complete();
      await tester.pump();
      expect(gateway.out.single.path, '/headers/2');
      taken.complete();
      await settle(tester);
      expect(gateway.out.single.path, '/headers/2');
      await leave(tester);
      expect(gateway.out, isEmpty);
    },
  );

  testWidgets(
    'one the engine refuses is let go, and what it had is not',
    variant: texturePlatform,
    (tester) async {
      await open(
        tester,
        const [_first, _second],
        capabilities: _twoHeaders,
        check: busyCheck,
      );
      await firstFrame(tester, engine);
      engine.onOpen = () => throw StateError('refused');
      playerHooks(tester).debugPickSource(1);
      await tester.pump();
      await tester.pump();
      expect(gateway.asked.take(3), [
        'wrap:headers',
        'wrap:headers',
        'release',
      ]);
      expect(gateway.out.first.path, '/headers/1');
      engine.onOpen = null;
      await settle(tester);
      await leave(tester);
      expect(gateway.out, isEmpty);
    },
  );

  group('with DNS over HTTPS on', () {
    final resolver = DohResolver()..apply(const DohSettings(enabled: true));
    final service = Uri.parse('https://cloudflare-dns.com/dns-query');
    tearDownAll(resolver.close);

    Future<void> openWithDns(
      WidgetTester tester, {
      required EngineCapabilities capabilities,
      bool proxy = true,
    }) {
      gateway = RecordingGateway(serves: proxy);
      return open(
        tester,
        const [_plain],
        capabilities: capabilities,
        overrides: [dohResolverProvider.overrideWithValue(resolver)],
      );
    }

    /// What the record says of the way the engine got its media.
    Object? via() => QoeLog.latest!.events
        .lastWhere((event) => event.kind == QoeEventKind.engine)
        .fields['via'];

    testWidgets(
      'an engine that can use the service gets it, and the real address',
      variant: texturePlatform,
      (tester) async {
        await openWithDns(
          tester,
          capabilities: FakePlayerEngine.everything.copyWith(
            dnsOverHttps: true,
          ),
        );
        expect(opens(engine), ['$_openPlain@0']);
        expect(engine.lastOptions?.dohUrl, service);
        expect(gateway.asked, isEmpty);
        expect(via(), isNull);
        await leave(tester);
      },
    );

    testWidgets(
      'any other gets its source through the proxy, which can',
      variant: texturePlatform,
      (tester) async {
        await openWithDns(
          tester,
          capabilities: FakePlayerEngine.everything.copyWith(
            dnsOverHttps: false,
          ),
        );
        expect(wrapped(), ['/dnsOverHttps/1']);
        expect(engine.lastOptions?.dohUrl, isNull);
        expect(via(), 'proxy');
        await leave(tester);
        expect(gateway.out, isEmpty);
      },
    );

    testWidgets(
      'and plays without the service where there is no proxy',
      variant: texturePlatform,
      (tester) async {
        await openWithDns(
          tester,
          capabilities: FakePlayerEngine.everything.copyWith(
            dnsOverHttps: false,
          ),
          proxy: false,
        );
        expect(opens(engine), ['$_openPlain@0']);
        expect(via(), isNull);
        await leave(tester);
      },
    );
  });

  group('an engine that takes an extension\'s interceptor by itself', () {
    const mine = StreamResult(
      url: 'https://a.test/x.mp4',
      source: 'A',
      interceptorHandle: 'h1',
    );
    late List<String> said;
    late Set<String> gone;
    setUp(() {
      said = <String>[];
      gone = <String>{};
    });

    Future<void> openHeld(WidgetTester tester, {HoldInterceptor? hold}) => open(
      tester,
      const [mine, _plain],
      overrides: [
        interceptorHoldProvider.overrideWithValue(
          hold ??
              (handle) async {
                said.add('hold $handle');
                if (gone.contains(handle)) return null;
                return () => said.add('let go $handle');
              },
        ),
      ],
    );

    testWidgets(
      'keeps the extension loaded until another source plays',
      variant: texturePlatform,
      (tester) async {
        await openHeld(tester);
        final source = engine.lastSource! as RemoteSource;
        expect(source.uri, Uri.parse('https://a.test/x.mp4'));
        expect(source.interceptorHandle, 'h1');
        await firstFrame(tester, engine);
        expect(said, ['hold h1']);
        playerHooks(tester).debugPickSource(1);
        await settle(tester);
        expect(opens(engine).last, startsWith('$_openPlain@'));
        expect(said, ['hold h1', 'let go h1']);
        await leave(tester);
        expect(said, hasLength(2));
      },
    );

    testWidgets(
      'lets go of it when the player closes, also while it is asked for',
      variant: texturePlatform,
      (tester) async {
        final answer = Completer<void Function()?>();
        await openHeld(tester, hold: (_) => answer.future);
        expect(opens(engine), isEmpty);
        await leave(tester);
        answer.complete(() => said.add('let go'));
        await tester.pump();
        expect(said, ['let go']);
        expect(opens(engine), isEmpty);
      },
    );

    testWidgets(
      'gets the next source when the interceptor is gone',
      variant: texturePlatform,
      (tester) async {
        gone.add('h1');
        await openHeld(tester);
        expect(opens(engine), ['$_openPlain@0']);
        expect(said, ['hold h1']);
        await leave(tester);
      },
    );

    for (final small in [false, true]) {
      testWidgets(
        'gets a new link when the interceptor is gone, and what played before '
        'doesn\'t play on meanwhile${small ? ', nor in its small window' : ''}',
        variant: texturePlatform,
        (tester) async {
          gone.add('h1');
          final answer = Completer<List<StreamResult>?>();
          final asked = <StreamResult>[];
          await open(
            tester,
            const [_plain, mine],
            overrides: [
              interceptorHoldProvider.overrideWithValue(
                (handle) async => gone.contains(handle) ? null : () {},
              ),
              linkReloadProvider.overrideWithValue(({
                required item,
                required episode,
                required videoUrl,
                required playing,
                required quietly,
                required scope,
              }) {
                asked.add(playing);
                return answer.future;
              }),
            ],
          );
          await firstFrame(tester, engine);
          await report(tester, engine, position: const Duration(minutes: 2));
          expect(engine.calls, isNot(contains('stop')));
          if (small) {
            engine.send(const PipChanged(true));
            await settle(tester);
          }
          playerHooks(tester).debugPickSource(1);
          await settle(tester);
          expect(asked, [mine]);
          expect(opens(engine), hasLength(1));
          // Any stop closes Apple's small window.
          expect(engine.calls, contains(small ? 'pause' : 'stop'));
          expect(engine.calls, isNot(contains(small ? 'stop' : 'pause')));

          answer.complete([_plain, mine.copyWith(interceptorHandle: 'h2')]);
          await settle(tester);
          expect(opens(engine).last, 'open:https://a.test/x.mp4@120000');
          expect((engine.lastSource! as RemoteSource).interceptorHandle, 'h2');
          await leave(tester);
        },
      );
    }
  });

  testWidgets(
    'the proxy is the app\'s own, and starts only for a source that needs it',
    variant: texturePlatform,
    (tester) async {
      final proxy = LocalProxyService.instance;
      engine = FakePlayerEngine(capabilities: _twoHeaders);
      await pumpPlayerOn(tester, engine, preloadedStreams: const [_plain]);
      final session = playerHooks(tester).debugSession;
      expect(session.gateway, isA<LocalProxyGateway>());
      expect(opens(engine), ['$_openPlain@0']);
      expect(proxy.port, 0);
      await leave(tester);
    },
  );
}
