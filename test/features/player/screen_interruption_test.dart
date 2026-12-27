/// A call on the real screen: the engine pauses for it by itself, and plays on
/// from the buffer at its end. Where it never gets the sound back, the film
/// stays paused until the viewer plays.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/features/player/domain/qoe_log.dart';

import 'support/engine_driver.dart';
import 'vlc_screen_harness.dart';

const _file = <StreamResult>[
  StreamResult(url: 'https://a.test/film.mp4', source: 'A'),
];

void main() => onEveryEngine(_cases);

void _cases() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  /// What a recovery leaves in the QoE log: none of it may follow a call.
  List<String> recoveries() => [
    for (final e in QoeLog.latest!.events)
      if (e.kind == QoeEventKind.error)
        'error ${e.fields['sign']}'
      else if (e.kind == QoeEventKind.check || e.kind == QoeEventKind.reopen)
        e.kind.name,
  ];

  /// Plays a 90-minute film to 2:00.
  Future<void> play(WidgetTester tester) async {
    await pumpPlayer(tester, preloadedStreams: _file);
    await sendFirstFrame(tester);
    await sendEvent(tester, snapshot(position: 120000, duration: 5400000));
    await settle(tester);
  }

  /// The film, paused by the engine.
  Map<String, Object?> silenced() =>
      snapshot(state: 'paused', position: 120500, duration: 5400000);

  testWidgets(
    'a call\'s end plays on from the buffer: no check and no reopen',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      final before = engineOpens().length;

      await sendEvent(tester, silenced());
      await tester.pump(const Duration(seconds: 17));
      await sendEvent(tester, snapshot(position: 121000, duration: 5400000));
      expect(playsAsked(), 0, reason: 'the engine played on by itself');
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 1));
      }

      expect(recoveries(), isEmpty);
      expect(engineOpens(), hasLength(before));

      await sendEvent(tester, snapshot(state: 'paused', position: 124000));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a loss that never gives the audio back stays paused, and the viewer\'s '
    'play goes on from the buffer',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      final before = engineOpens().length;

      // Another app started playing: focus is gone for good.
      await sendEvent(tester, silenced());
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(recoveries(), isEmpty);
      expect(playsAsked(), 0, reason: 'nothing plays it');
      expect(engineOpens(), hasLength(before));

      await resumePlayback(tester);
      await sendEvent(tester, snapshot(position: 121000, duration: 5400000));
      await settle(tester);

      expect(playsAsked(), 1);
      expect(engineOpens(), hasLength(before));
      expect(recoveries(), isEmpty);

      await sendEvent(tester, snapshot(state: 'paused', position: 121500));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
