// RequestGate, the metadata clients' one-at-a-time queue (Ruling 3A-10, M9):
// one turn at a time in arrival order, a minimum gap between sends, a hold
// after a 429, a limit on the wait, a cached answer that spends no gap, and a
// cancel that leaves the queue. Every case runs under fakeAsync, which drives
// `clock.now()` and `Future.delayed` alike.
import 'package:clock/clock.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart'
    show MetadataCancelled, RequestGate, RequestGateHeld;

const _gap = Duration(milliseconds: 700);

Duration _ms(int milliseconds) => Duration(milliseconds: milliseconds);

/// What the requests of one case did, each line stamped with the milliseconds
/// since the case began.
final class _Record {
  /// Its stamps come from the clock of the zone it is made in, so a case that
  /// runs the gate under a clock of its own still stamps fake time.
  _Record() : _clock = clock, _start = clock.now();

  final Clock _clock;
  final DateTime _start;

  /// The sends, in the order they started: `'a at 0'`.
  final List<String> sends = [];

  /// How each request ended: `'a answered a at 300'`,
  /// `'b threw MetadataCancelled at 500'`.
  final List<String> ends = [];

  int get _now => _clock.now().difference(_start).inMilliseconds;

  /// The send of the request named [name]: it notes when it starts, takes
  /// [takes], and then answers [name], or throws a [StateError] when [fails].
  Future<String> Function() send(
    String name, {
    Duration takes = Duration.zero,
    bool fails = false,
  }) => () async {
    sends.add('$name at $_now');
    await Future<void>.delayed(takes);
    if (fails) throw StateError('$name failed');
    return name;
  };

  /// Notes how [request], the request named [name], ends.
  void watch(String name, Future<String> request) {
    request.then<void>(
      (answer) => ends.add('$name answered $answer at $_now'),
      onError: (Object error) =>
          ends.add('$name threw ${_describe(error)} at $_now'),
    );
  }
}

String _describe(Object error) => switch (error) {
  RequestGateHeld(:final remaining) =>
    'RequestGateHeld(${remaining.inMilliseconds} ms)',
  MetadataCancelled() => 'MetadataCancelled',
  StateError() => 'StateError',
  _ => 'something else: $error',
};

/// A cancel token the gate can learn of only by racing its `whenCancel`:
/// [isCancelled] always reads false, as for a gate that has stopped reading
/// it. Read past a bound, it throws, so that a wait which spins on the cancel
/// fails its case rather than hanging it.
final class _UnreadToken extends CancelToken {
  int _reads = 0;

  @override
  bool get isCancelled {
    if (++_reads > 1000) throw StateError('a wait spun on its cancel');
    return false;
  }
}

/// Runs [body] with the gate's clock [step] ahead of fake time, so that a case
/// can set the clock back or forward while fake time runs on.
void _withSteppedClock(Duration Function() step, void Function() body) {
  final fake = clock;
  withClock(Clock(() => fake.now().add(step())), body);
}

void main() {
  test('one turn at a time, in arrival order', () {
    fakeAsync((async) {
      final record = _Record();
      final gate = RequestGate(minGap: Duration.zero);
      record.watch('a', gate.run(record.send('a', takes: _ms(300))));
      record.watch('b', gate.run(record.send('b', takes: _ms(100))));
      record.watch('c', gate.run(record.send('c', takes: _ms(200))));
      async.elapse(_ms(1000));
      expect(record.sends, ['a at 0', 'b at 300', 'c at 400']);
      expect(
        record.ends,
        unorderedEquals([
          'a answered a at 300',
          'b answered b at 400',
          'c answered c at 600',
        ]),
      );
    });
  });

  test(
    'a send starts minGap after the last one ended, not after it started',
    () {
      fakeAsync((async) {
        final record = _Record();
        final gate = RequestGate(minGap: _gap);
        record.watch('a', gate.run(record.send('a', takes: _ms(2000))));
        record.watch('b', gate.run(record.send('b')));
        async.elapse(_ms(5000));
        // Long after the last send ended, a send goes at once.
        record.watch('c', gate.run(record.send('c')));
        async.elapse(_ms(1000));
        expect(record.sends, ['a at 0', 'b at 2700', 'c at 5000']);
      });
    },
  );

  test('a failed send still spaces the next', () {
    fakeAsync((async) {
      final record = _Record();
      final gate = RequestGate(minGap: _gap);
      record.watch(
        'a',
        gate.run(record.send('a', takes: _ms(1000), fails: true)),
      );
      record.watch('b', gate.run(record.send('b')));
      async.elapse(_ms(3000));
      expect(record.sends, ['a at 0', 'b at 1700']);
      expect(
        record.ends,
        unorderedEquals(['a threw StateError at 1000', 'b answered b at 1700']),
      );
    });
  });

  test('a turn whose cached reader answers returns it at once, sends nothing, '
      "and leaves the gap's clock alone", () {
    fakeAsync((async) {
      final record = _Record();
      final gate = RequestGate(minGap: _gap);
      String? memo;
      final sendA = record.send('a', takes: _ms(1000));
      Future<String> sendAndKeep() async => memo = await sendA();
      // 'b', a twin of 'a' queued behind it, finds a's answer when its turn
      // comes, before any wait.
      record.watch('a', gate.run(sendAndKeep, cached: () => memo));
      record.watch('b', gate.run(record.send('b'), cached: () => memo));
      record.watch('c', gate.run(record.send('c')));
      async.elapse(_ms(2000));
      // At 2000, after c's send ended at 1700: a cached turn, then a send,
      // which goes the gap after c's send, not after the cached turn.
      record.watch('d', gate.run(record.send('d'), cached: () => memo));
      record.watch('e', gate.run(record.send('e')));
      async.elapse(_ms(1000));
      expect(record.sends, ['a at 0', 'c at 1700', 'e at 2400']);
      expect(
        record.ends,
        unorderedEquals([
          'a answered a at 1000',
          'b answered a at 1000',
          'c answered c at 1700',
          'd answered a at 2000',
          'e answered e at 2400',
        ]),
      );
    });
  });

  test('holdFor holds every send until its end; the later of two holds wins', () {
    fakeAsync((async) {
      final record = _Record();
      final gate = RequestGate(minGap: _gap);
      gate.holdFor(const Duration(seconds: 5));
      record.watch('a', gate.run(record.send('a')));
      async.elapse(_ms(6000));
      // At 6000, a shorter hold after a longer one leaves the longer one's end.
      gate.holdFor(const Duration(seconds: 3));
      gate.holdFor(const Duration(seconds: 1));
      record.watch('b', gate.run(record.send('b')));
      async.elapse(_ms(4000));
      // At 10000, a longer hold after a shorter one moves the end.
      gate.holdFor(const Duration(seconds: 1));
      gate.holdFor(const Duration(seconds: 2));
      record.watch('c', gate.run(record.send('c')));
      async.elapse(_ms(3000));
      // At 13000, d is sent, and ends at 14000; e's turn comes then, and its
      // gap ends at 14700. A hold that comes at 14200 holds e too.
      record.watch('d', gate.run(record.send('d', takes: _ms(1000))));
      record.watch('e', gate.run(record.send('e')));
      async.elapse(_ms(1200));
      gate.holdFor(const Duration(seconds: 2));
      async.elapse(_ms(3000));
      expect(record.sends, [
        'a at 5000',
        'b at 9000',
        'c at 12000',
        'd at 13000',
        'e at 16200',
      ]);
    });
  });

  test(
    'a turn more than maxWait away throws RequestGateHeld with the time left, '
    'sending nothing, and so does each one behind it while the hold lasts',
    () {
      fakeAsync((async) {
        final record = _Record();
        final gate = RequestGate(minGap: _gap);
        // a's answer is a 429 that asks for 30 s, and its send holds the gate
        // for it, as a client does: the hold ends at 31000.
        final sendA = record.send('a', takes: _ms(1000));
        Future<String> sendAndHold() async {
          await sendA();
          gate.holdFor(const Duration(seconds: 30));
          throw StateError('429');
        }

        record.watch('a', gate.run(sendAndHold));
        record.watch('b', gate.run(record.send('b')));
        record.watch('c', gate.run(record.send('c')));
        async.elapse(_ms(15000));
        record.watch('d', gate.run(record.send('d')));
        async.elapse(_ms(6000));
        // At 21000, 10 s are left: maxWait itself, which e waits out.
        record.watch('e', gate.run(record.send('e', takes: _ms(1000))));
        async.elapse(_ms(10500));
        // f's turn comes at 32000, when e's send ends, and its gap would end at
        // 32700. A hold of 20 s that comes at 32200 fails it then.
        record.watch('f', gate.run(record.send('f')));
        async.elapse(_ms(700));
        gate.holdFor(const Duration(seconds: 20));
        async.elapse(_ms(1000));
        expect(record.sends, ['a at 0', 'e at 31000']);
        expect(
          record.ends,
          unorderedEquals([
            'a threw StateError at 1000',
            'b threw RequestGateHeld(30000 ms) at 1000',
            'c threw RequestGateHeld(30000 ms) at 1000',
            'd threw RequestGateHeld(16000 ms) at 15000',
            'e answered e at 32000',
            'f threw RequestGateHeld(20000 ms) at 32200',
          ]),
        );
      });

      // maxWait is the gate's own.
      fakeAsync((async) {
        final record = _Record();
        final gate = RequestGate(
          minGap: _gap,
          maxWait: const Duration(seconds: 2),
        );
        gate.holdFor(const Duration(seconds: 3));
        record.watch('a', gate.run(record.send('a')));
        async.elapse(_ms(1000));
        record.watch('b', gate.run(record.send('b')));
        async.elapse(_ms(3000));
        expect(record.sends, ['b at 3000']);
        expect(
          record.ends,
          unorderedEquals([
            'a threw RequestGateHeld(3000 ms) at 0',
            'b answered b at 3000',
          ]),
        );
      });
    },
  );

  test(
    'a cancel while waiting throws MetadataCancelled, sends nothing, and the '
    'queue moves on',
    () {
      fakeAsync((async) {
        final record = _Record();
        final gate = RequestGate(minGap: _gap);
        final inLine = CancelToken();
        final inGap = CancelToken();
        record.watch('a', gate.run(record.send('a', takes: _ms(1000))));
        record.watch('b', gate.run(record.send('b'), cancelToken: inLine));
        record.watch('c', gate.run(record.send('c'), cancelToken: inGap));
        record.watch('d', gate.run(record.send('d')));
        async.elapse(_ms(500));
        // b waits in line behind a.
        inLine.cancel();
        async.elapse(_ms(700));
        // At 1200, c's turn has come, and it waits for its gap until 1700.
        inGap.cancel();
        async.elapse(_ms(2000));
        // A token cancelled before its request comes sends nothing either.
        final cancelledBefore = CancelToken()..cancel();
        record.watch(
          'e',
          gate.run(record.send('e'), cancelToken: cancelledBefore),
        );
        record.watch('f', gate.run(record.send('f')));
        async.elapse(_ms(1000));
        expect(record.sends, ['a at 0', 'd at 1700', 'f at 3200']);
        expect(
          record.ends,
          unorderedEquals([
            'a answered a at 1000',
            'b threw MetadataCancelled at 500',
            'c threw MetadataCancelled at 1200',
            'd answered d at 1700',
            'e threw MetadataCancelled at 3200',
            'f answered f at 3200',
          ]),
        );
      });
    },
  );

  // A wait ends by the cancel itself, raced as a future that throws, so a gate
  // that did not read the token would still end the wait, not spin (M1).
  test(
    'a cancelled waiter leaves the queue at its cancel, though the gate never '
    'reads its token, and the gate moves on',
    () {
      fakeAsync((async) {
        final record = _Record();
        final gate = RequestGate(minGap: _gap);
        final inLine = _UnreadToken();
        final inGap = _UnreadToken();
        record.watch('a', gate.run(record.send('a', takes: _ms(1000))));
        record.watch('b', gate.run(record.send('b'), cancelToken: inLine));
        record.watch('c', gate.run(record.send('c'), cancelToken: inGap));
        record.watch('d', gate.run(record.send('d')));
        async.elapse(_ms(500));
        // b waits in line behind a.
        inLine.cancel();
        async.elapse(_ms(700));
        // At 1200, c's turn has come, and it waits for its gap until 1700.
        inGap.cancel();
        async.elapse(_ms(2000));
        expect(record.sends, ['a at 0', 'd at 1700']);
        expect(
          record.ends,
          unorderedEquals([
            'a answered a at 1000',
            'b threw MetadataCancelled at 500',
            'c threw MetadataCancelled at 1200',
            'd answered d at 1700',
          ]),
        );
      });
    },
  );

  // The clock the gate reads is the wall clock, which can be set back or
  // forward while time runs on (Ruling 3A-37, I1). Fake time stamps the lines.
  test(
    'a clock set back, during a send, a wait or an idle spell, costs the next '
    'request at most the gap, and fails none as held',
    () {
      fakeAsync((async) {
        final record = _Record();
        var step = Duration.zero;
        _withSteppedClock(() => step, () {
          final gate = RequestGate(minGap: _gap);
          record.watch('a', gate.run(record.send('a', takes: _ms(1000))));
          record.watch('b', gate.run(record.send('b')));
          // At 500, during a's send, the clock is set back 3 minutes: a's end
          // is read on the stepped clock, and b's gap runs from it.
          async.elapse(_ms(500));
          step = const Duration(minutes: -3);
          // At 1300, while b waits for its gap until 1700, the clock is set
          // back 3 minutes more. b's wait runs its whole length, so the gate
          // sees the whole step, and b sends on time.
          async.elapse(_ms(800));
          step = const Duration(minutes: -6);
          async.elapse(_ms(1000));
          // At 2300, c finds b's gap 100 ms from its end.
          record.watch('c', gate.run(record.send('c')));
          async.elapse(_ms(600));
          // At 2900, on an idle gate, the clock is set back 3 minutes more. d,
          // at 3500, can measure the step only from the gate's last reading,
          // at c's end: it waits the gap from its arrival, and no more.
          step = const Duration(minutes: -9);
          async.elapse(_ms(600));
          record.watch('d', gate.run(record.send('d')));
          async.elapse(_ms(2000));
          expect(record.sends, [
            'a at 0',
            'b at 1700',
            'c at 2400',
            'd at 4200',
          ]);
          expect(
            record.ends,
            unorderedEquals([
              'a answered a at 1000',
              'b answered b at 1700',
              'c answered c at 2400',
              'd answered d at 4200',
            ]),
          );
        });
      });
    },
  );

  test(
    'a clock set back during a hold leaves the hold its own length: the held '
    'request sends about 5 s after the hold began',
    () {
      fakeAsync((async) {
        final record = _Record();
        var step = Duration.zero;
        _withSteppedClock(() => step, () {
          final gate = RequestGate(minGap: _gap);
          // a's answer is a 429 that asks for 5 s, and its send holds the
          // gate for it, from 1000 until 6000.
          final sendA = record.send('a', takes: _ms(1000));
          Future<String> sendAndHold() async {
            await sendA();
            gate.holdFor(const Duration(seconds: 5));
            throw StateError('429');
          }

          record.watch('a', gate.run(sendAndHold));
          record.watch('b', gate.run(record.send('b')));
          // At 2000, while b is held, the clock is set back 3 minutes. b's
          // wait runs its whole length, so b sends when the 5 s are up.
          async.elapse(_ms(2000));
          step = const Duration(minutes: -3);
          async.elapse(_ms(5000));
          // At 7000, on an idle gate, a hold of 5 s; at 8000, the clock is set
          // back 3 minutes more, and c comes. The gate last read the clock at
          // the hold's start, so the hold keeps the 5 s it had then: c sends
          // at 13000, a second late, and not 3 minutes late.
          gate.holdFor(const Duration(seconds: 5));
          async.elapse(_ms(1000));
          step = const Duration(minutes: -6);
          record.watch('c', gate.run(record.send('c')));
          async.elapse(_ms(10000));
          expect(record.sends, ['a at 0', 'b at 6000', 'c at 13000']);
          expect(
            record.ends,
            unorderedEquals([
              'a threw StateError at 1000',
              'b answered b at 6000',
              'c answered c at 13000',
            ]),
          );
        });
      });
    },
  );

  test(
    'a clock set forward sends the next request at once, and ends a hold early',
    () {
      fakeAsync((async) {
        final record = _Record();
        var step = Duration.zero;
        _withSteppedClock(() => step, () {
          final gate = RequestGate(minGap: _gap);
          record.watch('a', gate.run(record.send('a')));
          async.elapse(_ms(100));
          // At 100, the clock is set forward 3 minutes: a's gap looks over.
          step = const Duration(minutes: 3);
          record.watch('b', gate.run(record.send('b')));
          async.elapse(_ms(100));
          // At 200, a hold of 5 s, and the clock 3 minutes more forward: the
          // hold looks over.
          gate.holdFor(const Duration(seconds: 5));
          step = const Duration(minutes: 6);
          record.watch('c', gate.run(record.send('c')));
          async.elapse(_ms(1000));
          expect(record.sends, ['a at 0', 'b at 100', 'c at 200']);
        });
      });
    },
  );

  // A finished wait leaves nothing behind (Ruling 3A-39). A wake shared by
  // every wait would keep a listener for each until a hold moved, which with
  // no 429 is never: memory that grows for the life of the app.
  test('a long run of full-length waits with no 429 leaves the gate holding no '
      "listener but the waiting turn's own", () {
    fakeAsync((async) {
      final gate = RequestGate(minGap: _gap);
      var sent = 0;
      for (var i = 0; i < 1000; i++) {
        gate.run(() async => sent++);
      }
      // Each send after the first waits the whole gap. The gate is read
      // every half gap, in the waits and between them.
      var most = 0;
      for (var i = 0; i < 2000; i++) {
        async.elapse(_ms(350));
        if (gate.debugWakeListeners > most) most = gate.debugWakeListeners;
      }
      expect(sent, 1000);
      expect(most, 1, reason: 'one waiting turn, with its own wake');
      expect(gate.debugWakeListeners, 0, reason: 'and none once it is done');
    });
  });

  test('a holdFor that moves nothing, during a wait across a clock set back, '
      "never lets the request send before the hold's end", () {
    fakeAsync((async) {
      final record = _Record();
      var step = Duration.zero;
      _withSteppedClock(() => step, () {
        final gate = RequestGate(minGap: _gap);
        // A hold of 5 s at 0, which b waits out.
        gate.holdFor(const Duration(seconds: 5));
        record.watch('b', gate.run(record.send('b')));
        // At 1000, the clock is set back 3 minutes. At 3000, a hold of 3 s,
        // to 6000. The gate measures the step from its reading at 0, so it
        // takes the first hold to end later than the new one, and moves
        // nothing: b's wait runs on. Its end must not take the step out a
        // second time, which would send b at 5000, inside the new hold.
        async.elapse(_ms(1000));
        step = const Duration(minutes: -3);
        async.elapse(_ms(2000));
        gate.holdFor(const Duration(seconds: 3));
        async.elapse(_ms(10000));
        // b sends after the hold's end, late by what the gate could not
        // see, and never early.
        expect(record.sends, ['b at 8000']);
      });
    });
  });
}
