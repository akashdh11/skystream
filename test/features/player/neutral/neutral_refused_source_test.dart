/// Sources that an engine can't play as they are, though the app's proxy can:
/// one whose server wants a cookie back that it has set itself, or refuses it for
/// the name of who asks or for how it asks, and one with a login that mpv might
/// show to another server.
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:sky_core/sky_core.dart';
import 'package:sky_net/sky_net.dart' show DohResolver, DohSettings;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/net/net_providers.dart'
    show dohResolverProvider;
import 'package:skystream/features/player/application/link_reload_provider.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_view_state.dart'
    show PlayerStage;
import 'package:skystream/features/player/application/proxied_servers.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/data/known_servers.dart';
import 'package:skystream/features/player/data/over_ipv4.dart';
import 'package:skystream/features/player/data/proxy/proxy_providers.dart';
import 'package:skystream/features/player/data/proxy/server_habit.dart';
import 'package:skystream/features/player/domain/qoe_log.dart';
import 'package:skystream/features/player/domain/source_check.dart'
    show CheckClass, CheckResult, SourceCheck;
import 'package:skystream/features/player/domain/stream_resolver.dart'
    show ProbeOutcome;
import 'package:skystream/features/player/presentation/screen/player_screen.dart';

import '../../../app/support/test_preferences.dart' show testPreferences;
import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../support/recording_gateways.dart';
import '../vlc_screen_harness.dart';

const _film = StreamResult(url: 'https://a.test/x.m3u8', source: 'A');
const _renewed = StreamResult(url: 'https://a.test/new.m3u8', source: 'A');
const _other = StreamResult(url: 'https://b.test/x.m3u8', source: 'B');
const _guarded = StreamResult(
  url: 'https://a.test/x.m3u8',
  source: 'A',
  headers: {'Authorization': 'made-up'},
);

/// Films in one file.
const _file = StreamResult(url: 'https://a.test/x.mp4', source: 'A');
const _otherFile = StreamResult(url: 'https://b.test/x.mp4', source: 'B');

const _openFilm = 'open:https://a.test/x.m3u8';
const _openRenewed = 'open:https://a.test/new.m3u8';
const _openOther = 'open:https://b.test/x.m3u8';

/// What mpv says of itself on Windows and Linux.
final _likeMpv = FakePlayerEngine.everything.copyWith(
  serverCookies: false,
  authorizationStays: false,
);

void main() {
  late FakePlayerEngine engine;
  late RecordingGateway gateway;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine(capabilities: _likeMpv);
    gateway = RecordingGateway();
  });
  tearDown(removeEngineMocks);

  Future<void> open(
    WidgetTester tester,
    List<StreamResult> sources, {
    List<StreamResult> renewed = const [],
    List<Override> overrides = const [],
    SourceCheck check = goneCheck,
  }) => pumpPlayerOn(
    tester,
    engine,
    preloadedStreams: sources,
    overrides: [
      sourceCheckProvider.overrideWithValue(check),
      proxyGatewayProvider.overrideWithValue(gateway),
      linkReloadProvider.overrideWithValue(
        ({
          required item,
          required episode,
          required videoUrl,
          required playing,
          required quietly,
          required scope,
        }) async => renewed,
      ),
      ...overrides,
    ],
  );

  /// As mpv tells of it: 403 is a link that has run out.
  Future<void> refuse(WidgetTester tester, int status) async {
    engine.fail(
      status == 403 ? FailureKind.expired : FailureKind.network,
      httpStatus: status,
    );
    await settle(tester);
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  Object? logged(QoeEventKind kind, String field) => QoeLog.latest!.events
      .lastWhere((event) => event.kind == kind)
      .fields[field];

  testWidgets(
    'one that is refused before its first picture opens once more through the '
    'proxy, and the log says why',
    variant: texturePlatform,
    (tester) async {
      for (final status in [401, 403]) {
        engine = FakePlayerEngine(capabilities: _likeMpv);
        gateway = RecordingGateway();
        await open(tester, const [_film, _other], renewed: const [_renewed]);
        await refuse(tester, status);
        expect(opens(engine), [
          '$_openFilm@0',
          'open:http://127.0.0.1:9000/cookies/1@0',
        ], reason: '$status');
        expect(logged(QoeEventKind.open, 'reason'), 'proxy-cookies');
        expect(logged(QoeEventKind.engine, 'via'), 'proxy');
        expect(logged(QoeEventKind.engine, 'reason'), 'cookies');
        await firstFrame(tester, engine);
        expect(playerHooks(tester).debugPanelData.value.failedSources, isEmpty);
        await leave(tester);
        expect(gateway.out, isEmpty);
      }
    },
  );

  testWidgets(
    'one that is refused through the proxy as well has run out: a new link is '
    'asked for',
    variant: texturePlatform,
    (tester) async {
      await open(tester, const [_film, _other], renewed: const [_renewed]);
      await refuse(tester, 403);
      await refuse(tester, 403);
      expect(opens(engine), [
        '$_openFilm@0',
        'open:http://127.0.0.1:9000/cookies/1@0',
        '$_openRenewed@0',
      ]);
      await leave(tester);
    },
  );

  testWidgets(
    'one that has played needs a new link at once',
    variant: texturePlatform,
    (tester) async {
      for (final capabilities in [_likeMpv, FakePlayerEngine.everything]) {
        engine = FakePlayerEngine(capabilities: capabilities);
        gateway = RecordingGateway();
        await open(tester, const [_film, _other], renewed: const [_renewed]);
        await firstFrame(tester, engine);
        await refuse(tester, 403);
        expect(opens(engine).last, startsWith('$_openRenewed@'));
        expect(gateway.asked, isEmpty);
        await leave(tester);
      }
    },
  );

  testWidgets(
    'on an engine that gives cookies back it may be for the name of who asks: '
    'it opens once more through the proxy, and then its link has run out',
    variant: texturePlatform,
    (tester) async {
      for (final status in [403, 428]) {
        engine = FakePlayerEngine();
        gateway = RecordingGateway();
        await open(tester, const [_film, _other], renewed: const [_renewed]);
        await refuse(tester, status);
        expect(opens(engine), [
          '$_openFilm@0',
          'open:http://127.0.0.1:9000/agent/1@0',
        ], reason: '$status');
        expect(logged(QoeEventKind.open, 'reason'), 'proxy-agent');
        expect(playerHooks(tester).debugPanelData.value.failedSources, isEmpty);
        if (status == 403) {
          await refuse(tester, status);
          expect(opens(engine).last, '$_openRenewed@0');
        } else {
          await firstFrame(tester, engine);
        }
        await leave(tester);
        expect(gateway.out, isEmpty);
      }
    },
  );

  testWidgets(
    'one from a server that is known for that goes through the proxy from the '
    'start',
    variant: texturePlatform,
    (tester) async {
      engine = FakePlayerEngine();
      final known = KnownServers(await testPreferences())
        ..keepHabit('a.test:443', ServerHabit.refusesBrowsers, isSo: true);
      await open(
        tester,
        const [_film, _other],
        overrides: [
          proxiedServersProvider.overrideWithValue(ProxiedServers(known)),
        ],
      );
      expect(opens(engine), ['open:http://127.0.0.1:9000/agent/1@0']);
      await leave(tester);
    },
  );

  testWidgets(
    'one with a login goes through the proxy from the start, and never without',
    variant: texturePlatform,
    (tester) async {
      await open(tester, const [_guarded, _other]);
      expect(opens(engine), ['open:http://127.0.0.1:9000/authorization/1@0']);
      expect(logged(QoeEventKind.engine, 'reason'), 'authorization');
      await leave(tester);

      engine = FakePlayerEngine(capabilities: _likeMpv);
      gateway = RecordingGateway(serves: false);
      await open(tester, const [_guarded, _other]);
      expect(opens(engine), ['$_openOther@0']);
      await leave(tester);
    },
  );

  group('one whose server hangs up on the engine', () {
    /// The engine fails at the first of [sources] without an answer, and the
    /// server gives our own check what [check] says.
    Future<void> hangUp(
      WidgetTester tester,
      List<StreamResult> sources, {
      SourceCheck check = answeringCheck,
      bool shows = false,
      int? status,
      int silence = 0,
    }) async {
      engine = FakePlayerEngine(capabilities: _likeMpv);
      gateway = RecordingGateway();
      await open(tester, sources, check: check);
      if (shows) await firstFrame(tester, engine);
      await tester.pump(Duration(seconds: silence));
      engine.fail(FailureKind.network, httpStatus: status);
      await settle(tester);
    }

    testWidgets(
      'and gives us a part of the film opens once more through the proxy, before '
      'another source has its turn, and only once',
      variant: texturePlatform,
      (tester) async {
        await hangUp(tester, const [_file, _otherFile]);
        expect(opens(engine), [
          'open:${_file.url}@0',
          'open:http://127.0.0.1:9000/parts/1@0',
        ]);
        expect(logged(QoeEventKind.open, 'reason'), 'proxy-parts');
        expect(playerHooks(tester).debugPanelData.value.failedSources, isEmpty);

        engine.fail(FailureKind.network);
        await settle(tester);
        expect(opens(engine), hasLength(3));
        expect(opens(engine).last, startsWith('open:${_otherFile.url}'));
        expect(gateway.asked.where((it) => it == 'wrap:parts'), hasLength(1));
        await leave(tester);
        expect(gateway.out, isEmpty);
      },
    );

    testWidgets(
      'after a long silence only where no other source is left',
      variant: texturePlatform,
      (tester) async {
        for (final (sources, next) in [
          (const [_file, _otherFile], 'open:${_otherFile.url}'),
          (const [_file], 'open:http://127.0.0.1:9000/parts/1'),
        ]) {
          await hangUp(tester, sources, silence: 12);
          expect(opens(engine).last, startsWith(next));
          await leave(tester);
        }
      },
    );

    testWidgets(
      'opens directly where it has answered or played, sends no parts, gives us '
      'nothing either, or has a playlist',
      variant: texturePlatform,
      (tester) async {
        Future<CheckResult> whole(StreamResult _) async => const CheckResult(
          kind: CheckClass.answers,
          outcome: ProbeOutcome.unseekable,
          status: 200,
        );
        Future<CheckResult> another(StreamResult _) async => const CheckResult(
          kind: CheckClass.answers,
          outcome: ProbeOutcome.healthy,
          status: 416,
        );
        for (final (name, source, check, shows, status) in [
          ('answered', _file, answeringCheck, false, 500),
          ('played', _file, answeringCheck, true, null),
          ('whole', _file, whole, false, null),
          ('another number', _file, another, false, null),
          ('gone', _file, goneCheck, false, null),
          ('playlist', _film, answeringCheck, false, null),
        ]) {
          await hangUp(
            tester,
            [source],
            check: check,
            shows: shows,
            status: status,
          );
          await tester.pump(const Duration(seconds: 5));
          await settle(tester);
          expect(gateway.asked, isNot(contains('wrap:parts')), reason: name);
          await leave(tester);
        }
      },
    );
  });

  group('one of which nothing came', () {
    late List<Uri> asked;
    setUp(() => asked = []);

    /// The engine opens the first of [sources] in vain, and gives up after so
    /// many seconds of [silence]. Its server [answers] over IPv4, or not.
    Future<void> openInVain(
      WidgetTester tester,
      List<StreamResult> sources, {
      FutureOr<bool> answers = true,
      int silence = 12,
      bool shows = false,
      int? status,
      DohResolver? dns,
    }) async {
      engine = FakePlayerEngine(
        capabilities: FakePlayerEngine.everything.copyWith(dnsOverHttps: true),
      );
      gateway = RecordingGateway();
      await open(
        tester,
        sources,
        check: answeringCheck,
        overrides: [
          answersOverIPv4Provider.overrideWithValue((server) async {
            asked.add(server);
            return answers;
          }),
          if (dns != null) dohResolverProvider.overrideWithValue(dns),
        ],
      );
      if (shows) await firstFrame(tester, engine);
      await tester.pump(Duration(seconds: silence));
      engine.fail(FailureKind.network, httpStatus: status);
      await settle(tester);
    }

    testWidgets(
      'opens once more through the proxy, over IPv4, and only once',
      variant: texturePlatform,
      (tester) async {
        await openInVain(tester, const [_film]);
        expect(opens(engine), [
          '$_openFilm@0',
          'open:http://127.0.0.1:9000/silence/1@0',
        ]);
        expect(asked, [Uri.parse(_film.url)]);
        expect(logged(QoeEventKind.open, 'reason'), 'proxy-silence');
        expect(playerHooks(tester).debugPanelData.value.failedSources, isEmpty);

        await tester.pump(const Duration(seconds: 12));
        engine.fail(FailureKind.network);
        await settle(tester);
        expect(asked, hasLength(1));
        expect(gateway.asked.where((it) => it == 'wrap:silence'), hasLength(1));
        await leave(tester);
        expect(gateway.out, isEmpty);
      },
    );

    testWidgets(
      'and once it plays that way, so does the next one of its server, for an '
      'hour and in the same network',
      variant: texturePlatform,
      (tester) async {
        await openInVain(tester, const [_film]);
        final servers = ProviderScope.containerOf(
          tester.element(find.byType(PlayerScreen)),
        ).read(proxiedServersProvider);
        final film = RemoteSource(
          uri: Uri.parse(_film.url),
          mediaType: MediaType.hls,
        );
        expect(servers.reasonFor(film), isNull);
        await firstFrame(tester, engine);
        expect(servers.reasonFor(film), ProxyReason.silence);
        withClock(
          Clock.fixed(clock.now().add(const Duration(hours: 1))),
          () => expect(servers.reasonFor(film), isNull),
        );
        for (final (network, reason) in [
          (['wifi'], isNotNull),
          (['wifi'], isNotNull),
          (['mobile'], isNull),
        ]) {
          await sendConnectivity(tester, network);
          expect(servers.reasonFor(film), reason, reason: '$network');
        }
        await leave(tester);
      },
    );

    testWidgets(
      'has failed where its server is silent over IPv4 too, has answered or has '
      'played, where another source is left, and after a moment without a line',
      variant: texturePlatform,
      (tester) async {
        for (final (sources, answers, silence, shows, status, asks) in [
          (const [_film], true, 9, false, null, 0),
          (const [_film], false, 12, false, null, 1),
          (const [_film], true, 12, false, 500, 0),
          (const [_film], true, 12, true, null, 0),
          (const [_film, _other], true, 12, false, null, 0),
        ]) {
          asked = [];
          await openInVain(
            tester,
            sources,
            answers: answers,
            silence: silence,
            shows: shows,
            status: status,
          );
          expect(asked, hasLength(asks));
          expect(gateway.asked, isNot(contains('wrap:silence')));
          if (!answers) {
            // Recovery goes on with it, as far as that leads.
            final session = playerHooks(tester).debugSession;
            for (
              var s = 0;
              s < 90 && session.stage != PlayerStage.failed;
              s++
            ) {
              await tester.pump(const Duration(seconds: 1));
            }
            expect(session.stage, PlayerStage.failed);
            expect(asked, hasLength(1));
          }
          await leave(tester);
        }
        expect(opens(engine).last, startsWith(_openOther));
      },
    );

    testWidgets(
      'is opened that way neither behind another open nor for a viewer who has '
      'left, whatever its server says then',
      variant: texturePlatform,
      (tester) async {
        for (final (does, opened) in [
          (() => playerHooks(tester).debugSession.retry(), 2),
          (() => playerHooks(tester).debugSession.handBack(), 1),
        ]) {
          asked = [];
          final answers = Completer<bool>();
          await openInVain(tester, const [_film], answers: answers.future);
          expect(asked, hasLength(1));
          expect(opens(engine), hasLength(1));
          does();
          await settle(tester);
          answers.complete(true);
          await settle(tester);
          expect(opens(engine), List.filled(opened, '$_openFilm@0'));
          expect(gateway.asked, isEmpty);
          await leave(tester);
        }
      },
    );

    testWidgets(
      "is asked nothing past the viewer's own DNS service",
      variant: texturePlatform,
      (tester) async {
        final dns = DohResolver()..apply(const DohSettings(enabled: true));
        addTearDown(dns.close);
        await openInVain(tester, const [_film], dns: dns);
        expect(engine.lastOptions?.dohUrl, isNotNull);
        expect(asked, isEmpty);
        expect(gateway.asked, isEmpty);
        await leave(tester);
      },
    );
  });
}
