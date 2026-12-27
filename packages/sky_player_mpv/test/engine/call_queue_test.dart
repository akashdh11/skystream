import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/engine/call_queue.dart';

void main() {
  late List<String> done;
  late List<Object> errors;
  late CallQueue queue;

  setUp(() {
    done = [];
    errors = [];
    queue = CallQueue(onError: (error, _) => errors.add(error));
  });

  test('a call waits until the one before it has ended', () async {
    final first = Completer<void>();
    final a = queue.run((turn) async {
      await turn(first.future);
      done.add('first');
    });
    final b = queue.run((turn) async => done.add('second'));
    await pumpEventQueue();
    expect(done, isEmpty);

    first.complete();
    expect(await a, isTrue);
    expect(await b, isTrue);
    expect(done, ['first', 'second']);
  });

  test(
    'a cut ends the wait of the turn under way, and the next begins',
    () async {
      final never = Completer<void>();
      final a = queue.run((turn) async {
        await turn(never.future);
        done.add('went on');
      });
      final b = queue.run((turn) async => done.add('next'));
      await pumpEventQueue();

      queue.cut();
      expect(await a, isFalse);
      expect(await b, isTrue);
      expect(done, ['next']);
      expect(errors, isEmpty);
    },
  );

  test('a cut leaves alone what has not had its turn yet', () async {
    final a = queue.run((turn) async {
      await turn(Completer<void>().future);
    });
    final b = queue.run((turn) async {
      await turn(Future<void>.value());
      done.add('a volume, set before the newer open');
    });
    await pumpEventQueue();
    queue.cut();
    expect(await a, isFalse);
    expect(await b, isTrue);
    expect(done, hasLength(1));
  });

  test('a turn whose film has gone does not begin', () async {
    var isOpen = true;
    final before = queue.run((turn) async {
      await turn(Future<void>.value());
      isOpen = false;
    });
    final after = queue.run(
      (turn) async => done.add('sought in the next film'),
      counts: () => isOpen,
    );
    expect(await before, isTrue);
    expect(await after, isFalse);
    expect(done, isEmpty);
  });

  test('a turn whose film goes while it waits does nothing more', () async {
    var isOpen = true;
    final answer = Completer<int>();
    final call = queue.run((turn) async {
      await turn(answer.future);
      done.add('went on');
    }, counts: () => isOpen);
    await pumpEventQueue();
    isOpen = false;
    answer.complete(1);
    expect(await call, isFalse);
    expect(done, isEmpty);
  });

  test(
    'what it waits for may fail later, when nobody waits any more',
    () async {
      final answer = Completer<void>();
      final call = queue.run((turn) => turn(answer.future));
      await pumpEventQueue();
      queue.cut();
      expect(await call, isFalse);
      answer.completeError(StateError('too late'));
      await pumpEventQueue();
      expect(errors, isEmpty);
    },
  );

  test('an error stays inside, and the next call has its turn', () async {
    final a = queue.run((turn) async => throw StateError('a mistake'));
    final b = queue.run((turn) async => done.add('next'));
    expect(await a, isFalse);
    expect(await b, isTrue);
    expect(errors, [isStateError]);
    expect(done, ['next']);
  });

  test('a turn can catch the error of what it waits for', () async {
    final call = queue.run((turn) async {
      try {
        await turn(Future<void>.error(const FormatException()));
      } on FormatException {
        done.add('caught');
      }
    });
    expect(await call, isTrue);
    expect(done, ['caught']);
    expect(errors, isEmpty);
  });

  test('a cut turn that catches everything still does nothing more', () async {
    final call = queue.run((turn) async {
      try {
        await turn(Completer<void>().future);
      } on Exception {
        done.add('caught');
      }
      done.add('went on');
    });
    await pumpEventQueue();
    queue.cut();
    expect(await call, isFalse);
    expect(done, isEmpty);
    expect(errors, isEmpty);
  });

  test('a cut turn that waits again is told at once', () async {
    late Turn kept;
    final call = queue.run((turn) async {
      kept = turn;
      await turn(Completer<void>().future);
    });
    await pumpEventQueue();
    queue.cut();
    expect(await call, isFalse);
    expect(kept.counts, isFalse);
    await expectLater(kept(Future.value(1)), throwsA(isA<TurnEnded>()));
  });
}
