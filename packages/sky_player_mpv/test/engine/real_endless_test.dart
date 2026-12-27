import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'endless_films.dart';
import 'real_evening.dart';

// Nobody says how long these are. Only a channel may be called live, and only once
// that is sure. In real time: they play side by side.
void main() {
  group(
    'on a real mpv, a stream without an end that is known',
    skip: skipWithoutFilms,
    () {
      late Directory films;

      setUpAll(() async {
        films = await Directory.systemTemp.createTemp('sky_endless');
        await makeFilms(films.path);
      });
      tearDownAll(() => films.delete(recursive: true));

      // As the app gives it.
      const budget = BufferBudget(
        maxBytes: 64 << 20,
        minBuffer: Duration(seconds: 15),
        maxBuffer: Duration(seconds: 50),
        startBuffer: Duration(seconds: 1),
        afterRebuffer: Duration(seconds: 1),
        backBuffer: Duration(seconds: 30),
        diskCacheBytes: 0,
      );

      /// Plays [uri] for [seconds] at most, and says all that was told of it.
      Future<(Evening, List<PlayerSnapshot>)> play(
        String uri, {
        required int seconds,
        bool Function(Evening it)? until,
        BufferBudget budget = budget,
      }) async {
        final it = await evening(films);
        final told = <PlayerSnapshot>[];
        it.engine.snapshots.listen(told.add);
        await it.open(uri, budget: budget);
        final clock = Stopwatch()..start();
        while (clock.elapsed.inSeconds < seconds &&
            !it.isOver &&
            !(until?.call(it) ?? false)) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        return (it, told);
      }

      test('is live only if it is a channel', timeout: inRealTime, () async {
        final server = await EndlessFilms.open(films.path);

        Future<void> isNone(String uri, {int seconds = 80}) async {
          final (it, told) = await play(uri, seconds: seconds);
          expect(it.told, isEmpty, reason: '$uri\n$it');
          expect(told.last.state, PlaybackState.ready, reason: '$uri\n$it');
          expect(told.where((now) => now.isLive), isEmpty, reason: uri);
          // Two minutes, once the reader has come to their end.
          expect(
            {for (final now in told) now.duration.inSeconds},
            anyOf(equals({0}), equals({0, 120})),
            reason: uri,
          );
          await it.end();
        }

        Future<void> isChannel(String uri) async {
          final (it, told) = await play(
            uri,
            seconds: 100,
            until: (it) => it.engine.current.isLive,
          );
          expect(it.engine.current.isLive, isTrue, reason: '$uri\n$it');
          final sure = told.indexWhere((now) => now.isLive);
          for (final now in told.take(sure)) {
            expect(now.duration, Duration.zero, reason: uri);
            expect(now.isSeekable, now.seekableEnd != null, reason: uri);
            expect(now.atLiveEdge, isFalse, reason: uri);
            expect(now.liveOffset, isNull, reason: uri);
          }
          // Together with where one can go, or the bar would jump twice.
          expect(told[sure].isSeekable, isTrue, reason: uri);
          expect(told[sure].seekableEnd, isNotNull, reason: uri);
          // One that has dropped its first parts is known at once, where the
          // playlist can be asked: see real_lists_test.dart.
          if (uri != server.sliding) {
            expect(
              told[sure].clock.anchor,
              greaterThan(const Duration(seconds: 55)),
            );
          }
          await it.end();
        }

        await Future.wait([
          isNone(server.film(hasRanges: true)),
          isNone(server.film(hasRanges: false)),
          isNone(server.recording),
          // It is all there after that, and has a length soon.
          isNone(server.growing, seconds: 30),
          isChannel(server.channel),
          isChannel(server.begun),
          isChannel(server.sliding),
        ]);
      });

      test('has an end though the last line of its list is missing', () async {
        final server = await EndlessFilms.open(films.path);
        final (it, told) = await play(server.listed, seconds: 40);
        expect(told.last.state, PlaybackState.ended, reason: '$it');
        expect(told.where((now) => now.isLive), isEmpty);
        expect(it.told, isEmpty, reason: '$it');
        expect(told.last.duration.inSeconds, inInclusiveRange(119, 120));
        expect(told.last.isSeekable, isTrue);

        // The viewer sees it from its beginning.
        await it.engine.seekTo(const Duration(seconds: 3));
        await it.until('it is back', () => it.position < 10);
        await it.until('it plays there', () => it.position > 6);
        expect(
          it.engine.current.duration.inSeconds,
          inInclusiveRange(119, 120),
        );
        expect(it.engine.current.isLive, isFalse);
        expect(it.told, isEmpty, reason: '$it');
      });

      test('is no film if it is a pack of files', () async {
        final server = await EndlessFilms.open(films.path);
        await Future.wait([
          for (final hasRanges in [true, false])
            () async {
              final (it, told) = await play(
                server.pack(hasRanges: hasRanges),
                seconds: 20,
              );
              expect(told.last.state, PlaybackState.failed, reason: '$it');
              expect(it.told.single.recoverable, isFalse);
              expect(it.told.single.kind, FailureKind.source);
              expect(told.where((now) => now.isLive), isEmpty);
              expect(
                told.where((now) => now.state == PlaybackState.ready),
                isEmpty,
              );
            }(),
        ]);
      });
    },
  );
}
