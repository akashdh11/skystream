@Timeout(Duration(minutes: 1))
library;

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';

import 'real_mpv.dart';

// How a real mpv ends, and that nothing of it stays behind. An mpv has about ten
// threads, and twice as many more while it plays, so they are counted. That needs
// a process without other tests in it.
void main() {
  group('a real mpv', skip: skipWithoutLibmpv, () {
    /// The threads of this process without an mpv.
    late int own;
    setUpAll(() async {
      // The first one loads the library, and Dart starts threads for its isolate.
      final first = await startMpv();
      await first.destroy();
      own = countThreads();
    });

    Future<void> allGone() =>
        waitUntil('mpv has gone', () => countThreads() <= own);

    /// Notes all that a client tells, `closed` at last.
    List<Object?> listen(MpvClient client) {
      final heard = <Object?>[];
      client.events.listen(heard.add, onDone: () => heard.add('closed'));
      return heard;
    }

    test('ten clients start and end without a thread left', () async {
      for (var i = 0; i < 10; i++) {
        final client = await startMpv();
        await play(client);
        expect(countThreads(), greaterThan(own));
        await client.destroy();
      }
      await allGone();
    });

    test('ten clients at once do not disturb each other', () async {
      final clients = await Future.wait(List.generate(10, (_) => startMpv()));
      await Future.wait(clients.map(play));
      for (final (i, client) in clients.indexed) {
        await client.setProperty('volume', i);
      }
      for (final (i, client) in clients.indexed) {
        expect(await client.getProperty('volume'), i);
      }
      await Future.wait(clients.map((client) => client.destroy()));
      await allGone();
    });

    test('a start that fails leaves no thread', () async {
      for (var i = 0; i < 5; i++) {
        await expectLater(
          startMpv({'o': 'film.nosuchformat'}),
          throwsA(isA<MpvStartException>()),
        );
      }
      await allGone();
    });

    test('an mpv that quits by itself leaves no thread', () async {
      // As it does at the end of a film without `idle`.
      final client = await startMpv({'idle': 'once'});
      final heard = listen(client);
      await play(client, film(seconds: 1));
      await waitUntil('the end', () => heard.contains('closed'));
      expect(client.isAlive, isFalse);
      expect(heard.whereType<MpvShutdown>(), hasLength(1));
      expect(heard.last, 'closed');
      expect(heard[heard.length - 2], isA<MpvShutdown>());
      await allGone();
    });

    test('a quit from outside ends with one shutdown, and destroy still '
        'completes', () async {
      final client = await startMpv();
      final heard = listen(client);
      await play(client);
      // Like a key that is bound to it. Its answer may not come any more.
      client.command(['quit']).ignore();
      await waitUntil('the end', () => heard.contains('closed'));
      expect(heard.whereType<MpvShutdown>(), hasLength(1));
      expect(heard[heard.length - 2], isA<MpvShutdown>());

      final clock = Stopwatch()..start();
      await client.destroy();
      expect(clock.elapsed, lessThan(const Duration(seconds: 5)));
      await allGone();
      expect(heard.last, 'closed');
    });

    test('mpv is freed only when this isolate has heard of its end', () async {
      final client = await startMpv();
      await play(client);
      final heard = listen(client);
      // All in one turn, in which nothing can be heard. mpv ends meanwhile, but
      // its handle can still be used: it takes another request. (The one thread
      // it has left proves nothing: Dart's own come and go.)
      client.command(['quit']).ignore();
      sleep(const Duration(seconds: 2));
      expect(client.isAlive, isTrue);
      // One that mpv refused would fail with an MpvException.
      final late = expectLater(client.getProperty('volume'), throwsStateError);

      await waitUntil('the end', () => heard.contains('closed'));
      await late;
      await allGone();
    });

    test('a request that still waits fails when mpv quits', () async {
      final client = await startMpv();
      final heard = listen(client);
      // The program would run for another minute.
      final waits = client.commandNamed('subprocess', {
        'args': ['sleep', '60'],
        'playback_only': false,
      });
      unawaited(
        waits.then<void>(
          (_) => heard.add('answered'),
          onError: (Object error) => heard.add(error.runtimeType),
        ),
      );
      client.command(['quit']).ignore();
      await waitUntil('the end', () => heard.contains('closed'));
      expect(heard.where((e) => e is! MpvEvent), [StateError, 'closed']);
      await expectLater(client.getProperty('volume'), throwsStateError);
      await allGone();
    });

    test('nothing arrives after destroy', () async {
      final client = await startMpv();
      watch(client, ['pause', 'core-idle', 'path', 'seeking']);
      await play(client);
      final heard = listen(client);
      final waits = expectLater(client.getProperty('volume'), throwsStateError);
      for (var i = 0; i < 20; i++) {
        client.setProperty('pause', i.isEven).ignore();
      }
      final destroyed = client.destroy();
      expect(client.isAlive, isFalse);
      await waits;
      await destroyed;
      expect(heard, ['closed']);
      await allGone();
    });

    test('a full queue does not keep destroy from ending mpv', () async {
      final client = await startMpv();
      final server = await SlowServer.start();
      client.command(['load-config-file', server.address]).ignore();
      await server.asked;
      for (var i = 0; i < 1100; i++) {
        client.getProperty('volume').ignore();
      }
      await expectLater(
        client.getProperty('volume'),
        throwsA(
          isA<MpvException>().having(
            (e) => e.code,
            'code',
            MpvError.eventQueueFull,
          ),
        ),
      );

      final clock = Stopwatch()..start();
      final destroyed = client.destroy();
      await server.answer();
      await destroyed;
      expect(clock.elapsed, lessThan(const Duration(seconds: 5)));
      await allGone();
    });

    test('destroy waits five seconds for an mpv that does not answer, which is '
        'freed when it does', () async {
      final client = await startMpv();
      final heard = listen(client);
      await play(client);
      final server = await SlowServer.start();
      client.command(['load-config-file', server.address]).ignore();
      await server.asked;

      final clock = Stopwatch()..start();
      await client.destroy();
      expect(clock.elapsed, greaterThan(const Duration(milliseconds: 4900)));
      expect(clock.elapsed, lessThan(const Duration(seconds: 10)));
      expect(countThreads(), greaterThan(own));

      await server.answer();
      await allGone();
      expect(heard.whereType<MpvShutdown>(), isEmpty);
    });

    test(
      'a helper that dies is told as one shutdown, and leaves no mpv',
      () async {
        final client = await startMpv();
        final heard = listen(client);
        await play(client);
        client.helper!.kill(priority: Isolate.immediate);
        await waitUntil('the end', () => heard.contains('closed'));
        expect(client.isAlive, isFalse);
        expect(heard.whereType<MpvShutdown>(), hasLength(1));
        expect(heard[heard.length - 2], isA<MpvShutdown>());
        await allGone();
        await client.destroy();
      },
    );

    test(
      'one that dies during a destroy is not told, and leaves none either',
      () async {
        final client = await startMpv();
        final heard = listen(client);
        client.helper!.kill(priority: Isolate.immediate);
        final clock = Stopwatch()..start();
        await client.destroy();
        expect(clock.elapsed, lessThan(const Duration(seconds: 5)));
        expect(heard.whereType<MpvShutdown>(), isEmpty);
        await allGone();
      },
    );
  });
}
