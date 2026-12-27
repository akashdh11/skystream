import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/player/domain/qoe_log.dart';

import 'support/engine_driver.dart';
import 'vlc_screen_harness.dart';

/// History that resumes every film three minutes in.
class _ResumeAtThreeMinutes extends NoHistory {
  @override
  ({int positionMs, int durationMs, int updatedAtMs})? placeOf(
    MultimediaItem item, [
    Episode? episode,
  ]) => episode == null
      ? (positionMs: 180000, durationMs: 1200000, updatedAtMs: 0)
      : null;
}

/// The real-life triggers - Home, a call, the network going - are judged
/// from the QoE log alone, also on a viewer's own device with the developer
/// option on, where the suite can't run (P1 Part 5 research B, task B2).
void main() => onEveryEngine(_cases);

/// The fields of every event of [kind] in the log.
List<Map<String, Object?>> logged(QoeEventKind kind) => [
  for (final e in QoeLog.latest!.events)
    if (e.kind == kind) e.fields,
];

void _cases() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  /// Real time between the open and the first report: the log's clock is a
  /// stopwatch, which the test's fake time doesn't move.
  Future<void> realPause(WidgetTester tester) => tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 400)),
  );

  testWidgets(
    'the app leaving and coming back is recorded once per change',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester);
      await sendFirstFrame(tester);

      // Away and back, as Home and a return go; the binding hands its
      // observers a repeated state as well.
      for (final state in <AppLifecycleState>[
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
        await tester.pump();
      }

      expect(logged(QoeEventKind.lifecycle).map((f) => f['state']), [
        'inactive',
        'hidden',
        'paused',
        'hidden',
        'inactive',
        'resumed',
      ]);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'the network is recorded as the screen opens and at each change',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester);
      await sendFirstFrame(tester);

      for (final kinds in <List<String>>[
        ['wifi'],
        ['none'],
        ['none'],
        ['mobile', 'wifi'],
        ['wifi', 'mobile'],
      ]) {
        await sendConnectivity(tester, kinds);
      }

      expect(logged(QoeEventKind.network), [
        {
          'online': true,
          'kinds': ['wifi'],
        },
        {
          'online': false,
          'kinds': ['none'],
        },
        {
          'online': true,
          'kinds': ['mobile', 'wifi'],
        },
      ]);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    "a resume's first frame counts the engine's part from where it opened",
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        preloadedStreams: const <StreamResult>[
          StreamResult(url: '/sources/film.mkv', source: '1080p'),
        ],
        overrides: [
          historyRepositoryProvider.overrideWithValue(_ResumeAtThreeMinutes()),
        ],
      );
      await realPause(tester);
      await sendEvent(tester, snapshot(position: 180300, duration: 1200000));

      final first = logged(QoeEventKind.firstFrame).single;
      expect(
        (first['reportMs']! as int) - (first['engineMs']! as int),
        300,
        reason: 'its first report read 300 ms past the 3:00 it opened at',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    "a live first frame's engine part is its first report",
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        item: MultimediaItem(
          title: 'Channel One',
          url: 'https://cdn.test/live/index.m3u8',
          posterUrl: '',
          provider: 'Remote',
          contentType: MultimediaContentType.livestream,
        ),
        videoUrl: 'https://cdn.test/live/index.m3u8',
      );
      await realPause(tester);
      // A place in the live window, not time played.
      await sendEvent(tester, snapshot(position: 30000, duration: 60000));

      final first = logged(QoeEventKind.firstFrame).single;
      expect(first['engineMs'], first['reportMs']);
      expect(first['reportMs'], greaterThanOrEqualTo(400));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
