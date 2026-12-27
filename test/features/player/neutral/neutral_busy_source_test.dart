/// A source picked by hand whose server calls itself busy to the check that goes
/// beside the opening: some allow a film one connection, and the engine has it.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_view_state.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _film = 'https://film.test/get';
const _more = 'https://more.test/get';
const _picked = 'https://picked.test/get';

/// The picked one's server answers a check with [status], the others send the
/// part that they are asked for.
MockClient _servers(int status) => MockClient(
  (request) async => request.url.host == 'picked.test'
      ? http.Response('', status)
      : http.Response.bytes(
          [
            ...const [0x1a, 0x45, 0xdf, 0xa3],
            for (var at = 0; at < 1020; at++) at.isEven ? 0xff : at % 251,
          ],
          206,
          headers: const {
            'content-type': 'application/octet-stream',
            'content-range': 'bytes 0-1023/9000000000',
          },
        ),
);

void main() {
  late FakePlayerEngine engine;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
  });
  tearDown(removeEngineMocks);

  List<String> opened() => [
    for (final open in opens(engine)) open.substring(5).split('@').first,
  ];

  /// The first source opens, and the last one is picked instead.
  Future<void> pick(WidgetTester tester) async {
    await pumpPlayerOn(
      tester,
      engine,
      isTv: false,
      preloadedStreams: [
        for (final url in const [_film, _more, _picked])
          StreamResult(url: url, source: url),
      ],
      overrides: [sourceCheckProvider.overrideWithValue(checkSource)],
    );
    await settle(tester);
    expect(opened(), [_film]);
    playerHooks(tester).debugSession.pickSource(2, onTrial: false);
    await settle(tester);
  }

  for (final status in const [429, 503]) {
    testWidgets(
      'the engine gets its try, and goes on alone: $status',
      variant: texturePlatform,
      (tester) => http.runWithClient(() async {
        await pick(tester);
        await tester.pump(const Duration(seconds: 5));
        expect(opened(), [_film, _picked]);
        await firstFrame(tester, engine);
        await settle(tester);
        final session = playerHooks(tester).debugSession;
        expect(session.viewState.value.stage, PlayerStage.playing);
        expect(opened(), [_film, _picked]);
      }, () => _servers(status)),
    );
  }

  testWidgets(
    'the film goes on elsewhere once the engine is refused as well',
    variant: texturePlatform,
    (tester) => http.runWithClient(() async {
      await pick(tester);
      expect(opened(), [_film, _picked]);
      engine.fail(FailureKind.network, httpStatus: 429);
      for (var s = 0; s < 40 && opened().last == _picked; s++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(opened().last, _film);
    }, () => _servers(429)),
  );

  testWidgets(
    'a link that is gone is given up before the engine gets it',
    variant: texturePlatform,
    (tester) => http.runWithClient(() async {
      await pick(tester);
      expect(opened(), isNot(contains(_picked)));
      expect(opened().skip(1), [_film]);
    }, () => _servers(404)),
  );
}
