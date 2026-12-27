// Whether a pick or a tap had the player open its media
// (integration_test/support/play_opens.dart), read from the player's own QoE log
// as the core loop reads the newest one:
// - latestOpen is the newest log's last open: the core loop keeps it before
//   what opens media.
// - opensAfter is true only once the newest log's last open is another than the
//   one kept: a new open on the same log, or a new screen's. With none within
//   its budget it is false (plan 2K, Task 2K-15's fix round; Ruling 2K-53). Its
//   looks stand for the core loop's pumps: what the app records between two
//   reads, each case records in a look.
//
// Pure Dart: the player's own QoeLog, its events recorded by hand through its
// calls, with no screen and no engine.

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/qoe_log.dart'
    show QoeEventKind, QoeLog;

import '../../integration_test/support/play_opens.dart';

/// A log whose clock stands still: no case here reads a time. Once made, it
/// is the newest, as each player screen's log is.
QoeLog _log() => QoeLog(nowMs: () => 0);

/// Records an open of the core loop's WAV in [log].
void _open(QoeLog log) => log.open(
  sourceIndex: 0,
  kind: 'file',
  url: 'http://127.0.0.1:8765/media/silence.wav',
  startAtMs: 0,
  reason: 'first',
);

void main() {
  // Each log made here becomes the newest: the one before is put back.
  QoeLog? newest;
  setUp(() => newest = QoeLog.latest);
  tearDown(() => QoeLog.latest = newest);

  test("latestOpen is the newest log's last open, and null before one", () {
    QoeLog.latest = null;
    expect(latestOpen(), isNull, reason: 'no log');
    final log = _log();
    expect(latestOpen(), isNull, reason: 'a log with no open yet');
    _open(log);
    _open(log);
    log.engine();
    final opens = [
      for (final event in log.events)
        if (event.kind == QoeEventKind.open) event,
    ];
    expect(opens, hasLength(2));
    expect(latestOpen(), same(opens.last));
    _log();
    expect(latestOpen(), isNull, reason: "the next screen's log, no open yet");
  });

  test('opensAfter: the open kept in before, and no other, is false after the '
      'budget', () async {
    final log = _log();
    _open(log);
    final before = latestOpen();
    var looks = 0;
    final clock = Stopwatch()..start();
    final opened = await opensAfter(
      before,
      look: () async {
        looks += 1;
        // The screen goes on, and opens nothing.
        if (looks == 1) {
          log
            ..engine()
            ..firstFrame();
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
      },
      within: const Duration(milliseconds: 500),
    );
    expect(opened, isFalse, reason: "the kept open is not the play's");
    expect(looks, greaterThan(1), reason: 'it looked until its budget was out');
    expect(
      clock.elapsed,
      allOf(
        greaterThanOrEqualTo(const Duration(milliseconds: 500)),
        lessThan(const Duration(seconds: 5)),
      ),
      reason: 'it gave up once its budget was out, and no later',
    );
  });

  test('opensAfter: a new open on the same log is one', () async {
    // A failed attempt's open, before Retry.
    final log = _log();
    _open(log);
    final before = latestOpen();
    var looks = 0;
    final opened = await opensAfter(
      before,
      look: () async {
        looks += 1;
        // Retry's open, on the same screen. Its check of the source fetched the
        // WAV before it.
        if (looks == 2) _open(log);
        await Future<void>.delayed(const Duration(milliseconds: 20));
      },
      within: const Duration(seconds: 5),
    );
    expect(opened, isTrue);
    expect(looks, 2, reason: 'seen at the first read after the new open');
  });

  test("opensAfter: a new screen's is one", () async {
    // The play before, on a screen of its own.
    _open(_log());
    final before = latestOpen();
    late final QoeLog screen;
    var looks = 0;
    final opened = await opensAfter(
      before,
      look: () async {
        looks += 1;
        if (looks == 1) {
          // The next screen's log: the newest from its first build, before
          // its first open.
          screen = _log();
        } else if (looks == 2) {
          _open(screen);
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
      },
      within: const Duration(seconds: 5),
    );
    expect(opened, isTrue);
    expect(looks, 2, reason: "seen once the new screen's log had an open");
  });
}
