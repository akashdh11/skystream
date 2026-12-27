import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_mpv/src/engine/playlist_facts.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

// What our own FFmpeg and mpv do with a playlist and others don't. Each patch in
// tool/patches that names this file has its test here. A library without them
// fails here, so that a new version of either can't lose one unseen.
void main() {
  group('on a real mpv, a playlist', skip: skipWithoutFilms, () {
    late Directory films;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_lists');
      await makeFilms(films.path);
    });
    tearDownAll(() => films.delete(recursive: true));

    /// Opens [uri], and waits for its first picture.
    Future<Evening> play(
      String uri, {
      Duration? start,
      BufferBudget? budget,
    }) async {
      final it = await evening(films);
      await (budget == null
          ? it.open(uri, start: start)
          : it.open(uri, start: start, budget: budget));
      await it.until(
        'it plays',
        () => it.isOver || it.engine.current.state == PlaybackState.ready,
        atMost: 30,
      );
      return it;
    }

    test('may have something before its first line', () async {
      final server = await _Lists.open(films.path);
      await Future.wait([
        for (final before in [
          '\uFEFF',
          '\n\r\n',
          '\uFEFF\n \n',
          '  \t',
          '',
        ]) ...[
          () async {
            final it = await play(server.add(before + _film()));
            expect(it.told, isEmpty, reason: '$it');
            expect(it.engine.current.duration.inSeconds, 120);
          }(),
          () async {
            final list = server.add(before + _film());
            final it = await play(
              server.add('$before#EXTM3U\n${_quality(list, 90)}'),
            );
            expect(it.told, isEmpty, reason: '$it');
            expect(it.engine.current.duration.inSeconds, 120);
          }(),
        ],
      ]);
    });

    test('is none without that line, however much comes before', () async {
      final server = await _Lists.open(films.path);
      await Future.wait([
        for (final text in [
          '\n' * 5000,
          '<html></html>\n${_film()}',
          '\uFEFF',
          '',
        ])
          () async {
            final it = await play(server.add(text));
            expect(it.engine.current.state, PlaybackState.failed);
            expect(it.told.single.recoverable, isFalse);
          }(),
      ]);
    });

    test('leads to no file of this computer', () async {
      final server = await _Lists.open(films.path);
      await Future.wait([
        for (final folder in ['file://${films.path}', films.path])
          () async {
            final it = await play(
              server.add(_film().replaceAll('/hls/', '$folder/hls/')),
            );
            expect(
              it.engine.current.state,
              PlaybackState.failed,
              reason: '$it',
            );
          }(),
      ]);
    });

    test('has the playlists it names fetched side by side', () async {
      final server = await _Lists.open(films.path);
      server.delay = const Duration(milliseconds: 400);
      final lists = [for (var i = 0; i < 12; i++) server.add(_film())];
      final clock = Stopwatch()..start();
      final it = await play(
        server.add(
          [
            '#EXTM3U',
            for (final (i, list) in lists.indexed) _quality(list, 90 + 90 * i),
          ].join('\n'),
        ),
      );
      expect(it.told, isEmpty, reason: '$it');
      // One after the other they alone took five seconds.
      expect(clock.elapsed.inMilliseconds, lessThan(4500), reason: '$it');
      expect(server.most, 6);
      for (final list in lists) {
        expect(server.asked.where(list.endsWith), hasLength(1));
      }
      expect(it.engine.current.duration.inSeconds, 120);
      await it.until('it goes on', () => it.position > 3);
    });

    test('has all it names, though its server answers two at a time', () async {
      final server = await _Lists.open(films.path);
      server
        ..delay = const Duration(milliseconds: 200)
        ..atMost = 2;
      final lists = [for (var i = 0; i < 8; i++) server.add(_film())];
      final it = await play(
        server.add(
          [
            '#EXTM3U',
            for (final (i, list) in lists.indexed) _quality(list, 90 + 90 * i),
          ].join('\n'),
        ),
      );
      expect(server.refused, greaterThan(0));
      expect(it.told, isEmpty, reason: '$it');
      final bitrates = it.engine.tracks
          .where((track) => track.ref.type == TrackType.video)
          .map((track) => track.bitrate);
      expect(bitrates.toSet(), {for (var i = 1; i < 9; i++) 90000 * i});
      // Whoever was refused is asked for once more, and nobody else.
      expect(
        server.asked.where((path) => lists.any((list) => list.endsWith(path))),
        hasLength(lists.length + server.refused),
      );
    });

    test('waits only once for a server that never answers', () async {
      final server = await _Lists.open(films.path);
      final silent = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(silent.close);
      var calls = 0;
      silent.listen((socket) {
        calls++;
        // Long enough to be no refusal.
        Timer(const Duration(seconds: 4), socket.destroy);
      });
      final gone = 'http://127.0.0.1:${silent.port}';
      final clock = Stopwatch()..start();
      final it = await play(
        server.add(
          [
            '#EXTM3U',
            _quality(server.add(_film()), 90),
            for (var i = 2; i < 7; i++) _quality('$gone/$i.m3u8', 90 * i),
          ].join('\n'),
        ),
      );
      expect(it.told, isEmpty, reason: '$it');
      // One after the other they would take twenty seconds.
      expect(clock.elapsed.inSeconds, lessThan(10), reason: '$it');
      expect(calls, 5, reason: 'none was asked for once more');
    });

    test('plays though one that it names is refused', () async {
      final server = await _Lists.open(films.path);
      final it = await play(
        server.add(
          [
            '#EXTM3U',
            _quality('/none.m3u8', 180),
            _quality(server.add(_film()), 90),
            _quality('/none-either.m3u8', 360),
          ].join('\n'),
        ),
      );
      expect(it.told, isEmpty, reason: '$it');
      await it.until('it goes on', () => it.position > 3);
      expect(it.engine.current.duration.inSeconds, 120);
    });

    // It may not, but some do, and the film's reader takes them.
    test('plays though one that it names only names more of them', () async {
      final server = await _Lists.open(films.path);
      final others = [for (var i = 0; i < 8; i++) server.add(_film())];
      final more = server.add(
        [
          '#EXTM3U',
          for (final (i, film) in others.indexed) _quality(film, 90 * (i + 2)),
        ].join('\n'),
      );
      final last = server.add(_film());
      final it = await play(
        server.add(
          ['#EXTM3U', _quality(more, 180), _quality(last, 90)].join('\n'),
        ),
      );
      expect(it.told, isEmpty, reason: '$it');
      await it.until('it goes on', () => it.position > 3);
      expect(it.engine.current.duration.inSeconds, 120);
      // FFmpeg takes no playlist like that for a quality, and asks once more.
      expect(server.asked.where(more.endsWith), hasLength(2));
      expect(server.asked.where(last.endsWith), hasLength(1));
      expect(server.asked.where((path) => others.any(path.endsWith)), isEmpty);
    });

    // As a trailer or an advertisement before a film that has one. It ended the app.
    test('may have a key that only later parts are for', () async {
      final server = await _Lists.open(films.path);
      final key = server.add('0123456789abcdef');
      final film = _film().split('#EXTINF');
      film[5] += '#EXT-X-KEY:METHOD=SAMPLE-AES,URI="$key"\n';
      final it = await play(server.add(film.join('#EXTINF')));
      expect(it.told, isEmpty, reason: '$it');
      // These parts have no such key, so what is shown of them says nothing.
      await it.until('it has read them', () => it.isOver || it.position > 14);
      expect(server.asked, contains(endsWith('/hls/8.ts')));
    });

    test('that begins at zero has its first part fetched once', () async {
      for (final isWhole in [true, false]) {
        final server = await _Lists.open(films.path);
        final it = await play(
          server.add(_film(isWhole: isWhole)),
          start: Duration.zero,
        );
        expect(it.position, lessThan(2));
        final parts = server.asked.where((path) => path.endsWith('.ts'));
        expect(parts.where((path) => path == '/hls/0.ts'), hasLength(1));
        // Nor anything of its end.
        expect(parts, isNot(contains('/hls/57.ts')), reason: 'whole: $isWhole');
        expect(it.told, isEmpty, reason: '$it');
      }
    });

    test('looks for its parts where it was sent to', () async {
      final server = await _Lists.open(films.path);
      final other = await _Lists.open(films.path);
      // Its parts are named without a server, so they are the other's.
      String sent(String text) => server.sendTo(other.add(text), other);
      await Future.wait([
        for (var i = 0; i < 6; i++)
          () async {
            final it = await play(
              i.isEven
                  ? sent(_film())
                  : server.add(
                      [
                        '#EXTM3U',
                        for (var i = 1; i < 5; i++)
                          _quality(sent(_film()), 90 * i),
                      ].join('\n'),
                    ),
            );
            expect(it.told, isEmpty, reason: '$it');
            await it.until('it goes on', () => it.position > 2);
          }(),
      ]);
      expect(server.asked.where((path) => path.endsWith('.ts')), isEmpty);
      expect(other.asked.where((path) => path.endsWith('.ts')), isNotEmpty);
    });

    test('may count its parts from another number in each quality', () async {
      final server = await _Lists.open(films.path);
      final it = await play(
        server.add(
          [
            '#EXTM3U',
            for (final (height, number) in [(90, 1000), (180, 0), (360, 500)])
              _quality(
                server.add(_film(isWhole: false, number: number)),
                height,
              ),
          ].join('\n'),
        ),
        start: Duration.zero,
      );
      final told = <PlayerSnapshot>[];
      it.engine.snapshots.listen(told.add);
      for (final quality in [
        for (final track in it.engine.tracks)
          if (track.ref.type == TrackType.video) track.ref,
      ]) {
        final at = it.position;
        await it.engine.selectTrack(quality);
        await it.until('it goes on', () => it.position > at + 4);
        // Nobody has taken it for a channel, and gone to its edge.
        expect(it.position, lessThan(at + 8), reason: '$it');
      }
      expect(told.map((now) => now.isLive), everyElement(isFalse));
      expect(it.told, isEmpty, reason: '$it');
    });

    test('says what it is', () async {
      final server = await _Lists.open(films.path);
      Future<PlaylistFacts> facts(String text) async {
        final it = await play(server.add(text));
        expect(it.told, isEmpty, reason: '$it');
        final value = await it.client.getProperty(PlaylistFacts.property);
        return PlaylistFacts.of(value) ?? fail('It says $value\n$it');
      }

      final [film, unfinished, channel, second] = await Future.wait([
        facts(_film()),
        facts(_film(isWhole: false)),
        facts(_film(first: 7, count: 6, isWhole: false)),
        // The one that plays, and not the first one.
        facts(
          '#EXTM3U\n${_quality('/none.m3u8', 90)}\n'
          '${_quality(server.add(_film(isWhole: false)), 180)}',
        ),
      ]);
      expect(film.isWhole, isTrue);
      expect(film.length, 120);
      expect(film.target, 2);
      expect((unfinished.isWhole, unfinished.first), (false, 0));
      expect(unfinished.length, 120);
      expect((channel.isWhole, channel.first), (false, 7));
      expect(channel.length, 12);
      expect([film, channel, second].map((list) => list.index), [0, 0, 1]);
    });

    test('of a channel shows with its next part that it is one', () async {
      final server = await _Lists.open(films.path);
      await Future.wait([
        for (final start in [null, Duration.zero, const Duration(minutes: 30)])
          () async {
            final it = await play(server.addChannel(), start: start);
            // It says so together with where one can go in it.
            await it.until('it is live', () {
              final now = it.engine.current;
              expect(now.duration, Duration.zero);
              if (now.isLive) expect(now.isSeekable, isTrue);
              return now.isLive;
            }, atMost: 8);
            expect(it.told, isEmpty, reason: '$it');
            final now = it.engine.current;
            expect(now.duration, Duration.zero);
            expect(now.isSeekable, isTrue);
            // At its edge, and not at the oldest part it has.
            expect(now.liveOffset!.inSeconds, lessThan(9), reason: '$start');
            final at = it.position;
            await it.until('it goes on', () => it.position > at + 5);
            expect(it.told, isEmpty, reason: '$it');
          }(),
      ]);
    });

    test(
      'of a film without its last line soon has a length',
      timeout: inRealTime,
      () async {
        final server = await _Lists.open(films.path);
        await Future.wait([
          for (final (start, budget, number, named) in [
            (Duration.zero, null, 0, 2.0),
            (const Duration(seconds: 40), null, 0, 2.0),
            // What the playlist says doesn't wait until all that has played.
            (Duration.zero, _large, 0, 2.0),
            // Not every film counts its parts from zero.
            (Duration.zero, null, 5, 2.0),
            (const Duration(seconds: 40), null, 5, 2.0),
            // Nor is each part as long as its playlist says.
            (Duration.zero, null, 0, 2.1),
            (const Duration(seconds: 40), null, 0, 2.1),
          ])
            () async {
              final it = await play(
                server.add(_film(isWhole: false, number: number, named: named)),
                start: start,
                budget: budget,
              );
              expect(it.position, closeTo(start.inSeconds, 2), reason: '$it');
              expect(it.engine.current.duration, Duration.zero);
              await it.until(
                'it has a length',
                () => it.engine.current.duration > Duration.zero,
                atMost: 25,
              );
              // Long before mpv has read all of it.
              expect(it.position, lessThan(start.inSeconds + 25));
              final length = (60 * named).round();
              expect(it.engine.current.duration.inSeconds, length);
              expect(it.engine.current.isLive, isFalse);
              expect(it.engine.current.isSeekable, isTrue);
              await it.engine.seekTo(const Duration(seconds: 100));
              await it.until('it is there', () => it.position > 101);
              expect(it.engine.current.duration.inSeconds, length);
              await it.engine.seekTo(const Duration(seconds: 116));
              await it.until('it is over', () => it.isOver, atMost: 20);
              expect(it.told, isEmpty, reason: '$it');
              expect(it.engine.current.state, PlaybackState.ended);
            }(),
        ]);
      },
    );

    test('of a film in the making can be gone back and forward in', () async {
      final server = await _Lists.open(films.path);
      await Future.wait([
        for (final start in [
          Duration.zero,
          const Duration(seconds: 20),
          // More than there is of it.
          const Duration(minutes: 30),
        ])
          () async {
            final it = await play(server.addMaking(), start: start);
            PlayerSnapshot now() => it.engine.current;
            expect(now().isSeekable, isTrue, reason: '$start: $it');
            expect(now().seekableStart, Duration.zero);
            expect(now().seekableEnd!.inSeconds, inInclusiveRange(37, 60));
            if (start > const Duration(minutes: 1)) {
              await it.until('it is near its end', () => it.position > 34);
            } else {
              expect(it.position, closeTo(start.inSeconds, 2), reason: '$it');
            }
            final end = now().seekableEnd!;
            await it.engine.seekTo(const Duration(hours: 1));
            await it.until(
              'it goes on from its last part',
              () => it.position > end.inSeconds + 3,
              atMost: 20,
            );
            expect(it.position, lessThan(end.inSeconds + 25), reason: '$it');
            await it.engine.seekTo(const Duration(seconds: 10));
            await it.until(
              'it is back',
              () => it.position > 11 && it.position < 20,
            );
            expect(now().isLive, isFalse);
            expect(it.told, isEmpty, reason: '$it');
          }(),
      ]);
    }, timeout: inRealTime);

    test(
      'that has all its parts is live as long as it grows',
      timeout: inRealTime,
      () async {
        final server = await _Lists.open(films.path);
        final it = await play(server.addEvent(), start: Duration.zero);
        final told = <PlayerSnapshot>[];
        it.engine.snapshots.listen(told.add);
        expect(it.position, lessThan(2));
        await it.until(
          'it is live',
          () => it.engine.current.isLive,
          atMost: 100,
        );
        expect({for (final now in told) now.duration}, {Duration.zero});
        expect(it.position, inInclusiveRange(55, 95));
        expect(it.told, isEmpty, reason: '$it');
      },
    );
  });
}

const _large = BufferBudget(
  maxBytes: 64 << 20,
  minBuffer: Duration(seconds: 15),
  maxBuffer: Duration(seconds: 50),
  startBuffer: Duration(seconds: 1),
  afterRebuffer: Duration(seconds: 1),
  backBuffer: Duration(seconds: 30),
  diskCacheBytes: 0,
);

/// The playlist of two minutes, or of its parts from the [first] one on. They
/// have two seconds each, whatever [named] says, and count from [number] on.
String _film({
  int first = 0,
  int count = 60,
  int number = 0,
  double named = 2,
  bool isWhole = true,
  String more = '',
}) => [
  '#EXTM3U',
  '#EXT-X-VERSION:3',
  '#EXT-X-TARGETDURATION:${named.ceil()}',
  '#EXT-X-MEDIA-SEQUENCE:${number + first}',
  if (more.isNotEmpty) more,
  for (var i = first; i < min(first + count, 60); i++) ...[
    '#EXTINF:$named,',
    '/hls/$i.ts',
  ],
  if (isWhole) '#EXT-X-ENDLIST',
  '',
].join('\n');

/// The lines of a quality in the playlist of all.
String _quality(String list, int height) =>
    '#EXT-X-STREAM-INF:BANDWIDTH=${height * 1000},'
    'RESOLUTION=${height * 16 ~/ 9}x$height\n$list';

/// A server that writes playlists, and counts what it is asked for.
final class _Lists {
  _Lists._(this.folder, this._server) {
    _server.listen((request) => unawaited(_answer(request).catchError((_) {})));
  }

  static Future<_Lists> open(String folder) async {
    final it = _Lists._(
      folder,
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    addTearDown(() => it._server.close(force: true));
    return it;
  }

  final String folder;
  final HttpServer _server;
  final _clock = Stopwatch()..start();
  final Map<String, String Function()> _lists = {};
  final Map<String, String> _sent = {};

  /// How long it thinks about each playlist.
  Duration delay = Duration.zero;

  /// How many of them it answers at once. It refuses what comes beyond that.
  int atMost = 100;
  int refused = 0;

  /// What it was asked for, and for how many playlists at once at most.
  final List<String> asked = [];
  int most = 0;
  int _now = 0;

  String get _address => 'http://127.0.0.1:${_server.port}';

  /// The address of a playlist that says [text].
  String add(String text) => _add(() => text);

  /// That of a channel whose parts have two seconds: it has the last twenty.
  String addChannel() {
    final since = _clock.elapsed;
    return _add(
      () => _film(first: 7 + _parts(since), count: 20, isWhole: false),
    );
  }

  /// That of a match that is on: it keeps all its parts.
  String addEvent() {
    final since = _clock.elapsed;
    return _add(
      () => _film(
        count: 20 + _parts(since),
        isWhole: false,
        more: '#EXT-X-PLAYLIST-TYPE:EVENT',
      ),
    );
  }

  /// That of a film that is made about three times as fast as it plays.
  String addMaking() {
    final since = _clock.elapsed;
    return _add(
      () => _film(
        count: min(60, 20 + (_clock.elapsed - since).inMilliseconds ~/ 700),
        isWhole: false,
      ),
    );
  }

  int _parts(Duration since) => (_clock.elapsed - since).inSeconds ~/ 2;

  String _add(String Function() list) {
    final path = '/list${_lists.length}.m3u8';
    _lists[path] = list;
    return '$_address$path';
  }

  /// An address that leads to [address] of the [other] one.
  String sendTo(String address, _Lists other) {
    final path = '/sent${_sent.length}.m3u8';
    _sent[path] = address;
    return '$_address$path';
  }

  Future<void> _answer(HttpRequest request) async {
    final HttpRequest(:response, uri: Uri(:path)) = request;
    asked.add(path);
    if (_sent[path] case final address?) {
      return response.redirect(Uri.parse(address));
    }
    if (_lists[path] case final list?) {
      if (_now >= atMost) {
        refused++;
        response.statusCode = HttpStatus.tooManyRequests;
        return response.close();
      }
      most = max(most, ++_now);
      await Future<void>.delayed(delay);
      _now--;
      response
        ..headers.contentType = ContentType('application', 'x-mpegurl')
        ..add(utf8.encode(list()));
      return response.close();
    }
    final file = File(p.join(folder, path.substring(1)));
    if (!file.existsSync()) {
      response.statusCode = HttpStatus.notFound;
      return response.close();
    }
    response.contentLength = file.lengthSync();
    await response.addStream(file.openRead());
    await response.close();
  }
}
