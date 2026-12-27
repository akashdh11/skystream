/// A jump that fails, or that takes long, stays in the film: the same source
/// opens again there under the bars, as long as its server answers.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/domain/source_check.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart'
    show ProbeOutcome;
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _sources = <StreamResult>[
  StreamResult(url: 'https://a.test/film.mp4', source: 'A 1080p'),
  StreamResult(url: 'https://b.test/film.mp4', source: 'B 720p'),
];
String _a(int minute) => 'open:https://a.test/film.mp4@${minute * 60000}';
String _b(int minute) => 'open:https://b.test/film.mp4@${minute * 60000}';

void main() {
  late FakePlayerEngine engine;
  late AppLocalizations l10n;

  setUp(() async {
    installEngineMocks();
    engine = FakePlayerEngine();
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });
  tearDown(removeEngineMocks);

  PlaybackNotifier playback(WidgetTester tester) =>
      playerHooks(tester).debugPlayback;

  /// The first source plays, from a minute in.
  Future<void> plays(
    WidgetTester tester, {
    Future<CheckResult> Function(StreamResult) check = answeringCheck,
    bool pushed = false,
    List<Override> overrides = const [],
  }) async {
    await pumpPlayerOn(
      tester,
      engine,
      isTv: false,
      preloadedStreams: _sources,
      pushed: pushed,
      overrides: [sourceCheckProvider.overrideWithValue(check), ...overrides],
    );
    await settle(tester);
    await firstFrame(tester, engine);
    await report(tester, engine, position: const Duration(minutes: 1));
    engine.calls.clear();
  }

  /// The film stands there for [seconds] at most, until [done]: its bars all the
  /// time, and never the page with the sources.
  Future<void> underTheBars(
    WidgetTester tester, {
    int seconds = 90,
    required bool Function() done,
  }) async {
    for (var i = 0; i < seconds * 4 && !done(); i++) {
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(PlayerKeys.startupView), findsNothing);
      expect(find.byKey(PlayerKeys.controls), findsOneWidget);
    }
    expect(done(), isTrue);
  }

  /// The viewer goes to [minute], and the engine is on its way there.
  Future<void> jump(WidgetTester tester, int minute) async {
    await playback(tester).seekTo(Duration(minutes: minute));
    await tester.pump();
    expect(engine.calls.last, 'seek:${minute * 60000}');
  }

  /// The picture is there, at [minute], and moves for two seconds.
  Future<void> arrives(WidgetTester tester, int minute) async {
    for (var s = 0; s < 3; s++) {
      await report(
        tester,
        engine,
        position: Duration(minutes: minute, seconds: s),
      );
      await tester.pump(const Duration(seconds: 1));
    }
  }

  for (final (what, kind, status) in const [
    ('its connection is lost', FailureKind.network, null),
    ('its server answers with 403', FailureKind.expired, 403),
    ('the engine calls the film broken there', FailureKind.source, null),
    ('nothing can be decoded there', FailureKind.decoder, null),
  ]) {
    testWidgets(
      'a jump on which $what opens the same source again there, however many '
      'have failed before',
      variant: texturePlatform,
      (tester) async {
        await plays(tester);
        for (var nth = 1; nth <= 7; nth++) {
          final minute = nth * 10;
          await jump(tester, minute);
          engine.fail(kind, httpStatus: status);
          await underTheBars(tester, done: () => opens(engine).length == nth);
          expect(opens(engine).last, _a(minute));
          expect(engine.lastKeepPicture, isTrue);
          expect(find.text(l10n.playerReconnecting), findsOneWidget);
          expect(find.byKey(PlayerKeys.bufferingIndicator), findsOneWidget);
          await arrives(tester, minute);
          expect(find.text(l10n.playerReconnecting), findsNothing);
          expect(find.byKey(PlayerKeys.bufferingIndicator), findsNothing);
        }
      },
    );
  }

  testWidgets(
    'nor does one that never arrives lead away from the film',
    variant: texturePlatform,
    (tester) async {
      await plays(tester);
      for (var nth = 1; nth <= 6; nth++) {
        await jump(tester, nth * 10);
        await underTheBars(tester, done: () => opens(engine).length == nth);
        expect(opens(engine).last, _a(nth * 10));
        await arrives(tester, nth * 10);
      }
    },
  );

  testWidgets(
    'the seek keys go on while the source opens again',
    variant: texturePlatform,
    (tester) async {
      await plays(tester);
      await jump(tester, 10);
      engine
        ..fail(FailureKind.network)
        ..calls.clear();
      await tester.pump();
      expect(playback(tester).value.position, const Duration(minutes: 10));
      expect(playback(tester).value.duration, filmLength);

      // Nothing is open that could go there: it opens there.
      await playback(tester).seekTo(const Duration(minutes: 20));
      await playback(tester).seekTo(const Duration(minutes: 30));
      await tester.pump();
      expect(playback(tester).value.position, const Duration(minutes: 30));
      await underTheBars(tester, done: () => opens(engine).isNotEmpty);
      expect(opens(engine), [_a(30)]);
      expect(engine.calls.where((call) => call.startsWith('seek:')), isEmpty);

      // It opens, and can't go anywhere yet: it does once it can.
      await playback(tester).seekTo(const Duration(minutes: 40));
      await tester.pump();
      expect(playback(tester).value.position, const Duration(minutes: 40));
      expect(engine.calls.where((call) => call.startsWith('seek:')), isEmpty);
      await report(tester, engine, position: const Duration(minutes: 30));
      expect(engine.calls.where((call) => call.startsWith('seek:')), [
        'seek:2400000',
      ]);
      expect(playback(tester).value.position, const Duration(minutes: 40));
      expect(opens(engine), hasLength(1));
    },
  );

  Iterable<String> seeks() =>
      engine.calls.where((call) => call.startsWith('seek:'));

  /// A server that counts what is asked of it lets nobody in for a while.
  const refusal = CheckResult(
    kind: CheckClass.gone,
    outcome: ProbeOutcome.unhealthy,
    status: 403,
  );

  for (final (moment, lifts) in const [
    ('just before the engine gives up', 0),
    ('as the engine gives up', 1),
    ('while the app looks whether it still answers', 2),
  ]) {
    testWidgets(
      'a finger that lifts $moment sends the film to its place',
      variant: texturePlatform,
      (tester) async {
        var isRefused = false;
        await plays(
          tester,
          check: (stream) =>
              isRefused ? Future.value(refusal) : answeringCheck(stream),
        );
        isRefused = true;
        engine.fail(FailureKind.expired, httpStatus: 403, recoverable: true);
        await tester.pump(const Duration(seconds: 2));
        await revealPlayerControls(tester);
        final bar = tester.getRect(find.byKey(PlayerKeys.seekBar));
        final finger = await tester.startGesture(
          Offset(bar.left + bar.width / 4, bar.center.dy),
        );
        await finger.moveTo(bar.center);
        await tester.pump();
        engine.calls.clear();
        final before = engine.current;
        if (lifts == 0) {
          await finger.up();
          expect(seeks(), hasLength(1));
        }
        // An engine that hasn't taken the seek yet gives up where it was, and
        // says why a moment later.
        engine.emit(
          before.copyWith(state: PlaybackState.failed, isSeekable: false),
        );
        await tester.pump();
        if (lifts == 1) await finger.up();
        engine.fail(FailureKind.expired, httpStatus: 403);
        await tester.pump();
        if (lifts == 2) await finger.up();
        await tester.pump();
        final there = playback(tester).value.position;
        expect(there.inMinutes, closeTo(filmLength.inMinutes / 2, 2));
        isRefused = false;
        await underTheBars(tester, done: () => opens(engine).isNotEmpty);
        expect(opens(engine), [
          'open:https://a.test/film.mp4@${there.inMilliseconds}',
        ]);
      },
    );
  }

  testWidgets(
    'the keys and the bar themselves do so, and it is sent there no second time',
    variant: texturePlatform,
    (tester) async {
      await plays(tester);
      Future<void> presses(int times) async {
        for (var press = 0; press < times; press++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
          await tester.pump(const Duration(milliseconds: 50));
        }
      }

      // The second breaks the first off and is on its way as the source fails,
      // and the third waits for it.
      await presses(3);
      expect(seeks(), ['seek:70000', 'seek:80000:keyframe']);
      engine
        ..fail(FailureKind.expired, httpStatus: 403)
        ..calls.clear();
      await tester.pump();
      await presses(2);
      await underTheBars(tester, done: () => opens(engine).isNotEmpty);
      expect(opens(engine), ['open:https://a.test/film.mp4@110000']);
      await presses(1);
      await tester.pump(const Duration(seconds: 1));
      expect(playback(tester).value.position, const Duration(minutes: 2));
      expect(seeks(), isEmpty);
      await report(tester, engine, position: const Duration(seconds: 110));
      expect(seeks(), ['seek:120000']);
      await arrives(tester, 2);

      await revealPlayerControls(tester);
      engine
        ..calls.clear()
        ..fail(FailureKind.network);
      await tester.pump();
      final bar = tester.getRect(find.byKey(PlayerKeys.seekBar));
      final finger = await tester.startGesture(
        Offset(bar.left + bar.width / 4, bar.center.dy),
      );
      await finger.moveTo(bar.center);
      await tester.pump();
      await finger.up();
      await tester.pump();
      final there = playback(tester).value.position;
      expect(there.inMinutes, closeTo(filmLength.inMinutes / 2, 2));
      await underTheBars(tester, done: () => opens(engine).isNotEmpty);
      expect(opens(engine), [
        'open:https://a.test/film.mp4@${there.inMilliseconds}',
      ]);
      await report(tester, engine, position: there);
      expect(seeks(), isEmpty);
      expect(playback(tester).value.position, there);
    },
  );

  testWidgets(
    'the finger that holds the bar as the source fails keeps it',
    variant: texturePlatform,
    (tester) async {
      await plays(tester);
      await revealPlayerControls(tester);
      final bar = tester.getRect(find.byKey(PlayerKeys.seekBar));
      final finger = await tester.startGesture(
        Offset(bar.left + bar.width / 4, bar.center.dy),
      );
      await finger.moveBy(const Offset(40, 0));
      await tester.pump();
      engine
        ..calls.clear()
        ..fail(FailureKind.network);
      await tester.pump();
      await finger.moveTo(bar.center);
      await tester.pump();
      await finger.up();
      await tester.pump();
      final there = playback(tester).value.position;
      expect(there.inMinutes, closeTo(filmLength.inMinutes / 2, 2));
      await underTheBars(tester, done: () => opens(engine).isNotEmpty);
      expect(opens(engine), [
        'open:https://a.test/film.mp4@${there.inMilliseconds}',
      ]);
    },
  );

  testWidgets(
    'who leaves meanwhile finds the film where they went',
    variant: texturePlatform,
    (tester) async {
      final history = RecordingWatchHistory(engine.calls);
      await plays(
        tester,
        pushed: true,
        overrides: [watchHistoryProvider.overrideWith(() => history)],
      );
      await jump(tester, 10);
      engine.fail(FailureKind.network);
      await tester.pump();
      await playback(tester).seekTo(const Duration(minutes: 20));
      await tester.pump();
      expect(opens(engine), isEmpty);
      await sendBack(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(history.writes.last.position, 20 * 60000);
      expect(history.writes.last.duration, filmLength.inMilliseconds);
    },
  );

  testWidgets(
    'a pause meanwhile holds in the new open, and so does Play after it',
    variant: texturePlatform,
    (tester) async {
      await plays(tester);
      void press() => playerHooks(tester).debugSession.togglePlay();

      await jump(tester, 10);
      engine
        ..fail(FailureKind.network)
        ..calls.clear();
      await tester.pump();
      press();
      await tester.pump();
      expect(playback(tester).value.paused, isTrue);
      await underTheBars(tester, done: () => opens(engine).isNotEmpty);
      expect(opens(engine), ['${_a(10)}:paused']);
      expect(find.byKey(PlayerKeys.bufferingIndicator), findsNothing);
      expect(playback(tester).value.paused, isTrue);

      press();
      await tester.pump();
      expect(told(engine).last, 'play');
      await arrives(tester, 10);

      await jump(tester, 20);
      engine
        ..fail(FailureKind.network)
        ..calls.clear();
      await tester.pump();
      press();
      await tester.pump();
      press();
      await underTheBars(tester, done: () => opens(engine).isNotEmpty);
      expect(opens(engine), [_a(20)]);
    },
  );

  testWidgets(
    'a place asked for while the next open is made ready is where it opens',
    variant: texturePlatform,
    (tester) async {
      await plays(tester);
      await jump(tester, 10);
      engine.fail(FailureKind.network);
      await underTheBars(tester, done: () => opens(engine).isNotEmpty);
      // It has failed there again.
      final ready = Completer<void>();
      var isMadeReady = false;
      engine
        ..calls.clear()
        ..onConfigure = () {
          isMadeReady = true;
          return ready.future;
        }
        ..fail(FailureKind.network);
      await underTheBars(tester, done: () => isMadeReady);
      expect(opens(engine), isEmpty);
      await playback(tester).seekTo(const Duration(minutes: 20));
      await tester.pump();
      ready.complete();
      await arrives(tester, 20);
      expect(
        told(engine).where((call) => call.contains('1200000')),
        isNotEmpty,
      );
    },
  );

  testWidgets(
    'the bars stay where the engine keeps no picture, and it is stopped',
    variant: texturePlatform,
    (tester) async {
      engine.changeCapabilities(
        engine.capabilities.copyWith(keepsPicture: false),
      );
      await plays(tester);
      await jump(tester, 10);
      engine.fail(FailureKind.network);
      await underTheBars(tester, done: () => opens(engine).isNotEmpty);
      expect(opens(engine), [_a(10)]);
      expect(engine.calls, contains('stop'));
      expect(playback(tester).value.duration, filmLength);
      await arrives(tester, 10);
      expect(opens(engine), hasLength(1));
    },
  );

  testWidgets(
    'a server that refuses the film for a while after a jump is asked again, '
    'and it opens there once it is let in',
    variant: texturePlatform,
    (tester) async {
      var isRefused = true;
      var asked = 0;
      await plays(
        tester,
        check: (stream) async {
          asked++;
          return isRefused ? refusal : await answeringCheck(stream);
        },
      );
      asked = 0;
      await jump(tester, 10);
      engine.fail(FailureKind.expired, httpStatus: 403);
      await underTheBars(tester, seconds: 26, done: () => asked == 3);
      expect(opens(engine), isEmpty);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);
      await playback(tester).seekTo(const Duration(minutes: 20));

      isRefused = false;
      await underTheBars(tester, done: () => opens(engine).isNotEmpty);
      expect(opens(engine), [_a(20)]);
      expect(asked, 4);
      await arrives(tester, 20);
      expect(find.text(l10n.playerReconnecting), findsNothing);
    },
  );

  testWidgets(
    'one that lets nobody in for a minute is gone',
    variant: texturePlatform,
    (tester) async {
      await plays(
        tester,
        check: (stream) async => stream.url.contains('a.test')
            ? refusal
            : await answeringCheck(stream),
      );
      await jump(tester, 10);
      engine.fail(FailureKind.expired, httpStatus: 403);
      for (var s = 0; s < 49; s++) {
        await tester.pump(const Duration(seconds: 1));
        expect(opens(engine), isEmpty);
        expect(find.byKey(PlayerKeys.startupView), findsNothing);
      }
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(opens(engine), [_b(10)]);
    },
  );

  testWidgets(
    'only a source that is gone leads to the next one, at the place that was '
    'asked for',
    variant: texturePlatform,
    (tester) async {
      await plays(
        tester,
        check: (stream) => stream.url.contains('a.test')
            ? goneCheck(stream)
            : answeringCheck(stream),
      );
      await jump(tester, 10);
      engine.fail(FailureKind.network);
      await settle(tester);
      await waitGone(tester);
      expect(opens(engine), [_b(10)]);
      expect(find.byKey(PlayerKeys.startupView), findsOneWidget);
    },
  );
}
