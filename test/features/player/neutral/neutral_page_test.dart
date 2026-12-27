/// A web page in the place of a film, as a site gives it whose link has run out:
/// the source's extension is asked for a new link, and where there is none the
/// link is at fault, not the device.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/interceptor_hold_provider.dart';
import 'package:skystream/features/player/application/link_reload_provider.dart';
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_view_state.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _film = 'https://film.test/get';
const _more = 'https://more.test/get';
const _page = 'https://page.test/get';
const _new = 'https://page.test/new';

/// The links that give a page by now.
final Set<String> _pages = {};

MockClient _servers() => MockClient(
  (request) async => _pages.contains('${request.url}')
      ? http.Response(
          '<!DOCTYPE html><html><body>Sorry</body></html>',
          200,
          headers: const {'content-type': 'text/html; charset=utf-8'},
        )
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
  late List<String> asked;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
    asked = [];
    _pages
      ..clear()
      ..add(_page);
  });
  tearDown(removeEngineMocks);

  void onScreen(String what, Future<void> Function(WidgetTester) body) =>
      testWidgets(
        what,
        variant: texturePlatform,
        (tester) => http.runWithClient(() => body(tester), _servers),
      );

  Future<void> open(
    WidgetTester tester,
    List<String> links, {
    String? renewed,
    String? interceptor,
  }) async {
    await pumpPlayerOn(
      tester,
      engine,
      isTv: false,
      preloadedStreams: [
        for (final url in links)
          StreamResult(url: url, source: url, interceptorHandle: interceptor),
      ],
      overrides: [
        sourceCheckProvider.overrideWithValue(checkSource),
        interceptorHoldProvider.overrideWithValue((_) async => () {}),
        linkReloadProvider.overrideWithValue(({
          required item,
          required episode,
          required videoUrl,
          required playing,
          required quietly,
          required scope,
        }) async {
          asked.add(playing.url);
          return [
            for (final url in links)
              StreamResult(
                url: url == _page ? renewed ?? url : url,
                source: url,
              ),
          ];
        }),
      ],
    );
    await settle(tester);
  }

  List<String> opened() => [
    for (final open in opens(engine)) open.substring(5).split('@').first,
  ];

  PlayerSession session(WidgetTester tester) =>
      playerHooks(tester).debugSession;

  onScreen('it is all there is: a new link is asked for, once, and the link is '
      'at fault', (tester) async {
    await open(tester, const [_page]);
    expect(opened(), [_page]);
    engine.fail(FailureKind.source);
    await settle(tester);
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    expect(asked, [_page]);
    expect(session(tester).stage, PlayerStage.failed);
    expect(
      session(tester).viewState.value.startup.failures[0],
      isA<LinkGoneFailure>(),
    );
  });

  onScreen('the new link plays', (tester) async {
    await open(tester, const [_page], renewed: _new);
    engine.fail(FailureKind.source);
    await settle(tester);
    expect(asked, [_page]);
    expect(opened(), [_page, _new]);
  });

  onScreen('a source picked by hand is asked about as it opens', (
    tester,
  ) async {
    await open(tester, const [_film, _more, _page], renewed: _new);
    session(tester).pickSource(2, onTrial: false);
    await settle(tester);
    expect(asked, [_page]);
    expect(opened().last, _new);
  });
  for (final kind in [FailureKind.source, FailureKind.wholeFileOnly]) {
    onScreen('a link that runs out in the middle of the film, which the engine '
        'calls ${kind.name}, is asked for again there', (tester) async {
      _pages.clear();
      await open(tester, const [_page], renewed: _new);
      await firstFrame(tester, engine);
      await report(tester, engine, position: const Duration(minutes: 40));
      _pages.add(_page);
      engine.fail(kind);
      await settle(tester);
      expect(asked, [_page]);
      expect(opens(engine).last, 'open:$_new@2400000');
    });
  }

  onScreen('a film that is a film still is left for what it is', (
    tester,
  ) async {
    _pages.clear();
    await open(tester, const [_film, _more], renewed: _new);
    await firstFrame(tester, engine);
    await report(tester, engine, position: const Duration(minutes: 40));
    engine.fail(FailureKind.source);
    await settle(tester);
    expect(asked, isEmpty);
    expect(opened(), [_film, _more]);
  });

  onScreen(
    'an extension that sends the requests itself may get a film where we '
    'get a page',
    (tester) async {
      await open(tester, const [_page], renewed: _new, interceptor: 'h1');
      await firstFrame(tester, engine);
      await report(tester, engine, position: const Duration(minutes: 40));
      engine.fail(FailureKind.network);
      await settle(tester);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(asked, isEmpty);
      expect(opened(), [_page, _page]);
    },
  );
}
