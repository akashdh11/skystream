import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/src/latest_ask.dart';

void main() {
  test('it gives the answer, whatever it is', () async {
    final asks = LatestAsk<int>();
    expect(await asks.ask(Future.value(1)), 1);
    expect(await asks.ask(Future.value()), isNull);
    await expectLater(asks.ask(Future.error('broken')), throwsA('broken'));
  });

  test('a newer one, or end, answers for the one that still waits', () async {
    final asks = LatestAsk<int>();
    final never = Completer<int?>().future;
    final first = asks.ask(never);
    final second = asks.ask(never);
    expect(await first, isNull);
    asks.end();
    expect(await second, isNull);
    asks.end();
  });

  test('an answer that comes too late is dropped, an error too', () async {
    final asks = LatestAsk<int>();
    final answer = Completer<int?>();
    final error = Completer<int?>();
    final waiting = [asks.ask(answer.future), asks.ask(error.future)];
    asks.end();
    expect(await Future.wait(waiting), [null, null]);
    answer.complete(1);
    error.completeError('broken');
    await pumpEventQueue();
  });
}
