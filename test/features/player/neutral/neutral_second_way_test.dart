/// A source that the engine can't open by itself opens once more through the
/// app's proxy, as one whose server shares no TLS version with the engine does.
library;

import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/link_reload_provider.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/data/proxy/proxy_providers.dart';
import 'package:skystream/features/player/domain/qoe_log.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../support/recording_gateways.dart';
import '../vlc_screen_harness.dart';

const _first = StreamResult(url: 'https://a.test/x.mp4', source: 'A');
const _sameServer = StreamResult(url: 'https://a.test/y.mp4', source: 'A2');
const _other = StreamResult(url: 'https://b.test/x.mp4', source: 'B');

const _openFirst = 'open:https://a.test/x.mp4';
const _openOther = 'open:https://b.test/x.mp4';

/// The [n]th source that the gateway wrapped.
String _openWrapped(int n) => 'open:http://127.0.0.1:9000/tls/$n';

void main() {
  late FakePlayerEngine engine;
  late RecordingGateway gateway;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
    gateway = RecordingGateway();
  });
  tearDown(removeEngineMocks);

  /// [renewed] is what whoever gave the links answers, asked once more.
  Future<void> open(
    WidgetTester tester,
    List<StreamResult> sources, {
    List<StreamResult> renewed = const [],
  }) => pumpPlayerOn(
    tester,
    engine,
    preloadedStreams: sources,
    overrides: [
      sourceCheckProvider.overrideWithValue(goneCheck),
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
    ],
  );

  Future<void> refuse(WidgetTester tester) async {
    engine.fail(FailureKind.tls);
    await settle(tester);
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  Set<int> failed(WidgetTester tester) =>
      playerHooks(tester).debugPanelData.value.failedSources;

  testWidgets(
    'the same source opens once more through the proxy, and counts as good',
    variant: texturePlatform,
    (tester) async {
      await open(tester, const [_first, _other]);
      await refuse(tester);
      expect(opens(engine), ['$_openFirst@0', '${_openWrapped(1)}@0']);
      expect(gateway.asked, ['wrap:tls']);
      expect(
        QoeLog.latest!.events
            .lastWhere((event) => event.kind == QoeEventKind.open)
            .fields['reason'],
        'proxy-tls',
      );
      expect(failed(tester), isEmpty);
      await firstFrame(tester, engine);
      await leave(tester);
      expect(gateway.out, isEmpty);
    },
  );

  testWidgets(
    'a film that has begun goes on where it was, and paused if it was',
    variant: texturePlatform,
    (tester) async {
      const there = Duration(minutes: 40);
      for (final paused in [false, true]) {
        engine = FakePlayerEngine();
        gateway = RecordingGateway();
        await open(tester, const [_first]);
        await firstFrame(tester, engine);
        await report(tester, engine, position: there);
        if (paused) await report(tester, engine, position: there, paused: true);
        await refuse(tester);
        expect(
          opens(engine).last,
          '${_openWrapped(1)}@${there.inMilliseconds}${paused ? ':paused' : ''}',
        );
        // For whoever watches the film goes on: nothing comes up over it.
        playerHooks(tester).debugChrome.dismiss();
        await firstFrame(tester, engine);
        expect(chromeShown(tester), isFalse);
        await leave(tester);
      }
    },
  );

  testWidgets(
    'the next source comes when the proxy gets no further, and nothing goes '
    'round in a circle',
    variant: texturePlatform,
    (tester) async {
      for (final kind in [FailureKind.source, FailureKind.tls]) {
        engine = FakePlayerEngine();
        gateway = RecordingGateway();
        await open(tester, const [_first, _other]);
        await refuse(tester);
        engine.fail(kind);
        await settle(tester);
        expect(opens(engine), [
          '$_openFirst@0',
          '${_openWrapped(1)}@0',
          '$_openOther@0',
        ]);
        expect(failed(tester), {0});
        await leave(tester);
      }
    },
  );

  testWidgets(
    'the next source comes where the proxy cannot be had',
    variant: texturePlatform,
    (tester) async {
      gateway = RecordingGateway(serves: false);
      await open(tester, const [_first, _other]);
      await refuse(tester);
      expect(opens(engine), ['$_openFirst@0', '$_openOther@0']);
      expect(failed(tester), {0});
      await leave(tester);
    },
  );

  testWidgets(
    'once a picture has come that way, another film of the same server takes '
    'it at once, and one of another server does not',
    variant: texturePlatform,
    (tester) async {
      for (final seen in [true, false]) {
        engine = FakePlayerEngine();
        gateway = RecordingGateway();
        await open(tester, const [_first, _sameServer, _other]);
        await refuse(tester);
        if (seen) await firstFrame(tester, engine);
        engine.fail(FailureKind.source);
        await settle(tester);
        expect(
          opens(engine).last,
          startsWith(seen ? _openWrapped(2) : 'open:${_sameServer.url}@'),
        );
        engine.fail(FailureKind.source);
        await settle(tester);
        expect(opens(engine).last, startsWith(_openOther));
        await leave(tester);
      }
    },
  );

  testWidgets(
    'a film that had begun by itself says nothing about its server',
    variant: texturePlatform,
    (tester) async {
      await open(tester, const [_first, _sameServer]);
      await firstFrame(tester, engine);
      await refuse(tester);
      await firstFrame(tester, engine);
      engine.fail(FailureKind.source);
      await settle(tester);
      expect(opens(engine).last, startsWith('open:${_sameServer.url}@'));
      await leave(tester);
    },
  );

  testWidgets(
    'a pick on trial that fails both ways goes back to what it interrupted',
    variant: texturePlatform,
    (tester) async {
      await open(tester, const [_other, _first]);
      await firstFrame(tester, engine);
      await report(tester, engine, position: const Duration(minutes: 40));
      engine.calls.clear();
      playerHooks(tester).debugSession.pickSource(1, onTrial: true);
      await settle(tester);
      await refuse(tester);
      engine.fail(FailureKind.source);
      await settle(tester);
      expect(opens(engine), [
        '$_openFirst@2400000',
        '${_openWrapped(1)}@2400000',
        '$_openOther@2400000',
      ]);
      await leave(tester);
    },
  );

  testWidgets(
    'a new link for the source has its own try',
    variant: texturePlatform,
    (tester) async {
      StreamResult link(String at) =>
          StreamResult(url: '${_first.url}?at=$at', source: 'A');
      await open(tester, [link('old')], renewed: [link('new')]);
      await refuse(tester);
      engine.fail(FailureKind.expired, httpStatus: 403);
      await settle(tester);
      expect(opens(engine).last, '$_openFirst?at=new@0');
      await refuse(tester);
      expect(opens(engine).last, '${_openWrapped(2)}@0');
      await leave(tester);
    },
  );
}
