// Plan 5C, R1: how the app finds the engine without a screen, and has Kotlin
// start one.
import 'dart:async';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart' show caseSettings;
import 'package:skystream/common/downloads/headless/android_door.dart';
import 'package:skystream/common/downloads/headless/engine_channel.dart';
import 'package:skystream/common/downloads/headless/engine_name.dart';

import '../support/played_kotlin.dart';

void main() {
  var number = 0;
  late IsolateName name;
  late PlayedMessenger app;

  /// What Kotlin does when it is asked to open, and how often it was.
  late Future<void> Function() onOpen;
  late int asked;

  setUp(() {
    name = IsolateName('door ${number++}');
    asked = 0;
    onOpen = () => fail('Nobody has to ask Kotlin.');
    app = PlayedMessenger((call) async {
      expect((call.method, call.arguments), ('open', null));
      asked++;
      await onOpen();
      return null;
    });
  });

  AndroidDoor door({Duration opensWithin = const Duration(seconds: 40)}) =>
      AndroidDoor(
        channel: AppChannel(messenger: app),
        name: name,
        answersWithin: const Duration(milliseconds: 200),
        opensWithin: opensWithin,
      );

  /// An engine that lives, as far as a door can tell, and has the name.
  SendPort engine() {
    final ears = ReceivePort();
    addTearDown(ears.close);
    ears.listen((message) {
      if (message case ['there', final SendPort answer]) answer.send(null);
    });
    name.take();
    expect(name.give(ears.sendPort), isTrue);
    return ears.sendPort;
  }

  test('the one that has the name is found, and Kotlin is not asked', () async {
    final there = engine();
    expect(name.give(there), isFalse, reason: 'It has the name.');
    expect(await door().open(), there);
    expect(asked, 0);
  });

  test('without one Kotlin starts one, also where the name of a dead one is '
      'left', () async {
    final dead = ReceivePort();
    for (final isLeft in [false, true]) {
      name.take();
      if (isLeft) name.give(dead.sendPort);
      dead.close();
      late SendPort started;
      onOpen = () async => started = engine();
      expect(await door().open(), started);
    }
    expect(asked, 2);
  });

  test(
    'two who ask at once are one question, and a later one is another',
    () async {
      final ready = Completer<void>();
      onOpen = () => ready.future;
      final it = door();
      final both = [it.open(), it.open()];
      await pumpEventQueue();
      final there = engine();
      ready.complete();
      expect(await both.wait, [there, there]);
      expect(asked, 1);
      name.take();
      onOpen = () async => engine();
      await it.open();
      expect(asked, 2);
    },
  );

  test('when Kotlin throws, starts none, or says nothing, whoever asked hears '
      'it, and may ask again', () async {
    final it = door(opensWithin: const Duration(milliseconds: 50));
    onOpen = () => throw PlatformException(code: 'late');
    for (final asker in [it.open(), it.open()]) {
      await expectLater(asker, throwsA(isA<PlatformException>()));
    }
    onOpen = () => throw MissingPluginException();
    await expectLater(it.open(), throwsA(isA<MissingPluginException>()));
    onOpen = () async {};
    await expectLater(it.open(), throwsStateError);
    onOpen = () => Completer<void>().future;
    await expectLater(it.open(), throwsA(isA<TimeoutException>()));
    onOpen = () async => engine();
    expect(await it.open(), name.lookUp());
  });

  test('an order has not failed while Kotlin throws: it can be given '
      'again', () async {
    onOpen = () => throw PlatformException(code: 'late');
    final remote = RemoteExecutor(
      door(),
      settings: caseSettings(),
      within: const Duration(milliseconds: 100),
      pause: const Duration(milliseconds: 20),
    );
    addTearDown(remote.close);
    await expectLater(remote.pause('v3-1'), throwsA(isA<ExecutorAway>()));
    expect(asked, greaterThan(1));
  });

  test('it hears of each engine that comes and goes', () async {
    final heard = <SendPort?>[];
    final listener = door().engines.listen(heard.add);
    final there = engine();
    await app.call('engine', {'isThere': true});
    await app.call('engine', {'isThere': false});
    await pumpEventQueue();
    expect(heard, [there, null]);
    await listener.cancel();
    expect(app.isHeard, isFalse);
  });

  test('a pause that no engine hears comes to the newest root, and is answered '
      'when that has paused all', () async {
    final channel = AppChannel(messenger: app);
    final heard = <String>[];
    final endFirst = channel.onPauseAll(() async => heard.add('first'));
    await app.call('pauseAll');
    final gate = Completer<void>();
    final endNext = channel.onPauseAll(() async {
      heard.add('next');
      await gate.future;
    });
    var isAnswered = false;
    final asked = app.call('pauseAll').then((_) => isAnswered = true);
    // The one before lets go later, and takes nothing from this one.
    endFirst();
    await pumpEventQueue();
    expect(heard, ['first', 'next']);
    expect(isAnswered, isFalse);
    gate.complete();
    await asked;
    endNext();
    expect(app.isHeard, isFalse, reason: 'The next engine is told then.');
    final engines = channel.engines.listen((_) {});
    await expectLater(
      app.call('pauseAll'),
      throwsA(isA<MissingPluginException>()),
    );
    await engines.cancel();
  });

  test('two roots of the app hear both, and the one that goes takes nothing '
      'from the other', () async {
    final channel = AppChannel(messenger: app);
    final [old, next] = [<bool>[], <bool>[]];
    final first = channel.engines.listen(old.add);
    channel.engines.listen(next.add);
    await first.cancel();
    await app.call('engine', {'isThere': true});
    await pumpEventQueue();
    expect(old, isEmpty);
    expect(next, [true]);
  });
}
