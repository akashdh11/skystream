import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

/// Our mpv notices by itself when a connection has died without a sign of it.
/// Any other waits for as long as the engine lets it.
void main() {
  group('on a real mpv, a server over HTTP', skip: skipWithoutFilms, () {
    late Directory films;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_quiet');
      await makeFilms(films.path);
    });
    tearDownAll(() => films.delete(recursive: true));

    /// The first [count] requests for one of [paths] are lost.
    bool Function(String path) first(Set<String> paths, [int count = 1]) {
      var left = count;
      return (path) => paths.contains(path) && left-- > 0;
    }

    const ways = [
      ('/film.mp4', '/film.mp4'),
      ('/hls/film.m3u8', '/hls/film.m3u8'),
      ('/hls/film.m3u8', '/hls/0.ts'),
      ('/dash/film.mpd', '/dash/film.mpd'),
      ('/dash/film.mpd', '/dash/init0.mp4'),
    ];

    test(
      'that forgets the first request costs a few seconds',
      timeout: inRealTime,
      () async {
        await Future.wait([
          for (final (path, lost) in ways)
            for (final sendsHead in [false, true])
              () async {
                final it = await evening(films);
                final isLost = first({lost});
                if (sendsHead) {
                  it.server.silentAfter = (path) => isLost(path) ? 0 : null;
                } else {
                  it.server.forgets = isLost;
                }
                await it.open(path);
                await it.until('it plays', () => it.position > 1, atMost: 15);
                final why = '$lost, sends its head: $sendsHead, $it';
                expect(it.clock.elapsed.inSeconds, lessThan(10), reason: why);
                expect(it.told, isEmpty, reason: why);
                expect(it.leftOut, isEmpty, reason: why);
                await it.end();
              }(),
        ]);
      },
    );

    test(
      'that takes twelve seconds for each answer is waited for, and gets no '
      'more than two requests beside the first',
      timeout: inRealTime,
      () async {
        final it = await evening(films, delay: const Duration(seconds: 12));
        await it.open('/film.mp4');
        await it.until('it plays', () => it.position > 1, atMost: 20);
        expect(it.clock.elapsed.inSeconds, lessThan(17), reason: '$it');
        expect(it.server.asked, hasLength(lessThanOrEqualTo(3)));
        expect(it.told, isEmpty, reason: '$it');
        await it.end();
      },
    );

    test(
      'that falls silent again and again costs a few seconds each time, and no '
      'film',
      timeout: inRealTime,
      () async {
        await Future.wait([
          for (final path in ['/film.mp4', '/hls/film.m3u8'])
            () async {
              final it = await evening(films);
              final parts = {'/hls/8.ts', '/hls/12.ts', '/hls/13.ts'};
              // Six seconds of the one each time, and a piece of three parts of
              // the other.
              it.server.silentAfter = (path) => switch (path) {
                '/film.mp4' => 7 << 20,
                _ when parts.remove(path) => 4000,
                _ => null,
              };
              await it.open(path);
              await it.until('it plays on', () => it.position > 40, atMost: 75);
              expect(it.stoodFor, lessThan(6), reason: '$path $it');
              expect(
                it.told.where((failure) => !failure.recoverable),
                isEmpty,
                reason: '$path $it',
              );
              expect(it.leftOut, isEmpty, reason: '$path $it');
              expect(it.leaps, isEmpty, reason: '$path $it');
              await it.end();
            }(),
        ]);
      },
    );

    // It still counts the connection that is silent, so it refuses the second one.
    test(
      'that takes one connection, and falls silent on each, costs a few seconds '
      'each time',
      timeout: inRealTime,
      () async {
        await Future.wait([
          for (final (says, isSentOn, atMost) in [
            ('503 Service Unavailable', false, 4),
            ('429 Too Many Requests', false, 4),
            ('509 Bandwidth Limit Exceeded', false, 4),
            // The link may also have run out for all but the first connection, so
            // it is asked twice.
            ('403 Forbidden', false, 9),
            (null, false, 4),
            (null, true, 4),
          ])
            () async {
              final it = await evening(films);
              final other = FilmServer(films.path);
              await other.comeBack();
              addTearDown(other.goAway);
              if (isSentOn) _sendsOn(it.server, other);
              _takesOne(
                isSentOn ? other : it.server,
                File('${films.path}/film.mp4'),
                says: says,
                sends: (_) => 7 << 20,
                endsFirst: says?.startsWith('403') ?? false,
              );
              await it.open('/film.mp4');
              await it.until('it plays on', () => it.position > 40, atMost: 75);
              final why = '$says, sent on: $isSentOn, $it';
              expect(it.longestStand, lessThan(atMost), reason: why);
              expect(
                it.told.where((failure) => !failure.recoverable),
                isEmpty,
                reason: why,
              );
              expect(it.leaps, isEmpty, reason: why);
              // For each silence the second one, one or two that come too early,
              // and the one that it takes.
              expect(it.server.asked, hasLength(lessThan(40)), reason: why);
              await it.end();
            }(),
        ]);
      },
    );

    test(
      'that refuses a second request is left alone as long as it may be slow',
      timeout: inRealTime,
      () async {
        const busy = '503 Service Unavailable';
        const some = 7 << 20;
        await Future.wait([
          for (final (what, says, sends, pause, asked) in [
            // Nobody asks again for a film that is being opened.
            ('a late first byte', busy, 0, 12, 3),
            ('a late first byte, hangs up', null, 0, 12, 3),
            ('a pause in its first bytes', busy, 300, 7, 2),
            ('a pause in its first bytes, hangs up', null, 300, 7, 2),
            // The film is open, and the server says something else with that.
            ('a link for one request', '403 Forbidden', some, 12, 3),
            ('has enough of us', '$busy\r\nRetry-After: 30', some, 12, 3),
          ])
            () async {
              final it = await evening(films);
              _takesOne(
                it.server,
                File('${films.path}/film.mp4'),
                says: says,
                sends: (_) => sends,
                goesOnAfter: Duration(seconds: pause),
              );
              await it.open('/film.mp4', budget: farAhead);
              await it.until('it plays on', () => it.position > 20, atMost: 45);
              final why = '$what: $it';
              expect(it.server.asked, hasLength(asked), reason: why);
              expect(it.told, isEmpty, reason: why);
              await it.end();
            }(),
          // It may be the link that has run out, or only the one who sends us on.
          for (final (says, isSentOn) in [
            ('403 Forbidden', false),
            (busy, true),
          ])
            () async {
              final it = await evening(films);
              final other = FilmServer(films.path);
              await other.comeBack();
              addTearDown(other.goAway);
              if (isSentOn) _sendsOn(it.server, other, says: says);
              final answers = _takesOne(
                isSentOn ? other : it.server,
                File('${films.path}/film.mp4'),
                says: says,
                sends: (_) => some,
                endsFirst: !isSentOn,
                goesOnAfter: const Duration(seconds: 8),
              );
              await it.open('/film.mp4', budget: farAhead);
              await it.until('it plays on', () => it.position > 20, atMost: 45);
              final why = '$says, sent on: $isSentOn, $it';
              expect(answers(), isSentOn ? 1 : 2, reason: why);
              expect(it.told, isEmpty, reason: why);
              await it.end();
            }(),
        ]);
      },
    );

    test(
      'that needs seven seconds for a part, and none for a piece of it, is not '
      'asked again and again',
      timeout: inRealTime,
      () async {
        await Future.wait([
          for (final (path, slow) in [
            ('/film.mp4', '/film.mp4'),
            ('/hls/film.m3u8', '/hls/0.ts'),
          ])
            () async {
              final it = await evening(films);
              it.server.takes = (request) async {
                final range = request.headers.value('range') ?? '';
                final isPiece = RegExp(r'^bytes=(\d+)-\1$').hasMatch(range);
                if (request.uri.path == slow && !isPiece) {
                  await Future<void>.delayed(const Duration(seconds: 7));
                }
                return false;
              };
              await it.open(path);
              await it.until('it plays', () => it.position > 1, atMost: 20);
              expect(it.clock.elapsed.inSeconds, lessThan(11), reason: '$it');
              expect(
                it.server.asked.where((path) => path == slow),
                hasLength(2),
                reason: '$it',
              );
              expect(it.told, isEmpty, reason: '$it');
              await it.end();
            }(),
        ]);
      },
    );

    test(
      'that is slow and ends a connection for the next one is left alone after '
      'one try',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        HttpRequest? open;
        it.server.takes = (request) async {
          final older = open;
          open = request;
          if (older != null) {
            final line = await older.response.detachSocket(writeHeaders: false);
            line.destroy();
          }
          await Future<void>.delayed(const Duration(seconds: 7));
          if (!identical(open, request)) return true;
          open = null;
          return false;
        };
        await it.open('/film.mp4');
        await it.until('it plays', () => it.position > 1, atMost: 25);
        expect(it.server.asked, hasLength(3), reason: '$it');
        expect(it.told, isEmpty, reason: '$it');
        await it.end();
      },
    );

    test(
      'that sends in bursts, six seconds and a half apart, is doubted once',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        final film = File('${films.path}/film.mp4');
        final length = film.lengthSync();
        final clock = Stopwatch()..start();
        it.server.takes = (request) async {
          final range = RegExp(r'^bytes=(\d+)-')
              .firstMatch(request.headers.value('range') ?? '');
          var at = int.parse(range?[1] ?? '0');
          final late = it.server.asked.length > 1 ? 300 : 0;
          await _sendOver(
            request,
            '206 Partial Content\r\n'
            'Content-Range: bytes $at-${length - 1}/$length\r\n'
            'Content-Length: ${length - at}',
            () {
              final bursts = (clock.elapsedMilliseconds - late) ~/ 6500;
              final from = at;
              at = max(at, min(length, (12 << 20) + (8 << 20) * bursts));
              return at == from ? null : film.openRead(from, at);
            },
            isOver: () => at == length,
          );
          return true;
        };
        await it.open('/film.mp4', budget: farAhead);
        await it.until('it plays on', () => it.position > 40, atMost: 60);
        expect(it.stoodFor, lessThan(1), reason: '$it');
        expect(it.server.asked, hasLength(2), reason: '$it');
        expect(it.told, isEmpty, reason: '$it');
        await it.end();
      },
    );

    test(
      'that sends a thousand bytes for each request is lost, and lets a jump go '
      'on once it sends more',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        await it.open('/film.mp4');
        await it.until('it plays', () => it.position > 1);
        it.server.silentAfter = (_) => 1000;
        await it.engine.seekTo(const Duration(seconds: 60));
        await it.until('it is told', () => it.told.isNotEmpty, atMost: 15);
        expect(it.told.last.recoverable, isTrue, reason: '$it');
        await it.engine.seekTo(const Duration(seconds: 90));
        await Future<void>.delayed(const Duration(seconds: 8));
        it.server.silentAfter = (_) => null;
        await it.until('it is there', () => it.position > 91, atMost: 15);
        it.server.silentAfter = (_) => 1000;
        await it.engine.seekTo(const Duration(seconds: 30));
        await it.until('it is over', () => it.isOver, atMost: 100);
        expect(it.told.last.kind, FailureKind.network, reason: '$it');
        await it.end();
      },
    );

    test(
      'that sends three hundred thousand for each request is lost, too',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        final isFirst = first({'/film.mp4'});
        it.server.silentAfter = (path) => isFirst(path) ? 12 << 20 : 300000;
        await it.open('/film.mp4');
        await it.until('it is over', () => it.isOver, atMost: 130);
        expect(it.told.first.recoverable, isTrue, reason: '$it');
        expect(it.told.last.kind, FailureKind.network, reason: '$it');
        await it.end();
      },
    );

    test(
      'that falls silent once is asked again over IPv6, if that is all it has',
      timeout: inRealTime,
      () async {
        final it = await evening(films, isOnBoth: true);
        it.server.refusesOver = InternetAddressType.IPv4;
        final isFirst = first({'/film.mp4'});
        it.server.silentAfter = (path) => isFirst(path) ? 30 << 20 : null;
        await it.open('/film.mp4', budget: farAhead);
        await it.until('it plays on', () => it.position > 20, atMost: 40);
        expect(it.server.refusedAt, isEmpty, reason: '$it');
        expect(it.told, isEmpty, reason: '$it');
        await it.end();
      },
    );

    test(
      'that says it knows ranges, and sends all of a film for each, may pause',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        final film = File('${films.path}/film.mp4');
        final length = film.lengthSync();
        it.server.takes = (request) async {
          final clock = Stopwatch()..start();
          var at = 0;
          await _sendOver(
            request,
            '200 OK\r\nAccept-Ranges: bytes\r\nContent-Length: $length',
            () {
              final from = at;
              at = clock.elapsedMilliseconds < 12000 ? 30 << 20 : length;
              return at == from ? null : film.openRead(from, at);
            },
            isOver: () => at == length,
          );
          return true;
        };
        await it.open('/film.mp4', budget: farAhead);
        await it.until('it plays on', () => it.position > 40, atMost: 60);
        expect(it.stoodFor, 0, reason: '$it');
        expect(it.told, isEmpty, reason: '$it');
        await it.end();
      },
    );

    test(
      'of a channel may pause for six seconds, whatever it says of ranges',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        final channel = File('${films.path}/channel.ts').readAsBytesSync();
        final second = channel.length ~/ 120 ~/ 188 * 188;
        final clock = Stopwatch()..start();
        it.server.takes = (request) async {
          var at = 0;
          // Ten seconds are there at once, then it goes by the clock.
          await _sendOver(
            request,
            '200 OK\r\nContent-Type: video/mp2t\r\nAccept-Ranges: bytes',
            () {
              final now = clock.elapsedMilliseconds;
              final from = at;
              if (now < 12000 || now > 18500) {
                at = min(channel.length, (now ~/ 1000 + 10) * second);
              }
              return at == from
                  ? null
                  : Stream.value(channel.sublist(from, at));
            },
            isOver: () => at == channel.length,
          );
          return true;
        };
        await it.open('/channel', isLive: true);
        await it.until('it plays on', () => it.position > 25, atMost: 45);
        expect(it.server.asked, hasLength(1), reason: '$it');
        expect(it.told, isEmpty, reason: '$it');
        await it.end();
      },
    );
  });
}

/// [server] has one connection for [film], and counts it for a moment after it is
/// gone. A request beside it gets the status [says], or is hung up on without one.
///
/// The connection falls silent after as many bytes as [sends] says for the nth
/// answer, and [goesOnAfter] so long, or never. The first one ends there if it
/// [endsFirst]. Tells how many answers it has begun.
int Function() _takesOne(
  FilmServer server,
  File film, {
  required String? says,
  required int Function(int nth) sends,
  Duration? goesOnAfter,
  bool endsFirst = false,
}) {
  final length = film.lengthSync();
  var isTaken = false;
  var answers = 0;
  server.takes = (request) async {
    if (isTaken) {
      final line = await request.response.detachSocket(writeHeaders: false);
      if (says != null) {
        line.write('HTTP/1.1 $says\r\nContent-Length: 0\r\n\r\n');
        await line.flush();
      }
      line.destroy();
      return true;
    }
    isTaken = true;
    final range = RegExp(r'^bytes=(\d+)-')
        .firstMatch(request.headers.value('range') ?? '');
    final from = int.parse(range?[1] ?? '0');
    final nth = answers++;
    final most = min(length, from + sends(nth));
    final clock = Stopwatch()..start();
    var at = from;
    await _sendOver(
      request,
      '206 Partial Content\r\n'
      'Content-Range: bytes $from-${length - 1}/$length\r\n'
      'Content-Length: ${length - from}',
      () {
        final since = at;
        final goesOn = goesOnAfter != null && clock.elapsed > goesOnAfter;
        at = goesOn ? length : most;
        return at == since ? null : film.openRead(since, at);
      },
      isOver: () => at == length || (endsFirst && nth == 0 && at == most),
      saysAtOnce: most > from,
    );
    if (!endsFirst || nth > 0) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    isTaken = false;
    return true;
  };
  return () => answers;
}

/// [server] sends whoever asks it on to [other]: each time, or if it [says] a status
/// for the others, only the first.
void _sendsOn(FilmServer server, FilmServer other, {String? says}) {
  server.takes = (request) async {
    if (says != null && server.asked.length > 1) {
      request.response.statusCode = int.parse(says.split(' ').first);
      await request.response.close();
      return true;
    }
    await request.response.redirect(other.address.resolve(request.uri.path));
    return true;
  };
}

/// Answers with [head], and then with what [next] has at the time, until it
/// [isOver] or nobody listens any more. Unless it [saysAtOnce], the head comes with
/// the first of that.
Future<void> _sendOver(
  HttpRequest request,
  String head,
  Stream<List<int>>? Function() next, {
  required bool Function() isOver,
  bool saysAtOnce = true,
}) async {
  final line = await request.response.detachSocket(writeHeaders: false);
  var isGone = false;
  void leave([Object? _]) => isGone = true;
  line.listen((_) {}, onDone: leave, onError: leave);
  unawaited(line.done.then(leave, onError: leave));
  var hasSaid = false;
  void say() {
    if (!hasSaid) line.write('HTTP/1.1 $head\r\n\r\n');
    hasSaid = true;
  }

  if (saysAtOnce) say();
  while (!isGone && !isOver()) {
    if (next() case final some?) {
      say();
      await line.addStream(some);
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  line.destroy();
}
