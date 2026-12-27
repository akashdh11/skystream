/// A film in parts, one of which its server doesn't have: the film goes on
/// behind it, and its place stays the one before it until something plays
/// there.
library;

import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/application/link_reload_provider.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_view_state.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/domain/qoe_log.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _one = [StreamResult(url: 'https://a.test/film.m3u8', source: 'A 1080p')];
const _two = [
  ..._one,
  StreamResult(url: 'https://b.test/film.m3u8', source: 'B 720p'),
];
const _a = 'open:https://a.test/film.m3u8';
const _b = 'open:https://b.test/film.m3u8';

/// Where the film stands at the part that isn't there.
const _at = Duration(minutes: 2);

/// Where it goes on behind it.
const _behind = Duration(seconds: 132);

void main() {
  late FakePlayerEngine engine;
  late RecordingWatchHistory history;

  /// How often a new link was asked for.
  late int asked;

  setUp(() {
    asked = 0;
    installEngineMocks();
    engine = FakePlayerEngine();
    history = RecordingWatchHistory(engine.calls);
  });
  tearDown(removeEngineMocks);

  /// The first of [sources] plays at [_at]. With [renewed] its link can be
  /// had anew, at another address each time.
  Future<void> play(
    WidgetTester tester, {
    List<StreamResult> sources = _one,
    bool renewed = false,
  }) async {
    await pumpPlayerOn(
      tester,
      engine,
      preloadedStreams: sources,
      overrides: [
        sourceCheckProvider.overrideWithValue(answeringCheck),
        watchHistoryProvider.overrideWith(() => history),
        historyRepositoryProvider.overrideWithValue(WrittenHistory(history)),
        linkReloadProvider.overrideWithValue(({
          required item,
          required episode,
          required videoUrl,
          required playing,
          required quietly,
          required scope,
        }) async {
          asked++;
          return [
            if (renewed)
              StreamResult(
                url: 'https://a.test/film.m3u8?at=$asked',
                source: 'A 1080p',
              ),
          ];
        }),
      ],
    );
    await settle(tester);
    await firstFrame(tester, engine);
    await report(tester, engine, position: _at);
    engine.calls.clear();
  }

  /// The server answers [status] for the next part, and [seconds] go by.
  Future<void> refuse(
    WidgetTester tester, {
    int status = 404,
    int seconds = 0,
  }) async {
    engine.fail(
      status == 403 ? FailureKind.expired : FailureKind.network,
      httpStatus: status,
    );
    await tester.pump(Duration(seconds: seconds));
    await settle(tester);
  }

  testWidgets(
    'the film goes on behind it at once, and the log says so',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      await refuse(tester);
      expect(opens(engine), ['$_a@132000']);
      expect(find.byKey(PlayerKeys.startupView), findsNothing);
      final reopen = QoeLog.latest!.events.lastWhere(
        (event) => event.kind == QoeEventKind.reopen,
      );
      expect(reopen.fields, {
        'reason': 'past-hole',
        'positionMs': 132000,
        'keptPicture': true,
      });

      await firstFrame(tester, engine);
      await report(tester, engine, position: _behind);
      expect(find.byKey(PlayerKeys.startupView), findsNothing);
      // Nobody is told of a few seconds.
      expect(playerHooks(tester).debugToast, isNull);
      await tester.pump(const Duration(seconds: 10));
      expect(opens(engine), hasLength(1));
    },
  );

  testWidgets(
    'the place stays before it for another source and for Retry, '
    'until something plays',
    variant: texturePlatform,
    (tester) async {
      await play(tester, sources: _two);
      for (var i = 0; i < 3; i++) {
        await refuse(tester);
        await report(
          tester,
          engine,
          state: PlaybackState.buffering,
          position: _behind + const Duration(seconds: 12) * i,
        );
      }
      expect(opens(engine), ['$_a@132000', '$_a@144000', '$_a@156000']);
      engine.calls.clear();
      await refuse(tester);
      expect(opens(engine), ['$_b@120000']);
      engine.calls.clear();
      engine.fail(FailureKind.source);
      await settle(tester);
      final session = playerHooks(tester).debugSession;
      expect(session.stage, PlayerStage.failed);
      expect(history.writes.last.position, 120000);

      session.retry();
      await settle(tester);
      expect(opens(engine), ['$_a@120000']);
    },
  );

  testWidgets(
    'who comes back to the place before it gets over it too',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      for (final seconds in const [0, 0, 0, 5, 10, 15, 0, 0]) {
        await refuse(tester, seconds: seconds);
      }
      final session = playerHooks(tester).debugSession;
      expect(session.stage, PlayerStage.failed);
      engine.calls.clear();

      session.retry();
      await settle(tester);
      await refuse(tester);
      expect(opens(engine), ['$_a@120000', '$_a@132000']);
      await firstFrame(tester, engine);
      await report(tester, engine, position: _behind);
      expect(session.stage, PlayerStage.playing);
    },
  );

  for (final renewed in const [true, false]) {
    testWidgets(
      'a server that has none of the next ones either is asked for the same '
      'place again, by a new link where there is one ($renewed)',
      variant: texturePlatform,
      (tester) async {
        await play(tester, renewed: renewed);
        for (var i = 0; i < 3; i++) {
          await refuse(tester);
        }
        expect(asked, 0);
        engine.calls.clear();
        await refuse(tester);
        expect(asked, 1);
        expect(opens(engine), renewed ? ['$_a?at=1@120000'] : isEmpty);
        if (!renewed) {
          await tester.pump(const Duration(seconds: 5));
          await settle(tester);
          expect(opens(engine), ['$_a@120000']);
        }
        await report(tester, engine, position: _at);
        expect(playerHooks(tester).debugSession.stage, PlayerStage.playing);
      },
    );
  }

  testWidgets(
    'a film that lacks a whole minute goes on behind that instead of being '
    'given up',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      for (final seconds in const [0, 0, 0, 5, 10, 15]) {
        await refuse(tester, seconds: seconds);
      }
      engine.calls.clear();
      await refuse(tester);
      expect(opens(engine), ['$_a@192000']);
      final session = playerHooks(tester).debugSession;
      String? told() => playerHooks(tester).debugToast?.message;
      expect(told(), isNull, reason: 'it may not play there either');
      await firstFrame(tester, engine);
      expect(told(), 'About a minute of this video is missing.');
      for (var s = 192; s < 200; s++) {
        await report(tester, engine, position: Duration(seconds: s));
        await tester.pump(const Duration(seconds: 1));
      }
      expect(session.stage, PlayerStage.playing);
      expect(opens(engine), hasLength(1));
    },
  );

  testWidgets(
    'an engine that only waits behind it is opened farther on',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      await refuse(tester);
      // The app's own watch gives it up.
      for (var s = 0; s < 60 && opens(engine).length < 2; s++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await settle(tester);
      expect(opens(engine), ['$_a@132000', '$_a@144000']);
    },
  );

  testWidgets(
    'the film stands where its engine gave up, not where it went just before',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      await report(
        tester,
        engine,
        state: PlaybackState.buffering,
        position: _at,
      );
      // It plays from the beginning of the last part it had.
      await report(tester, engine, position: _at - const Duration(seconds: 6));
      engine
        ..emit(
          engine.current.copyWith(
            state: PlaybackState.failed,
            clock: engine.current.clock.stopped().copyWith(anchor: _at),
          ),
        )
        ..send(
          const Failed(
            kind: FailureKind.network,
            message: 'HTTP 404',
            recoverable: false,
            httpStatus: 404,
          ),
        );
      await settle(tester);
      expect(opens(engine), ['$_a@132000']);
      // The next part is silent: that is the same hole, and the way over it
      // goes on from there.
      for (var s = 0; s < 60 && opens(engine).length < 2; s++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await settle(tester);
      expect(opens(engine), ['$_a@132000', '$_a@144000']);
    },
  );

  testWidgets(
    'a film whose last part it is has ended there',
    variant: texturePlatform,
    (tester) async {
      await play(tester, sources: _two);
      final length = playerHooks(tester).debugPlayback.value.duration;
      await report(
        tester,
        engine,
        position: length - const Duration(seconds: 8),
      );
      await refuse(tester);
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      expect(opens(engine), isEmpty);
      expect(find.byKey(PlayerKeys.endedCard), findsOneWidget);
      // Nothing is waited for any more.
      await tester.pump(const Duration(seconds: 1));
      expect(playerHooks(tester).debugPlayback.opensAgain, isFalse);
      expect(find.byKey(PlayerKeys.bufferingIndicator), findsNothing);
    },
  );

  testWidgets(
    'nothing opens any more once the page leaves',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      await refuse(tester, status: 503);
      playerHooks(tester).debugSession.handBack();
      await tester.pump(const Duration(seconds: 2));
      expect(opens(engine), isEmpty);
    },
  );

  testWidgets(
    'what plays behind it has the place from then on',
    variant: texturePlatform,
    (tester) async {
      await play(tester, sources: _two);
      await refuse(tester);
      await report(tester, engine, position: _behind);
      engine.fail(FailureKind.source);
      await settle(tester);
      expect(opens(engine), ['$_a@132000', '$_b@132000']);
    },
  );

  testWidgets(
    'a viewer who seeks meanwhile is where they went',
    variant: texturePlatform,
    (tester) async {
      await play(tester, sources: _two);
      await refuse(tester);
      await playerHooks(tester).debugPlayback
          .seekTo(const Duration(minutes: 10));
      await report(
        tester,
        engine,
        state: PlaybackState.buffering,
        position: const Duration(minutes: 10),
      );
      // There it is tried like any other place, before another source is.
      for (final wait in const [1, 2]) {
        engine.fail(FailureKind.source);
        await tester.pump(Duration(seconds: wait));
        await settle(tester);
      }
      engine.fail(FailureKind.source);
      await settle(tester);
      expect(opens(engine), [
        '$_a@132000',
        '$_a@600000',
        '$_a@600000',
        '$_b@600000',
      ]);
    },
  );

  testWidgets(
    'a paused film stays paused, and a picture behind it that has not moved is '
    'no place to keep',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      await report(tester, engine, paused: true, position: _at);
      await refuse(tester);
      expect(opens(engine), ['$_a@132000:paused']);
      await report(tester, engine, paused: true, position: _behind);
      await refuse(tester);
      expect(opens(engine).last, '$_a@144000:paused');
      await report(
        tester,
        engine,
        paused: true,
        position: const Duration(seconds: 144),
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(history.writes.last.position, 120000);
    },
  );

  testWidgets(
    'a link that has run out is renewed, which is all that it takes',
    variant: texturePlatform,
    (tester) async {
      await play(tester, renewed: true);
      await refuse(tester, status: 403);
      expect(opens(engine), ['$_a?at=1@120000']);
      for (var s = 0; s <= 10; s++) {
        await report(tester, engine, position: _at + Duration(seconds: s));
        await tester.pump(const Duration(seconds: 1));
      }
      expect(opens(engine), hasLength(1));
      expect(asked, 1);
    },
  );

  testWidgets(
    'a new link that is refused at the same place is not asked for again',
    variant: texturePlatform,
    (tester) async {
      await play(tester, renewed: true);
      await refuse(tester, status: 403);
      // It shows the last picture before the part.
      await report(tester, engine, position: _at);
      await refuse(tester, status: 403);
      expect(opens(engine), ['$_a?at=1@120000', '$_a?at=1@132000']);
      expect(asked, 1);
    },
  );

  for (final (status, kind, before) in const [
    (404, FailureKind.network, <String>[]),
    // Refused, and once more while the film is still opening: it is the film
    // that has played, not the attempt.
    (403, FailureKind.expired, ['$_a@120900']),
  ]) {
    testWidgets(
      'it begins where the engine says that it stopped, which the last report '
      "didn't know ($status)",
      variant: texturePlatform,
      (tester) async {
        await play(tester);
        await report(
          tester,
          engine,
          state: PlaybackState.failed,
          position: const Duration(milliseconds: 120900),
        );
        engine.send(
          Failed(
            kind: kind,
            message: 'HTTP $status',
            recoverable: false,
            httpStatus: status,
          ),
        );
        await tester.pump(const Duration(seconds: 1));
        await settle(tester);
        if (before.isNotEmpty) {
          expect(opens(engine), before);
          await refuse(tester, status: status);
        }
        expect(opens(engine), [...before, '$_a@132900']);
      },
    );
  }

  testWidgets(
    'three parts one after the other are left out, and a fourth once the film '
    'has played for a while',
    variant: texturePlatform,
    (tester) async {
      var place = 120;
      Future<void> playOn(int seconds) async {
        for (final to = place + seconds; place < to;) {
          place++;
          await report(tester, engine, position: Duration(seconds: place));
          await tester.pump(const Duration(seconds: 1));
        }
      }

      await play(tester);
      for (var part = 1; part <= 3; part++) {
        await refuse(tester);
        place += 12;
        expect(opens(engine).last, '$_a@${place}000');
        await playOn(8);
      }
      await refuse(tester, seconds: 1);
      expect(opens(engine).last, '$_a@${place}000');
      await playOn(35);
      await refuse(tester);
      expect(opens(engine).last, '$_a@${place + 12}000');
      expect(opens(engine), hasLength(5));
    },
  );

  testWidgets(
    'a busy server is asked again for the same place',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      for (final seconds in const [1, 2]) {
        await refuse(tester, status: 503, seconds: seconds);
      }
      expect(opens(engine), ['$_a@120000', '$_a@120000']);
    },
  );

  testWidgets('a channel opens again at its edge', variant: texturePlatform, (
    tester,
  ) async {
    await play(tester);
    // Only the engine knows it for a channel.
    await report(
      tester,
      engine,
      position: const Duration(seconds: 1100),
      window: (const Duration(seconds: 1000), const Duration(seconds: 1120)),
    );
    for (var i = 0; i < 2; i++) {
      await refuse(tester, seconds: 2);
    }
    expect(opens(engine), ['$_a@default', '$_a@default']);
  });

  testWidgets('a file opens again at its place', variant: texturePlatform, (
    tester,
  ) async {
    await play(
      tester,
      sources: const [
        StreamResult(url: 'https://a.test/film.mp4', source: 'A 1080p'),
      ],
    );
    await refuse(tester, seconds: 1);
    expect(opens(engine), ['open:https://a.test/film.mp4@120000']);
  });
}
