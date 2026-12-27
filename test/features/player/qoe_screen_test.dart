import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/features/player/domain/qoe_log.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';

import 'support/engine_driver.dart';
import 'vlc_screen_harness.dart';

const _two = <StreamResult>[
  StreamResult(url: 'https://a.test/film.m3u8', source: 'A', providerName: 'A'),
  StreamResult(url: 'https://b.test/film.m3u8', source: 'B', providerName: 'B'),
];

/// What the reports take from the events of a failover: `recoveryOf`,
/// `outageMeasures` and the rows' own fields in `integration_test/player`,
/// which `tool/qoe/report.py` judges. An error's `detail` is read only where
/// it has no `sign`; the buffer's fields have a case of their own below.
const _reported = <QoeEventKind, List<String>>{
  QoeEventKind.open: [
    'sourceIndex',
    'reason',
    'startAtMs',
    'keptPicture',
    'autoPlay',
  ],
  QoeEventKind.firstFrame: ['appMs', 'engineMs'],
  QoeEventKind.error: ['sign'],
  QoeEventKind.check: ['sourceIndex', 'kind', 'status'],
  QoeEventKind.failover: ['from', 'to', 'reason'],
  QoeEventKind.end: ['why'],
};

void main() => onEveryEngine(_cases);

void _cases() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  List<QoeEventKind> kinds() =>
      QoeLog.latest!.events.map((e) => e.kind).toList();

  /// The whole log as the reports read it: every event in its order, with its
  /// [_reported] fields. Two kinds are left out, whose place in it is not the
  /// screen's to say: `memory` comes by the clock, `network` with the
  /// platform's answer.
  List<Map<String, Object?>> report() => [
    for (final event in QoeLog.latest!.events)
      if (event.kind != QoeEventKind.memory &&
          event.kind != QoeEventKind.network)
        {
          'event': event.kind.name,
          for (final field in _reported[event.kind] ?? const <String>[])
            if (event.fields.containsKey(field)) field: event.fields[field],
        },
  ];

  testWidgets(
    'a session is recorded from the open to the viewer leaving',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester);
      await sendFirstFrame(tester);

      expect(
        kinds(),
        containsAllInOrder(<QoeEventKind>[
          QoeEventKind.open,
          QoeEventKind.engine,
          QoeEventKind.firstFrame,
        ]),
      );
      final open = QoeLog.latest!.events.firstWhere(
        (e) => e.kind == QoeEventKind.open,
      );
      expect(open.fields['host'], 'example.com');
      expect(open.fields['kind'], 'file');
      expect(open.fields['reason'], 'first');

      await tester.pumpWidget(const SizedBox());

      expect(QoeLog.latest!.events.last.kind, QoeEventKind.end);
      expect(QoeLog.latest!.events.last.fields['why'], 'left');
    },
  );

  testWidgets(
    'an engine error is recorded, and the session ends as failed',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester);
      await sendEvent(tester, snapshot(state: 'error'));
      await settle(tester);

      expect(kinds(), contains(QoeEventKind.error));

      await tester.pumpWidget(const SizedBox());

      expect(QoeLog.latest!.events.last.fields['why'], 'failed');
    },
  );

  testWidgets(
    'the buffer plan is recorded before the engine starts',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester);
      await sendFirstFrame(tester);

      expect(
        kinds(),
        containsAllInOrder(<QoeEventKind>[
          QoeEventKind.open,
          QoeEventKind.buffer,
          QoeEventKind.engine,
        ]),
      );
      final buffer = QoeLog.latest!.events.firstWhere(
        (e) => e.kind == QoeEventKind.buffer,
      );
      expect(buffer.fields, containsPair('media', 'httpFile'));
      expect(buffer.fields, containsPair('ringMb', 172));
      expect(buffer.fields, containsPair('capMb', 256));
      expect(buffer.fields, containsPair('totalMb', 4096));
      expect(buffer.fields, containsPair('metered', false));

      await tester.pumpWidget(const SizedBox());
    },
  );

  // Spec 1.8: the metered state is read once as the screen opens and kept
  // current by connectivity events; an open reads the kept answer.
  testWidgets(
    'the network is asked once per screen, and a change reaches the next open',
    variant: texturePlatform,
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var asked = 0;
      messenger.setMockMethodCallHandler(connectivityChannel, (call) async {
        if (call.method == 'check') asked++;
        return <String>['wifi'];
      });
      late MockStreamHandlerEventSink network;
      messenger.setMockStreamHandler(
        connectivityStatus,
        MockStreamHandler.inline(
          onListen: (arguments, sink) {
            network = sink;
          },
        ),
      );

      await pumpPlayer(tester);
      await sendFirstFrame(tester);
      network.success(<String>['mobile']);
      await tester.pump();
      // The source drops, and the same-source retry opens it again.
      await sendEvent(tester, snapshot(state: 'error'));
      await settle(tester);

      expect(asked, 1);
      final buffers = [
        for (final e in QoeLog.latest!.events)
          if (e.kind == QoeEventKind.buffer) e.fields,
      ];
      expect(buffers.map((b) => b['metered']), [false, true]);
      expect(
        buffers.last['ringMb'],
        58,
        reason: '60 s at 8 Mbit/s, on mobile data',
      );

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a source that dies before its first picture is recorded as its error, '
    'its check and the open of the next',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        preloadedStreams: _two,
        overrides: [sourceCheckProvider.overrideWithValue(goneCheck)],
      );
      await sendEvent(tester, snapshot(state: 'error', position: 0));
      await settle(tester);
      await sendFirstFrame(tester);
      await tester.pumpWidget(const SizedBox());

      expect(report(), [
        {'event': 'open', 'sourceIndex': 0, 'reason': 'first', 'startAtMs': 0},
        {'event': 'buffer'},
        {'event': 'engine'},
        {'event': 'error', 'sign': 'engineError'},
        {'event': 'check', 'sourceIndex': 0, 'kind': 'gone', 'status': 404},
        {
          'event': 'open',
          'sourceIndex': 1,
          'reason': 'failover',
          'startAtMs': 0,
        },
        {'event': 'failover', 'from': 0, 'to': 1, 'reason': 'failover'},
        {'event': 'buffer'},
        {'event': 'engine'},
        {'event': 'firstFrame', 'appMs': isA<int>(), 'engineMs': isA<int>()},
        {'event': 'end', 'why': 'left'},
      ]);
    },
  );

  testWidgets(
    'a source that dies while it plays is recorded the same way, and the next '
    'one opens where it stopped',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        preloadedStreams: _two,
        overrides: [sourceCheckProvider.overrideWithValue(goneCheck)],
      );
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 120000, duration: 5400000));
      // At once: a position that stands still for longer is a stall, and has
      // events of its own.
      await sendEvent(
        tester,
        snapshot(state: 'error', position: 120000, duration: 5400000),
      );
      await settle(tester);
      await waitGone(tester);
      await sendEvent(tester, snapshot(position: 120500, duration: 5400000));
      await tester.pumpWidget(const SizedBox());

      expect(report(), [
        {'event': 'open', 'sourceIndex': 0, 'reason': 'first', 'startAtMs': 0},
        {'event': 'buffer'},
        {'event': 'engine'},
        {'event': 'firstFrame', 'appMs': isA<int>(), 'engineMs': isA<int>()},
        {'event': 'error', 'sign': 'engineError'},
        {'event': 'check', 'sourceIndex': 0, 'kind': 'gone', 'status': 404},
        {'event': 'check', 'sourceIndex': 0, 'kind': 'gone', 'status': 404},
        {
          'event': 'open',
          'sourceIndex': 1,
          'reason': 'failover',
          'startAtMs': 120000,
        },
        {'event': 'failover', 'from': 0, 'to': 1, 'reason': 'failover'},
        {'event': 'buffer'},
        {'event': 'engine'},
        {'event': 'firstFrame', 'appMs': isA<int>(), 'engineMs': isA<int>()},
        {'event': 'end', 'why': 'left'},
      ]);
    },
  );
}
