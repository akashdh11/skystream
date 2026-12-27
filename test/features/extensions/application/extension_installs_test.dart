// The app's one queue of installs (plan 6C-7): two at a time, a person's own
// press first, one install for two presses, and an end that is no failure when
// nobody wants it any more.

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/features/extensions/application/extension_installs.dart';

import '../domain/support/hub_shelf.dart' show addressOf, idOf;

/// A queue over installs that end when the test says so.
final class _Bench {
  _Bench(this.time);

  final FakeAsync time;
  final queue = ExtensionInstalls();

  /// Those whose turn came, in order, and how each ends.
  final begun = <String>[];
  final _gates = <String, Completer<void>>{};

  /// How each ask ended: `done`, `cancelled` or the error.
  final ends = <String, Object>{};
  int _asks = 0;

  /// Asks for [name] from the repository [from]; the ask's name in [ends].
  String ask(
    String name, {
    String from = 'one',
    bool isOwn = true,
    bool Function()? isWanted,
    void Function()? onTurn,
  }) {
    final ask = '$name-${++_asks}';
    unawaited(
      queue
          .run(
            idOf(name),
            (scope, turn) async {
              await turn;
              if (scope.isCancelled) throw ExtensionCancelled(idOf(name));
              begun.add(name);
              final gate = _gates[name] = Completer();
              final cancel = scope.whenCancelled.then(
                (_) => throw ExtensionCancelled(idOf(name)),
              );
              await Future.any([gate.future, cancel]);
            },
            from: addressOf(from),
            isOwn: isOwn,
            isWanted: isWanted,
            onTurn: onTurn,
          )
          .then<void>(
            (_) => ends[ask] = 'done',
            onError: (Object error) =>
                ends[ask] = error is ExtensionCancelled ? 'cancelled' : error,
          ),
    );
    time.flushMicrotasks();
    return ask;
  }

  void end(String name, [Object? error]) {
    final gate = _gates.remove(name)!;
    error == null ? gate.complete() : gate.completeError(error);
    time.flushMicrotasks();
  }
}

void _bench(String what, void Function(_Bench bench) body) =>
    test(what, () => fakeAsync((time) => body(_Bench(time))));

void main() {
  _bench(
    'two run at a time, and the next begins as one ends, however it does',
    (bench) {
      for (final name in ['a', 'b', 'c', 'd']) {
        bench.ask(name);
      }
      expect(bench.begun, ['a', 'b']);
      bench.end('b');
      expect(bench.begun, ['a', 'b', 'c']);
      bench.end('a', StateError('it failed'));
      expect(bench.begun, ['a', 'b', 'c', 'd']);
      expect(bench.ends, {'a-1': isStateError, 'b-2': 'done'});
    },
  );

  _bench("a person's own press goes before what \"Install all\" has waiting, "
      'and after what they pressed before', (bench) {
    for (final name in ['a', 'b', 'c', 'd']) {
      bench.ask(name, isOwn: false);
    }
    bench
      ..ask('mine')
      ..ask('mine-too');
    expect(bench.begun, ['a', 'b'], reason: 'nothing that runs is stopped');
    for (final name in ['a', 'b', 'mine', 'mine-too', 'c', 'd']) {
      bench.end(name);
    }
    expect(bench.begun, ['a', 'b', 'mine', 'mine-too', 'c', 'd']);
  });

  _bench('two presses are one install, and both hear its end', (bench) {
    final first = bench.ask('a');
    final second = bench.ask('a');
    bench.end('a', StateError('it failed'));
    expect(bench.begun, ['a']);
    expect(bench.ends[first], isStateError);
    expect(bench.ends[second], isStateError);
    // It ended: the next press is another try.
    bench.ask('a');
    expect(bench.begun, ['a', 'a']);
  });

  _bench('a press on one that "Install all" has waiting moves it up, and it '
      'stays wanted when that is stopped', (bench) {
    var isStopped = false;
    bool isWanted() => !isStopped;
    for (final name in ['a', 'b', 'c', 'd']) {
      bench.ask(name, isOwn: false, isWanted: isWanted);
    }
    final pressed = bench.ask('d');
    isStopped = true;
    bench.end('a');
    expect(bench.begun, ['a', 'b', 'd']);
    bench
      ..end('b')
      ..end('d');
    expect(bench.begun, ['a', 'b', 'd'], reason: 'c is not wanted any more');
    expect(bench.ends['c-3'], 'cancelled');
    expect(bench.ends['a-1'], 'done', reason: 'the two that ran finished');
    expect(bench.ends[pressed], 'done');
    expect(bench.ends['d-4'], 'done');
  });

  _bench('one that is wanted again after a stop is installed', (bench) {
    for (final name in ['a', 'b']) {
      bench.ask(name, isOwn: false);
    }
    var isStopped = false;
    bench.ask('c', isOwn: false, isWanted: () => !isStopped);
    isStopped = true;
    final again = bench.ask('c', isOwn: false, isWanted: () => true);
    bench.end('a');
    expect(bench.begun, ['a', 'b', 'c']);
    bench.end('c');
    expect(bench.ends[again], 'done');
  });

  _bench('one that nobody who asked for it wants any more is given up, and all '
      'of them hear it', (bench) {
    for (final name in ['a', 'b']) {
      bench.ask(name, isOwn: false);
    }
    final wanted = {'first', 'second'};
    final asks = [
      for (final who in ['first', 'second'])
        bench.ask('c', isOwn: false, isWanted: () => wanted.contains(who)),
    ];
    wanted.clear();
    bench.end('a');
    expect(bench.begun, ['a', 'b']);
    expect(
      [for (final ask in asks) bench.ends[ask]],
      ['cancelled', 'cancelled'],
    );
  });

  _bench(
    'what comes from a repository that went is given up, and its turns are '
    'free at once',
    (bench) {
      for (final name in ['a', 'b', 'c']) {
        bench.ask(name);
      }
      bench
        ..ask('d', from: 'two')
        ..ask('e', from: 'two');
      bench.queue.giveUp(ExtensionSystem.cloudstream, from: addressOf('one'));
      expect(bench.begun, ['a', 'b'], reason: "another system's");

      bench.queue.giveUp(ExtensionSystem.skystream, from: addressOf('one'));
      bench.time.flushMicrotasks();
      expect(bench.begun, ['a', 'b', 'd', 'e']);
      expect(bench.ends, {
        'a-1': 'cancelled',
        'b-2': 'cancelled',
        'c-3': 'cancelled',
      });
    },
  );

  test('one that is given up holds no turn and is joined by nobody, though it '
      'goes on, and what it fails with is no failure', () async {
    final queue = ExtensionInstalls();
    final from = addressOf('one');
    final gates = [for (var i = 0; i < 3; i++) Completer<void>()];
    var begun = 0;
    Future<void> press(String name) => queue.run(idOf(name), (_, turn) async {
      await turn;
      await gates[begun++].future;
    }, from: from);

    final first = expectLater(
      press('a'),
      throwsA(isA<ExtensionCancelled>()),
      reason: 'though its download fails',
    );
    unawaited(press('b'));
    await pumpEventQueue();
    queue.giveUp(ExtensionSystem.skystream, from: from);

    // Its repository was added again.
    final again = press('a');
    await pumpEventQueue();
    expect(begun, 3);
    gates[0].completeError(StateError('the host has gone'));
    await first;
    gates[2].complete();
    await again;
  });

  test('one that is over is let go of', () async {
    final queue = ExtensionInstalls();
    CallScope? scope;
    await queue.run(idOf('a'), (its, _) async {
      scope = its;
    }, from: addressOf('one'));
    queue.close();
    expect(scope!.isCancelled, isFalse);
  });

  _bench('the same extension from another repository is another install', (
    bench,
  ) {
    bench
      ..ask('a')
      ..ask('a', from: 'two');
    expect(bench.begun, ['a', 'a']);
  });

  _bench('a turn is told as it comes, and never of one that is given up', (
    bench,
  ) {
    final turns = <String>[];
    var isStopped = false;
    for (final name in ['a', 'b', 'c', 'd']) {
      bench.ask(
        name,
        isOwn: false,
        isWanted: () => name != 'c' || !isStopped,
        onTurn: () => turns.add(name),
      );
    }
    expect(turns, ['a', 'b']);
    isStopped = true;
    bench.end('a');
    expect(turns, ['a', 'b', 'd']);
  });

  _bench('closing ends all of them, those that wait too, and nothing begins '
      'after it', (bench) {
    for (final name in ['a', 'b', 'c']) {
      bench.ask(name);
    }
    bench.queue.close();
    bench.time.flushMicrotasks();
    bench.ask('late');
    expect(bench.begun, ['a', 'b']);
    expect(bench.ends.values, everyElement('cancelled'));
    expect(bench.ends, hasLength(4));
  });

  test('one that nobody waits for fails without a word', () async {
    final queue = ExtensionInstalls();
    unawaited(
      queue.run(
        idOf('a'),
        (_, _) async => throw StateError('it failed'),
        from: addressOf('one'),
      ),
    );
    await pumpEventQueue();
    // Nor does an install that ends before its turn hold a place.
    final done = queue.run(
      idOf('b'),
      (_, turn) => turn,
      from: addressOf('one'),
    );
    await done.timeout(const Duration(seconds: 30));
  });
}
