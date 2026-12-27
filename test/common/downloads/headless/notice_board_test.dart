// Plan 5C, R9: when a notification changes. Never more often than once a second,
// never to say the same, and never while nobody can see it.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/downloads/headless/download_notice.dart';

void main() {
  /// Runs [body] with a board that shows the number that [say] was told last.
  void board(
    void Function(
      FakeAsync time,
      NoticeBoard board,
      void Function(int number) say,
      List<(int, String)> shown,
    )
    body, {
    Duration makes = Duration.zero,
  }) => fakeAsync((time) {
    var number = 0;
    final shown = <(int, String)>[];
    late final NoticeBoard board;
    board = NoticeBoard(
      make: () async {
        final now = DownloadNotices(
          now: DownloadNotice(
            title: '$number',
            text: '',
            kind: NoticeKind.loading,
          ),
        );
        if (makes > Duration.zero) await Future<void>.delayed(makes);
        return now;
      },
      show: (notices) =>
          shown.add((time.elapsed.inMilliseconds, notices.now!.title)),
    );
    body(time, board, (it) {
      number = it;
      board.changed();
    }, shown);
  });

  const second = Duration(seconds: 1);

  test('at most one a second, and the last one is the newest', () {
    board((time, _, say, shown) {
      for (var i = 1; i <= 95; i++) {
        say(i);
        time.elapse(const Duration(milliseconds: 100));
      }
      time.elapse(second * 5);
      expect(shown.length, inInclusiveRange(9, 11));
      for (var i = 1; i < shown.length; i++) {
        expect(shown[i].$1 - shown[i - 1].$1, greaterThanOrEqualTo(1000));
      }
      expect(shown.last.$2, '95');
      expect(time.pendingTimers, isEmpty);
    });
  });

  test('one that has to come at once does, and after it there is again at most '
      'one a second', () {
    board((time, board, say, shown) {
      say(1);
      time.elapse(const Duration(milliseconds: 500));
      say(2);
      unawaited(board.atOnce());
      time.elapse(Duration.zero);
      expect(shown.map((it) => it.$2), ['1', '2']);
      for (var i = 3; i <= 60; i++) {
        time.elapse(const Duration(milliseconds: 100));
        say(i);
      }
      time.elapse(second * 5);
      for (var i = 2; i < shown.length; i++) {
        expect(shown[i].$1 - shown[i - 1].$1, greaterThanOrEqualTo(1000));
      }
      expect(shown.last.$2, '60');
      expect(time.pendingTimers, isEmpty);
    });
  });

  test('what changes in one go is one notice, and the same is not told '
      'twice', () {
    board((time, _, say, shown) {
      for (var i = 1; i <= 30; i++) {
        say(i);
      }
      time.elapse(second * 3);
      expect(shown.map((it) => it.$2), ['30']);
      for (var i = 0; i < 20; i++) {
        say(30);
        time.elapse(second);
      }
      expect(shown, hasLength(1));
    });
  });

  test('what has ended is told once, whatever else changes, and again when '
      'SkyStream was on the screen in between', () {
    fakeAsync((time) {
      DownloadNotice notice(NoticeKind kind, String title) =>
          DownloadNotice(title: title, text: '', kind: kind);
      var made = const DownloadNotices();
      final shown = <DownloadNotices>[];
      final board = NoticeBoard(make: () async => made, show: shown.add);
      List<List<String?>> say({
        String? now,
        String? finished,
        String? stopped,
      }) {
        made = DownloadNotices(
          now: now == null ? null : notice(NoticeKind.loading, now),
          finished: finished == null
              ? null
              : notice(NoticeKind.finished, finished),
          stopped: stopped == null ? null : notice(NoticeKind.stopped, stopped),
        );
        shown.clear();
        board.changed();
        time.elapse(second * 2);
        return [
          for (final it in shown)
            [it.now?.title, it.finished?.title, it.stopped?.title],
        ];
      }

      expect(say(now: '1 %', finished: 'A'), [
        ['1 %', 'A', null],
      ]);
      expect(say(now: '2 %', finished: 'A'), [
        ['2 %', null, null],
      ]);
      expect(say(now: '2 %', finished: 'A', stopped: 'B'), [
        ['2 %', null, 'B'],
      ]);
      // The app looks for a link in between, and nothing has stopped then.
      expect(say(now: '2 %', finished: 'A'), isEmpty);
      expect(say(now: '2 %', finished: 'A', stopped: 'B'), isEmpty);
      expect(say(now: '3 %', finished: 'A and C', stopped: 'B'), [
        ['3 %', 'A and C', null],
      ]);
      expect(say(finished: 'A and C', stopped: 'B'), [
        [null, null, null],
      ]);
      // One goes on, and then another episode of B's show stops.
      board.forgetStopped();
      expect(say(finished: 'A and C', stopped: 'B'), [
        [null, null, 'B'],
      ]);
      board.forgetEnded();
      expect(say(), isEmpty);
      expect(say(stopped: 'B'), [
        [null, null, 'B'],
      ]);
    });
  });

  test('none while the screen is off, and the newest at once when it is on '
      'again', () {
    board((time, board, say, shown) {
      say(1);
      time.elapse(second * 2);
      board.isOn = false;
      for (var i = 2; i <= 50; i++) {
        say(i);
        time.elapse(second);
      }
      expect(shown.map((it) => it.$2), ['1']);
      expect(time.pendingTimers, isEmpty, reason: 'It wakes nobody.');
      final at = time.elapsed.inMilliseconds;
      board.isOn = true;
      time.elapse(Duration.zero);
      expect(shown.last, (at, '50'));
      // Nothing has changed: nothing is told.
      board
        ..isOn = false
        ..isOn = true;
      time.elapse(second * 2);
      expect(shown, hasLength(2));
    });
  });

  test('one that is being made when the screen goes off comes when it is on '
      'again', () {
    board(makes: const Duration(milliseconds: 100), (time, board, say, shown) {
      say(1);
      time.elapse(const Duration(milliseconds: 250));
      board.isOn = false;
      time.elapse(second);
      expect(shown, isEmpty);
      board.isOn = true;
      time.elapse(second);
      expect(shown.map((it) => it.$2), ['1']);
    });
  });

  test('at once it comes also while the screen is off, and what comes later '
      'waits for the screen', () {
    board(makes: const Duration(milliseconds: 100), (time, board, say, shown) {
      say(1);
      time.elapse(second * 2);
      board.isOn = false;
      say(2);
      time.elapse(second * 9);
      expect(shown.map((it) => it.$2), ['1']);
      var isOver = false;
      unawaited(board.atOnce().then((_) => isOver = true));
      time.elapse(const Duration(milliseconds: 150));
      expect(isOver, isTrue);
      expect(shown.map((it) => it.$2), ['1', '2']);
      unawaited(board.atOnce());
      say(3);
      time.elapse(second * 9);
      expect(shown.map((it) => it.$2), ['1', '2'], reason: 'Nothing was due.');
      board.isOn = true;
      time.elapse(second * 2);
      expect(shown.map((it) => it.$2), ['1', '2', '3']);
      expect(time.pendingTimers, isEmpty);
    });
  });

  test('the last one comes also while the screen is off, and none after '
      'it', () {
    for (final isMaking in [false, true]) {
      board(makes: const Duration(milliseconds: 100), (
        time,
        board,
        say,
        shown,
      ) {
        say(1);
        if (isMaking) time.elapse(const Duration(milliseconds: 250));
        board.isOn = false;
        say(2);
        var isOver = false;
        board.last().whenComplete(() => isOver = true);
        time.elapse(const Duration(milliseconds: 250));
        expect(isOver, isTrue);
        expect(shown.last.$2, '2');
        final count = shown.length;
        board.isOn = true;
        say(3);
        time.elapse(second * 3);
        expect(shown, hasLength(count));
        expect(time.pendingTimers, isEmpty);
      });
    }
  });
}
