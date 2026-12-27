import 'dart:async';
import 'dart:isolate';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/src/ffi/event_decoder.dart';
import 'package:sky_player_mpv/src/ffi/event_isolate.dart';
import 'package:sky_player_mpv/src/ffi/ffi_mpv_client.dart';
import 'package:sky_player_mpv/src/ffi/library_locator.dart';

import 'scripted_mpv.dart';

/// The client's port, into which a test puts the helper's messages.
final class _Port extends Fake implements RawReceivePort {
  late void Function(Object? message) tell;
  bool isClosed = false;

  @override
  set handler(Function? handler) =>
      tell = handler! as void Function(Object? message);

  @override
  void close() => isClosed = true;
}

/// Where the client says that mpv may be freed.
final class _Word extends Fake implements SendPort {
  _Word(this._onSend);

  final void Function() _onSend;

  @override
  void send(Object? message) => _onSend();
}

// How the client treats a libmpv and a helper that a test plays. What a real mpv
// does is in real_mpv_test.dart, and its end in real_mpv_end_test.dart.
void main() {
  late ScriptedMpv mpv;
  late _Port helper;
  late FfiMpvClient client;

  /// What the client said to its listeners and callers, in order.
  late List<String> heard;

  setUp(() {
    mpv = ScriptedMpv();
    helper = _Port();
    heard = [];
    client = FfiMpvClient(
      mpv,
      const MpvStarted(
        library: '/libmpv',
        handle: ScriptedMpv.handle,
        clientName: 'main',
        refusedOptions: {'nonsense': -5},
      ),
      helper,
    );
    client.events.listen(
      (event) => heard.add('${event.runtimeType}'),
      onDone: () => heard.add('closed'),
    );
  });
  tearDown(() => mpv.free());

  /// Notes how a request ends.
  void note(Future<Object?> request) => unawaited(
    request.then(
      (value) => heard.add('$value'),
      onError: (Object error) => heard.add('${error.runtimeType}'),
    ),
  );

  /// The helper says that mpv has quit. `mpv.calls` notes when it may be freed.
  void quits() => helper.tell(
    MpvEnded(
      _Word(() {
        expect(client.isAlive, isFalse);
        mpv.calls.add('may be freed');
      }),
    ),
  );

  group('a start', () {
    const plan = MpvLibraryPlan(
      candidates: ['/there/is/no/libmpv'],
      platformOptions: {},
      lcNumeric: null,
      missingText: 'None there.',
      tooOldText: 'Too old.',
    );

    Matcher fails(String text) => throwsA(
      isA<MpvStartException>().having((e) => e.message, 'message', text),
    );

    test('a library that is missing fails the start with its text', () async {
      await expectLater(
        FfiMpvClient.start(plan, options: const {}, logLevel: 'warn'),
        fails('None there.'),
      );
    });
  });

  group('requests', () {
    test('each has a number of its own, and its answer finds it', () async {
      final duration = client.getProperty('duration');
      final volume = client.getProperty('volume');
      final done = client.setProperty('pause', true);
      final entry = client.command(['loadfile', 'film']);
      final named = client.commandNamed('seek', {'target': 5});
      client.observeProperty('pause');
      expect(mpv.calls, [
        'get 1 duration',
        'get 2 volume',
        'set 3 pause',
        'command 4 [loadfile, film]',
        'command 5 {_name: seek, target: 5}',
        'observe 0 pause',
      ]);

      // mpv may answer in another order.
      helper
        ..tell(const MpvReply(id: 2, error: 0, value: 80.0))
        ..tell(const MpvReply(id: 1, error: 0, value: 62.5))
        ..tell(const MpvReply(id: 5, error: 0))
        ..tell(const MpvReply(id: 4, error: 0, value: {'playlist_entry_id': 1}))
        ..tell(const MpvReply(id: 3, error: 0));
      expect(await duration, 62.5);
      expect(await volume, 80.0);
      await done;
      expect(await entry, {'playlist_entry_id': 1});
      expect(await named, isNull);
    });

    test('a refusal says what was asked for, never the value', () async {
      Matcher refused(int code, String what) => throwsA(
        isA<MpvException>()
            .having((e) => e.code, 'code', code)
            .having((e) => e.what, 'what', what)
            .having((e) => '$e', 'text', isNot(contains('made-up'))),
      );

      // At once.
      mpv.codes['command'] = [-4];
      mpv.codes['observe'] = [-2];
      await expectLater(
        client.command(['loadfile', 'https://made-up.test/film']),
        refused(-4, 'command loadfile'),
      );
      await expectLater(
        client.commandNamed('loadfile', {'url': 'https://made-up.test/film'}),
        refused(-4, 'command loadfile'),
      );
      expect(
        () => client.observeProperty('pause'),
        refused(-2, 'observe pause'),
      );

      // With the answer.
      final write = client.setProperty('http-header-fields', 'Cookie: made-up');
      final read = client.getProperty('duration');
      helper
        ..tell(const MpvReply(id: 3, error: -7))
        ..tell(const MpvReply(id: 4, error: -10));
      await expectLater(write, refused(-7, 'set http-header-fields'));
      await expectLater(read, refused(-10, 'get duration'));

      // Before mpv sees it.
      await expectLater(
        client.setProperty('user-agent', Uri.parse('made-up:key')),
        throwsA(
          isA<ArgumentError>().having(
            (e) => '$e',
            'text',
            isNot(contains('made-up')),
          ),
        ),
      );
    });

    test('an error of the helper is logged without its text', () {
      final lines = <String?>[];
      final print = debugPrint;
      debugPrint = (line, {wrapWidth}) => lines.add(line);
      addTearDown(() => debugPrint = print);
      helper.tell(['made-up-key is no number', '#0 decodeNode']);
      expect(lines.single, contains('#0 decodeNode'));
      expect(lines.single, isNot(contains('made-up-key')));
    });

    test('what mpv said at the start is known', () {
      expect(client.clientName, 'main');
      expect(client.refusedOptions, {'nonsense': MpvError.optionNotFound});
      expect(client.isAlive, isTrue);
    });
  });

  group('mpv quits by itself', () {
    test('what waits fails, then comes the shutdown, then nothing', () async {
      note(client.getProperty('duration'));
      helper.tell(const MpvSeek());
      await pumpEventQueue();
      quits();
      // Nobody can ask for more from here on, not even in the same turn.
      expect(client.isAlive, isFalse);
      note(client.setProperty('pause', true));
      expect(() => client.observeProperty('pause'), throwsStateError);
      await pumpEventQueue();
      expect(heard, [
        'MpvSeek',
        'StateError',
        'StateError',
        'MpvShutdown',
        'closed',
      ]);
      expect(mpv.calls, ['get 1 duration', 'may be freed']);

      // It is free once the helper has gone.
      final destroyed = client.destroy();
      note(destroyed);
      await pumpEventQueue();
      expect(heard, hasLength(5));
      helper.tell(null);
      await destroyed;
      expect(helper.isClosed, isTrue);
      expect(mpv.calls, hasLength(2));
    });

    test(
      'a destroy that a failed request made keeps the shutdown back',
      () async {
        client
            .getProperty('duration')
            .whenComplete(() => unawaited(client.destroy()))
            .ignore();
        quits();
        await pumpEventQueue();
        expect(heard, ['closed']);
        helper.tell(null);
      },
    );
  });

  group('destroy', () {
    test('ends every request and event at once, and mpv when it can', () async {
      note(client.getProperty('duration'));
      final destroyed = client.destroy();
      expect(client.isAlive, isFalse);
      expect(client.destroy(), same(destroyed));
      note(client.command(['stop']));
      helper
        ..tell(const MpvReply(id: 1, error: 0, value: 62.5))
        ..tell(const MpvSeek());
      quits();
      await pumpEventQueue();
      expect(heard, unorderedEquals(['closed', 'StateError', 'StateError']));
      expect(mpv.calls, ['get 1 duration', 'command 0 [quit]', 'may be freed']);

      note(destroyed);
      await pumpEventQueue();
      expect(heard, hasLength(3));
      helper.tell(null);
      await destroyed;
      expect(helper.isClosed, isTrue);
    });

    test('asks mpv again while it is too busy to take a quit', () {
      fakeAsync((async) {
        mpv.codes['command'] = [-1, -1, 0];
        unawaited(client.destroy());
        async.elapse(const Duration(seconds: 30));
        expect(mpv.calls, List.filled(3, 'command 0 [quit]'));
      });
    });

    test('makes no call once mpv may be freed', () {
      fakeAsync((async) {
        mpv.codes['command'] = [-1];
        unawaited(client.destroy());
        async.elapse(const Duration(milliseconds: 500));
        expect(mpv.calls.length, greaterThan(1));
        // Something else has ended it meanwhile.
        quits();
        async.elapse(const Duration(seconds: 30));
        expect(mpv.calls.last, 'may be freed');
      });
    });

    test('waits five seconds for mpv, and frees it even if it comes later', () {
      fakeAsync((async) {
        var isDone = false;
        unawaited(client.destroy().then((_) => isDone = true));
        async.elapse(const Duration(milliseconds: 4999));
        expect(isDone, isFalse);
        async.elapse(const Duration(milliseconds: 1));
        expect(isDone, isTrue);

        async.elapse(const Duration(minutes: 1));
        quits();
        helper.tell(null);
        async.elapse(const Duration(minutes: 1));
        expect(mpv.calls, ['command 0 [quit]', 'may be freed']);
        expect(helper.isClosed, isTrue);
      });
    });
  });
}
