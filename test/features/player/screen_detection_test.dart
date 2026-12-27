/// What notices a failure, on the real screen over the fake engine (spec 2,
/// Detection): the watchdog on wall-clock time, and a stall on HLS left to ride
/// out.
library;

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/features/player/domain/qoe_log.dart';

import 'support/engine_driver.dart';
import 'vlc_screen_harness.dart';

const _hls = <StreamResult>[
  StreamResult(url: 'https://a.test/show/master.m3u8', source: 'A'),
];
const _file = <StreamResult>[
  StreamResult(url: 'https://a.test/film.mp4', source: 'A'),
];

void main() => onEveryEngine(_cases);

void _cases() {
  /// How far the wall clock runs ahead of the test's fake time.
  var jump = Duration.zero;

  setUp(() {
    installEngineMocks();
    jump = Duration.zero;
  });
  tearDown(removeEngineMocks);

  /// Runs [body] on a wall clock [jump] ahead of the fake time. Everything the
  /// screen makes in it - its timers, its listeners - reads that clock, so
  /// moving [jump] moves the wall clock the way a correction or a sleeping
  /// laptop does, with no timer firing.
  Future<void> onJumpingClock(Future<void> Function() body) {
    final fake = clock;
    return withClock(Clock(() => fake.now().add(jump)), body);
  }

  int opens() => engineOpens().length;
  List<String> errorSigns() => [
    for (final e in QoeLog.latest!.events)
      if (e.kind == QoeEventKind.error && e.fields['sign'] != null)
        '${e.fields['sign']}',
  ];

  /// Plays [sources] to [positionMs] of a 90-minute film.
  Future<void> play(
    WidgetTester tester,
    List<StreamResult> sources, {
    int positionMs = 120000,
  }) async {
    await pumpPlayer(tester, preloadedStreams: sources);
    await sendFirstFrame(tester);
    await sendEvent(tester, snapshot(position: positionMs, duration: 5400000));
    await settle(tester);
  }

  /// Healthy playback for [span]: the position reported four times a second,
  /// so every watchdog tick sees it move.
  Future<void> playOn(
    WidgetTester tester,
    Duration span, {
    required int from,
  }) async {
    var position = from;
    for (
      var t = Duration.zero;
      t < span;
      t += const Duration(milliseconds: 250)
    ) {
      position += 250;
      await sendSnapshot(
        tester,
        snapshot(position: position, duration: 5400000),
      );
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  group('the watchdog counts wall-clock time', () {
    testWidgets(
      'a frozen picture noticed a minute late goes to recovery at once',
      variant: texturePlatform,
      (tester) async {
        await onJumpingClock(() async {
          await play(tester, _file);

          // The laptop slept with the picture frozen: no event and no tick,
          // and a minute gone on the wall clock when it wakes.
          jump += const Duration(minutes: 1);
          await tester.pump(const Duration(seconds: 1));
          await tester.pump();

          expect(errorSigns(), contains('stalled'));
          expect(
            loggedFailures(),
            contains('stalled: the source stopped responding'),
          );

          await tester.pumpWidget(const SizedBox());
        });
      },
    );

    testWidgets(
      'a clock jump during healthy playback reopens nothing',
      variant: texturePlatform,
      (tester) async {
        await onJumpingClock(() async {
          await play(tester, _file);
          final before = opens();

          await playOn(tester, const Duration(seconds: 2), from: 120000);
          // An NTP correction, or a television leaving standby, while
          // playback goes on.
          jump += const Duration(minutes: 1);
          await playOn(tester, const Duration(seconds: 3), from: 122000);

          expect(opens(), before);
          expect(errorSigns(), isEmpty);

          await tester.pumpWidget(const SizedBox());
        });
      },
    );
  });

  group('HLS and DASH stalls', () {
    testWidgets(
      'an HLS stall goes to recovery at 25 s',
      variant: texturePlatform,
      (tester) async {
        await play(tester, _hls);

        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        expect(errorSigns(), isEmpty);

        for (var i = 0; i < 7; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        expect(errorSigns(), contains('stalled'));

        await tester.pumpWidget(const SizedBox());
      },
    );
  });
}
