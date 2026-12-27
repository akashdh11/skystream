import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/testing.dart';

/// An event in a few words, so that a test can list a whole sequence.
String words(MpvEvent event) => switch (event) {
  MpvPropertyChange(:final name, :final value) => '$name = $value',
  MpvLogMessage(:final prefix, :final level, :final text) =>
    '$prefix $level: $text',
  MpvClientMessage(:final args) => 'message ${args.join(' ')}',
  MpvStartFile(:final entryId) => 'start $entryId',
  MpvFileLoaded() => 'loaded',
  MpvSeek() => 'seek',
  MpvPlaybackRestart() => 'restart',
  MpvEndFile(:final entryId, :final reason, :final replacedBy?) =>
    'end $entryId: ${reason.name} to $replacedBy',
  MpvEndFile(:final entryId, :final reason, :final error) =>
    'end $entryId: ${reason.name}, ${mpvErrorName(error)}',
  MpvQueueOverflow() => 'overflow',
  MpvSettled() => 'settled',
  MpvShutdown() => 'shutdown',
};

/// A line of the log.
MpvLogMessage line(String text) =>
    MpvLogMessage(prefix: 'curl', level: 'warn', text: text);

Matcher refusedWith(int code) =>
    throwsA(isA<MpvException>().having((e) => e.code, 'code', code));

void main() {
  group('a slow mpv:', () => fakeTests(isQuick: false));
  group('a quick mpv:', () => fakeTests(isQuick: true));
}

void fakeTests({required bool isQuick}) {
  late FakeMpvClient fake;

  /// What arrived, in order: the events, and what a test puts between them.
  late List<String> seen;

  setUp(() {
    fake = FakeMpvClient();
    if (isQuick) fake.isQuick = true; // It is slow by itself.
    seen = [];
    fake.events.listen(
      (event) => seen.add(words(event)),
      onDone: () => seen.add('closed'),
    );
  });

  // So that a test that fails tells the next one nothing.
  tearDown(() => fake.destroy());

  group('requests', () {
    test('the factory hands the fake its start-up options', () async {
      final client = await fake.factory({'vo': 'gpu-next', 'osc': 'no'});
      expect(client, same(fake));
      expect(fake.initialOptions, {'vo': 'gpu-next', 'osc': 'no'});
      expect(client.refusedOptions, isEmpty);
      expect(client.clientName, 'main');
    });

    test('a start can be made to fail, and the next one to work', () async {
      const missing = MpvStartException('The player library is missing.');
      fake.startError = missing;
      await expectLater(fake.factory({}), throwsA(same(missing)));
      fake.startError = null;
      expect(await fake.factory({}), same(fake));
    });

    test('it records commands and property writes in order', () async {
      await fake.setProperty('pause', true);
      await fake.command(['seek', 12.5, 'absolute+exact']);
      await fake.commandNamed('osd-overlay', {'id': 1, 'data': ''});
      await fake.setProperty('speed', 1.5);
      expect(fake.commands, [
        ['seek', 12.5, 'absolute+exact'],
        [
          'osd-overlay',
          {'id': 1, 'data': ''},
        ],
      ]);
      expect(fake.commandNames, ['seek', 'osd-overlay']);
      expect(fake.sets, [('pause', true), ('speed', 1.5)]);
      expect(fake.requests, [
        'set pause',
        'command seek',
        'command osd-overlay',
        'set speed',
      ]);
    });

    test(
      'it answers reads from its property map and fails unknown ones like mpv',
      () async {
        fake.properties['time-pos'] = 42.0;
        expect(await fake.getProperty('time-pos'), 42.0);
        await fake.setProperty('volume', 80.0);
        expect(await fake.getProperty('volume'), 80.0);
        await expectLater(
          fake.getProperty('duration'),
          refusedWith(MpvError.propertyUnavailable),
        );
      },
    );

    test('a command can be made to fail or to answer', () async {
      fake.results['osd-overlay'] = (command) => {'args': command.last};
      expect(await fake.commandNamed('osd-overlay', {'id': 1}), {
        'args': {'id': 1},
      });
      expect(await fake.command(['stop']), isNull);

      fake.errors['sub-add'] = MpvError.command;
      await expectLater(
        fake.command(['sub-add', 'hex://00']),
        refusedWith(MpvError.command),
      );
    });

    test('a refused property write changes nothing', () async {
      fake.properties['aid'] = 1;
      fake.observeProperty('aid');
      fake.errors['aid'] = MpvError.propertyError;
      await expectLater(
        fake.setProperty('aid', 9),
        refusedWith(MpvError.propertyError),
      );
      await pumpEventQueue();
      expect(fake.sets, [('aid', 9)]);
      expect(fake.properties['aid'], 1);
      expect(seen, ['aid = 1', 'settled']);
    });

    test('a held command answers only when it is let go', () async {
      final letGo = fake.hold('seek');
      unawaited(fake.command(['seek', 5]).then((_) => seen.add('sought 5')));
      unawaited(fake.command(['stop']).then((_) => seen.add('stopped')));
      unawaited(fake.command(['seek', 9]).then((_) => seen.add('sought 9')));
      await pumpEventQueue();
      expect(fake.commandNames, ['seek', 'stop', 'seek']);
      expect(seen, ['stopped', 'settled']);

      seen.clear();
      letGo();
      await fake.command(['seek', 12]);
      seen.add('sought 12');
      expect(seen, ['sought 5', 'sought 9', 'sought 12']);
    });

    test('mpv carries a held request out only when it is let go', () async {
      fake.properties['duration'] = 10.0;
      final letGo = fake.hold('duration');
      final read = fake.getProperty('duration');
      fake.change('duration', 60.0);
      letGo();
      expect(await read, 60.0);
    });
  });

  group('order', () {
    test('three events in a row are followed by one settled', () async {
      fake
        ..emit(const MpvSeek())
        ..emit(const MpvPlaybackRestart())
        ..emit(line('HTTP error 403'));
      await pumpEventQueue();
      expect(seen, ['seek', 'restart', 'curl warn: HTTP error 403', 'settled']);
    });

    test('events come first, then what changed, then the log', () async {
      fake
        ..observeProperty('pause')
        ..observeProperty('seeking')
        ..emit(line('HTTP error 403'))
        ..change('seeking', false)
        ..change('pause', true)
        ..playbackRestart();
      unawaited(fake.command(['stop']).then((_) => seen.add('stopped')));
      fake.emit(const MpvSeek());
      await pumpEventQueue();
      expect(seen, [
        'restart',
        'stopped',
        'seek',
        // In the order the engine asked for them, not that of the changes.
        'pause = true',
        'seeking = false',
        'curl warn: HTTP error 403',
        'settled',
      ]);
    });

    test('an answer is followed by settled too', () async {
      await fake.command(['stop']);
      seen.add('stopped');
      await pumpEventQueue();
      expect(seen, ['stopped', 'settled']);
    });

    test('a change made in a batch is told in it if mpv is quick', () async {
      fake
        ..properties['pause'] = false
        ..observeProperty('pause');
      fake.events.listen((event) {
        if (event is! MpvSeek) return;
        unawaited(
          fake.setProperty('pause', true).then((_) => seen.add('paused')),
        );
      });
      fake.emit(const MpvSeek());
      await pumpEventQueue();
      expect(seen, [
        'seek',
        if (!isQuick) ...['pause = false', 'settled'],
        'paused',
        'pause = true',
        'settled',
      ]);
    });

    test('what comes meanwhile takes its place if mpv is quick', () async {
      fake
        ..observeProperty('pause')
        ..observeProperty('volume');
      await pumpEventQueue();
      seen.clear();
      fake.results['seek'] = (_) {
        fake
          ..emit(line('second'))
          ..change('pause', true)
          ..emit(const MpvSeek());
        return null;
      };
      fake.events.listen((event) {
        if (event is! MpvPlaybackRestart) return;
        unawaited(fake.command(['seek', 5]).then((_) => seen.add('sought')));
      });
      fake
        ..playbackRestart()
        ..change('volume', 50.0)
        ..emit(line('first'));
      await pumpEventQueue();
      expect(
        seen,
        isQuick
            ? [
                'restart',
                'sought',
                'seek',
                'pause = true',
                'volume = 50.0',
                'curl warn: first',
                'curl warn: second',
                'settled',
              ]
            : [
                'restart',
                'volume = 50.0',
                'curl warn: first',
                'settled',
                'sought',
                'seek',
                'pause = true',
                'curl warn: second',
                'settled',
              ],
      );
    });

    test('nothing that a listener makes is lost or told twice', () {
      const count = 30;
      fakeAsync((async) {
        fake.observeProperty('volume');
        var made = 0;
        fake.events.listen((_) {
          if (made == count) return;
          made++;
          fake
            ..emit(MpvClientMessage(['$made']))
            ..change('volume', made)
            ..emit(line('$made'));
        });
        async.elapse(Duration.zero);
      });
      List<String> told(String kind) =>
          seen.where((words) => words.startsWith(kind)).toList();
      expect(told('message'), [for (var i = 1; i <= count; i++) 'message $i']);
      expect(told('curl'), [for (var i = 1; i <= count; i++) 'curl warn: $i']);
      final volumes = told('volume'); // Of these only the newest each time.
      expect(volumes.toSet(), hasLength(volumes.length));
      expect(volumes.last, 'volume = $count');
      expect(seen.last, 'settled');
    });

    test('an event that a command causes comes after its answer', () async {
      fake.results['seek'] = (_) {
        fake.emit(const MpvSeek());
        return null;
      };
      unawaited(fake.command(['seek', 5]).then((_) => seen.add('sought')));
      await pumpEventQueue();
      expect(seen, ['sought', 'seek', 'settled']);
    });

    test('no event can be put in the wrong place', () async {
      expect(() => fake.emit(const MpvSettled()), throwsArgumentError);
      fake
        ..observeProperty('pause')
        ..emit(const MpvPropertyChange('pause', true))
        ..emit(const MpvPropertyChange('volume', 50.0)) // Not observed.
        ..emit(const MpvSeek());
      await pumpEventQueue();
      expect(seen, ['seek', 'pause = true', 'settled']);
      expect(fake.properties, {'pause': true, 'volume': 50.0});
    });

    test('what waits for an answer has run before the next event', () async {
      Future<void> open() async {
        final answer = await fake.command(['loadfile', 'a']);
        for (var i = 0; i < 20; i++) {
          await null; // A long way through the engine, all in the same turn.
        }
        seen.add('$answer');
      }

      unawaited(open());
      fake.startFile();
      await pumpEventQueue();
      expect(seen, ['{playlist_entry_id: 1}', 'start 1', 'settled']);
    });

    test('one pumpEventQueue is enough for a long batch', () async {
      final names = [for (var i = 0; i < 30; i++) 'user-data/$i'];
      names.forEach(fake.observeProperty);
      await pumpEventQueue();
      seen.clear();
      fake.properties.addAll({for (final name in names) name: 1});
      fake.fileLoaded();
      await pumpEventQueue();
      expect(seen, [
        'loaded',
        for (final name in names) '$name = 1',
        'settled',
      ]);
    });

    test('who asks at every settled sets off no flood', () async {
      fake.events.listen((event) {
        if (event is MpvSettled) fake.command(['stop']).ignore();
      });
      fake.emit(const MpvSeek());
      await pumpEventQueue(times: 10);
      expect(fake.commands, hasLength(inInclusiveRange(2, 10)));
    });

    test('thousands of log lines are soon told on a fake clock', () {
      final texts = [for (var i = 0; i < 3000; i++) 'line $i'];
      fakeAsync((async) {
        texts.map(line).forEach(fake.emit);
        async.elapse(Duration.zero);
      });
      expect(seen, [for (final text in texts) 'curl warn: $text', 'settled']);
    });

    test('who asks at every settled is stopped, with the reason', () {
      final errors = <Object>[];
      runZonedGuarded(
        () => fakeAsync((async) {
          // mpv rests after each of these, so they don't add up.
          for (var i = 0; i < 11000; i++) {
            fake.emit(const MpvSeek());
            async.elapse(Duration.zero);
          }
          expect(errors, isEmpty);

          fake.events.listen((_) => fake.command(['stop']).ignore());
          fake.emit(const MpvSeek());
          async.elapse(Duration.zero);
        }),
        (error, _) => errors.add(error),
      );
      expect(
        errors.single,
        isA<StateError>().having((e) => e.message, 'text', contains('a rest')),
      );
      expect(fake.isAlive, isFalse);
    });

    test('on a fake clock all of it arrives without time passing', () async {
      // On the real clock, as in a setUp. The settled is still to come.
      await fake.command(['stop']);
      fake.observeProperty('pause');
      fakeAsync((async) {
        fake.command(['stop']).then((_) => seen.add('stopped'));
        fake.emit(const MpvSeek());
        async.flushMicrotasks();
        expect(seen, isEmpty);
        async.elapse(Duration.zero);
        expect(seen, [
          if (!isQuick) 'settled',
          'stopped',
          'seek',
          'pause = null',
          'settled',
        ]);
      });
    });
  });

  group('properties', () {
    test(
      'change writes the property and tells listeners, only if observed',
      () async {
        fake.observeProperty('pause');
        fake.change('pause', true);
        fake.change('volume', 50.0); // Not observed.
        await pumpEventQueue();
        expect(seen, ['pause = true', 'settled']);
        expect(fake.properties, {'pause': true, 'volume': 50.0});
      },
    );

    test('a value is told at first, then only when it is another', () async {
      List<Object?> tracks() => [
        {'id': 1, 'type': 'audio'},
      ];
      fake.observeProperty('track-list');
      await pumpEventQueue();
      expect(seen, ['track-list = null', 'settled']);

      seen.clear();
      fake.change('track-list', tracks());
      await pumpEventQueue();
      expect(seen, ['track-list = [{id: 1, type: audio}]', 'settled']);

      seen.clear();
      fake.change('track-list', tracks());
      await pumpEventQueue();
      expect(seen, isEmpty); // Nothing to tell, so nothing to settle.
    });

    test('only the newest value of a batch is told', () async {
      fake.change('pause', false);
      fake.observeProperty('pause');
      fake.change('pause', true);
      fake.change('pause', false);
      await pumpEventQueue();
      expect(seen, ['pause = false', 'settled']);

      seen.clear();
      fake.change('pause', true);
      fake.change('pause', false); // As it was told last.
      await pumpEventQueue();
      expect(seen, isEmpty);
    });

    test('at a settled the engine knows every value', () async {
      fake.observeProperty('duration');
      await pumpEventQueue();
      seen.clear();
      fake.properties['duration'] = 60.0; // Without a word from mpv.
      fake.fileLoaded();
      await pumpEventQueue();
      expect(seen, ['loaded', 'duration = 60.0', 'settled']);
    });

    test("the engine's own write is told after its answer, once", () async {
      fake.observeProperty('pause');
      await pumpEventQueue();
      seen.clear();
      await fake.setProperty('pause', true);
      seen.add('first');
      await fake.setProperty('pause', true);
      seen.add('second');
      await pumpEventQueue();
      expect(seen, [
        'first',
        if (isQuick) 'second',
        'pause = true',
        'settled',
        if (!isQuick) ...['second', 'settled'],
      ]);
    });
  });

  group('files', () {
    test('loadfile answers with a new entry id each time', () async {
      expect(await fake.command(['loadfile', 'a']), {'playlist_entry_id': 1});
      expect(await fake.command(['loadfile', 'b']), {'playlist_entry_id': 2});
    });

    test('an end names the file that started, not the one to come', () async {
      await fake.command(['loadfile', 'a']);
      await pumpEventQueue();
      seen.clear();
      fake
        ..startFile()
        ..fileLoaded()
        ..playbackRestart();
      await pumpEventQueue();
      expect(seen, ['start 1', 'loaded', 'restart', 'settled']);

      seen.clear();
      final loading = fake.command(['loadfile', 'b']);
      fake
        ..endFile(MpvEndFileReason.stop)
        ..startFile()
        ..endFile(MpvEndFileReason.error, error: MpvError.loadingFailed);
      await loading;
      await pumpEventQueue();
      expect(seen, [
        'end 1: stop, success',
        'start 2',
        'end 2: error, loading failed',
        'settled',
      ]);
    });

    test('a redirect names the entry that starts next', () async {
      unawaited(fake.command(['loadfile', 'list.m3u']));
      fake
        ..startFile()
        ..endFile(MpvEndFileReason.redirect)
        ..startFile();
      await pumpEventQueue();
      expect(seen, ['start 1', 'end 1: redirect to 2', 'start 2', 'settled']);
      expect(await fake.command(['loadfile', 'a']), {'playlist_entry_id': 3});
    });

    test('a file starts only once the engine asked for one', () {
      expect(fake.startFile, throwsStateError);
      expect(() => fake.endFile(MpvEndFileReason.eof), throwsStateError);
    });
  });

  group('the end', () {
    test('destroy marks it dead and closes the stream', () async {
      fake.hold('seek');
      final held = expectLater(fake.command(['seek', 5]), throwsStateError);
      final sent = expectLater(fake.command(['stop']), throwsStateError);
      fake.emit(const MpvSeek()); // It won't arrive any more.
      expect(fake.isAlive, isTrue);

      final destroyed = fake.destroy();
      expect(fake.isAlive, isFalse);
      await destroyed;
      await fake.destroy(); // Twice is once.
      await held;
      await sent;
      await pumpEventQueue();
      expect(fake.isDestroyed, isTrue);
      expect(seen, ['closed']);

      // The fake keeps what was asked too late, so that a test can see it.
      await expectLater(fake.setProperty('pause', true), throwsStateError);
      await expectLater(fake.getProperty('pause'), throwsStateError);
      expect(() => fake.observeProperty('pause'), throwsStateError);
      expect(fake.requests.skip(2), ['set pause', 'get pause']);
    });

    test('a shutdown fails what still waits and is the last event', () async {
      fake.observeProperty('pause'); // It won't be told any more.
      final letGo = fake.hold('seek');
      final held = expectLater(fake.command(['seek', 5]), throwsStateError);
      bool? aliveThen;
      fake.events.listen((event) {
        if (event is MpvShutdown) aliveThen = fake.isAlive;
      });
      fake
        ..emit(const MpvShutdown())
        ..emit(const MpvSeek());
      expect(fake.isAlive, isTrue);
      await held;
      letGo();
      await pumpEventQueue();
      expect(seen, ['shutdown', 'closed']);
      expect(aliveThen, isFalse);
      // The client has freed mpv by itself, and one more destroy does no harm.
      expect(fake.isDestroyed, isTrue);
      await fake.destroy();
    });
  });
}
