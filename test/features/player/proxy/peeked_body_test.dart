// A body that is looked at before it goes on: nothing of it gets lost, and its
// source hears at once of a reader who pauses or leaves.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/proxy/peeked_body.dart';

const _soon = Duration(seconds: 10);

void main() {
  late StreamController<List<int>> source;
  late PeekedBody body;

  setUp(() {
    source = StreamController(sync: true);
    body = PeekedBody(source.stream);
  });

  tearDown(() => source.close().ignore());

  /// Everything that [stream] brings, in one list.
  Future<List<int>> all(Stream<List<int>> stream) =>
      stream.expand((piece) => piece).toList();

  test('it is read piece by piece, and then goes on whole', () async {
    source
      ..add([1])
      ..add([2, 3])
      ..add([4]);
    expect(await body.readOn(within: _soon), isTrue);
    expect(body.start, [1]);
    expect(await body.readOn(within: _soon), isTrue);
    expect(body.start, [1, 2, 3]);
    expect(body.length, 3);
    final rest = all(body.stream);
    source.add([5]);
    unawaited(source.close());
    expect(await rest, [1, 2, 3, 4, 5]);
  });

  test('one that was read to its end still goes on', () async {
    source.add([1]);
    unawaited(source.close());
    expect(await body.readOn(within: _soon), isTrue);
    expect(await body.readOn(within: _soon), isFalse);
    expect(await body.readOn(within: _soon), isFalse);
    expect(await all(body.stream), [1]);
  });

  test('one that nobody looked at goes on as it is', () async {
    source.add([1]);
    unawaited(source.close());
    expect(await all(body.stream), [1]);
  });

  test('an error comes out where it is met: at the look, or later', () async {
    source.add([1]);
    expect(await body.readOn(within: _soon), isTrue);
    source.addError(StateError('broken'));
    await expectLater(body.readOn(within: _soon), throwsStateError);

    source = StreamController(sync: true);
    body = PeekedBody(source.stream);
    source.add([1]);
    expect(await body.readOn(within: _soon), isTrue);
    final rest = expectLater(
      body.stream,
      emitsInOrder([
        [1],
        emitsError(isStateError),
      ]),
    );
    source.addError(StateError('broken'));
    await rest;
  });

  test('a silent one ends the look, not the body', () async {
    const moment = Duration(milliseconds: 10);
    await expectLater(
      body.readOn(within: moment),
      throwsA(isA<TimeoutException>()),
    );
    await body.cancel();
    expect(source.hasListener, isFalse);
  });

  test('its source waits while nobody reads on, and hears at once of a reader '
      'who pauses, goes on or leaves', () async {
    expect(source.isPaused, isTrue);
    source.add([1]);
    expect(await body.readOn(within: _soon), isTrue);
    expect(source.isPaused, isTrue);
    final reader = body.stream.listen(null);
    await pumpEventQueue();
    expect(source.isPaused, isFalse);
    reader.pause();
    expect(source.isPaused, isTrue);
    reader.resume();
    expect(source.isPaused, isFalse);
    unawaited(reader.cancel());
    expect(source.hasListener, isFalse);
  });
}
