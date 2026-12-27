/// A film whose only server isn't there: no such name, or nobody who takes a
/// connection. It is given up once the device's line has been proven, and not
/// after a minute.
library;

import 'dart:async' show Completer, TimeoutException;
import 'dart:io' show SocketException;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/interceptor_hold_provider.dart';
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_view_state.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/data/nobody_there.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _picture = 'https://pictures.test/film.jpg';

const _one = [StreamResult(url: 'https://a.test/film.mp4', source: 'A 1080p')];
const _sameServer = [
  ..._one,
  StreamResult(url: 'https://a.test/small.mp4', source: 'A 720p'),
];

const _noName = SocketException("Failed host lookup: 'a.test'");

void main() {
  late FakePlayerEngine engine;

  /// What a request to the film's server ends in: an error, a status, or
  /// nothing at all.
  late Object? film;

  /// Whether nobody takes a connection there, and how often that was asked.
  late bool isNobody;
  late int asked;

  /// Whether the server of the title's picture answers, and how often it was
  /// asked by us.
  late bool lineWorks;
  late int pictures;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
    film = _noName;
    isNobody = lineWorks = true;
    asked = pictures = 0;
  });
  tearDown(removeEngineMocks);

  http.Client servers() => MockClient((request) async {
    if (request.url.host == 'pictures.test') {
      if (request.headers.keys.any((name) => name.toLowerCase() == 'range')) {
        pictures++;
      }
      if (!lineWorks) throw const SocketException('Network is unreachable');
      return http.Response(
        'no film',
        200,
        headers: const {'content-type': 'image/jpeg'},
      );
    }
    return switch (film) {
      final int status => http.Response('', status),
      final error? => throw error,
      null => await Completer<http.Response>().future,
    };
  });

  void onScreen(String what, Future<void> Function(WidgetTester) body) =>
      testWidgets(
        what,
        variant: texturePlatform,
        (tester) => http.runWithClient(() => body(tester), servers),
      );

  Future<void> open(
    WidgetTester tester, {
    List<StreamResult> sources = _one,
  }) async {
    await pumpPlayerOn(
      tester,
      engine,
      preloadedStreams: sources,
      item: MultimediaItem(title: 'Film', url: 'film', posterUrl: _picture),
      overrides: [
        sourceCheckProvider.overrideWithValue(checkSource),
        interceptorHoldProvider.overrideWithValue((_) async => () {}),
        nobodyThereProvider.overrideWithValue((server) async {
          expect(server.host, 'a.test');
          asked++;
          return isNobody;
        }),
      ],
    );
    await settle(tester);
  }

  PlayerSession session(WidgetTester tester) =>
      playerHooks(tester).debugSession;

  /// How many seconds it takes until the film is given up, [most] at most.
  Future<int> gaveUpAfter(WidgetTester tester, {int most = 25}) async {
    for (var s = 0; s < most; s++) {
      if (session(tester).stage == PlayerStage.failed) return s;
      await passSecond(tester);
    }
    return most;
  }

  onScreen('a name that does not exist ends it once two looks and another '
      'server have said so', (tester) async {
    await open(tester);
    engine.fail(FailureKind.network);
    await settle(tester);
    expect(await gaveUpAfter(tester), inInclusiveRange(6, 10));
    expect(session(tester).viewState.value.startup.failures, {
      0: const NoAnswerFailure(),
    });
    expect((asked, pictures), (2, 1));
  });

  onScreen('so does a server that takes no connection, while the engine still '
      'tries', (tester) async {
    film = TimeoutException('No connection');
    await open(tester);
    expect(await gaveUpAfter(tester), lessThan(20));
    expect(asked, 2);
  });

  onScreen(
    'so does one that says nothing, whose check ends only after the film '
    'has opened',
    (tester) async {
      film = null;
      await open(tester);
      expect(await gaveUpAfter(tester), lessThan(20));
      expect((asked, pictures), (2, 1));
    },
  );

  onScreen('and one that is picked by hand is asked about as it opens', (
    tester,
  ) async {
    await open(tester);
    engine.fail(FailureKind.network);
    await settle(tester);
    await gaveUpAfter(tester);
    asked = 0;
    session(tester).pickSource(0, onTrial: false);
    await settle(tester);
    expect(await gaveUpAfter(tester), inInclusiveRange(6, 12));
    expect(asked, 2);
  });

  onScreen('the other links of that server are left out with it', (
    tester,
  ) async {
    await open(tester, sources: _sameServer);
    engine.fail(FailureKind.network);
    await settle(tester);
    expect(await gaveUpAfter(tester), lessThan(11));
    expect(opens(engine), hasLength(1));
  });

  for (final (what, set) in <(String, void Function())>[
    ('somebody is there', () => isNobody = false),
    ('nothing else answers either', () => lineWorks = false),
    (
      'something of it comes',
      () => engine.statsNow = const PlaybackStats(
        extra: {'networkBytesPerSecond': '40000'},
      ),
    ),
  ]) {
    onScreen('it waits as before where $what', (tester) async {
      set();
      await open(tester);
      expect(await gaveUpAfter(tester), 25);
      expect(asked, greaterThan(0));
    });
  }

  onScreen('a server that starts late is there at the second look', (
    tester,
  ) async {
    await open(tester);
    for (var s = 0; s < 4; s++) {
      await passSecond(tester);
    }
    expect(asked, 1);
    isNobody = false;
    expect(await gaveUpAfter(tester), 25);
  });

  onScreen('a server that has answered is asked for no connection', (
    tester,
  ) async {
    film = 503;
    await open(tester);
    expect(await gaveUpAfter(tester, most: 15), 15);
    expect(asked, 0);
  });

  onScreen('nor is one whose requests an extension may send elsewhere', (
    tester,
  ) async {
    await open(
      tester,
      sources: [_one.single.copyWith(interceptorHandle: 'h1')],
    );
    expect(await gaveUpAfter(tester, most: 15), 15);
    expect(asked, 0);
  });

  onScreen('a film that has played is waited for, whoever is there', (
    tester,
  ) async {
    await open(tester);
    await firstFrame(tester, engine);
    await report(tester, engine, position: const Duration(minutes: 2));
    engine.fail(FailureKind.network);
    await settle(tester);
    expect(await gaveUpAfter(tester), 25);
    expect(asked, 0);
  });
}
