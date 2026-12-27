import 'dart:async';

import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/core/providers/device_memory.dart';
import 'package:skystream/features/player/domain/qoe_log.dart';

import 'support/engine_driver.dart';
import 'vlc_screen_harness.dart';

/// The QoE suite's 4K file, `tool/qoe/media/big4k.mp4`: 475,440,277 bytes,
/// which over its 3 minutes is 21,130 kbit/s.
const int _big4k = 475440277;

/// A CDN a tenth of a second away, serving [_big4k] bytes in ranges.
MockClient _cdn() => MockClient((request) async {
  await Future<void>.delayed(const Duration(milliseconds: 100));
  return http.Response(
    '',
    206,
    headers: {
      'content-type': 'video/mp4',
      'content-range': 'bytes 0-1023/$_big4k',
    },
  );
});

/// Every buffer plan the screen logged: where its bitrate came from, and
/// the bitrate.
List<(Object?, Object?)> _plans() => [
  for (final e in QoeLog.latest!.events)
    if (e.kind == QoeEventKind.buffer)
      (e.fields['bitrateFrom'], e.fields['bitrateKbps']),
];

void main() => onEveryEngine(_cases);

void _cases() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  testWidgets(
    "a reopen doesn't wait on a memory read of its own",
    variant: texturePlatform,
    (tester) async {
      // Each read takes a second, as a busy phone emulator's platform thread
      // can make it (1-141 ms measured, P1 Part 2): read at every open, it
      // came before every reopen's setSource.
      var reads = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(deviceMemoryChannel, (call) async {
            reads += 1;
            await Future<void>.delayed(const Duration(seconds: 1));
            return harnessMemory;
          });
      await pumpPlayer(
        tester,
        preloadedStreams: const <StreamResult>[
          StreamResult(url: 'https://cdn.test/a.mp4', source: 'A'),
          StreamResult(url: 'https://cdn.test/b.mp4', source: 'B'),
        ],
      );
      await tester.pump(const Duration(seconds: 3));
      final opened = engineOpens().length;
      expect(opened, 1);

      // Source A ends before its first frame: the next source opens.
      await sendEvent(tester, snapshot(state: 'error'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        engineOpens().length,
        greaterThan(opened),
        reason: 'the reading started after the last plan is ready',
      );
      expect(reads, greaterThanOrEqualTo(2));
      // The reading this reopen started for the open after it.
      await tester.pump(const Duration(seconds: 1));
    },
  );

  // The buffer rule sizes a file from its size over its runtime (spec 1.2),
  // and the size comes from the open's check. A lone source's check ran
  // alongside its open, and the plan, made a few milliseconds in, used the
  // 1080p guess: memory-4k planned 8 Mbit/s in 7 of 31 runs, every iOS run
  // among them (P1 Part 5 research A, section 2.4).
  testWidgets(
    'a link opened on its own is planned from the size its check reads',
    variant: texturePlatform,
    (tester) async {
      await http.runWithClient(() async {
        await pumpPlayer(
          tester,
          item: MultimediaItem(
            title: 'Big film',
            url: 'https://cdn.test/big4k.mp4',
            posterUrl: '',
            provider: 'Remote',
            duration: 3,
          ),
          videoUrl: 'https://cdn.test/big4k.mp4',
        );
      }, _cdn);

      expect(_plans(), [('sizeAndRuntime', 21130)]);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('so is a lone source in a list', variant: texturePlatform, (
    tester,
  ) async {
    await http.runWithClient(() async {
      await pumpPlayer(
        tester,
        item: MultimediaItem(
          title: 'Big film',
          url: 'https://example.com/big',
          posterUrl: '',
          duration: 3,
        ),
        preloadedStreams: const <StreamResult>[
          StreamResult(url: 'https://cdn.test/big4k.mkv', source: 'Server'),
        ],
      );
    }, _cdn);

    expect(_plans(), [('sizeAndRuntime', 21130)]);
    await tester.pumpWidget(const SizedBox());
  });

  // Review Focus 2: the wait is the screen's while it stands. Its dispose
  // abandons the resolve, and nothing opens behind a screen that is gone.
  testWidgets(
    'a viewer who leaves while the check is out gets no open',
    variant: texturePlatform,
    (tester) async {
      final never = Completer<void>();
      await http.runWithClient(
        () async {
          await pumpPlayer(
            tester,
            preloadedStreams: const <StreamResult>[
              StreamResult(url: 'https://cdn.test/slow.mkv', source: 'Server'),
            ],
          );
          expect(
            engineOpens(),
            isEmpty,
            reason: 'the open waits for the check, a second at most',
          );

          await tester.pumpWidget(const SizedBox());
          // The check's own timeouts run out: its GET's, then its HEAD's.
          await tester.pump(const Duration(seconds: 7));
        },
        () => MockClient((request) async {
          await never.future;
          return http.Response('', 206);
        }),
      );

      expect(engineOpens(), isEmpty);
    },
  );
}
