import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/engine/live_sign.dart';
import 'package:sky_player_mpv/src/engine/playlist_facts.dart';

void main() {
  /// Looks at [sign] four times a second for [seconds], [from] one of them on.
  /// [end] says where the buffer ends by then. The answer: when it was called live
  /// for the first time.
  double? watch(
    LiveSign sign,
    double? Function(double now) end, {
    double from = 0,
    double seconds = 200,
    bool isInParts = true,
    bool isDash = false,
    bool isFile = false,
    bool hasReadAll = false,
  }) {
    for (var now = from; now <= from + seconds; now += 0.25) {
      final bufferEnd = end(now);
      sign.look(
        at: (now * 1e6).round(),
        duration: bufferEnd,
        readTo: bufferEnd,
        bufferEnd: bufferEnd,
        hasReadAll: hasReadAll,
        isInParts: isInParts,
        isDash: isDash,
        isFile: isFile,
      );
      if (sign.isLive ?? false) return now;
    }
    return null;
  }

  /// One look at a film, or a few with the same numbers.
  LiveSign seen({
    double? duration,
    double? readTo,
    bool? hint,
    bool isInParts = false,
    bool isFile = false,
    bool hasReadAll = false,
    bool hasMoved = false,
  }) {
    final sign = LiveSign(hint);
    for (final at in [0, 250000, 500000]) {
      sign.look(
        at: at,
        duration: duration,
        readTo: readTo,
        bufferEnd: readTo,
        hasReadAll: hasReadAll,
        isInParts: isInParts,
        isFile: isFile,
        hasMoved: hasMoved,
      );
    }
    return sign;
  }

  /// The end of a playlist whose parts take [part] seconds each.
  double Function(double now) listOf(double part, {double by = 0}) =>
      (now) => 30 + ((now + by) / part).floorToDouble() * part;

  test('what the source says counts', () {
    expect(LiveSign(true).isLive, isTrue);
    expect(LiveSign(true).isOpenEnded, isTrue);
    expect(seen(duration: 600, readTo: 5, hint: true).isLive, isTrue);
    final film = LiveSign(false);
    expect(watch(film, listOf(6)), isNull);
    expect(film.isOpenEnded, isFalse);
  });

  test(
    'a known film is not live by its pace, but by a channel\'s own signs',
    () {
      for (final end in [
        listOf(6),
        listOf(4, by: 1),
        (double now) => 30 + now,
      ]) {
        final film = LiveSign(null, isKnownFilm: true);
        expect(watch(film, end, seconds: 900), isNull);
        expect(film.isLive, isNull, reason: 'nobody knows its length yet');
        expect(film.knowsLength, isFalse);
        expect((film..drop()).isLive, isTrue);
        expect((LiveSign(null, isKnownFilm: true)..sayLive()).isLive, isTrue);
      }
      // Its maker is done.
      final film = LiveSign(null, isKnownFilm: true);
      watch(film, listOf(6), seconds: 300);
      expect(watch(film, (_) => 330, from: 300, seconds: 40), isNull);
      expect(film.knowsLength, isTrue);
      expect(film.stoodAt, 330);
    },
  );

  test('a film whose length is known is not live', () {
    for (final isInParts in [true, false]) {
      final sign = seen(duration: 600, readTo: 5, isInParts: isInParts);
      expect(sign.isLive, isFalse);
      expect(sign.knowsLength, isTrue);
      expect(sign.isSettled, isTrue);
    }
  });

  test('a short film that is all there is not live', () {
    final sign = seen(duration: 20, readTo: 20, hasReadAll: true);
    expect(sign.isLive, isFalse);
    expect(sign.knowsLength, isTrue);
  });

  test('it stays what it was found to be', () {
    final sign = seen(duration: 600, readTo: 5, isInParts: true);
    // The buffer has caught up with the end of the film.
    expect(watch(sign, (_) => 600, from: 1), isNull);
    expect(sign.knowsLength, isTrue);
  });

  test(
    'of a file that says nothing of its length it is none that is known',
    () {
      final sign = seen(duration: 18, readTo: 18, isFile: true);
      expect(sign.isLive, isFalse);
      expect(sign.knowsLength, isFalse);
      expect(sign.isOpenEnded, isFalse);
      // A channel's pace says nothing there: the line may be as slow as that.
      expect(watch(sign, (now) => 18 + now, isFile: true), isNull);
      expect(sign.knowsLength, isFalse);
      watch(sign, (_) => 90, from: 61, seconds: 1, hasReadAll: true);
      expect(sign.knowsLength, isTrue);
    },
  );

  test('what was read before a jump back is no length', () {
    final sign = seen(duration: 90, readTo: 12, hasMoved: true, isFile: true);
    expect(sign.isLive, isFalse);
    expect(sign.knowsLength, isFalse);
  });

  test('the manifest of a channel says so itself', () {
    final channel = LiveSign(null)..sayLive();
    expect(channel.isLive, isTrue);
    expect(channel.isOpenEnded, isTrue);
    expect(channel.hasDropped, isFalse);
    final film = LiveSign(false)..sayLive();
    expect(film.isLive, isFalse, reason: 'the source knows');
    final known = seen(duration: 600, readTo: 5)..sayLive();
    expect(known.isLive, isFalse);
  });

  test('a buffer that is empty for another quality says nothing', () {
    for (final isDash in [true, false]) {
      final sign = LiveSign(null);
      void look(double at, {required double? readTo}) => sign.look(
        at: (at * 1e6).round(),
        // What mpv had read of the quality before.
        duration: max(12, readTo ?? 0),
        readTo: readTo,
        bufferEnd: readTo,
        isInParts: true,
        isDash: isDash,
      );
      look(0, readTo: null);
      expect(sign.isLive, isNull);
      expect(sign.knowsLength, isFalse);
      look(1, readTo: 16);
      look(2, readTo: 16);
      expect(sign.isOpenEnded, isTrue);
      expect(sign.isLive, isDash ? isTrue : isNull);
    }
    // Of a file it is the length that its head names, and a film in parts has had
    // it from the start.
    expect(seen(duration: 600).knowsLength, isTrue);
    final film = LiveSign(null)
      ..look(
        at: 0,
        duration: 600,
        readTo: null,
        bufferEnd: null,
        isInParts: true,
        isDash: true,
        saysLength: true,
      );
    expect(film.knowsLength, isTrue);
    expect(film.isLive, isFalse);
  });

  test('a playlist that grows is played as a channel, and nobody is told', () {
    final sign = LiveSign(null);
    watch(sign, listOf(6), seconds: 0.25);
    expect(sign.isOpenEnded, isFalse, reason: 'it may be a film, all there');
    watch(sign, listOf(6), from: 0.5, seconds: 5);
    expect(sign.isOpenEnded, isTrue);
    expect(sign.isLive, isNull);
    expect(sign.knowsLength, isFalse);
  });

  test('a channel is found out by its pace', () {
    for (final part in [2.0, 4.0, 6.0, 10.0]) {
      for (final by in [0.0, 1.0, 5.0]) {
        final sign = LiveSign(null);
        final found = watch(sign, listOf(part, by: by));
        expect(found, isNotNull, reason: '$part, $by');
        // The first part that comes says nothing: it may have been there before.
        final least = max(60, 10 * part);
        expect(
          found,
          inInclusiveRange(least, least + 2 * part),
          reason: '$part, $by',
        );
        expect(sign.knowsLength, isFalse);
        expect(sign.isOpenEnded, isTrue);
      }
    }
  });

  test('a channel in one piece is found out behind its first rush', () {
    // A server begins with what it has of the last seconds.
    final found = watch(
      LiveSign(null),
      (now) => now < 1 ? now * 12 : 12 + now,
      isInParts: false,
    );
    expect(found, inInclusiveRange(61, 63));
  });

  test('a film that comes as fast as it can is no channel', () {
    for (final isInParts in [true, false]) {
      for (final pace in [0.3, 0.8, 1.2, 3, 20]) {
        final sign = LiveSign(null);
        final found = watch(
          sign,
          (now) => 10 + now * pace,
          seconds: 600,
          isInParts: isInParts,
        );
        expect(found, isNull, reason: '$pace');
        expect(sign.knowsLength, isFalse, reason: 'nobody says it');
      }
    }
  });

  test('a film over a line that is a little faster is no channel', () {
    // Its scenes differ: some need twice as much as the others.
    final random = Random(1);
    for (final pace in [1.5, 2.0]) {
      for (var i = 0; i < 40; i++) {
        final needs = [for (var i = 0; i < 80; i++) 0.5 + random.nextDouble()];
        var (scene, left, end) = (0, 8.0, 5.0);
        double comes(double now) {
          for (var load = pace / 4; load > 0 && scene < needs.length;) {
            final part = min(left, load / needs[scene]);
            end += part;
            load -= part * needs[scene];
            left -= part;
            if (left <= 0) (scene, left) = (scene + 1, 8);
          }
          return end;
        }

        final sign = LiveSign(null);
        expect(
          watch(sign, comes, seconds: 400, isInParts: false),
          isNull,
          reason: '$pace: $needs',
        );
      }
    }
  });

  test('a film whose maker waits for its viewer in the end is no channel', () {
    // It is made faster than it plays, and then no further ahead than that.
    for (final ahead in [30, 120, 180]) {
      for (final part in [0.25, 6.0]) {
        double made(double now) {
          final there = 10 + min(2.5 * now, now + ahead);
          return (there / part).floorToDouble() * part;
        }

        final sign = LiveSign(null);
        final found = watch(sign, made, seconds: 900);
        expect(found, isNull, reason: '$ahead ahead in parts of $part');
        // Nor behind a while in which nobody could see its end.
        watch(sign, (_) => null, from: 901, seconds: 5);
        expect(watch(sign, made, from: 907, seconds: 600), isNull);
      }
    }
  });

  test('a channel that makes up for a gap is found', () {
    // Its server was away for 40 seconds, and then all of that comes at once.
    double comes(double now) =>
        30 + (now >= 20 && now < 60 ? 18 : (now / 2).floorToDouble() * 2);
    expect(
      watch(LiveSign(null), comes, seconds: 400),
      inInclusiveRange(120, 330),
    );
  });

  test('a film that is still being made is none', () {
    // Parts of six seconds, and three of them in the time of one.
    final sign = LiveSign(null);
    double made(double now) => 60 + (now / 2).floorToDouble() * 6;
    expect(watch(sign, made, seconds: 300), isNull);
    expect(sign.knowsLength, isFalse);
    expect(watch(sign, (_) => 960, from: 300.25, seconds: 20), isNull);
    expect(sign.isLive, isFalse, reason: 'it is made');
    expect(sign.stoodAt, 960);
  });

  test('a playlist that stands still is a film\'s', () {
    final sign = LiveSign(null);
    expect(watch(sign, (_) => 90, seconds: 14), isNull);
    expect(sign.isLive, isNull, reason: 'the next part may be late');
    expect(watch(sign, (_) => 90, from: 14.25, seconds: 1), isNull);
    expect(sign.isLive, isFalse);
    expect(sign.knowsLength, isTrue);
    expect(sign.stoodAt, 90);
    expect(sign.isOpenEnded, isFalse);

    // The viewer goes back in it. What is loaded there says nothing of its end.
    expect(watch(sign, (now) => now, from: 20, seconds: 40), isNull);
    expect(watch(sign, (_) => 60, from: 60.25, seconds: 20), isNull);
    expect(sign.stoodAt, 90);
  });

  test('an encoder that was only away makes it no film', () {
    final sign = LiveSign(null);
    watch(sign, (_) => 90, seconds: 16);
    expect(sign.isLive, isFalse);
    double goesOn(double now) => 96 + ((now - 20) / 6).floorToDouble() * 6;
    expect(watch(sign, goesOn, from: 20, seconds: 1), isNull);
    expect(sign.isLive, isNull);
    expect(sign.knowsLength, isFalse);
    expect(watch(sign, goesOn, from: 21.25), isNotNull);
  });

  test('of a file that stands still nobody knows whether it is over', () {
    final sign = LiveSign(null);
    expect(watch(sign, (_) => 90, isInParts: false), isNull);
    expect(sign.isLive, isNull);
    expect(sign.knowsLength, isFalse);
  });

  test('what nobody sees counts for nothing', () {
    // mpv wants no more for now, or the server is away.
    final sign = LiveSign(null);
    expect(watch(sign, listOf(2), seconds: 50), isNull);
    expect(watch(sign, (_) => null, from: 50.25), isNull);
    expect(watch(sign, listOf(2), from: 251, seconds: 50), isNull);
    expect(sign.isLive, isNull);
    expect(sign.knowsLength, isFalse);
  });

  test('a computer that slept has not waited', () {
    final sign = LiveSign(null);
    watch(sign, (_) => 90, seconds: 5);
    watch(sign, (_) => 90, from: 3600, seconds: 14);
    expect(sign.isLive, isNull);
    watch(sign, (_) => 90, from: 3614.25, seconds: 1);
    expect(sign.isLive, isFalse);
  });

  test('DASH says at once whether it is live', () {
    // The manifest of a film says how long it is.
    expect(watch(LiveSign(null), listOf(6), isDash: true), 0.5);
    expect(seen(duration: 600, readTo: 5, isInParts: true).isLive, isFalse);
  });

  group('where the playlist can be asked', () {
    /// Looks at [sign] four times a second for [seconds], [from] one of them on.
    /// The playlist is [length] long by then, and is fetched with each [target]
    /// seconds of the film. mpv has read [ahead] seconds from its beginning at
    /// once, and goes on as the film is played, up to the end, which is at [real].
    /// The answer: when anything was known of it for the first time.
    double? watchList(
      LiveSign sign,
      double Function(double now) length, {
      double from = 0,
      double seconds = 60,
      double target = 6,
      double ahead = 30,
      double? real,
      int Function(double now)? index,
      int first = 0,
      double? dropsAt,
      bool Function(double now)? isWhole,
    }) {
      double? found;
      for (var now = from; now <= from + seconds; now += 0.25) {
        final fetches = now ~/ target;
        final fetchedAt = fetches * target;
        final list = PlaylistFacts(
          index: index?.call(fetchedAt) ?? 0,
          first: first,
          hasDropped: dropsAt != null && fetchedAt >= dropsAt,
          length: length(fetchedAt),
          target: target,
          isWhole: isWhole?.call(fetchedAt) ?? false,
          fetches: fetches + 1,
        );
        final readTo = min(ahead + now, real ?? list.length);
        sign.look(
          at: (now * 1e6).round(),
          duration: readTo,
          readTo: readTo,
          bufferEnd: readTo,
          isInParts: true,
          list: list,
        );
        if (sign.isLive != null) found ??= now;
      }
      return found;
    }

    test('one is live as soon as it drops its first part', () {
      for (final first in [0, 1, 1234]) {
        final sign = LiveSign(null);
        final found = watchList(sign, (_) => 36, first: first, dropsAt: 6);
        expect(found, 6, reason: '$first');
        expect(sign.isLive, isTrue);
        expect(sign.isOpenEnded, isTrue);
        expect(sign.isSettled, isTrue);
        expect(sign.hasDropped, isTrue);
      }
    });

    test('and also if it stood still before', () {
      // Its encoder was away for a minute.
      final sign = LiveSign(null);
      watchList(sign, (_) => 36, seconds: 59);
      expect(sign.stoodAt, 36);
      expect(sign.isLive, isFalse);
      watchList(sign, (_) => 36, dropsAt: 60, from: 60, seconds: 1);
      expect(sign.isLive, isTrue);
      expect(sign.stoodAt, isNull);
      expect(sign.knowsLength, isFalse);
    });

    test('it is so before there is a picture, too', () {
      final sign = LiveSign(null)..drop();
      expect(
        (sign.isLive, sign.hasDropped, sign.isSettled),
        (true, true, true),
      );
      final film = LiveSign(false)..drop();
      expect((film.isLive, film.isOpenEnded), (false, false));
      expect(film.knowsLength, isFalse);
    });

    test(
      'one of a few parts has a minute, if it counts from a high number',
      () {
        // Its encoder may be away just as it is opened.
        for (final (first, length, found) in [
          (1234, 36.0, 60.0),
          (1234, 60.0, 60.0),
          (1234, 66.0, 18.0),
          (1, 36.0, 18.0),
          (0, 36.0, 18.0),
        ]) {
          final sign = LiveSign(null);
          expect(
            watchList(sign, (_) => length, first: first, seconds: 70),
            found,
            reason: '$length from $first',
          );
        }
      },
    );

    test('but a film may count its parts from any number on', () {
      for (final first in [1, 2, 5, 1234, 1700000000]) {
        final sign = LiveSign(null);
        final found = watchList(sign, (_) => 5400, first: first);
        expect(found, 18, reason: '$first');
        expect(sign.isLive, isFalse);
        expect(sign.stoodAt, 5400);
        expect(sign.hasDropped, isFalse);
      }
    });

    test('a quality that is new and longer by parts takes the length back', () {
      // The film was still being made, and this one was seen last before that.
      final sign = LiveSign(null);
      watchList(sign, (_) => 300, seconds: 40);
      expect(sign.stoodAt, 300);
      watchList(sign, (_) => 600, from: 42, seconds: 3, index: (_) => 1);
      expect(sign.stoodAt, isNull);
      expect(sign.isLive, isNull);
      watchList(sign, (_) => 600, from: 46, seconds: 30, index: (_) => 1);
      expect(sign.stoodAt, 600);
    });

    test('a film whose last line is missing soon has its length', () {
      for (final target in [2.0, 6.0, 10.0]) {
        final sign = LiveSign(null);
        final found = watchList(sign, (_) => 5400, target: target);
        final still = target * 3 < 15 ? 15 : target * 3;
        expect(found, inInclusiveRange(still, still + target));
        expect(sign.isLive, isFalse);
        expect(sign.knowsLength, isTrue);
        expect(sign.stoodAt, 5400);
        expect(sign.isOpenEnded, isFalse);
      }
    });

    test('and keeps it, though it does not end where the playlist says', () {
      for (final real in [599.9, 600.02, 600.1, 612.0]) {
        final sign = LiveSign(null);
        double? found;
        for (var now = 0.0; now < 700; now++) {
          watchList(sign, (_) => 600, from: now, seconds: 0.75, real: real);
          if (sign.knowsLength) found ??= now;
          if (found == null) continue;
          expect(sign.stoodAt, 600, reason: '$real at $now');
          expect(sign.isLive, isFalse, reason: '$real at $now');
        }
        expect(found, inInclusiveRange(17, 24), reason: '$real');
      }
    });

    test('nor does another quality of it change that', () {
      // Their parts never come to the same sum. Two may even be told of in turn.
      for (final other in [599.0, 599.98, 600.02, 600.4, 602.0]) {
        for (final (isFirst, name) in [
          ((double now) => now < 60, 'changed once it was known'),
          ((double now) => now < 6, 'before that'),
          ((double now) => now ~/ 6 % 2 == 0, 'in turn'),
        ]) {
          final sign = LiveSign(null);
          double? found;
          for (var now = 0.0; now < 700; now++) {
            watchList(
              sign,
              (now) => isFirst(now) ? 600 : other,
              from: now,
              seconds: 0.75,
              index: (now) => isFirst(now) ? 0 : 1,
              real: 600,
            );
            if (sign.knowsLength) found ??= now;
            if (found == null) continue;
            expect(sign.stoodAt, closeTo(600, 2), reason: '$other $name $now');
            expect(sign.isLive, isFalse, reason: '$other $name $now');
          }
          expect(found, inInclusiveRange(17, 24), reason: '$other $name');
        }
      }
    });

    test('a playlist that goes on after all takes the length back', () {
      // Its encoder was away for a minute, and mpv stood at the end.
      double length(double now) =>
          now < 72 ? 36 : 36 + ((now - 66) / 6).floorToDouble() * 6;
      final sign = LiveSign(null);
      watchList(sign, length, seconds: 71, real: 36.1);
      expect(sign.stoodAt, 36);
      for (var now = 72.0; now < 100; now++) {
        watchList(sign, length, from: now, seconds: 0.75);
        expect(sign.knowsLength, isFalse, reason: '$now');
      }
      watchList(sign, length, from: 100);
      expect(sign.isLive, isTrue);
    });

    test('so does one that has gone on while the computer slept', () {
      final sign = LiveSign(null);
      watchList(sign, (_) => 36, seconds: 40);
      expect(sign.stoodAt, 36);
      watchList(sign, (_) => 636, from: 640, seconds: 1);
      expect(sign.knowsLength, isFalse);
      expect(sign.isLive, isNull);
    });

    test('it is no channel meanwhile, as long as there is more to read', () {
      final sign = LiveSign(null);
      watchList(sign, (_) => 5400, seconds: 10);
      expect(sign.isOpenEnded, isFalse);
      expect(sign.knowsLength, isFalse);

      final short = LiveSign(null);
      watchList(short, (_) => 40, seconds: 10);
      expect(short.isOpenEnded, isTrue, reason: 'mpv holds all there is');
      expect(short.isLive, isNull);
    });

    test('a slow line stands still, and not the film', () {
      // mpv has a minute of it and gets no more.
      final sign = LiveSign(null);
      const list = PlaylistFacts(
        first: 0,
        length: 5400,
        target: 6,
        isWhole: false,
        fetches: 1,
      );
      for (var now = 0; now < 60; now++) {
        sign.look(
          at: now * 1000000,
          duration: 60,
          readTo: 60,
          bufferEnd: 60,
          isInParts: true,
          list: list,
        );
      }
      expect(sign.isLive, isNull);
      expect(sign.knowsLength, isFalse);
    });

    test('a match that is still on is live, also from its beginning', () {
      for (final target in [2.0, 6.0, 10.0]) {
        final sign = LiveSign(null);
        final found = watchList(
          sign,
          (now) => 3600 + (now / target).floorToDouble() * target,
          target: target,
          seconds: 200,
        );
        expect(found, inInclusiveRange(60, 130), reason: '$target');
        expect(sign.isLive, isTrue);
        expect(sign.knowsLength, isFalse);
      }
    });

    test('at its edge that shows as soon as from its beginning', () {
      final sign = LiveSign(null);
      double grows(double now) => 36 + (now / 6).floorToDouble() * 6;
      expect(
        watchList(sign, grows, ahead: 1000, seconds: 200),
        inInclusiveRange(60, 75),
      );
      expect(sign.isLive, isTrue);
    });

    test('a film that is being made is neither', () {
      final sign = LiveSign(null);
      expect(watchList(sign, (now) => 60 + now * 3, seconds: 300), isNull);
      expect(sign.knowsLength, isFalse);
      // Its last line comes with its last part.
      final found = watchList(
        sign,
        (_) => 966,
        from: 302,
        seconds: 10,
        isWhole: (_) => true,
      );
      expect(found, 302);
      expect(sign.isLive, isFalse);
      expect(sign.knowsLength, isTrue);
      expect(sign.stoodAt, 966);
    });

    test('nor one whose maker waits for its viewer in the end', () {
      // Known, and left so: with only 30 seconds it is called live after four
      // minutes. The playlist is fetched once for each part, so the first rush
      // isn't seen, and 18 seconds of the rest are too few.
      for (final ahead in [60, 120, 180]) {
        final sign = LiveSign(null);
        double made(double now) {
          final there = 10 + min(2.5 * now, now + ahead);
          return (there / 6).floorToDouble() * 6;
        }

        watchList(sign, made, seconds: 900);
        expect(sign.isLive, isNull, reason: '$ahead ahead');
        expect(sign.knowsLength, isFalse);
      }
    });

    test('one that is whole at the open needs nothing of this', () {
      final sign = LiveSign(null);
      expect(watchList(sign, (_) => 20, isWhole: (_) => true), 0);
      expect(sign.isLive, isFalse);
      expect(sign.knowsLength, isTrue);
      expect(sign.stoodAt, isNull, reason: 'mpv says it');
    });

    test('mpv\'s own word for its length counts for nothing', () {
      // An EVENT playlist has a length for FFmpeg: that of the open.
      final sign = LiveSign(null)
        ..look(
          at: 0,
          duration: 3600,
          readTo: 30,
          bufferEnd: 30,
          isInParts: true,
          list: const PlaylistFacts(
            first: 0,
            length: 3600,
            target: 6,
            isWhole: false,
            fetches: 1,
          ),
        );
      expect(sign.isLive, isNull);
      expect(sign.knowsLength, isFalse);
    });

    test('what the source says counts more', () {
      final film = LiveSign(false);
      watchList(film, (_) => 36, first: 100, dropsAt: 6);
      expect(film.isLive, isFalse);
      expect(film.isOpenEnded, isFalse);
    });
  });

  group('a playlist that keeps its first part', () {
    /// When it is found to be live, if it is, in seconds. Its parts of [part]
    /// seconds come [pace] times as fast as time passes, and up to [late] later.
    /// FFmpeg asks again so long after a new part as that one is, and half a
    /// [target] after an answer without one. With [asks] the playlist can be asked.
    double? isFound(
      Random random, {
      required bool asks,
      required double part,
      required double target,
      double pace = 1,
      double late = 0.5,
    }) {
      final sign = LiveSign(null);
      final phase = random.nextDouble() * part;
      final comes = [
        for (var at = phase; at < 250; at += part / pace)
          at + random.nextDouble() * late,
      ];
      var (parts, fetches, next) = (5, 1, part);
      for (var now = 0.0; now < 240; now += 0.25) {
        if (now >= next) {
          final there = 5 + comes.where((at) => at <= now).length;
          next = now + random.nextDouble() / 10;
          next += there > parts ? part : target / 2;
          parts = there;
          fetches++;
        }
        final end = parts * part;
        sign.look(
          at: (now * 1e6).round(),
          duration: end,
          readTo: end,
          bufferEnd: end,
          isInParts: true,
          list: asks
              ? PlaylistFacts(
                  first: 0,
                  length: end,
                  target: target,
                  isWhole: false,
                  fetches: fetches,
                )
              : null,
        );
        if (sign.isLive ?? false) return now;
      }
      return null;
    }

    // With today's libraries of others mpv can't ask the playlist.
    for (final asks in [true, false]) {
      final how = asks ? 'that can be asked' : 'that says nothing';

      test('$how is found, whatever its parts are', () {
        final random = Random(1);
        for (final (part, target) in [
          (2.0, 2.0),
          (2.0, 10.0),
          (4.0, 6.0),
          (5.76, 6.0),
          (6.0, 6.0),
          (6.0, 10.0),
          (10.0, 10.0),
        ]) {
          final times = [
            for (var i = 0; i < 40; i++)
              isFound(random, asks: asks, part: part, target: target) ?? 999,
          ]..sort();
          final reason = '$part of $target: $times';
          expect(times.first, greaterThan(max(59, 10 * part)), reason: reason);
          expect(times[20], lessThan(170), reason: reason);
          expect(times.last, lessThan(240), reason: reason);
        }
      });

      test('$how is no channel if its parts come slower or faster', () {
        final random = Random(1);
        for (final (part, target) in [
          (2.0, 2.0),
          (4.0, 6.0),
          (6.0, 6.0),
          (10.0, 10.0),
        ]) {
          for (final pace in [0.7, 0.8, 1.2, 1.4, 3.0]) {
            for (var i = 0; i < 20; i++) {
              expect(
                isFound(
                  random,
                  asks: asks,
                  part: part,
                  target: target,
                  pace: pace,
                ),
                isNull,
                reason: '$part of $target at $pace',
              );
            }
          }
        }
      });
    }
  });

  group('what a playlist says', () {
    test('is read as FFmpeg writes it', () {
      final facts = PlaylistFacts.of(
        'index=2 first=1234 parts=6 length=36.036 target=7.000 ends=0 '
        'dropped=1 left=4 fetches=3',
      )!;
      expect(facts.index, 2);
      expect(facts.first, 1234);
      expect(facts.length, 36.036);
      expect(facts.target, 7);
      expect(facts.isWhole, isFalse);
      expect(facts.hasDropped, isTrue);
      expect(facts.left, 4);
      expect(facts.fetches, 3);
      final whole = PlaylistFacts.of(
        'index=2 first=1234 parts=6 length=36.036 target=7.000 ends=1 '
        'dropped=0 left=1 fetches=3',
      )!;
      expect(whole.isWhole, isTrue);
      expect(whole.hasDropped, isFalse);
    });

    test('is nothing where it is something else', () {
      for (final value in [
        null,
        '',
        3,
        'a film',
        'first= fetches=',
        'first=1',
      ]) {
        expect(PlaylistFacts.of(value), isNull, reason: '$value');
      }
      final odd = PlaylistFacts.of('first=0 length=nan target=-1 fetches=1')!;
      expect(odd.length, 0);
      expect(odd.target, 0);
      expect(odd.isWhole, isFalse);
    });
  });
}
