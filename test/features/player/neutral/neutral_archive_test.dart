/// A link whose server gives out an archive where a film should be. An engine can
/// take its bytes for sound, and says so before it fails.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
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
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _zip = 'https://zip.test/get';
const _film = 'https://film.test/get';
const _more = 'https://more.test/get';

/// Whether the archive's server lets whoever asks wait.
var _isSlow = false;

/// Every server sends the part that it is asked for, as bytes of no type.
MockClient _servers() => MockClient((request) async {
  final isZip = request.url.host == 'zip.test';
  if (isZip && request.method == 'HEAD') return http.Response('', 403);
  if (isZip && _isSlow) await Completer<void>().future;
  return http.Response.bytes(
    [
      if (isZip) ...const [0x50, 0x4b, 0x03, 0x04] else ...const [
        0x1a,
        0x45,
        0xdf,
        0xa3,
      ],
      for (var at = 0; at < 1020; at++) at.isEven ? 0xff : at % 251,
    ],
    206,
    headers: const {
      'content-type': 'application/octet-stream',
      'content-range': 'bytes 0-1023/9000000000',
    },
  );
});

void main() {
  late FakePlayerEngine engine;
  late AppLocalizations l10n;

  setUp(() async {
    installEngineMocks();
    _isSlow = false;
    engine = FakePlayerEngine();
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });
  tearDown(removeEngineMocks);

  void onScreen(String what, Future<void> Function(WidgetTester) body) =>
      testWidgets(
        what,
        variant: texturePlatform,
        (tester) => http.runWithClient(() => body(tester), _servers),
      );

  Future<void> open(WidgetTester tester, List<String> links) async {
    await pumpPlayerOn(
      tester,
      engine,
      isTv: false,
      preloadedStreams: [
        for (final url in links) StreamResult(url: url, source: url),
      ],
      overrides: [sourceCheckProvider.overrideWithValue(checkSource)],
    );
    await settle(tester);
  }

  List<String> opened() => [
    for (final open in opens(engine)) open.substring(5).split('@').first,
  ];

  PlayerSession session(WidgetTester tester) =>
      playerHooks(tester).debugSession;

  onScreen('that is picked by hand goes before the engine says anything', (
    tester,
  ) async {
    await open(tester, const [_film, _more, _zip]);
    expect(opened(), [_film]);
    session(tester).pickSource(2, onTrial: false);
    await settle(tester);
    expect(opened(), [_film, _zip, _film]);
    expect(session(tester).probes[2], ProbeOutcome.notVideo);
  });

  onScreen('that comes first is not opened at all', (tester) async {
    await open(tester, const [_zip, _film, _more]);
    expect(opened(), [_film]);
  });

  onScreen('that the engine took for sound is not opened again once it fails', (
    tester,
  ) async {
    _isSlow = true;
    await open(tester, const [_film, _more, _zip]);
    session(tester).pickSource(2, onTrial: false);
    await settle(tester);
    expect(opened(), [_film, _zip]);
    // Black, and for a moment.
    await report(tester, engine, duration: Duration.zero, height: 0);
    _isSlow = false;
    engine.fail(FailureKind.network);
    await settle(tester);
    expect(opened(), [_film, _zip, _film]);
    expect(session(tester).probes[2], ProbeOutcome.notVideo);
    // The check that got no answer gives up too.
    await tester.pump(kCheckTimeout);
  });

  onScreen('that is all there is says why, as soon as the engine fails', (
    tester,
  ) async {
    await open(tester, const [_zip]);
    expect(opened(), [_zip]);
    engine.fail(FailureKind.source);
    await settle(tester);
    expect(opened(), [_zip]);
    expect(session(tester).viewState.value.stage, PlayerStage.failed);
    expect(find.textContaining(l10n.playerReasonUnsupported), findsOneWidget);
  });
}
