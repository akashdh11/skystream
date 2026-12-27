@Timeout(Duration(minutes: 1))
library;

import 'dart:async';
import 'dart:ffi';
import 'dart:math';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/src/ffi/library_locator.dart';

import 'real_mpv.dart';

// What a real mpv answers and tells through FfiMpvClient.
void main() {
  group('a real mpv', skip: skipWithoutLibmpv, () {
    test('it starts, answers mpv-version and shuts down', () async {
      final client = await startMpv();
      final events = client.events.toList();
      expect(client.isAlive, isTrue);
      expect(client.clientName, 'main');
      expect(client.refusedOptions, isEmpty);
      expect(await client.getProperty('mpv-version'), startsWith('mpv '));

      final clock = Stopwatch()..start();
      await client.destroy();
      expect(clock.elapsed, lessThan(const Duration(seconds: 5)));
      expect(client.isAlive, isFalse);
      expect(await events, isNot(contains(isA<MpvShutdown>())));
    });

    test('a refused start-up option is reported, not fatal', () async {
      final client = await startMpv({
        'no-such-option': 'yes',
        'volume': 'made-up',
        'speed': '2',
      });
      expect(client.refusedOptions, {
        'no-such-option': MpvError.optionNotFound,
        'volume': MpvError.optionError,
      });
      expect(await client.getProperty('speed'), 2.0);
    });

    test('an mpv that cannot start says why', () async {
      // It can't write this kind of file, and finds that out as it starts.
      await expectLater(
        startMpv({'o': 'film.nosuchformat'}),
        throwsA(
          isA<MpvStartException>().having(
            (e) => e.message,
            'message',
            'The player could not start: invalid parameter.',
          ),
        ),
      );
    });

    test('it starts in an app that writes its numbers another way', () async {
      // As a Linux app does whose viewer has set a language. mpv refuses to be
      // made then.
      final plan = planLibmpv(const MpvEngineConfig(), MpvHostInfo.current());
      using((arena) {
        final set = DynamicLibrary.process()
            .lookupFunction<
              Pointer<Utf8> Function(Int32, Pointer<Utf8>),
              Pointer<Utf8> Function(int, Pointer<Utf8>)
            >('setlocale');
        final locales = ['de_DE.UTF-8', 'en_US.UTF-8', 'C.UTF-8'];
        expect(
          locales.any(
            (name) =>
                set(plan.lcNumeric!, name.toNativeUtf8(allocator: arena)) !=
                nullptr,
          ),
          isTrue,
        );
      });
      await startMpv();
    });

    test('an observed property reports at once', () async {
      final client = await startMpv();
      final told = watch(client, ['volume', 'duration']);
      await waitUntil('a first value', () => told.length == 2);
      expect(told, {'volume': 100.0, 'duration': null});
      await client.setProperty('volume', 50);
      await waitUntil('the new value', () => told['volume'] == 50.0);
    });

    test('a failing command fails its future with the mpv error', () async {
      final client = await startMpv();
      Matcher fails(int code, String what) => throwsA(
        isA<MpvException>()
            .having((e) => e.code, 'code', code)
            .having((e) => e.what, 'what', what),
      );
      // This one at once, the others with mpv's answer.
      await expectLater(
        client.command(['no-such-command']),
        fails(MpvError.invalidParameter, 'command no-such-command'),
      );
      await expectLater(
        client.command(['seek', 10]),
        fails(MpvError.command, 'command seek'),
      );
      await expectLater(
        client.commandNamed('seek', {'target': 10}),
        fails(MpvError.command, 'command seek'),
      );
      await expectLater(
        client.setProperty('no-such-property', 1),
        fails(MpvError.propertyNotFound, 'set no-such-property'),
      );
      await expectLater(
        client.getProperty('duration'),
        fails(MpvError.propertyUnavailable, 'get duration'),
      );
    });

    test(
      'what waits for an answer has run before the next event arrives',
      () async {
        final client = await startMpv();
        final log = <Object?>[];
        final told = watch(client, ['volume']);
        await waitUntil('a first value', () => told.isNotEmpty);
        client.events.listen((event) {
          if (event case MpvPropertyChange(:final value)) {
            log.add('told $value');
          }
        });
        for (var i = 0.0; i < 100; i++) {
          final arrives = client.events.firstWhere(
            (e) => e is MpvPropertyChange,
          );
          await client.setProperty('volume', i);
          log.add('done $i');
          await arrives;
        }
        expect(log, [
          for (var i = 0.0; i < 100; i++) ...['done $i', 'told $i'],
        ]);
      },
    );

    test('the log line of a failed open arrives before the settled that closes '
        'it', () async {
      final client = await startMpv();
      final events = <MpvEvent>[];
      client.events.listen(events.add);
      for (var i = 0; i < 100; i++) {
        events.clear();
        await client.command(['loadfile', '/there/is/no/film/$i']);
        await waitUntil(
          'the end, and what closes it',
          () => events.skipWhile((e) => e is! MpvEndFile).any(_isSettled),
        );
        final end = events.indexWhere((e) => e is MpvEndFile);
        expect((events[end] as MpvEndFile).reason, MpvEndFileReason.error);
        final line = events.indexWhere(
          (e) => e is MpvLogMessage && e.level == 'error',
        );
        expect(line, isNonNegative);
        expect(line, lessThan(events.indexWhere(_isSettled, end)));
      }
    });

    group('what has changed is told before the settled:', () {
      /// How often it was, and what was wrong.
      late int checks;
      late Set<String> wrong;
      setUp(() {
        checks = 0;
        wrong = {};
      });

      /// Compares, at each settled behind one of the events in question, what
      /// was told with what is right then.
      void check(
        MpvClient client,
        Map<String, Object?> told,
        Map<String, Object?>? Function(MpvEvent event) right,
      ) {
        Map<String, Object?>? due;
        client.events.listen((event) {
          due = right(event) ?? due;
          if (!_isSettled(event) || due == null) return;
          checks++;
          due!.forEach((name, value) {
            if (told[name] != value) wrong.add('$name is ${told[name]}');
          });
          due = null;
        });
      }

      test('a write', () async {
        final client = await startMpv();
        final told = watch(client, ['pause', 'core-idle']);
        await play(client);
        // An answer is no event, so this one keeps its own count.
        bool? written;
        client.events.where(_isSettled).listen((_) {
          if (written == null) return;
          checks++;
          if (told['pause'] != written) wrong.add('pause is ${told['pause']}');
        });
        // As many as it takes: mpv is nearly always quick enough.
        for (var i = 0; i < 5000; i++) {
          final value = i.isEven;
          written = null;
          await client.setProperty('pause', value);
          written = value;
          await client.events.firstWhere(_isSettled);
        }
        expect(wrong, isEmpty);
        expect(checks, greaterThanOrEqualTo(5000));
      });

      test('a change of track', () async {
        final client = await startMpv();
        final told = watch(client, ['pause', 'track-list', 'hwdec-current']);
        await play(client, twoPictures);
        bool plays(int track) => (told['track-list']! as List).any(
          (e) => (e as Map)['id'] == track && e['selected'] == true,
        );
        // With the new picture mpv changes the list twice. Where it was told in
        // between, it held the list back: one time in eight.
        for (var i = 0; i < 400; i++) {
          final track = i.isEven ? 2 : 1;
          await client.setProperty('vid', track);
          await client.events.firstWhere(_isSettled);
          checks++;
          if (!plays(track)) wrong.add('track $track is not in the list');
        }
        expect(wrong, isEmpty);
        expect(checks, 400);
      });

      test('a start', () async {
        final client = await startMpv();
        final told = watch(client, ['path', 'seeking', 'core-idle']);
        late String path;
        check(
          client,
          told,
          (event) => switch (event) {
            MpvStartFile() || MpvFileLoaded() => {'path': path},
            MpvPlaybackRestart() => {
              'path': path,
              'seeking': false,
              'core-idle': false,
            },
            _ => null,
          },
        );
        for (var i = 1; i <= 100; i++) {
          path = film(seconds: 100 + i);
          await play(client, path);
          await client.events.firstWhere(_isSettled);
        }
        expect(wrong, isEmpty);
        expect(checks, greaterThanOrEqualTo(100));
      });

      test('a seek', () async {
        final client = await startMpv({
          'cache': 'yes',
          'demuxer-readahead-secs': '60',
        });
        final told = watch(client, ['seeking', 'core-idle']);
        await play(client);
        await _cache(client, seconds: 30);
        check(
          client,
          told,
          (event) => switch (event) {
            MpvSeek() => {'seeking': true, 'core-idle': true},
            MpvPlaybackRestart() => {'seeking': false, 'core-idle': false},
            _ => null,
          },
        );
        for (var i = 0; i < 100; i++) {
          final landed = client.events.firstWhere(
            (e) => e is MpvPlaybackRestart,
          );
          await client.command(['seek', 1 + i % 25, 'absolute+exact']);
          await landed;
          await client.events.firstWhere(_isSettled);
        }
        expect(wrong, isEmpty);
        expect(checks, greaterThanOrEqualTo(100));
      });
    });

    test('a stall that a seek ended is told as over', () async {
      final client = await startMpv({
        'cache': 'yes',
        'demuxer-readahead-secs': '60',
        // The film begins with a stall that nothing ends but a seek.
        'cache-pause-initial': 'yes',
        'cache-pause-wait': '1000',
      });
      final told = watch(client, ['paused-for-cache', 'cache-buffering-state']);
      for (var i = 0; i < 20; i++) {
        await client.setProperty('cache-pause-initial', true);
        await play(client);
        await _cache(client, seconds: 10);
        expect(told['paused-for-cache'], isTrue);
        expect(told['cache-buffering-state'], lessThan(100));

        await client.setProperty('cache-pause-initial', false);
        final atTheSettled = Completer<Object?>();
        var hasBegun = false;
        final events = client.events.listen((event) {
          if (event is MpvSeek) hasBegun = true;
          if (!hasBegun || !_isSettled(event) || atTheSettled.isCompleted) {
            return;
          }
          atTheSettled.complete({...told});
        });
        await client.command(['seek', 5, 'absolute+exact']);
        expect(await atTheSettled.future, {
          'paused-for-cache': false,
          'cache-buffering-state': 100,
        });
        await events.cancel();
      }
    });

    test('the isolate that draws the app is never held up', () async {
      final clock = Stopwatch()..start();
      var last = clock.elapsed, longest = Duration.zero;
      final ticks = Timer.periodic(const Duration(milliseconds: 5), (_) {
        final now = clock.elapsed;
        if (now - last > longest) longest = now - last;
        last = now;
      });
      addTearDown(ticks.cancel);

      const held = Duration(seconds: 3);
      // mpv stands still in the middle of its start.
      final server = await SlowServer.start();
      final starts = startMpv({'include': server.address});
      await server.asked;
      await Future<void>.delayed(held);
      await server.answer();
      final client = await starts;
      await play(client);

      // It plays, and stands still again.
      final slow = await SlowServer.start();
      final answers = client.command(['load-config-file', slow.address]);
      await slow.asked;
      final waits = client.getProperty('volume');
      await Future<void>.delayed(held);
      await slow.answer();
      await answers;
      expect(await waits, 100.0);

      await client.destroy();
      expect(longest, lessThan(held ~/ 2));
    });
  });
}

bool _isSettled(MpvEvent event) => event is MpvSettled;

/// Waits until this much of the film lies in the cache.
Future<void> _cache(MpvClient client, {required int seconds}) => waitUntil(
  '$seconds s in the cache',
  () async =>
      max(0, await client.getProperty('demuxer-cache-time') as double) >=
      seconds,
);
