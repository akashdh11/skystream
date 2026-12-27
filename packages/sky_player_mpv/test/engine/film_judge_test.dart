import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/client/mpv_error.dart';
import 'package:sky_player_mpv/src/client/mpv_event.dart';
import 'package:sky_player_mpv/src/engine/ask_pace.dart';
import 'package:sky_player_mpv/src/engine/film_judge.dart';
import 'package:sky_player_mpv/src/engine/film_reading.dart';
import 'package:sky_player_mpv/src/engine/mpv_options.dart' show OpenAs;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

const key = '0123456789abcdef0123456789abcdef';

RemoteSource remote({
  String address = 'https://host.example/film.mp4',
  MediaType type = MediaType.progressive,
  bool? isLive,
  Map<String, String> keys = const {},
}) => RemoteSource(
  uri: Uri.parse(address),
  mediaType: type,
  isLiveHint: isLive,
  clearKeys: keys,
);

final torrent = TorrentSource(Uri.parse('http://127.0.0.1:8090/stream'));

/// What mpv says when something is wrong, word for word.
const refused403 = '[curl] error: HTTP error 403';
const refused404 = '[curl] error: HTTP error 404';
const notConnected = '[curl] error: error: Could not connect to server';
const lost =
    '[curl] warn: Lost the server (Could not connect to server), waiting for it';
const busy = '[curl] warn: Lost the server (HTTP error 503), waiting for it';
const refusesAll =
    '[curl] warn: The server refuses everything (HTTP error 403), waiting for '
    'it';
const refusedStill =
    '[curl] warn: Lost the server (HTTP error 403), waiting for it';
const back = '[curl] warn: The server is back after 12.3 s';
const gaveUp = '[curl] warn: Gave up on the server after 20.1 s';
const gaveUpPart = '[curl] warn: Gave up on a single segment after 20.1 s';
const cutOff =
    '[curl] warn: Lost the server (Transferred a partial file), waiting for it';
const goesOn = '[curl] warn: Going on over a new connection';
const noRest = '[curl] error: transfer failed: Transferred a partial file';
const partial =
    '[ffmpeg/demuxer] error: mov,mp4,m4a,3gp,3g2,mj2: stream 1, offset 0x1: partial file';
const notOpened =
    '[ffmpeg/demuxer] warn: dash: Failed to open fragment of playlist';
const noList = '[ffmpeg/demuxer] warn: hls: Failed to reload playlist 0';
String leftOut(int segment, {int playlist = 0}) =>
    '[ffmpeg/demuxer] warn: hls: Segment $segment of playlist $playlist failed '
    'too many times, skipping';
String notThere(int segment) =>
    '[ffmpeg/demuxer] warn: hls: Failed to open segment $segment of playlist 0';

/// A film that the test moves, and its judge. The test says what mpv has, and
/// asks the judge four times a second, as the engine does.
final class Film {
  Film([PlaybackSource? source]) : judge = FilmJudge(source ?? remote());

  /// One that has played for [played] seconds, up to 100.
  factory Film.playing({
    PlaybackSource? source,
    double played = 20,
    double? length = 600,
    bool isLive = false,
    bool isInParts = false,
    bool isDash = false,
    double ahead = 30,
  }) {
    final film = Film(source)
      ..length = length
      ..isLive = isLive
      ..isInParts = isInParts
      ..isDash = isDash
      ..time = 100 - played
      ..end = 100 - played + ahead
      ..comeUp();
    expect(film.play(played), isEmpty);
    return film;
  }

  final FilmJudge judge;
  int now = 1000000;
  int _count = 1;

  int file = 0;
  int place = 0;
  double? sentTo;
  bool wasHeld = false;

  /// Whether mpv takes its time to leave when it is sent farther on.
  bool leavesLate = false;
  int wentAt = 0;
  bool isOpening = true;
  bool hasBegun = true;
  bool isUp = false;
  bool isPaused = false;
  bool waits = false;
  bool isAtEnd = false;
  bool hasDecoded = true;
  bool missesTrack = false;
  bool isPicture = false;
  bool canSeek = true;
  bool startsOver = false;
  bool isFromList = false;
  bool isLive = false;
  bool isInParts = false;
  bool isDash = false;
  bool hasReadAll = false;
  bool isIdle = false;

  /// Whether mpv answers when it is asked what it holds, and whether what is
  /// known is still its answer from before.
  bool answers = true;
  bool isLate = false;
  int _asked = 0;
  MpvEndFile? ended;
  double time = 0;
  double? target;

  /// How far the position is ahead of mpv's time, since it leapt.
  double positionAhead = 0;

  /// How far mpv has read, whichever track the last piece was of.
  double? end;

  /// Where the picture or the sound stops: no more of it comes, and mpv reads on
  /// in the other one.
  double? pictureStops;
  double? soundStops;

  /// Whether it has a picture, and whether mpv tells of none that is there.
  bool hasPicture = true;
  bool lacksPicture = false;

  /// Whether mpv says what it has of the longer track.
  bool tellsReader = true;
  double? length = 600;
  double? mpvLength;
  int bytes = 0;

  /// How fast mpv reads the film, by its last count.
  int rate = 0;

  /// What the judge gave that has to be carried out or told, with the second it
  /// came at.
  final List<(double, FilmVerdict)> orders = [];
  final int _start = 1000000;
  double get second => (now - _start) / 1e6;

  bool get stands =>
      !isOpening &&
      !isPaused &&
      (!isUp || waits || target != null || ended != null);

  FilmVerdict ask() {
    double? upTo(double? stop) => switch (end) {
      final end? when stop != null => min(end, stop),
      _ => end,
    };
    final at = target ?? (isUp ? time : null);
    final picture = upTo(pictureStops);
    final sound = upTo(soundStops);
    final verdict = judge.judge(
      FilmReading(
        file: file,
        place: place,
        sentTo: switch (sentTo) {
          final sentTo? => Duration(milliseconds: (sentTo * 1000).round()),
          _ => null,
        },
        wasHeld: wasHeld,
        wentAt: wentAt,
        asked: !answers || !hasBegun
            ? null
            : isLate
            ? _asked
            : _asked = ++_count,
        // That of the track with the least left.
        bufferEnd: picture == null || sound == null
            ? null
            : hasPicture && !lacksPicture
            ? min(picture, sound)
            : sound,
        pictureEnd: hasPicture && !lacksPicture ? picture : null,
        lacksPicture: hasPicture && lacksPicture,
        soundEnd: sound,
        hasPicture: hasPicture,
        readTo: tellsReader ? end : null,
        bytes: bytes,
        rate: rate,
        hasReadAll: hasReadAll,
        // mpv wants nothing more, then.
        isIdle: isIdle || hasReadAll,
        time: at,
        position: Duration(
          milliseconds: ((target ?? time + positionAhead) * 1000).round(),
        ),
        length: switch (length) {
          final length? when !isLive => Duration(
            milliseconds: (length * 1000).round(),
          ),
          _ => null,
        },
        mpvLength: mpvLength ?? (isLive ? end : length),
        end: ended,
        isOpening: isOpening,
        hasBegun: hasBegun,
        isUp: isUp,
        isOnItsWay: target != null,
        isPaused: isPaused,
        stands: stands,
        isPlaying: !isOpening && !isPaused && !stands && !isAtEnd,
        isAtEnd: isAtEnd,
        hasDecoded: hasDecoded,
        missesTrack: missesTrack,
        isPicture: isPicture,
        canSeek: canSeek,
        startsOver: startsOver,
        isFromList: isFromList,
        isLive: isLive,
        isInParts: isInParts,
        isDash: isDash,
      ),
      now,
    );
    if (verdict is! FilmGoesOn && verdict is! FilmWaits) {
      orders.add((second, verdict));
    }
    if (verdict is FilmIsSoughtBehind && !leavesLate) wentAt++;
    return verdict;
  }

  /// Time passes, and the judge is asked. Answers what it gave meanwhile. It
  /// stops with the film, and when that has to be opened again.
  List<(double, FilmVerdict)> pass(double seconds, {void Function()? each}) {
    final before = orders.length;
    for (var left = seconds; left > 1e-6; left -= 0.25) {
      now += 250000;
      each?.call();
      final verdict = ask();
      if (verdict is FilmHasFailed ||
          verdict is FilmIsOver ||
          verdict is FilmOpensAgain) {
        break;
      }
    }
    return orders.sublist(before);
  }

  /// It plays, and its buffer grows along.
  List<(double, FilmVerdict)> play(double seconds) => pass(
    seconds,
    each: () {
      time += 0.25;
      if (end case final last? when !hasReadAll) end = last + 0.25;
    },
  );

  void line(String written) {
    final parts = RegExp(r'^\[([^\]]+)\] (\w+): (.*)$').firstMatch(written)!;
    judge.read(
      MpvLogMessage(prefix: parts[1]!, level: parts[2]!, text: parts[3]!),
      number: ++_count,
      file: file,
    );
  }

  void lines(Iterable<String> all) => all.forEach(line);

  /// mpv is asked now, and answers only after what comes next.
  void beLate() {
    _asked = ++_count;
    isLate = true;
  }

  void trackOff() => judge.trackOff(number: ++_count);
  void leaveServer() => judge.serverLeft(number: ++_count);

  /// mpv reads all the rest of the tracks that go on, which takes no time.
  void readOn() {
    end = length;
    hasReadAll = true;
  }

  /// What is there is of new files or parts: no track has stopped yet.
  void _readAnew() {
    pictureStops = soundStops = null;
    lacksPicture = hasReadAll = false;
  }

  /// The app has seen the first picture.
  void comeUp() {
    isUp = true;
    ask();
    isOpening = false;
  }

  /// The file has ended by itself.
  void leave([int? error]) => ended = MpvEndFile(
    entryId: 1,
    reason: error == null ? MpvEndFileReason.eof : MpvEndFileReason.error,
    error: error ?? MpvError.success,
  );

  /// mpv is at the end of what it has.
  FilmVerdict playOut() {
    if (end case final last?) end = max(last, time);
    isAtEnd = hasReadAll = true;
    return ask();
  }

  void seek(double to, {bool wasHeld = false}) {
    place++;
    target = sentTo = to;
    this.wasHeld = wasHeld;
    isAtEnd = false;
    if (!wasHeld) _readAnew();
  }

  /// It lands where it was sent, and mpv has it up to [end] now.
  void land({double? end}) {
    time = target!;
    target = null;
    this.end = end ?? this.end;
  }

  /// mpv reads the tracks anew, for one it has not played yet. It throws away
  /// what it has, and comes from far behind the place where the film is.
  void changeTrack() {
    _readAnew();
    end = null;
    expect(pass(0.25), isEmpty);
    for (final last in [5.3, 25.7, time + 1]) {
      end = last;
      expect(pass(0.25, each: () => time += 0.25), isEmpty);
    }
    end = time + 5;
  }

  /// The engine has opened it again. mpv has begun with it, and has nothing yet.
  void reopen() {
    file++;
    place++;
    wasHeld = isUp = isAtEnd = isIdle = waits = false;
    ended = end = target = null;
    _readAnew();
    bytes = 0;
  }
}

/// What the judge gave, in the order it came.
Iterable<FilmVerdict> verdicts(List<(double, FilmVerdict)> orders) =>
    orders.map((order) => order.$2);

Matcher failsWith(FailureKind kind, {int? status, Object? message}) =>
    isA<FilmHasFailed>()
        .having((it) => it.failure.kind, 'kind', kind)
        .having((it) => it.failure.httpStatus, 'status', status)
        .having((it) => it.failure.recoverable, 'recoverable', isFalse)
        .having((it) => it.failure.message, 'message', message ?? isNotEmpty);

Matcher troubles({int? status, Object? message}) => isA<FilmIsInTrouble>()
    .having((it) => it.failure.kind, 'kind', FailureKind.network)
    .having((it) => it.failure.httpStatus, 'status', status)
    .having((it) => it.failure.recoverable, 'recoverable', isTrue)
    .having((it) => it.failure.message, 'message', message ?? isNotEmpty);

/// The app hears once that the server refuses the film, [stands] or not.
Matcher refusedNow({required bool stands}) => isA<FilmIsInTrouble>()
    .having((it) => it.failure.kind, 'kind', FailureKind.expired)
    .having((it) => it.failure.httpStatus, 'status', 403)
    .having((it) => it.failure.recoverable, 'recoverable', isTrue)
    .having((it) => it.stands, 'stands', stands);

Matcher opensAgainAs(OpenAs openAs) =>
    isA<FilmOpensAgain>().having((it) => it.openAs, 'openAs', openAs);

final opensAgain = opensAgainAs(OpenAs.said);

void main() {
  group('while it opens', () {
    test('one that begins at its start and not where it was to, fails', () {
      final film = Film()..startsOver = true;
      expect(film.ask(), failsWith(FailureKind.wholeFileOnly));
    });

    test('a 403 at open is an expired link', () {
      final film = Film()
        ..line(refused403)
        ..leave(MpvError.loadingFailed);
      expect(film.ask(), failsWith(FailureKind.expired, status: 403));
    });

    test('a 404 at open is a network failure with its status', () {
      final film = Film()
        ..line(refused404)
        ..leave(MpvError.loadingFailed);
      expect(
        film.ask(),
        failsWith(FailureKind.network, status: 404, message: 'HTTP error 404'),
      );
    });

    test(
      'a connection refused at open is tried once more, a refusal is not',
      () {
        final film = Film()
          ..ask()
          ..line(notConnected)
          ..leave(MpvError.loadingFailed);
        expect(film.ask(), isA<FilmGoesOn>());
        expect(film.pass(0.75), isEmpty);
        expect(verdicts(film.pass(0.25)), [opensAgain]);
        film
          ..reopen()
          ..line(notConnected)
          ..leave(MpvError.loadingFailed);
        expect(film.ask(), failsWith(FailureKind.network));
      },
    );

    test('a connection that was lost late is not tried again', () {
      final film = Film()..ask();
      expect(film.pass(5), isEmpty);
      film
        ..line('[curl] error: error: Timeout was reached')
        ..leave(MpvError.loadingFailed);
      expect(film.ask(), failsWith(FailureKind.network));
    });

    test('a file on this computer is not asked for twice', () {
      final film = Film(LocalSource(Uri.parse('file:///film.mkv')))
        ..leave(MpvError.loadingFailed);
      expect(film.ask(), failsWith(FailureKind.source));
    });

    test('a quality whose playlist is refused does not fail the film', () {
      final film = Film(remote(type: MediaType.hls));
      for (var i = 0; i < 12; i++) {
        film.lines([
          refused404,
          '[stream] error: Failed to open https://host.example/$i.m3u8.',
        ]);
        expect(film.pass(0.5), isEmpty);
      }
      film
        ..end = 6
        ..comeUp();
      expect(film.play(5), isEmpty);
    });

    test('refused segments at open do not wait for the end', () {
      final film = Film(remote(type: MediaType.hls));
      final orders = film.pass(
        10,
        each: () => film.lines([refused403, notThere(3)]),
      );
      expect(verdicts(orders), [failsWith(FailureKind.expired, status: 403)]);
      expect(orders.single.$1, closeTo(2.25, 0.3));
    });

    test('two refused segments at open are no reason to give up', () {
      final film = Film(remote(type: MediaType.hls))
        ..lines([refused404, notThere(0), refused404, notThere(1)]);
      expect(film.pass(8), isEmpty);
    });

    test('a silent host at open fails after thirty seconds', () {
      final film = Film()..ask();
      final orders = film.pass(60);
      expect(verdicts(orders), [
        failsWith(FailureKind.network, message: 'The server sends nothing.'),
      ]);
      expect(orders.single.$1, 30);
    });

    test('a slow one that sends something does not', () {
      final film = Film()..end = 0;
      expect(film.pass(90, each: () => film.end = film.second / 100), isEmpty);
    });

    test('the time until mpv begins does not count', () {
      final film = Film()..hasBegun = false;
      expect(film.pass(40), isEmpty);
      film.hasBegun = true;
      expect(film.pass(29.75), isEmpty);
      expect(film.pass(0.25), hasLength(1));
    });

    test('a torrent gets three minutes, and is tried again meanwhile', () {
      final film = Film(torrent);
      final tries = <double>[];
      while (film.second < 200) {
        film
          ..line(notConnected)
          ..leave(MpvError.loadingFailed);
        final (at, verdict) = film.pass(200).first;
        if (verdict is FilmHasFailed) {
          expect(verdict, failsWith(FailureKind.network));
          expect(at, closeTo(180, 1));
          break;
        }
        expect(verdict, opensAgain);
        tries.add(at);
        film.reopen();
      }
      final pauses = [
        for (var i = 1; i < tries.length; i++) tries[i] - tries[i - 1],
      ];
      expect(pauses.take(5), [
        for (final pause in [1, 2, 4, 5, 5]) closeTo(pause, 0.6),
      ]);
      expect(tries.length, greaterThan(25));
    });

    test('an address that is a plain list is opened again as one, once', () {
      final film = Film(remote(type: MediaType.hls))
        ..leave(MpvError.unknownFormat);
      expect(film.ask(), opensAgainAs(OpenAs.list));
      film
        ..reopen()
        ..leave(MpvError.unknownFormat);
      expect(film.ask(), failsWith(FailureKind.source));
    });

    group('a playlist that neither its address nor its type names', () {
      const line =
          '[ffmpeg] error: Not detecting m3u8/hls with non standard extension '
          'and non standard mime type';

      test('is opened again as HLS, then as a list, and then no more', () {
        final film = Film(remote(type: MediaType.hls))
          ..line(line)
          ..leave(MpvError.unknownFormat);
        expect(film.ask(), opensAgainAs(OpenAs.hls));
        film
          ..reopen()
          ..leave(MpvError.unknownFormat);
        expect(film.ask(), opensAgainAs(OpenAs.list));
        film
          ..reopen()
          ..line(line)
          ..isFromList = true;
        expect(film.ask(), isA<FilmGoesOn>());
        film.leave(MpvError.unknownFormat);
        expect(film.ask(), failsWith(FailureKind.source));
      });

      test('is so too when mpv has taken its parts for films', () {
        final film = Film()
          ..line(line)
          ..isFromList = true;
        expect(film.ask(), opensAgainAs(OpenAs.hls));
      });

      test('a list of films goes on with its first one', () {
        expect((Film()..isFromList = true).ask(), isA<FilmGoesOn>());
      });

      test('a list of films goes on, too, when its first one is one', () {
        final film = Film()..isFromList = true;
        expect(film.ask(), isA<FilmGoesOn>());
        film.line(line);
        expect(film.ask(), isA<FilmGoesOn>());
      });

      test('the line alone says nothing: it can be about a subtitle', () {
        expect((Film()..line(line)).ask(), isA<FilmGoesOn>());
      });
    });

    test('a stream of web pages is none', () {
      final film = Film(remote(type: MediaType.hls))
        ..line(
          "[ffmpeg/demuxer] error: hls: Error when loading first segment 'a.ts'",
        )
        ..leave(MpvError.unknownFormat);
      expect(film.ask(), failsWith(FailureKind.source));
    });

    test('an end of the wrong kind names what is wrong', () {
      FilmVerdict of(MpvEndFileReason reason) =>
          (Film()..ended = MpvEndFile(entryId: 1, reason: reason)).ask();
      expect(of(MpvEndFileReason.redirect), failsWith(FailureKind.source));
      expect(of(MpvEndFileReason.stop), failsWith(FailureKind.source));
    });

    test('a wrong key is a drm failure although mpv plays on', () {
      for (final source in [
        remote(type: MediaType.dash),
        remote(keys: {key: key}),
      ]) {
        final film = Film(source)..end = 6;
        for (var i = 0; i < 50; i++) {
          film.line('[ad] error: Error decoding audio.');
        }
        expect(film.ask(), isA<FilmGoesOn>());
        film
          ..comeUp()
          ..play(1)
          ..line('[vd] warn: Error while decoding frame!');
        expect(film.ask(), failsWith(FailureKind.drm));
      }
    });

    test('a channel that starts in the middle of a picture is not', () {
      final film = Film(remote(type: MediaType.hls, isLive: true))..end = 6;
      for (var i = 0; i < 300; i++) {
        film.line('[vd] warn: Error while decoding frame!');
      }
      expect(film.ask(), isA<FilmGoesOn>());
    });

    test('nor is a film that breaks up later on', () {
      final film = Film.playing(source: remote(type: MediaType.dash));
      for (var i = 0; i < 300; i++) {
        film.line('[vd] warn: Error while decoding frame!');
      }
      expect(film.ask(), isA<FilmGoesOn>());
    });

    test('sound that nothing here can decode is a decoder failure', () {
      final film = Film()
        ..end = 6
        ..line(
          "[ad] error: Failed to initialize a decoder for codec 'mpegh_3d_audio'.",
        );
      expect(film.ask(), isA<FilmGoesOn>());
      film.missesTrack = true;
      expect(film.ask(), failsWith(FailureKind.decoder));
    });

    test('a still picture is no film', () {
      final film = Film()..isPicture = true;
      expect(film.ask(), failsWith(FailureKind.source));
    });

    test('sound that the viewer turned off is no failure', () {
      final film = Film()
        ..end = 6
        ..missesTrack = true;
      expect(film.ask(), isA<FilmGoesOn>());
    });

    test('no message holds an address', () {
      for (final (line, error) in [
        (
          '[curl] error: no way to https://host.example/a?t=1',
          MpvError.loadingFailed,
        ),
        (
          "[vd] error: Failed to initialize a decoder for 'https://a.example/'",
          MpvError.nothingToPlay,
        ),
      ]) {
        final film = Film()..line(line);
        film.leave(error);
        final orders = film.pass(
          3,
          each: () => film.ended ?? film.leave(error),
        );
        final failure = (orders.last.$2, film.ask());
        for (final verdict in [failure.$1, failure.$2]) {
          if (verdict is! FilmHasFailed) continue;
          expect(verdict.failure.message, isNot(contains('example')));
        }
      }
    });
  });

  group('an end', () {
    test('of a film is the end', () {
      final film = Film.playing()..time = 599.96;
      expect(film.playOut(), isA<FilmIsOver>());
    });

    test('a few seconds early is one too, whatever was said', () {
      // DASH asks for one fragment more than there is.
      final film = Film.playing(isInParts: true, isDash: true)
        ..time = 595
        ..line(refused404);
      expect(film.playOut(), isA<FilmIsOver>());
    });

    test('a film of which nothing was decoded has not ended', () {
      final film = Film()
        ..length = 0.01
        ..hasDecoded = false
        ..comeUp();
      expect(film.playOut(), failsWith(FailureKind.source));
      final refused = Film()
        ..length = 0.01
        ..hasDecoded = false
        ..line(refused403)
        ..comeUp();
      expect(refused.playOut(), failsWith(FailureKind.expired, status: 403));
    });

    test('a film that has played was decoded, whatever mpv says', () {
      final film = Film.playing()
        ..hasDecoded = false
        ..time = 600;
      expect(film.playOut(), isA<FilmIsOver>());
    });

    test('a file cut off in the middle is a source failure, one cut off in its '
        'credits has ended', () {
      final film = Film.playing()
        ..line(partial)
        ..time = 300;
      expect(film.playOut(), failsWith(FailureKind.source));
      film.time = 539;
      expect(film.ask(), failsWith(FailureKind.source));
      film.time = 540;
      expect(film.ask(), isA<FilmIsOver>());
    });

    // Advertisements in it have clocks of their own.
    test('of a film in parts is its length, if all of them came', () {
      Film at(double time, {bool isInParts = true}) =>
          Film.playing(isInParts: isInParts)..time = time;
      final isAtLength = isA<FilmIsOver>().having(
        (end) => end.isAtLength,
        'isAtLength',
        isTrue,
      );
      final isBefore = isA<FilmIsOver>().having(
        (end) => end.isAtLength,
        'isAtLength',
        isFalse,
      );
      expect(at(540).playOut(), isAtLength);
      expect(at(540, isInParts: false).playOut(), isBefore);
      // The film came on behind a part that was refused.
      final film = at(500)..line(refused404);
      expect(film.play(2), isEmpty);
      expect((film..time = 540).playOut(), isBefore);
      final onDisk = at(540)..line(leftOut(9));
      expect(onDisk.playOut(), isBefore);
    });

    test('of a film played over its advertisements is one, too', () {
      // Of 60 seconds 20 are advertisement, which has a clock of its own.
      Film film() => Film.playing(isInParts: true)
        ..length = 60
        ..seek(10)
        ..land(end: 60);
      final whole = film()..play(10);
      whole
        ..time = 0
        ..play(20)
        ..time = 20
        ..play(20);
      expect(whole.playOut(), isA<FilmIsOver>());
      // Who jumps leaves behind what had played.
      final jumped = film()..play(10);
      jumped
        ..time = 0
        ..play(20)
        ..time = 20
        ..seek(25)
        ..land(end: 60)
        ..play(15);
      expect(jumped.playOut(), failsWith(FailureKind.source));
      // It lands in an advertisement whose clock is ahead.
      final ahead = film()
        ..seek(24)
        ..land(end: 60)
        ..time = 104
        ..play(6);
      ahead
        ..time = 20
        ..play(5);
      expect(ahead.playOut(), failsWith(FailureKind.source));
    });

    // A page to sign in where a part should be: mpv says no word of it.
    test('of a film in parts is none with more than a tenth missing', () {
      final film = Film.playing(isInParts: true)..time = 539;
      expect(film.playOut(), failsWith(FailureKind.source));
    });

    test('a link refused before the credits has not ended', () {
      final film = Film.playing()
        ..line(refused403)
        ..time = 594;
      expect(film.playOut(), failsWith(FailureKind.expired, status: 403));
    });

    test(
      'a refusal far ahead does not stop a film on its way in the buffer',
      () {
        final film = Film.playing()
          ..seek(90, wasHeld: true)
          ..pass(0.25)
          ..line(refused403)
          ..hasReadAll = true;
        expect(film.pass(0.5), isEmpty);
        film
          ..target = null
          ..time = 90;
        expect(film.play(5), isEmpty);
      },
    );

    test('a refusal that reading went past is no reason later', () {
      final film = Film.playing(isInParts: true)..line(refused404);
      expect(film.play(1), isEmpty);
      film.time = 560;
      expect(film.playOut(), isA<FilmIsOver>());
    });

    // curl still holds up to four megabytes when the server refuses the rest.
    test('a refusal counts though more of a film in one file comes in', () {
      for (final time in [300.0, 560.0]) {
        final film = Film.playing()..line(refused403);
        expect(film.play(4), isEmpty);
        film
          ..time = time
          ..seek(time, wasHeld: true);
        expect(film.play(0.5), isEmpty);
        film
          ..target = null
          ..playOut();
        expect(
          film.orders.single.$2,
          failsWith(FailureKind.expired, status: 403),
        );
      }
    });

    test('nor is a film in one file over that mpv has given up on', () {
      final film = Film.playing()
        ..line(busy)
        ..line(gaveUp);
      expect(film.play(20), isEmpty);
      film
        ..time = 590
        ..playOut();
      expect(verdicts(film.pass(0.5)), [opensAgain]);
      expect(film.orders.first.$2, troubles(status: 503));
    });

    test('nor one whose rest came with an error', () {
      const wrongPlace = '[curl] error: unexpected reply with offset 0';
      for (final said in [noRest, wrongPlace]) {
        final film = Film.playing()..line(said);
        expect(film.play(20), isEmpty);
        film
          ..time = 594
          ..playOut();
        expect(verdicts(film.pass(0.5)), [opensAgain]);
        expect(film.orders.first.$2, troubles());
      }
    });

    // Opened again it would begin at 0:00.
    test('one that nobody can seek in fails, and the app hears why', () {
      for (final time in [300.0, 590.0]) {
        final film = Film.playing()
          ..canSeek = false
          ..line(noRest);
        expect(film.play(20), isEmpty);
        film.time = time;
        expect(film.playOut(), failsWith(FailureKind.wholeFileOnly));
      }
    });

    test('nor does one go on at its start that was opened again', () {
      final film = Film.playing()..line(noRest);
      film
        ..time = 300
        ..playOut()
        ..pass(0.5);
      expect(film.orders.last.$2, opensAgain);
      film
        ..reopen()
        ..startsOver = true;
      expect(film.ask(), failsWith(FailureKind.wholeFileOnly));
    });

    test('a channel that nobody can seek in is opened again', () {
      final film = Film.playing(length: null, isLive: true)
        ..canSeek = false
        ..line(noRest)
        ..playOut()
        ..pass(0.5);
      expect(verdicts(film.orders), [troubles(), opensAgain]);
    });

    test('nor is one in one file that never said how long it is', () {
      // mpv takes what it has read for the length.
      for (final hint in [null, false]) {
        final film = Film(remote(isLive: hint))
          ..canSeek = false
          ..length = 40
          ..end = 40
          ..comeUp()
          ..line(noRest)
          ..hasReadAll = true;
        expect(film.play(39.75), isEmpty);
        film.time = 40;
        expect(film.playOut(), failsWith(FailureKind.wholeFileOnly));
      }
    });

    test('but one that said it before is, though its answer had no end', () {
      // The server sends all of it, and no word that this was all.
      final film = Film.playing()
        ..canSeek = false
        ..line(noRest)
        ..time = 600;
      expect(film.playOut(), isA<FilmIsOver>());
    });

    test('but one that has all come is, whatever was refused beside it', () {
      final film = Film.playing()
        ..canSeek = false
        ..line(refused404)
        ..time = 600;
      expect(film.playOut(), isA<FilmIsOver>());
    });

    // Picture and sound can come in parts or files of their own. mpv plays the
    // sound on when the server gives no more of the picture.
    group('of one track', () {
      const inTime = [cutOff, refused403, gaveUp];
      const isExpired = (FailureKind.expired, 403);

      /// One in parts that has played up to 103 s when it gets no more of its
      /// picture, or of its sound, than up to 108 s.
      Film cut(
        List<String> said, {
        bool isDash = true,
        bool isSound = false,
        double length = 600,
      }) {
        final film = Film.playing(
          length: length,
          isInParts: true,
          isDash: isDash,
          ahead: 5,
        )..lines(said);
        // What curl still had.
        expect(film.play(3), isEmpty);
        isSound ? film.soundStops = 108 : film.pictureStops = 108;
        return film;
      }

      void expectFailsAtBreak(Film film, (FailureKind, int) what) {
        expect(film.play(4), isEmpty);
        final (kind, status) = what;
        expect(verdicts(film.play(20)), [failsWith(kind, status: status)]);
        expect(film.time, closeTo(108, 0.5));
      }

      test('is the end of the film, as the server put it', () {
        // A link that runs out shows in the middle of an answer, or in the next
        // one.
        for (final said in [
          inTime,
          [refused403],
        ]) {
          final film = cut(said)
            ..line(partial)
            ..readOn();
          expectFailsAtBreak(film, isExpired);
        }
      });

      test('is that in a stream in parts, too', () {
        for (final isDash in [true, false]) {
          final film = cut([refused404], isDash: isDash);
          for (var i = 20; i < 60; i++) {
            film.lines(
              isDash
                  ? [refused404, notOpened]
                  : [refused404, notThere(i), if (i % 4 == 3) leftOut(i)],
            );
          }
          film.readOn();
          expectFailsAtBreak(film, (FailureKind.network, 404));
        }
      });

      test('is that though mpv has no room for all of the sound', () {
        final film = cut([refused404])
          ..end = 150
          ..isIdle = true;
        expectFailsAtBreak(film, (FailureKind.network, 404));
      });

      test('has the film opened again where it was if the server was lost', () {
        final film = cut([cutOff, busy, gaveUp, partial])..readOn();
        expect(verdicts(film.play(20)), [troubles(), opensAgain]);
        expect(film.time, closeTo(108, 0.5));
      });

      test('counts while the film stands and mpv reads the sound', () {
        final film = cut([...inTime, partial]);
        expect(film.play(4.75), isEmpty);
        film.waits = true;
        // Four seconds of it in one.
        final orders = film.pass(20, each: () => film.end = film.end! + 1);
        expect(verdicts(orders), [failsWith(FailureKind.expired, status: 403)]);
        expect(film.end, lessThan(140));
      });

      test('counts where nothing of it came behind a seek', () {
        final film = Film.playing(isInParts: true, isDash: true)
          ..seek(400)
          ..pass(0.25)
          ..line(refused403)
          ..lacksPicture = true
          ..readOn();
        expect(verdicts(film.pass(1)), [
          failsWith(FailureKind.expired, status: 403),
        ]);
      });

      test('counts there while the sound plays, though it comes slowly', () {
        final film = Film.playing(isInParts: true, isDash: true)
          ..seek(400)
          ..pass(0.25)
          ..line(refused403)
          ..lacksPicture = true
          ..land(end: 405);
        expect(film.play(20), isEmpty);
        expect(verdicts(film.play(20)), [
          failsWith(FailureKind.expired, status: 403),
        ]);
      });

      test('is none while the clock of the film jumps', () {
        // Behind an advertisement in the buffer. Something was refused long ago.
        final film = Film.playing(isInParts: true, ahead: 60)
          ..line(refused404)
          ..isIdle = true;
        expect(film.play(3), isEmpty);
        film.lacksPicture = true;
        expect(film.play(5), isEmpty);
        film.lacksPicture = false;
        expect(film.play(60), isEmpty);
      });

      test('is none while the film stands with picture left', () {
        final film = cut([...inTime, partial])
          ..readOn()
          ..waits = true;
        expect(film.pass(5), isEmpty);
      });

      test('goes by what ended the answer, not by a later refusal', () {
        final film = cut([cutOff, busy, gaveUp, partial, refused404])..readOn();
        expect(verdicts(film.play(20)), [troubles(), opensAgain]);
      });

      test('counts once a pause is over', () {
        final film = cut([...inTime, partial])..readOn();
        expect(film.play(4.75), isEmpty);
        film.isPaused = true;
        expect(film.pass(90), isEmpty);
        film.isPaused = false;
        expect(verdicts(film.play(1)), [
          failsWith(FailureKind.expired, status: 403),
        ]);
      });

      test('counts for the sound where its file breaks off', () {
        final film = cut([...inTime, partial], isSound: true)..readOn();
        expectFailsAtBreak(film, isExpired);
      });

      test('counts for the sound, too, if the picture is over soon', () {
        final film = cut([...inTime, partial], isSound: true)
          ..end = 111
          ..hasReadAll = true;
        expect(film.play(7.75), isEmpty);
        expect(film.playOut(), failsWith(FailureKind.expired, status: 403));
      });

      test('is none where the sound is the shorter one', () {
        // The server says no to parts that never were.
        final film = cut(
          [for (var i = 0; i < 40; i++) refused404],
          isSound: true,
          length: 117,
        )..readOn();
        expect(film.play(13.75), isEmpty);
        expect(film.playOut(), isA<FilmIsOver>());
      });

      test('is told once where the server refuses the rest of the sound', () {
        for (final isDash in [true, false]) {
          final film = cut(
            [for (var i = 0; i < 40; i++) refused404],
            isDash: isDash,
            isSound: true,
          )..readOn();
          expect(film.play(4.75), isEmpty);
          expect(verdicts(film.play(1)), [isA<FilmIsSilent>()]);
          expect(film.time, closeTo(109, 0.5));
          expect(film.play(480), isEmpty);
          expect(film.playOut(), isA<FilmIsOver>());
        }
      });

      test('is not told where the sound goes on behind one part', () {
        final film = cut([refused404], isDash: false, isSound: true);
        // mpv reads a part of the picture ahead of the sound's next one.
        expect(film.play(9), isEmpty);
        film.soundStops = null;
        expect(film.play(60), isEmpty);
      });

      test('nor where the sound just ends', () {
        final film = cut([], isDash: false, isSound: true)..readOn();
        expect(film.play(496.75), isEmpty);
        expect(film.playOut(), isA<FilmIsOver>());
      });

      test('is no end in the credits', () {
        for (final said in [
          [refused404],
          [...inTime, partial],
        ]) {
          final film = cut(said, length: 112)..readOn();
          expect(film.play(8.75), isEmpty);
          expect(film.playOut(), isA<FilmIsOver>());
        }
      });

      test('nor is it in those of a film that says too much of its length', () {
        final film = cut([refused404], length: 120)
          ..end = 112
          ..hasReadAll = true;
        expect(film.play(8.75), isEmpty);
        expect(film.playOut(), isA<FilmIsOver>());
      });

      test('is none where there is no picture', () {
        final film = Film.playing(isInParts: true, isDash: true, ahead: 5)
          ..hasPicture = false
          ..line(refused404)
          ..readOn();
        expect(film.play(499.75), isEmpty);
        expect(film.playOut(), isA<FilmIsOver>());
      });

      test('is none where the next part comes', () {
        final film = Film.playing(isInParts: true, isDash: true, ahead: 5)
          ..line(cutOff);
        expect(film.pass(4.75, each: () => film.time += 0.25), isEmpty);
        film.waits = true;
        expect(verdicts(film.pass(20)), [troubles()]);
        film.lines([gaveUp, noRest, partial]);
        expect(film.pass(5), isEmpty);
        film
          ..waits = false
          ..end = 112;
        expect(film.play(60), isEmpty);
      });

      test('is none where only some parts of it are missing', () {
        final film = Film.playing(isInParts: true, ahead: 5)
          ..lines([refused404, notThere(10), refused404, leftOut(10)])
          // Of the sound mpv has what goes with them.
          ..pictureStops = 105
          ..end = 125;
        expect(film.play(4.75), isEmpty);
        film.waits = true;
        expect(verdicts(film.pass(5)).whereType<FilmHasFailed>(), isEmpty);
        film
          ..pictureStops = null
          ..waits = false;
        expect(verdicts(film.play(60)).whereType<FilmHasFailed>(), isEmpty);
      });

      test('is forgotten with another track in its place', () {
        for (final played in [2.0, 4.75]) {
          final film = cut([...inTime, partial])..readOn();
          expect(film.play(played), isEmpty);
          film.changeTrack();
          expect(film.play(60), isEmpty);
        }
      });

      test('is forgotten once that track is turned off', () {
        final film = cut([...inTime, partial], isSound: true)..readOn();
        expect(film.play(2), isEmpty);
        film
          ..trackOff()
          ..soundStops = null;
        expect(film.play(60), isEmpty);
      });

      test('is forgotten at a place that mpv has to fetch anew', () {
        final film = cut([...inTime, partial])
          ..readOn()
          ..seek(400)
          ..pass(0.5)
          ..land(end: 405);
        expect(film.play(30), isEmpty);
      });

      test('is forgotten in another stretch that mpv holds', () {
        final film = cut([...inTime, partial])
          ..readOn()
          ..seek(300, wasHeld: true)
          ..pass(0.5)
          ..land(end: 360)
          ..pictureStops = null
          ..hasReadAll = false;
        expect(film.play(60), isEmpty);
      });

      test('is not forgotten in the same one', () {
        final film = cut([...inTime, partial])
          ..readOn()
          ..seek(95, wasHeld: true)
          ..pass(0.5)
          ..land();
        expect(film.play(10), isEmpty);
        expect(verdicts(film.play(10)), [
          failsWith(FailureKind.expired, status: 403),
        ]);
      });

      test('has a channel opened again', () {
        for (final (said, orders) in [
          ([refused404], [opensAgain]),
          ([...inTime, partial], [refusedNow(stands: true), opensAgain]),
        ]) {
          final film = Film.playing(
            length: null,
            isLive: true,
            isInParts: true,
            ahead: 5,
          )..lines(said);
          expect(film.play(3), isEmpty);
          film
            ..pictureStops = 108
            ..end = 180
            ..isIdle = true;
          expect(verdicts(film.play(20)), orders);
        }
      });

      test('leaves the end of a channel as it is', () {
        final film = Film.playing(
          length: null,
          isLive: true,
          isInParts: true,
          ahead: 5,
        )..line(refused404);
        expect(film.play(3), isEmpty);
        film
          ..pictureStops = 104
          ..time = 108;
        expect(film.playOut(), isA<FilmIsOver>());
      });
    });

    // Whatever the reason, nobody may take it for one they have seen.
    test('is none if the picture stopped long before it', () {
      Film cut(List<String> said) => Film.playing(isInParts: true)
        ..tellsReader = false
        ..lines(said)
        ..pictureStops = 130
        ..readOn()
        ..time = 599.75;
      expect(
        cut([refused403]).playOut(),
        failsWith(FailureKind.expired, status: 403),
      );
      final film = cut([busy, gaveUp])
        ..playOut()
        ..pass(0.5);
      expect(verdicts(film.orders), [troubles(status: 503), opensAgain]);
      final again = film.orders.last.$2 as FilmOpensAgain;
      expect(again.at, const Duration(seconds: 130));
    });

    test('a server that is back in time leaves nothing behind', () {
      final film = Film.playing()
        ..line(lost)
        ..line(back);
      expect(film.play(1), isEmpty);
      film.time = 560;
      expect(film.playOut(), isA<FilmIsOver>());
    });

    test('a page behind a refused channel is no refusal', () {
      final film = Film.playing(length: null, isLive: true, isInParts: true)
        ..line(refused403)
        ..playOut()
        ..pass(1);
      expect(film.orders.last.$2, opensAgain);
      film
        ..reopen()
        ..leave(MpvError.unknownFormat)
        ..pass(3);
      expect(verdicts(film.orders).whereType<FilmHasFailed>(), isEmpty);
    });

    test('single parts that are missing here and there do not add up', () {
      final film = Film.playing(isInParts: true, played: 5)..judge;
      for (var i = 0; i < 4; i++) {
        film.lines([refused404, leftOut(i * 10)]);
        if (i < 3) film.play(15);
      }
      film.waits = true;
      expect(verdicts(film.pass(3)).whereType<FilmHasFailed>(), isEmpty);
    });

    test('a channel whose list was a web page for a while goes on', () {
      final film = Film.playing(length: null, isLive: true, isInParts: true)
        ..line(noList);
      // Of the parts mpv had read before.
      film.end = film.end! + 1;
      expect(film.pass(1), isEmpty);
      // At its end mpv counts how long the last picture stays.
      film
        ..hasReadAll = true
        ..end = film.end! + 0.03;
      expect(film.pass(1), isEmpty);
      film.playOut();
      expect(verdicts(film.pass(0.5)), [opensAgain]);
      expect(film.orders.first.$2, troubles(message: 'The server hung up.'));
    });

    test('one whose list was read again since has ended', () {
      final film = Film.playing(length: null, isLive: true, isInParts: true)
        ..line(noList);
      expect(film.play(2), isEmpty);
      expect(film.playOut(), isA<FilmIsOver>());
    });

    test('a refusal counts until something came in behind it', () {
      // What came in before the line shows only behind it.
      final film = Film.playing()..line(refused404);
      film.end = film.end! + 3;
      expect(film.pass(1), isEmpty);
      film.time = 560;
      expect(film.playOut(), failsWith(FailureKind.network, status: 404));
    });

    // Then mpv counts how long the last picture stays: 23.96 becomes 23.98.
    test('a refusal counts though the end of what is there moves', () {
      final film = Film.playing(isInParts: true)
        ..lines([refused403, leftOut(20)])
        ..hasReadAll = true;
      expect(film.pass(0.5), isEmpty);
      film.end = film.end! + 0.02;
      expect(film.pass(0.5), isEmpty);
      expect(film.playOut(), failsWith(FailureKind.expired, status: 403));
    });

    test('a refusal behind a seek fails with the target as the position', () {
      final film = Film.playing(isInParts: true)
        ..line(refused403)
        ..hasReadAll = true;
      expect(film.pass(1), isEmpty);
      film
        ..seek(400)
        // mpv lands at the end of what it has, and the film isn't there yet.
        ..time = 130;
      expect(film.playOut(), failsWith(FailureKind.expired, status: 403));
    });

    // mpv looks for the film's last picture when nothing comes from a place, and
    // says that the film is there then.
    group('at a place of which nothing came', () {
      Film sentTo(double to, List<String> lines, {bool isInParts = false}) =>
          Film.playing(isInParts: isInParts)
            ..seek(to)
            ..pass(0.25)
            ..lines(lines)
            ..target = null
            ..end = null
            ..time = 600;

      test('is no end where the server refused it', () {
        for (final isInParts in [false, true]) {
          final film = sentTo(400, [refused403], isInParts: isInParts);
          expect(film.playOut(), failsWith(FailureKind.expired, status: 403));
          expect(film.judge.lostAt, const Duration(seconds: 400));
        }
      });

      test('is no end where mpv has given up on the server', () {
        final film = sentTo(400, [busy, gaveUp]);
        film.playOut();
        expect(
          verdicts(film.pass(3)).last,
          isA<FilmOpensAgain>().having(
            (it) => it.at,
            'at',
            const Duration(seconds: 400),
          ),
        );
      });

      test('is one within the last seconds', () {
        expect(sentTo(597, [refused404]).playOut(), isA<FilmIsOver>());
      });
    });

    test('a channel whose server hangs up goes on', () {
      final film = Film.playing(length: null, isLive: true);
      film.playOut();
      final orders = film.pass(0.5);
      expect(verdicts(film.orders), [
        troubles(message: 'The server hung up.'),
        opensAgain,
      ]);
      expect(orders, hasLength(1));
    });

    test('the same with isLiveHint false has ended', () {
      final film = Film.playing(source: remote(isLive: false), length: null);
      expect(film.playOut(), isA<FilmIsOver>());
    });

    test('a film in one file that is said to be live has ended', () {
      final film = Film(remote(isLive: true))
        ..isLive = true
        ..mpvLength = 600
        ..end = 30
        ..comeUp()
        ..play(20)
        ..end = 600
        ..time = 600;
      expect(film.playOut(), isA<FilmIsOver>());
    });

    test('a live playlist that is over has ended', () {
      final film = Film.playing(length: null, isLive: true, isInParts: true);
      expect(film.playOut(), isA<FilmIsOver>());
    });

    test('a live stream that ends with an error goes on', () {
      final film = Film.playing(length: null, isLive: true, isInParts: true)
        ..leave(MpvError.loadingFailed);
      film.pass(1);
      expect(verdicts(film.orders), [troubles(), opensAgain]);
    });

    test('a live stream that is not there is opened afresh once, and again '
        'after ten seconds of playing', () {
      final film = Film.playing(length: null, isLive: true, isInParts: true)
        ..line(refused404);
      expect(film.playOut(), opensAgain);
      film.reopen();
      film
        ..end = 6
        ..comeUp()
        ..play(9)
        ..line(refused404);
      expect(film.playOut(), failsWith(FailureKind.network, status: 404));

      film
        ..reopen()
        ..end = 6
        ..comeUp()
        ..play(11)
        ..line(refused404);
      expect(film.playOut(), opensAgain);
    });

    // A channel in one file: its server hangs up, and then takes the old
    // connection for one that is still there.
    test('a live stream that the server refuses is opened again for a minute, '
        'with longer and longer pauses', () {
      final film = Film.playing(length: null, isLive: true)..leave();
      final began = film.second;
      final opened = <double>[];
      while (opened.length < 30) {
        final (at, verdict) = film.pass(20).last;
        if (verdict is FilmHasFailed) break;
        expect(verdict, opensAgain);
        opened.add(at - began);
        film
          ..reopen()
          ..line(refused403)
          ..leave(MpvError.loadingFailed);
      }
      expect(opened.first, lessThan(1));
      expect(
        [for (var i = 1; i < opened.length; i++) opened[i] - opened[i - 1]],
        [
          for (final pause in [1, 2, 5, 5, 5, 10, 10, 10]) closeTo(pause, 0.3),
        ],
      );
      expect(verdicts(film.orders).where((it) => it is! FilmOpensAgain), [
        troubles(message: 'The server hung up.'),
        refusedNow(stands: true),
        failsWith(FailureKind.expired, status: 403),
      ]);
      expect(film.orders.last.$1 - began, closeTo(60, 1));
    });

    test('that somebody else brought about is none', () {
      final film = Film.playing()
        ..ended = const MpvEndFile(entryId: 1, reason: MpvEndFileReason.stop);
      expect(film.ask(), isA<FilmGoesOn>());
    });

    test('that comes of an error is a failure of its kind', () {
      final film = Film.playing()..leave(MpvError.unsupported);
      expect(film.ask(), failsWith(FailureKind.unsupported));
    });

    test('a refusal of all that is left does not wait for mpv', () {
      final film = Film.playing(isInParts: true);
      for (var i = 20; i < 30; i++) {
        film.lines([refused403, notThere(i), leftOut(i)]);
      }
      // Nobody hears of it while the film plays on.
      expect(film.pass(20), isEmpty);
      film.waits = true;
      // From a server that is far away.
      for (var i = 30; i < 32; i++) {
        film.lines([refused403, notThere(i), leftOut(i)]);
        expect(verdicts(film.pass(2.5)), isNot(contains(isA<FilmHasFailed>())));
      }
      film.lines([refused403, notThere(32), leftOut(32)]);
      expect(
        verdicts(film.pass(1)).last,
        failsWith(FailureKind.expired, status: 403),
      );
    });

    test('many parts left out at once are no end: the others may be there', () {
      // The sound of a film is missing from here on. mpv asks for all of that
      // first, and for the picture then.
      final film = Film.playing(isInParts: true)..waits = true;
      for (var i = 20; i < 90; i++) {
        film.lines([refused403, notThere(i), leftOut(i)]);
      }
      expect(verdicts(film.pass(8)), isNot(contains(isA<FilmHasFailed>())));
    });

    test('nor are those of long ago when the film comes to stand', () {
      final film = Film.playing(isInParts: true);
      for (var i = 20; i < 90; i++) {
        film.lines([refused403, notThere(i), leftOut(i)]);
      }
      film.play(10);
      film.waits = true;
      expect(verdicts(film.pass(8)), isNot(contains(isA<FilmHasFailed>())));
    });

    test('parts that were left out before the server refused all of it are no '
        'end', () {
      // A film whose sound isn't there, say.
      final film = Film.playing(isInParts: true);
      for (var i = 20; i < 30; i++) {
        film.lines([refused403, notThere(i), leftOut(i)]);
      }
      film.line(refusesAll);
      film.pass(5);
      film
        ..waits = true
        ..lines([refused403, notThere(30), leftOut(30)]);
      expect(verdicts(film.pass(10)), isNot(contains(isA<FilmHasFailed>())));
    });

    test('three parts that were left out are not all', () {
      final film = Film.playing(isInParts: true);
      for (var i = 20; i < 23; i++) {
        for (final playlist in [0, 1]) {
          film.lines([refused404, leftOut(i, playlist: playlist)]);
        }
      }
      film.waits = true;
      expect(film.pass(5), isEmpty);
    });

    test('a refusal does not end a film that mpv holds', () {
      // It has read all of it, and one fragment more. The viewer goes back.
      final film = Film.playing(isInParts: true, isDash: true)
        ..end = 599
        ..line(refused404)
        ..hasReadAll = true;
      expect(film.pass(1), isEmpty);
      film.seek(50, wasHeld: true);
      expect(film.pass(3), isEmpty);
      // Or to a place that it has to ask for again.
      film
        ..seek(5)
        ..end = null;
      expect(film.pass(3), isEmpty);
    });
  });

  // Some know no ranges, say they do, and send the file's beginning.
  group('a server that sends something else', () {
    const noPicture = '[vd] warn: Error while decoding frame!';
    const noSound = '[ad] error: Error decoding audio.';

    /// mpv tries what came, and can't show anything of it.
    void tries(Film film, {int pictures = 0, int sounds = 0}) {
      for (var i = 0; i < pictures; i++) {
        film.line(noPicture);
      }
      for (var i = 0; i < sounds; i++) {
        film.line(noSound);
      }
    }

    /// The film is looked for farther on, twice, and nothing of it is there either.
    void isNowhere(Film film, int from) {
      for (final step in [30, 75]) {
        final to = Duration(seconds: from + step);
        expect(
          film.ask(),
          isA<FilmIsSoughtBehind>().having((it) => it.to, 'to', to),
        );
        expect(film.pass(0.25), isEmpty);
        expect(film.judge.lostAt, Duration(seconds: from));
        tries(film, pictures: 501);
      }
    }

    /// It was opened to begin there.
    Film openedAt(double place) => Film()
      ..sentTo = place
      ..time = place;

    test('behind a seek has the film fail there', () {
      final film = Film.playing()..seek(400);
      expect(film.pass(0.5), isEmpty);
      tries(film, pictures: 51);
      expect(film.pass(0.25), isEmpty);
      expect(film.judge.lostAt, const Duration(seconds: 400));
      film.land(end: 600);
      film.time = 600;
      expect(film.playOut(), failsWith(FailureKind.source));
      expect(film.judge.lostAt, const Duration(seconds: 400));
    });

    test('is found out before all of it has come', () {
      final film = Film.playing()..seek(400);
      expect(film.pass(0.25), isEmpty);
      tries(film, pictures: 250, sounds: 250);
      expect(film.pass(1), isEmpty);
      tries(film, sounds: 1);
      isNowhere(film, 400);
      expect(film.ask(), failsWith(FailureKind.source));
      expect(film.judge.lostAt, const Duration(seconds: 400));
    });

    test('is found out though a moment of noise was played', () {
      final film = Film.playing()
        ..seek(400)
        ..land(end: 430);
      expect(film.play(1.5), isEmpty);
      tries(film, pictures: 501);
      for (var i = 0; i < 2; i++) {
        expect(film.ask(), isA<FilmIsSoughtBehind>());
        expect(film.pass(0.25), isEmpty);
        tries(film, pictures: 501);
      }
      expect(film.ask(), failsWith(FailureKind.source));
    });

    test(
      'plays the film only from its start, if it was to begin elsewhere',
      () {
        final film = openedAt(90);
        tries(film, pictures: 501);
        isNowhere(film, 90);
        expect(film.ask(), failsWith(FailureKind.wholeFileOnly));
        expect(film.judge.lostAt, const Duration(seconds: 90));
        // Before the first look nobody knows how long it is.
        final short = openedAt(90)..length = null;
        tries(short, pictures: 60);
        expect(short.playOut(), failsWith(FailureKind.wholeFileOnly));
        final empty = openedAt(90)..hasDecoded = false;
        expect(empty.playOut(), failsWith(FailureKind.wholeFileOnly));
        // By chance some of it can be decoded, and the film counts as begun.
        final begun = openedAt(90)..comeUp();
        tries(begun, pictures: 501);
        isNowhere(begun, 90);
        expect(begun.ask(), failsWith(FailureKind.wholeFileOnly));
      },
    );

    test('is none if the film is there behind a part that is broken', () {
      final film = Film.playing()..seek(400);
      expect(film.pass(0.25), isEmpty);
      tries(film, pictures: 501);
      expect(film.ask(), isA<FilmIsSoughtBehind>());
      film
        ..land(end: 460)
        ..time = 430;
      expect(film.play(0.25), isEmpty);
      // It shows where it stands once it is the film for sure.
      expect(film.judge.lostAt, const Duration(seconds: 400));
      expect(film.play(4), isEmpty);
      expect(film.judge.lostAt, isNull);
      // The next part that is broken is another one.
      film.seek(500);
      expect(film.pass(0.25), isEmpty);
      tries(film, pictures: 501);
      expect(
        film.ask(),
        isA<FilmIsSoughtBehind>().having((it) => it.to.inSeconds, 'to', 530),
      );
    });

    test('is not found behind it by what still comes of the place before', () {
      final film = Film.playing()
        ..seek(400)
        ..leavesLate = true;
      expect(film.pass(0.25), isEmpty);
      tries(film, pictures: 501);
      expect(film.ask(), isA<FilmIsSoughtBehind>());
      tries(film, pictures: 501);
      expect(film.pass(0.25), isEmpty);
      tries(film, pictures: 501);
      film.wentAt++;
      expect(film.pass(0.25), isEmpty);
      tries(film, pictures: 501);
      expect(film.ask(), isA<FilmIsSoughtBehind>());
      // One that never leaves is not waited for.
      tries(film, pictures: 501);
      expect(film.pass(6), isEmpty);
      tries(film, pictures: 501);
      expect(film.ask(), failsWith(FailureKind.source));
    });

    test('is not looked for elsewhere on a slow line, nor at the end', () {
      final slow = Film.playing()..seek(400);
      expect(slow.pass(7), isEmpty);
      tries(slow, pictures: 501);
      expect(slow.ask(), failsWith(FailureKind.source));
      final last = Film.playing()..seek(568);
      expect(last.pass(0.25), isEmpty);
      tries(last, pictures: 501);
      expect(last.ask(), failsWith(FailureKind.source));
    });

    test('is found out where mpv has nothing to say of it', () {
      // In the credits, too.
      for (final place in [400.0, 590.0]) {
        final film = Film.playing()
          ..seek(place)
          ..land(end: 600)
          ..time = 600;
        expect(film.playOut(), failsWith(FailureKind.source));
        expect(film.judge.lostAt, Duration(seconds: place.round()));
      }
      // Opened there, its first look says it.
      final opened = openedAt(400);
      expect(opened.playOut(), isA<FilmGoesOn>());
      opened
        ..isUp = true
        ..time = 600;
      expect(opened.ask(), failsWith(FailureKind.wholeFileOnly));
    });

    test('is found out where mpv takes the length from it', () {
      // One in TS says nowhere how long it is.
      final film = openedAt(400)
        ..isUp = true
        ..length = 0.3
        ..time = 0;
      expect(film.playOut(), failsWith(FailureKind.wholeFileOnly));
      expect(film.judge.lostAt, const Duration(seconds: 400));
      // This one was sent beyond its end.
      final short = openedAt(400)
        ..isUp = true
        ..length = 300
        ..time = 300;
      expect(short.playOut(), isA<FilmIsOver>());
    });

    test('has the film fail where it was seen last, if its line broke', () {
      final film = Film.playing();
      expect(film.play(200), isEmpty);
      film
        ..line(lost)
        ..line(back);
      tries(film, pictures: 30, sounds: 30);
      expect(film.pass(0.25), isEmpty);
      expect(film.judge.lostAt, isNull);
      tries(film, pictures: 30, sounds: 30);
      expect(film.pass(0.25), isEmpty);
      // mpv's clock begins anew, or goes to the end.
      film.time = 0;
      expect(film.pass(0.5), isEmpty);
      expect(film.judge.lostAt, const Duration(seconds: 300));
      tries(film, pictures: 200, sounds: 200);
      expect(film.ask(), failsWith(FailureKind.source));
      expect(film.judge.lostAt, const Duration(seconds: 300));
    });

    test('has it fail there, too, where its beginning is played', () {
      final film = Film.playing();
      expect(film.play(200), isEmpty);
      film
        ..line(lost)
        ..line(back);
      expect(film.play(10), isEmpty);
      film.time = 0;
      expect(verdicts(film.play(1)), [failsWith(FailureKind.source)]);
      expect(film.judge.lostAt, const Duration(seconds: 310));
      // Two films that somebody has joined: the clock of the second is its own.
      final joined = Film.playing();
      expect(joined.play(200), isEmpty);
      joined.time = 0;
      expect(joined.play(10), isEmpty);
      expect(joined.judge.lostAt, isNull);
    });

    test('is none where a part of the film is broken, however long', () {
      final film = Film.playing();
      tries(film, pictures: 2000, sounds: 3000);
      expect(film.pass(0.25), isEmpty);
      expect(film.judge.lostAt, const Duration(seconds: 100));
      film.time = 170;
      expect(film.play(1), isEmpty);
      expect(film.judge.lostAt, isNull);
      tries(film, pictures: 400);
      expect(film.play(1), isEmpty);
    });

    test('is none where only the sound can not be decoded', () {
      final film = Film.playing();
      tries(film, sounds: 3000);
      expect(film.pass(0.25), isEmpty);
      expect(film.judge.lostAt, isNull);
      film.seek(400);
      tries(film, sounds: 3000);
      expect(film.pass(0.25), isEmpty);
      final opened = openedAt(400);
      tries(opened, sounds: 3000);
      expect(opened.pass(0.25), isEmpty);
      // One without a picture has nothing else.
      final song = Film.playing()
        ..hasPicture = false
        ..seek(400);
      expect(song.pass(0.25), isEmpty);
      tries(song, sounds: 501);
      expect(song.ask(), isA<FilmIsSoughtBehind>());
    });

    test('is none where the clock leaps back for a moment', () {
      final film = Film.playing()
        ..line(lost)
        ..line(back);
      expect(film.play(4), isEmpty);
      film.time = 0;
      expect(film.pass(0.25), isEmpty);
      // Nobody is told of the leap.
      expect(film.judge.lostAt, const Duration(seconds: 104));
      film.time = 106;
      expect(film.pass(0.25), isEmpty);
      expect(film.judge.lostAt, isNull);
      // Nor where it goes back by a little, or the viewer sends it back.
      film.time = 102;
      expect(film.play(1), isEmpty);
      film
        ..seek(20, wasHeld: true)
        ..land(end: 110);
      expect(film.play(2), isEmpty);
      expect(film.judge.lostAt, isNull);
    });

    test('is none long after the line broke, and is well again', () {
      Film wellAgain() {
        final film = Film.playing()
          ..line(lost)
          ..line(back);
        // It had thirty seconds more by then.
        expect(film.play(95), isEmpty);
        return film;
      }

      final broken = wellAgain();
      tries(broken, pictures: 2000, sounds: 3000);
      expect(broken.pass(0.25), isEmpty);
      broken.time = 230;
      expect(broken.play(1), isEmpty);
      final joined = wellAgain()..time = 0;
      expect(joined.play(10), isEmpty);
      expect(joined.judge.lostAt, isNull);
    });

    test('is none where the viewer goes back picture by picture', () {
      final film = Film.playing()
        ..line(lost)
        ..line(back);
      expect(film.play(20), isEmpty);
      film.isPaused = true;
      for (var i = 0; i < 40; i++) {
        film.time -= 0.5;
        expect(film.pass(0.25), isEmpty);
        expect(film.judge.lostAt, isNull);
      }
      film.isPaused = false;
      expect(film.play(1), isEmpty);
    });

    test('is none where a picture stands for long', () {
      final slides = Film.playing()
        ..seek(560)
        ..land(end: 600);
      for (; slides.time < 592; slides.time += 8) {
        expect(slides.pass(8), isEmpty);
      }
      expect(slides.judge.lostAt, isNull);
      slides.time = 600;
      expect(slides.playOut(), isA<FilmIsOver>());
    });

    test('is none for two seconds of sound in very many pieces', () {
      final film = openedAt(400);
      tries(film, pictures: 60, sounds: 2400);
      expect(film.pass(0.25), isEmpty);
      tries(film, pictures: 110, sounds: 3000);
      expect(film.ask(), isA<FilmIsSoughtBehind>());
    });

    test('is none at the end of the film', () {
      // Its last tenth is broken.
      final film = Film.playing();
      expect(film.play(440), isEmpty);
      tries(film, pictures: 1500, sounds: 2500);
      expect(film.pass(0.25), isEmpty);
      film.time = 600;
      expect(film.playOut(), isA<FilmIsOver>());
      final credits = Film.playing()..seek(596);
      expect(credits.pass(0.25), isEmpty);
      tries(credits, pictures: 60);
      credits
        ..land(end: 600)
        ..time = 600;
      expect(credits.playOut(), isA<FilmIsOver>());
      // Of a short one the last seconds, though they are more than a tenth.
      final short = Film.playing(length: 104);
      tries(short, pictures: 100);
      expect(short.pass(0.25), isEmpty);
      short.time = 104;
      expect(short.playOut(), isA<FilmIsOver>());
    });

    test('is one where more than a tenth is broken, up to the end', () {
      final film = Film.playing();
      expect(film.play(300), isEmpty);
      tries(film, pictures: 3000);
      film.time = 600;
      expect(film.playOut(), failsWith(FailureKind.source));
      expect(film.judge.lostAt, const Duration(seconds: 400));
    });

    test('is none where a seek has landed in a pause', () {
      final film = Film.playing()
        ..isPaused = true
        ..seek(400);
      tries(film, pictures: 75);
      expect(film.pass(0.25), isEmpty);
      film
        ..land(end: 430)
        ..time = 403;
      expect(film.pass(0.25), isEmpty);
      expect(film.judge.lostAt, isNull);
      // mpv reads on in the pause: from here on it finds nothing more.
      tries(film, pictures: 75);
      expect(film.pass(0.25), isEmpty);
      expect(film.judge.lostAt, const Duration(seconds: 403));
    });

    test(
      'is none in a film in parts, a channel or a file of this computer',
      () {
        for (final film in [
          Film.playing(isInParts: true),
          Film.playing(length: null, isLive: true),
          Film.playing(source: LocalSource(Uri.file('/films/film.mp4'))),
        ]) {
          film.seek(400);
          tries(film, pictures: 600);
          expect(film.pass(1), isEmpty);
          expect(film.judge.lostAt, isNull);
        }
      },
    );

    test('is none at the start of a film', () {
      final film = Film()..end = 6;
      tries(film, pictures: 600);
      expect(film.ask(), isA<FilmGoesOn>());
      expect(film.judge.lostAt, isNull);
    });

    test('is none where the server says no', () {
      final film = Film.playing()
        ..seek(400)
        ..line(refused403)
        ..land(end: 600)
        ..time = 600;
      expect(film.playOut(), isNot(failsWith(FailureKind.source)));
    });
  });

  test('a server that is lost is asked every two seconds while the picture '
      'stands', () {
    final film = Film.playing()..line(lost);
    final asks = <double>[];
    void pass(double seconds, {void Function()? each}) {
      for (var left = seconds; left > 1e-6; left -= 0.25) {
        film.pass(0.25, each: each);
        if (film.judge.askOrder == AskOrder.now) asks.add(film.second);
      }
    }

    pass(10, each: () => film.time += 0.25);
    expect(asks, isEmpty);
    film.waits = true;
    pass(7);
    expect(asks, [30.25, 32.25, 34.25, 36.25]);
    film
      ..line(back)
      ..waits = false;
    pass(5, each: () => film.time += 0.25);
    expect(asks, hasLength(4));
  });

  group('a server that refuses a film which has played, and is asked again', () {
    /// The seconds at which mpv is told to ask, and to ask no more.
    List<Object> asks(Film film, double seconds, {void Function()? each}) {
      final orders = <Object>[];
      for (var left = seconds; left > 1e-6; left -= 0.25) {
        film.pass(0.25, each: each);
        switch (film.judge.askOrder) {
          case AskOrder.now || AskOrder.anew:
            orders.add(film.second);
          case AskOrder.hold:
            orders.add('hold');
          case null:
        }
      }
      return orders;
    }

    test('is told of at once and once, and the film plays on', () {
      final film = Film.playing()..line(refusedStill);
      final orders = film.pass(29, each: () => film.time += 0.25);
      expect(verdicts(orders), [refusedNow(stands: false)]);
      expect(orders.single.$1, 20.25);
    });

    test('is final once the picture has stood for a minute', () {
      final film = Film.playing()..line(refusedStill);
      film.pass(5, each: () => film.time += 0.25);
      film.waits = true;
      final orders = film.pass(100);
      expect(verdicts(orders), [failsWith(FailureKind.expired, status: 403)]);
      expect(orders.single.$1, closeTo(86, 1));
    });

    test('is final as such though the last of the film came behind it', () {
      // mpv says that it is refused once for all its tries.
      final film = Film.playing()..line(refusedStill);
      expect(verdicts(film.play(2)), [refusedNow(stands: false)]);
      film
        ..waits = true
        ..end = film.end! + 0.5;
      expect(verdicts(film.pass(100)), [
        failsWith(FailureKind.expired, status: 403),
      ]);
    });

    test('is told of though the app has heard that it was lost', () {
      final film = Film.playing()
        ..line(lost)
        ..waits = true;
      expect(verdicts(film.pass(5)), [troubles()]);
      film.line(refusedStill);
      expect(verdicts(film.pass(5)), [refusedNow(stands: true)]);
    });

    test('is told of again when it refuses anew, later on', () {
      final film = Film.playing()
        ..line(refusedStill)
        ..play(1)
        ..line(back)
        ..play(15)
        ..line(refusedStill);
      expect(verdicts(film.play(1)), [refusedNow(stands: false)]);
      expect(film.orders, hasLength(2));
    });

    test('leaves nothing behind when it is back', () {
      final film = Film.playing()
        ..line(refusedStill)
        ..play(1)
        ..line(back);
      expect(film.play(20), isEmpty);
      film.time = film.end = 600;
      expect(film.playOut(), isA<FilmIsOver>());
    });

    test('at a jump has the film wait at the place where it is to go', () {
      final film = Film.playing()..seek(400);
      film
        ..pass(0.25)
        ..line(refusedStill);
      expect(verdicts(film.pass(40)), [refusedNow(stands: true)]);
      film
        ..line(back)
        ..land(end: 402);
      expect(film.play(30), isEmpty);
    });

    test('has a film fail at once that has never played', () {
      final film = Film(remote())
        ..isUp = false
        ..line(refusedStill);
      expect(verdicts(film.pass(1)), [
        failsWith(FailureKind.expired, status: 403),
      ]);
      expect(film.second, 0.25);
    });

    test(
      'is no news if it is one part, as the film goes on with the next one',
      () {
        final film = Film.playing(isInParts: true)..line(refusedStill);
        expect(asks(film, 5, each: () => film.time += 0.25), isEmpty);
        expect(film.orders, isEmpty);
      },
    );

    test('may refuse all of a film in parts, which counts as much', () {
      final film = Film.playing(isInParts: true)..line(refusedStill);
      film
        ..pass(3, each: () => film.time += 0.25)
        ..line(refusesAll);
      final orders = asks(
        film,
        36,
        each: () {
          film.time + 0.25 <= film.end! ? film.time += 0.25 : film.waits = true;
        },
      );
      expect(verdicts(film.orders), [refusedNow(stands: false)]);
      expect(orders, [40, 45, 50, 55]);
      film.line(back);
      film
        ..waits = false
        ..end = 200;
      expect(film.play(60), isEmpty);
    });

    test('refuses one part only, though it has refused all of it', () {
      final film = Film.playing(isInParts: true)
        ..line(refusesAll)
        ..play(1)
        ..line(back)
        ..play(5)
        ..line(refusedStill);
      expect(asks(film, 9, each: () => film.time += 0.25), isEmpty);
      expect(film.orders, hasLength(1));
    });

    test('is left alone while there is much of the film', () {
      final film = Film.playing()..line(refusedStill);
      expect(asks(film, 19, each: () => film.time += 0.25), isEmpty);
    });

    test('is asked every five seconds from ten seconds before its end, and '
        'every ten once the picture has stood for twenty', () {
      final film = Film.playing()..line(refusedStill);
      final orders = asks(
        film,
        75,
        each: () {
          film.time + 0.25 <= film.end! ? film.time += 0.25 : film.waits = true;
        },
      );
      expect(orders, [40, 45, 50, 55, 60, 65, 70, 80, 90]);
    });

    test('is left to mpv at a jump until it has asked twice', () {
      // It may count the connection that the jump has ended for a second more.
      // mpv asks after 0.5 and 1.5 seconds, but not where it is told when.
      final film = Film.playing()..seek(400);
      film
        ..pass(0.25)
        ..line(refusedStill);
      expect(asks(film, 13), [25, 30]);
    });

    test('is asked at once where the film comes to stand later on', () {
      final film = Film.playing()..line(refusedStill);
      expect(asks(film, 3, each: () => film.time += 0.25), isEmpty);
      film.waits = true;
      expect(asks(film, 6), [23.25, 28.25]);
    });

    test('is asked on at the second jump, of which mpv says nothing', () {
      final film = Film.playing()..seek(400);
      film
        ..pass(0.25)
        ..line(refusedStill);
      expect(asks(film, 7), [25]);
      film.seek(500);
      expect(asks(film, 9), [30, 35]);
      film.isPaused = true;
      expect(asks(film, 60), ['hold']);
      film.isPaused = false;
      expect(asks(film, 1), [96.5]);
      expect(verdicts(film.orders), [refusedNow(stands: true)]);
    });

    test('is asked nothing while the film is paused, and at once after it', () {
      final film = Film.playing()..line(refusedStill);
      expect(asks(film, 1, each: () => film.time += 0.25), isEmpty);
      film.isPaused = true;
      expect(asks(film, 300), ['hold']);
      film.isPaused = false;
      expect(asks(film, 4, each: () => film.time += 0.25), [321.25]);
    });

    test('is asked again though it was let in during a pause', () {
      final film = Film.playing()
        ..line(refusedStill)
        ..isPaused = true;
      expect(asks(film, 1), ['hold']);
      film.line(back);
      expect(asks(film, 1), [21.25]);
    });
  });

  group('an outage', () {
    test('is asked about for five minutes of a pause, and when it is over', () {
      final film = Film.playing()
        ..line(lost)
        ..isPaused = true;
      final orders = <AskOrder>[];
      void pass(double seconds) =>
          film.pass(seconds, each: () => orders.addAll([?film.judge.askOrder]));
      pass(295);
      expect(orders, isEmpty);
      pass(600);
      expect(orders, [AskOrder.hold]);
      film.isPaused = false;
      pass(1);
      expect(orders, [AskOrder.hold, AskOrder.now]);
      expect(film.orders, isEmpty);
    });

    test('goes on at the second jump, of which mpv says nothing', () {
      // In DASH a track can be a file of its own, which waits on for what it has
      // asked for before the jump.
      final film = Film.playing(isInParts: true)..seek(400);
      film
        ..line(lost)
        ..seek(500)
        ..isPaused = true;
      final orders = <AskOrder>[];
      film.pass(600, each: () => orders.addAll([?film.judge.askOrder]));
      expect(orders, [AskOrder.hold]);
    });

    test('while the buffer lasts nobody is told', () {
      final film = Film.playing()..line(lost);
      expect(film.pass(30), isEmpty);
    });

    test('is told once, when the picture stands', () {
      final film = Film.playing()..line(busy);
      film.pass(5);
      film.waits = true;
      final orders = film.pass(30);
      expect(verdicts(orders), [
        troubles(status: 503, message: 'HTTP error 503'),
      ]);
      expect(orders.single.$1, closeTo(25.25, 0.01));
    });

    test('that is over is told of no more', () {
      final film = Film.playing()
        ..line(lost)
        ..line(back);
      expect(film.play(1), isEmpty);
      film.waits = true;
      expect(film.pass(14), isEmpty);
    });

    test('goes by what mpv holds where it does not say how far', () {
      final film = Film.playing()
        ..end = null
        ..waits = true
        ..line(lost);
      expect(film.pass(1), hasLength(1));
      film.bytes += 1000;
      film.pass(0.25);
      film.waits = false;
      expect(film.play(11), isEmpty);
      film.waits = true;
      expect(film.pass(14.75), isEmpty);
    });

    // mpv plays on from what curl had fetched before: four megabytes, half a
    // minute of a small film.
    test('is on though mpv still gets what curl had before', () {
      final film = Film.playing()..line(lost);
      expect(film.play(20), isEmpty);
      film.waits = true;
      final orders = film.pass(1);
      expect(verdicts(orders), [
        troubles(message: 'Could not connect to server'),
      ]);
    });

    test('that mpv ended by itself in time is forgotten', () {
      final film = Film.playing()
        ..line('[curl] warn: Timeout was reached, retrying (#1)');
      expect(film.play(1), isEmpty);
      film.waits = true;
      expect(film.pass(14.75), isEmpty);
    });

    group('for a track that was turned off', () {
      Film playing() => Film.playing(isInParts: true)..line(lost);
      final push = isA<FilmNeedsPush>().having((it) => it.to, 'to', 105);

      test('is over with one push, before the app hears of it', () {
        final film = playing()..trackOff();
        expect(film.pass(4, each: () => film.time += 0.25), isEmpty);
        film.waits = true;
        expect(verdicts(film.pass(1)), [push, troubles()]);
      });

      test('is over once the viewer goes on from a pause', () {
        final film = playing()
          ..time = 104
          ..isPaused = true
          ..trackOff();
        expect(film.pass(1), isEmpty);
        film
          ..isPaused = false
          ..waits = true;
        expect(verdicts(film.pass(0.25)), [push]);
      });

      test('is not, if something has come in since', () {
        final film = Film.playing(isInParts: true)..trackOff();
        expect(film.play(1), isEmpty);
        film
          ..line(lost)
          ..waits = true;
        expect(verdicts(film.pass(1)), [troubles()]);
      });

      test('though mpv wanted nothing while the track was on', () {
        final film = playing()
          ..time = 104
          ..isIdle = true
          ..beLate()
          ..trackOff();
        expect(film.pass(1), isEmpty);
        film
          ..isLate = film.isIdle = false
          ..waits = true;
        expect(verdicts(film.pass(1)), [push, troubles()]);
      });

      test('nor if mpv wanted nothing then', () {
        final film = Film.playing(isInParts: true)
          ..isIdle = true
          ..trackOff();
        expect(film.pass(1), isEmpty);
        film
          ..isIdle = false
          ..line(lost)
          ..waits = true;
        expect(verdicts(film.pass(1)), [troubles()]);
      });
    });

    test('is not over for what mpv said before it began', () {
      final film = Film.playing()..waits = true;
      film
        ..beLate()
        ..line(lost);
      expect(verdicts(film.pass(1)), [troubles()]);
      // This came in before it as well.
      film
        ..isLate = false
        ..end = film.end! + 1;
      film.pass(1);
      expect(film.judge.isOut, isTrue);
    });

    test('is over when something comes in while the film stands', () {
      final film = Film.playing()
        ..line(lost)
        ..waits = true;
      expect(film.pass(1), hasLength(1));
      film.end = film.end! + 1;
      film.pass(0.25);
      film.waits = false;
      expect(film.play(11), isEmpty);
      film.waits = true;
      expect(film.pass(14.75), isEmpty);
    });

    test('is not told of when the viewer only moves about in the buffer', () {
      final film = Film.playing()
        ..line(lost)
        ..seek(90, wasHeld: true);
      expect(film.pass(0.75), isEmpty);
      film
        ..target = null
        ..time = 90;
      expect(film.play(2), isEmpty);
      film.seek(95, wasHeld: true);
      expect(verdicts(film.pass(5)), [
        troubles(message: 'Could not connect to server'),
      ]);
    });

    test('whose end mpv never told costs one message, in the next stall', () {
      final film = Film.playing()..line(lost);
      expect(film.play(60), isEmpty);
      film.waits = true;
      expect(film.pass(2), hasLength(1));
      film.end = film.end! + 1;
      film.pass(0.25);
      film.waits = false;
      expect(film.play(11), isEmpty);
      film.waits = true;
      expect(film.pass(14.75), isEmpty);

      final other = Film.playing()
        ..line(lost)
        ..seek(90, wasHeld: true)
        ..pass(0.25)
        ..target = null
        ..time = 90;
      expect(other.play(60), isEmpty);
      other.waits = true;
      expect(other.pass(0.75), isEmpty);
      other.end = other.end! + 1;
      expect(other.pass(14.75), isEmpty);
      other.waits = false;
      expect(other.playOut(), failsWith(FailureKind.source));
    });

    test('is over with the part that mpv gives up', () {
      final film = Film.playing(isInParts: true)
        ..line(busy)
        ..line(gaveUp);
      expect(film.play(1), isEmpty);
      film.waits = true;
      expect(film.pass(14.75), isEmpty);
    });

    test('is not on at a place that mpv has to fetch anew', () {
      final film = Film.playing()
        ..line(lost)
        ..seek(300);
      film.pass(1);
      expect(film.orders, hasLength(1));
      film
        ..target = null
        ..time = 300
        ..end = 302;
      film.orders.clear();
      film.pass(0.25);
      expect(film.play(11), isEmpty);
      film.waits = true;
      expect(film.pass(14.75), isEmpty);
    });

    test('a slow line is no outage', () {
      final film = Film.playing()..waits = true;
      expect(
        film.pass(
          120,
          each: () {
            if (film.second % 10 == 0) film.end = film.end! + 0.1;
          },
        ),
        isEmpty,
      );
    });

    test('fifteen seconds without anything are one', () {
      final film = Film.playing()..waits = true;
      expect(film.pass(14.75), isEmpty);
      expect(verdicts(film.pass(0.25)), [
        troubles(message: 'The server sends nothing.'),
      ]);
    });

    group('on the way to a place in a film without an index', () {
      Film sought() => Film.playing()
        ..seek(500)
        ..end = null;

      test('it is none while mpv reads', () {
        final film = sought();
        var looks = 0;
        // It counts anew once a second, and is asked four times.
        void reads() => film.rate = 500000 + looks++ ~/ 4;
        expect(film.pass(200, each: reads), isEmpty);
      });

      test('it is one as soon as nothing comes any more', () {
        final film = sought();
        var looks = 0;
        film.pass(100, each: () => film.rate = 500000 + looks++ ~/ 4);
        expect(film.pass(15), isEmpty, reason: 'the last count stays');
        expect(verdicts(film.pass(2)), [
          troubles(message: 'The server sends nothing.'),
        ]);
      });

      // Opened at a place it has the same way, and what gives it up after a while
      // is the app.
      test('nor is it one while it opens there', () {
        final film = Film()..target = 500;
        var looks = 0;
        void reads() => film.rate = 500000 + looks++ ~/ 4;
        expect(film.pass(50, each: reads), isEmpty);
        expect(film.pass(30), isEmpty);
        expect(verdicts(film.pass(3)), [failsWith(FailureKind.network)]);
      });

      test('but one that begins at its start shows something in time', () {
        final film = Film()..target = 0;
        var looks = 0;
        final orders = film.pass(
          40,
          each: () => film.rate = 500000 + looks++ ~/ 4,
        );
        expect(orders.single.$1, closeTo(30, 0.5));
        expect(verdicts(orders), [failsWith(FailureKind.network)]);
      });

      // It is told once that the server is there no more. What comes then is no
      // more of an outage, however long the way is.
      test('one that was opened again there is left to read', () {
        final film = Film.playing()
          ..line(noRest)
          ..time = 300
          ..playOut()
          ..pass(0.5);
        expect(film.orders.last.$2, opensAgain);
        film
          ..reopen()
          ..target = 300;
        var looks = 0;
        final orders = film.pass(
          200,
          each: () => film.rate = 500000 + looks++ ~/ 4,
        );
        expect(orders, isEmpty);
        // And as soon as nothing comes, it is tried again as ever.
        expect(verdicts(film.pass(60)).last, opensAgain);
      });
    });

    test('the rate at which a film is read that stands says nothing', () {
      final film = Film.playing()..waits = true;
      var looks = 0;
      final orders = film.pass(20, each: () => film.rate = 500000 + looks++);
      expect(verdicts(orders), [
        troubles(message: 'The server sends nothing.'),
      ]);
    });

    group('calls for another server', () {
      Film parts({double ahead = 6}) =>
          Film.playing(isInParts: true, ahead: ahead);

      /// It plays on what it has, and no more comes.
      void runsOn(Film film, double seconds) =>
          film.pass(seconds, each: () => film.time += 0.25);

      test('once it has lasted for four seconds and little is left', () {
        final film = parts(ahead: 12)..line(lost);
        runsOn(film, 1);
        expect(film.judge.needsOtherServer, isFalse);
        runsOn(film, 2.5);
        expect(film.judge.needsOtherServer, isFalse);
        runsOn(film, 1);
        expect(film.judge.needsOtherServer, isTrue);
      });

      test('not before that if the server is back', () {
        final film = parts()..line(lost);
        runsOn(film, 3);
        film
          ..line(back)
          ..bytes += 1000;
        runsOn(film, 2);
        expect(film.judge.needsOtherServer, isFalse);
      });

      test('later where the server takes its time for each part', () {
        final film = parts();
        for (var part = 0; part < 3; part++) {
          film.pass(3.75);
          expect(film.judge.needsOtherServer, isFalse);
          film.bytes += 1000;
        }
        film.pass(5.25);
        expect(film.judge.needsOtherServer, isFalse);
        film.pass(1);
        expect(film.judge.needsOtherServer, isTrue);
      });

      test('not as long as there is much to play', () {
        final film = parts(ahead: 60)..line(lost);
        runsOn(film, 20);
        expect(film.judge.needsOtherServer, isFalse);
      });

      test('where nothing comes, though nobody says why', () {
        final film = parts();
        runsOn(film, 3);
        expect(film.judge.needsOtherServer, isFalse);
        runsOn(film, 1.5);
        expect(film.judge.needsOtherServer, isTrue);
        // Nor does mpv want anything once it has enough.
        film.isIdle = true;
        film.pass(0.25);
        expect(film.judge.needsOtherServer, isFalse);
      });

      test('where it refuses two parts of a quality', () {
        final film = parts()
          ..line(refused404)
          ..line(leftOut(7));
        film.pass(0.25);
        expect(film.judge.needsOtherServer, isFalse);
        film
          ..line(refused404)
          ..line(leftOut(8));
        film.pass(0.25);
        expect(film.judge.needsOtherServer, isTrue);
      });

      test('nor for the time in which there was no network', () {
        final film = parts()
          ..line(lost)
          ..waits = true
          ..judge.isOffline = true;
        film.pass(20);
        film.judge.isOffline = false;
        film.pass(0.25);
        expect(film.judge.needsOtherServer, isFalse);
        film.pass(4);
        expect(film.judge.needsOtherServer, isTrue);
      });

      test('no more once the film has left the one that was lost', () {
        final film = parts()..line(lost);
        runsOn(film, 5);
        expect(film.judge.needsOtherServer, isTrue);
        film.leaveServer();
        for (var i = 0; i < 60; i++) {
          film
            ..bytes += 1000
            ..end = film.end! + 1;
          runsOn(film, 1);
          expect(film.judge.needsOtherServer, isFalse);
        }
        // This one can be lost, too.
        film.line(lost);
        runsOn(film, 5);
        expect(film.judge.needsOtherServer, isTrue);
      });

      test('soon again, whatever nobody waited for before', () {
        final film = parts(ahead: 9);
        film.pass(3.75);
        for (var i = 0; i < 2; i++) {
          film.pass(20);
          film
            ..seek(300)
            ..land(end: 309);
          film.pass(0.5);
          film.bytes += 1000;
          film.pass(0.5);
        }
        film.pass(3.5);
        expect(film.judge.needsOtherServer, isFalse);
        film.pass(1);
        expect(film.judge.needsOtherServer, isTrue);
      });

      for (final (part, isLate) in [
        (4, false),
        (4, true),
        (5, true),
        (6, true),
      ]) {
        final how = isLate ? 'late' : 'in time';
        test('not while a channel waits for $part s that come $how', () {
          final film = Film()
            ..isLive = true
            ..isInParts = true
            ..time = 0
            ..end = 6;
          film.ask();
          for (final end in [part * 2.0, part * 3.0]) {
            film
              ..end = end
              ..bytes += 1000;
            film.pass(0.25);
          }
          film.comeUp();
          runsOn(film, part * (isLate ? 1.5 : 1) + 0.25);
          expect(film.judge.needsOtherServer, isFalse);
          // But where it stands for that, or for longer, it does.
          runsOn(film, 12);
          expect(film.judge.needsOtherServer, isTrue);
        });
      }

      test('not in a pause, nor without a network, nor of one file', () {
        final paused = parts()
          ..isPaused = true
          ..line(lost);
        paused.pass(6);
        expect(paused.judge.needsOtherServer, isFalse);
        final offline = parts()
          ..judge.isOffline = true
          ..line(lost)
          ..waits = true;
        offline.pass(6);
        expect(offline.judge.needsOtherServer, isFalse);
        final whole = Film.playing(ahead: 6)
          ..line(lost)
          ..waits = true;
        whole.pass(6);
        expect(whole.judge.needsOtherServer, isFalse);
      });
    });

    test('is none while mpv wants nothing', () {
      final film = Film.playing()
        ..seek(300, wasHeld: true)
        ..isIdle = true;
      expect(film.pass(59.75), isEmpty);
      // But a film that is stuck ends.
      expect(verdicts(film.pass(0.25)), [failsWith(FailureKind.network)]);
    });

    test('after a minute of standing still it is final', () {
      final film = Film.playing()
        ..line(lost)
        ..waits = true;
      final orders = film.pass(100);
      expect(verdicts(orders), [
        troubles(),
        failsWith(FailureKind.network, message: 'Could not connect to server'),
      ]);
      expect(orders.last.$1 - orders.first.$1, closeTo(60, 0.3));
    });

    test('the fifteen seconds count for the minute', () {
      final film = Film.playing()..waits = true;
      final orders = film.pass(100);
      expect(orders.last.$1, closeTo(80, 0.3));
      expect(verdicts(orders).last, failsWith(FailureKind.network));
    });

    test('a torrent has three minutes, and says so after fifteen seconds', () {
      final film = Film.playing(source: torrent)..waits = true;
      final orders = film.pass(300);
      expect([for (final (at, _) in orders) at], [35, 200]);
    });

    test('a pause and an offline computer stop the minute', () {
      final film = Film.playing()
        ..line(lost)
        ..waits = true;
      film.pass(30);
      expect(film.judge.isOut, isTrue);
      film.isPaused = true;
      expect(film.pass(300), isEmpty);
      expect(film.judge.isOut, isFalse);
      film.isPaused = false;
      film.pass(1);
      film.judge.isOffline = true;
      expect(film.pass(300), isEmpty);
      film.judge.isOffline = false;
      expect(film.pass(28), isEmpty);
      expect(verdicts(film.pass(2)), [failsWith(FailureKind.network)]);
    });

    test('ten seconds of playing start the count anew, five do not', () {
      List<FilmVerdict> behind(double played) {
        final film = Film.playing()
          ..line(lost)
          ..waits = true
          ..pass(40)
          ..waits = false
          ..play(played)
          ..line(lost)
          ..waits = true;
        return [...verdicts(film.pass(30))];
      }

      expect(behind(5), [failsWith(FailureKind.network)]);
      expect(behind(10), [troubles()]);
    });

    test('a server that breaks off every few seconds of the film ends nothing '
        'while the film gets on', () {
      final film = Film.playing();
      for (var i = 0; i < 30; i++) {
        film
          ..line(lost)
          ..waits = true;
        expect(verdicts(film.pass(10)), everyElement(troubles()));
        film.waits = false;
        expect(film.play(6), isEmpty);
      }
    });

    test(
      'and not while it hardly does, nor a channel that leaps to its edge',
      () {
        for (final (isLive, leap) in [(false, 0), (true, 4)]) {
          final film = Film.playing(
            length: isLive ? null : 600,
            isLive: isLive,
          );
          final failed = <FilmVerdict>[];
          var stood = 0;
          while (failed.isEmpty && stood < 200) {
            film
              ..line(lost)
              ..waits = true;
            failed.addAll(verdicts(film.pass(8)).whereType<FilmHasFailed>());
            stood += 8;
            film
              ..waits = false
              ..time += leap;
            if (failed.isEmpty) film.play(2);
          }
          expect(failed, [failsWith(FailureKind.network)], reason: '$isLive');
          expect(stood, inInclusiveRange(56, 72), reason: '$isLive');
        }
      },
    );

    test('a server that falls silent on each connection is lost, whatever each '
        'of them brings', () {
      /// The film shows [shown] seconds, then it stands for [silences] of five
      /// seconds, and each time a little comes in.
      Film evening({
        required double shown,
        required int silences,
        bool isLive = false,
      }) {
        final film = Film.playing(length: isLive ? null : 600, isLive: isLive);
        bool isOver() => film.orders.any((order) => order.$2 is FilmHasFailed);
        while (film.second < 200 && !isOver()) {
          film.waits = true;
          for (var i = 0; i < silences && !isOver(); i++) {
            film
              ..end = film.end! + 0.2
              ..pass(5)
              ..line(goesOn);
          }
          film.waits = false;
          if (!isOver()) film.play(shown);
        }
        return film;
      }

      for (final isLive in [false, true]) {
        final film = evening(shown: 1, silences: 4, isLive: isLive);
        expect(verdicts(film.orders), [
          troubles(),
          failsWith(FailureKind.network),
        ], reason: '$isLive');
        expect(film.orders.first.$1, closeTo(20 + 11, 2), reason: '$isLive');
        expect(
          film.second,
          inInclusiveRange(20 + 65, 20 + 85),
          reason: '$isLive',
        );
      }
      // Half of it stands. That is no evening, but it is the film.
      expect(
        verdicts(evening(shown: 6, silences: 1).orders),
        everyElement(troubles()),
      );
    });

    test('one that did so once, or while the film played, is not', () {
      final film = Film.playing()..waits = true;
      film
        ..pass(5)
        ..line(goesOn)
        ..end = film.end! + 0.2;
      expect(film.pass(10), isEmpty);
      film.waits = false;
      for (var i = 0; i < 20; i++) {
        expect((film..line(goesOn)).play(5), isEmpty);
      }
    });

    test('and one that sends the same seconds each time costs its minute', () {
      final film = Film.playing();
      final failed = <FilmVerdict>[];
      for (var i = 0; i < 6 && failed.isEmpty; i++) {
        film
          ..line(lost)
          ..waits = true;
        failed.addAll(verdicts(film.pass(12)).whereType<FilmHasFailed>());
        film.waits = false;
        if (failed.isEmpty) film.play(4);
        film.time -= 4;
      }
      expect(failed, [failsWith(FailureKind.network)]);
      expect(film.second, inInclusiveRange(20 + 60, 20 + 60 + 5 * 4));
    });

    test('a computer that slept keeps its minute', () {
      final film = Film.playing()
        ..line(lost)
        ..waits = true
        ..pass(10)
        ..now += const Duration(hours: 8).inMicroseconds;
      expect(film.pass(45), isEmpty);
      expect(film.pass(5), hasLength(1));
    });

    test('a mute mpv ends too', () {
      final film = Film.playing()
        ..answers = false
        ..waits = true;
      expect(verdicts(film.pass(100)), [
        troubles(),
        failsWith(FailureKind.network),
      ]);
    });

    test('a seek does not end it', () {
      final film = Film.playing()
        ..line(lost)
        ..waits = true
        ..pass(40)
        ..seek(400);
      expect(film.pass(18), isEmpty);
      expect(film.pass(4), hasLength(1));
    });
  });

  group('the tries', () {
    /// A channel in one endless file, whose server has hung up.
    Film hungUp() => Film.playing(length: null, isLive: true)..playOut();

    test('come after 0, 1, 2, 4 and then every five seconds', () {
      final film = hungUp();
      final tries = <double>[];
      while (tries.length < 6) {
        while (film.ask() is! FilmOpensAgain) {
          film.now += 250000;
        }
        tries.add(film.second);
        film
          ..reopen()
          ..leave(MpvError.loadingFailed);
      }
      final start = film.orders.first.$1;
      expect(
        [for (final at in tries) at - start],
        [
          for (final at in [0, 1, 3, 7, 12, 17]) closeTo(at, 1.6),
        ],
      );
      expect(
        film.orders.map((it) => it.$2).whereType<FilmIsInTrouble>(),
        hasLength(1),
      );
    });

    test('end the film after a minute', () {
      final film = hungUp();
      while (film.orders.last.$2 is! FilmHasFailed) {
        film.pass(100);
        if (film.orders.last.$2 is! FilmOpensAgain) continue;
        film
          ..reopen()
          ..leave(MpvError.loadingFailed);
      }
      expect(film.orders.last.$1 - film.orders.first.$1, closeTo(60, 1));
      expect(film.orders.last.$2, failsWith(FailureKind.network));
    });

    test('do so, too, though the sound of the film plays on meanwhile', () {
      // The file of its picture is cut off there for good.
      final film = Film.playing(isInParts: true, isDash: true, ahead: 5)
        ..lines([noRest, partial])
        ..pictureStops = 105
        ..readOn();
      final since = film.second;
      while (verdicts(film.play(60)).last is FilmOpensAgain) {
        film
          ..reopen()
          ..lines([noRest, partial])
          ..pass(1)
          ..isUp = true
          ..pictureStops = 105
          ..readOn();
      }
      expect(film.orders.last.$2, failsWith(FailureKind.network));
      expect(film.second - since, inInclusiveRange(60, 80));
    });

    test('come to an end where the sound comes no faster than it plays', () {
      final film = Film.playing(isInParts: true, isDash: true, ahead: 5)
        ..lines([noRest, partial])
        ..pictureStops = 105
        ..readOn();
      final since = film.second;
      while (verdicts(film.play(60)).last is FilmOpensAgain) {
        film
          ..reopen()
          ..lines([noRest, partial])
          ..pass(1)
          ..isUp = true
          ..pictureStops = 105
          ..end = 135;
      }
      expect(film.orders.last.$2, failsWith(FailureKind.network));
      expect(film.second - since, inInclusiveRange(60, 200));
    });

    test('that show nothing for ten seconds are over', () {
      final film = hungUp()..pass(1);
      film.reopen();
      expect(film.pass(10.75), isEmpty);
      expect(verdicts(film.pass(0.5)), [opensAgain]);
    });

    test('that bring something get longer', () {
      final film = hungUp()..pass(1);
      film
        ..reopen()
        ..end = 1;
      expect(film.pass(30, each: () => film.end = film.end! + 0.1), isEmpty);
    });

    test('a page in place of the film does not end them', () {
      final film = hungUp()..pass(1);
      film
        ..reopen()
        ..leave(MpvError.unknownFormat);
      expect(verdicts(film.pass(2)), [opensAgain]);
    });

    test('three pages one after another are what the server has now', () {
      final film = Film.playing()
        ..line('[curl] error: transfer failed: Could not connect to server')
        ..playOut()
        ..pass(1);
      final since = film.second;
      for (var i = 0; i < 2; i++) {
        film
          ..reopen()
          ..leave(MpvError.unknownFormat)
          ..pass(3);
        expect(film.orders.last.$2, opensAgain);
      }
      film
        ..reopen()
        ..leave(MpvError.unknownFormat);
      expect(verdicts(film.pass(1)), [failsWith(FailureKind.expired)]);
      expect(film.second - since, lessThan(8));
    });

    // Of one in a single endless file nobody may know yet that it is a channel.
    for (final (name, isLive) in [
      ('a channel', true),
      ('what may be a channel', false),
    ]) {
      test('pages of $name go on for a minute', () {
        final film = Film.playing(length: isLive ? 600 : null, isLive: isLive)
          ..line('[curl] error: transfer failed: Could not connect to server')
          ..playOut()
          ..pass(1);
        final since = film.second;
        while (film.orders.last.$2 is! FilmHasFailed) {
          film
            ..reopen()
            ..leave(MpvError.unknownFormat)
            ..pass(12);
        }
        expect(film.second - since, inInclusiveRange(50, 80));
      });
    }

    for (final (name, comes) in [
      ('a refusal', (Film film) => film.line(refused403)),
      ('one that brings nothing', (Film film) => film.pass(12)),
    ]) {
      test('pages with $name in between are not three in a row', () {
        final film = Film.playing()
          ..line('[curl] error: transfer failed: Could not connect to server')
          ..playOut()
          ..pass(1);
        void page() => film
          ..reopen()
          ..leave(MpvError.unknownFormat)
          ..pass(6);
        page();
        page();
        film.reopen();
        comes(film);
        film
          ..leave(MpvError.loadingFailed)
          ..pass(12);
        page();
        expect(film.orders.last.$2, opensAgain);
      });
    }

    group('of a film in parts,', () {
      Film sentTo(double to) => Film.playing(isInParts: true)
        ..seek(to)
        ..pass(0.25);

      // As mpv leaves it: at the end, or where it was sent to.
      for (final standsAt in [600.0, 400.0]) {
        test(
          'all of which are pages, is no film that is over, at $standsAt',
          () {
            final film = sentTo(400);
            for (var i = 0; i < 3; i++) {
              film
                ..land()
                ..time = standsAt
                ..playOut();
              expect(film.judge.lostAt, const Duration(seconds: 400));
              film.pass(3);
              expect(film.orders.last.$2, opensAgain);
              expect((film.orders.last.$2 as FilmOpensAgain).at.inSeconds, 400);
              film
                ..reopen()
                ..isUp = true
                ..target = 400;
            }
            film
              ..land()
              ..time = standsAt;
            expect(film.playOut(), failsWith(FailureKind.expired));
            expect(film.judge.lostAt, const Duration(seconds: 400));
          },
        );
      }

      test('pages from before it played again do not count', () {
        final film = sentTo(400);
        void page(double to) {
          film
            ..land()
            ..time = 600;
          expect(film.playOut(), isNot(isA<FilmHasFailed>()));
          expect(verdicts(film.pass(6)).last, opensAgain);
          film
            ..reopen()
            ..isUp = true
            ..target = to;
        }

        for (var i = 0; i < 3; i++) {
          page(400);
        }
        film
          ..land(end: 430)
          ..play(5)
          ..seek(500)
          ..pass(0.25);
        for (var i = 0; i < 3; i++) {
          page(500);
        }
      });

      test('jumps in a pause are no tries', () {
        final film = sentTo(400)..isPaused = true;
        for (final to in [400.0, 300.0, 200.0, 100.0, 50.0]) {
          film
            ..seek(to)
            ..pass(0.25)
            ..land()
            ..time = 600
            ..playOut()
            ..pass(1);
        }
        expect(film.orders, isEmpty);
        film.isPaused = false;
        expect(verdicts(film.pass(6)).last, opensAgain);
        expect((film.orders.last.$2 as FilmOpensAgain).at.inSeconds, 50);
      });

      test(
        'all of which are pages once a lost server is back, is not over',
        () {
          final film = Film.playing(isInParts: true)
            ..line(lost)
            ..seek(400)
            ..pass(1)
            ..line(back)
            ..pass(0.25)
            ..land()
            ..time = 600;
          expect(film.playOut(), isNot(isA<FilmIsOver>()));
          film.pass(3);
          expect(film.orders.last.$2, opensAgain);
        },
      );

      test('one that fails unseen stands where it was sent to', () {
        // mpv says that it is at its end when nothing has come.
        final film = Film()
          ..isInParts = true
          ..hasDecoded = false
          ..seek(560)
          ..pass(0.25)
          ..land()
          ..time = 600;
        expect(film.playOut(), failsWith(FailureKind.source));
        expect(film.judge.lostAt, const Duration(seconds: 560));
      });

      test('a tenth may be missing at its end', () {
        final film = sentTo(545)
          ..land()
          ..time = 600;
        expect(film.playOut(), isA<FilmIsOver>());
      });
    });

    test('a page now and then is none', () {
      final film = Film.playing()
        ..line('[curl] error: transfer failed: Could not connect to server')
        ..playOut()
        ..pass(1);
      for (var i = 0; i < 4; i++) {
        film
          ..reopen()
          ..leave(MpvError.unknownFormat)
          ..pass(6)
          ..reopen()
          ..line(lost)
          ..leave(MpvError.unknownFormat)
          ..pass(6);
      }
      expect(verdicts(film.orders).whereType<FilmHasFailed>(), isEmpty);
    });

    group('of a film that the server refuses then', () {
      Film openedAgain(String refusal) {
        final film = Film.playing()
          ..line('[curl] error: transfer failed: Could not connect to server')
          ..playOut();
        film.pass(1);
        expect(verdicts(film.orders), [troubles(), opensAgain]);
        return film
          ..reopen()
          ..line(refusal)
          ..leave(MpvError.loadingFailed);
      }

      // mpv asks again by itself only once a film is open.
      test('go on for a minute, and the app hears why at once', () {
        final film = openedAgain(refused403);
        final since = film.second;
        expect(film.ask(), refusedNow(stands: true));
        while (verdicts(film.pass(12)).lastOrNull is FilmOpensAgain) {
          film
            ..reopen()
            ..line(refused403)
            ..leave(MpvError.loadingFailed);
        }
        expect(
          film.orders.last.$2,
          failsWith(FailureKind.expired, status: 403),
        );
        expect(film.second - since, inInclusiveRange(50, 80));
      });

      test('go on well once it lets the film in', () {
        final film = openedAgain(refused403);
        expect(verdicts(film.pass(3)).last, opensAgain);
        film
          ..reopen()
          ..isUp = true
          ..end = 160;
        expect(verdicts(film.play(20)).whereType<FilmHasFailed>(), isEmpty);
      });

      test('end where it says that there is no such film', () {
        expect(
          openedAgain(refused404).ask(),
          failsWith(FailureKind.network, status: 404),
        );
      });
    });

    test('rest in a pause', () {
      final film = hungUp()..isPaused = true;
      expect(film.pass(300), isEmpty);
      film.isPaused = false;
      expect(verdicts(film.pass(1)), [opensAgain]);
    });

    test('go on where the film stands', () {
      final film = Film.playing()
        ..time = 130
        ..line('[curl] error: transfer failed: Could not connect to server')
        ..playOut()
        ..pass(1);
      expect(
        (film.orders.last.$2 as FilmOpensAgain).at,
        const Duration(seconds: 130),
      );
    });

    test('a seek back into what mpv holds calls them off', () {
      final film = hungUp()..seek(60, wasHeld: true);
      expect(film.pass(0.5), isEmpty);
      film.target = null;
      expect(film.play(3), isEmpty);
    });

    test('a new encoder starts them', () {
      final film = Film.playing(length: null, isLive: true, isInParts: true)
        ..line(
          '[ffmpeg/demuxer] warn: hls: Media sequence changed unexpectedly: 10003 -> 4',
        );
      expect(film.pass(5), isEmpty);
      film
        ..waits = true
        ..pass(1);
      expect(verdicts(film.orders), [troubles(), opensAgain]);
    });

    test('a live stream that is over by now does not begin again', () {
      final film = Film.playing(length: null, isLive: true, isInParts: true)
        ..leave(MpvError.loadingFailed)
        ..pass(1);
      film
        ..reopen()
        ..end = 12
        ..mpvLength = 7200;
      expect(film.ask(), isA<FilmIsOver>());
    });

    // mpv counts from the first picture on, and pictures that need it can lie
    // before it.
    test('nor does it if its first look comes too early', () {
      final film = Film.playing(length: null, isLive: true, isInParts: true)
        ..leave(MpvError.loadingFailed)
        ..pass(1);
      film
        ..reopen()
        ..end = -0.059
        ..mpvLength = 112;
      expect(film.ask(), isNot(isA<FilmIsOver>()));
      film.end = 0.4;
      expect(film.ask(), isA<FilmIsOver>());
    });

    test('a channel that begins with an advertisement stays one', () {
      final film = Film(remote(type: MediaType.hls, isLive: true))
        ..length = null
        ..isLive = true
        ..isInParts = true
        ..mpvLength = 6
        ..end = -988
        ..comeUp();
      film
        ..play(1)
        ..mpvLength = 12
        ..end = 6
        ..play(5)
        ..line(noList)
        ..mpvLength = null
        ..playOut()
        ..pass(0.5);
      expect(verdicts(film.orders), [troubles(), opensAgain]);
    });

    test('one that goes on does', () {
      final film = Film.playing(length: null, isLive: true, isInParts: true)
        ..leave(MpvError.loadingFailed)
        ..pass(1);
      film
        ..reopen()
        ..end = 12
        ..isUp = true;
      expect(film.play(20), isEmpty);
      // The clock of an advertisement begins anew. mpv's length stays.
      film
        ..mpvLength = film.end
        ..end = 3;
      expect(film.play(20), isEmpty);
    });

    test('nor is one over that begins with an advertisement', () {
      final film = Film.playing(length: null, isLive: true, isInParts: true)
        ..leave(MpvError.loadingFailed)
        ..pass(1);
      film
        ..reopen()
        ..isUp = true
        ..mpvLength = 6
        ..end = -988;
      expect(film.play(1), isEmpty);
    });

    test('an rtmp stream that falls silent starts them', () {
      final film = Film.playing(
        source: remote(address: 'rtmp://host.example/live', isLive: true),
        length: null,
        isLive: true,
      )..waits = true;
      expect(film.pass(14.75), isEmpty);
      expect(verdicts(film.pass(1)), [troubles(), opensAgain]);
    });
  });

  group('a hole', () {
    const leap =
        '[cplayer] warn: Invalid video timestamp: 130.000000 -> 136.000000';

    test('is played over with one push', () {
      final film = Film.playing(isInParts: true)
        ..lines([refused404, leftOut(21)]);
      expect(film.play(30), isEmpty);
      film.line(leap);
      expect(verdicts(film.play(5)), [
        isA<FilmNeedsPush>().having((it) => it.to, 'to', 136),
      ]);
      film.line(leap);
      expect(film.play(5), isEmpty);
    });

    test('a cut in a playlist is none', () {
      final film = Film.playing(isInParts: true)
        ..play(30)
        ..line(leap);
      expect(film.play(5), isEmpty);
    });

    test('a leap far from it is none', () {
      final film = Film.playing(isInParts: true, ahead: 100)
        ..lines([refused404, leftOut(35)])
        ..line(leap);
      expect(film.play(5), isEmpty);
    });

    test('a picture that stands at one is pushed on once', () {
      final film = Film.playing(isInParts: true, isDash: true)
        ..lines([
          refused404,
          '[ffmpeg/demuxer] warn: dash: Failed to open fragment of playlist',
        ]);
      film.play(30);
      expect(film.time, 130);
      expect(film.pass(0.5, each: () => film.end = film.end! + 0.25), isEmpty);
      expect(verdicts(film.pass(3, each: () => film.end = film.end! + 0.25)), [
        isA<FilmNeedsPush>().having((it) => it.to, 'to', 130.5),
      ]);
    });

    group('from when the server was away', () {
      const awayAt21 = [lost, gaveUp];
      final fetchedAgain = isA<FilmOpensAgain>().having(
        (it) => it.at.inMilliseconds,
        'at',
        closeTo(130000, 300),
      );
      final playedOver = isA<FilmNeedsPush>().having((it) => it.to, 'to', 136);

      test('is fetched again', () {
        final film = Film.playing(isInParts: true)
          ..lines([...awayAt21, leftOut(21), back]);
        expect(film.play(30), isEmpty);
        film.line(leap);
        expect(verdicts(film.play(5)), [fetchedAgain]);
      });

      // It would be the first that the film asks for, and never come.
      test('is played over if the server had others meanwhile', () {
        final film = Film.playing(isInParts: true)
          ..lines([lost, gaveUpPart, leftOut(21)]);
        expect(film.play(30), isEmpty);
        film.line(leap);
        expect(verdicts(film.play(5)), [playedOver]);
        // Of one that had come in part FFmpeg says nothing.
        final other = Film.playing(isInParts: true)..lines([lost, gaveUpPart]);
        expect(other.play(30), isEmpty);
        other.line(leap);
        expect(verdicts(other.play(5)), [playedOver]);
        film.lines([lost, gaveUp, leftOut(40), back]);
        expect(film.play(20), isEmpty);
        film.time += 6;
        expect(verdicts(film.play(5)), [isA<FilmOpensAgain>()]);
      });

      test('is fetched from its start, though mpv is past it', () {
        final film = Film.playing(isInParts: true)
          ..lines([...awayAt21, leftOut(21), back]);
        expect(film.play(30), isEmpty);
        // The position goes on from where it was.
        film
          ..time = 136
          ..positionAhead = -6;
        expect(verdicts(film.play(5)), [fetchedAgain]);
      });

      // Where the sound leaps first, mpv begins anew behind the hole.
      test('is fetched though mpv plays on behind it without a word', () {
        final film = Film.playing(isInParts: true)
          ..lines([...awayAt21, leftOut(21), back]);
        expect(film.play(30), isEmpty);
        film.time = 136;
        expect(verdicts(film.play(5)), [fetchedAgain]);
        // One that the server refused is not there.
        final other = Film.playing(isInParts: true)
          ..lines([refused404, leftOut(21)]);
        expect(other.play(30), isEmpty);
        other.time = 136;
        expect(other.play(5), isEmpty);
      });

      test('is fetched however long it is', () {
        for (final gap in [6, 12, 29]) {
          final film = Film.playing(isInParts: true)
            ..lines([...awayAt21, leftOut(21), back]);
          expect(film.play(30), isEmpty);
          film
            ..time = 130.0 + gap
            ..end = 200;
          expect(verdicts(film.play(5)), [fetchedAgain], reason: '$gap');
        }
      });

      test('is no leap where a new file begins elsewhere', () {
        final film = Film.playing(isInParts: true)
          ..reopen()
          ..time = 500
          ..end = 503
          ..lines([...awayAt21, leftOut(83)])
          ..comeUp();
        expect(film.play(1), isEmpty);
      });

      test('has a while to come up again, however long the film stood', () {
        final film = Film.playing(isInParts: true)..lines(awayAt21);
        expect(film.pass(30, each: () => film.time += 0.25), isEmpty);
        film
          ..waits = true
          ..line(leftOut(21));
        expect(verdicts(film.pass(50)), [troubles()]);
        film
          ..end = 200
          ..waits = false
          ..line(back);
        expect(film.play(2), isEmpty);
        film.time += 6;
        expect(verdicts(film.play(1)), [isA<FilmOpensAgain>()]);
        film.reopen();
        expect(verdicts(film.pass(30)), isNot(contains(isA<FilmHasFailed>())));
      });

      test(
        'is not fetched for a seek, nor for a film at four times the speed',
        () {
          final film = Film.playing(isInParts: true)
            ..lines([...awayAt21, leftOut(21), back]);
          expect(film.pass(7, each: () => film.time += 1), isEmpty);
          film
            ..seek(135, wasHeld: true)
            ..land();
          expect(film.play(2), isEmpty);
        },
      );

      test('is fetched where the picture stands', () {
        final film = Film.playing(isInParts: true, isDash: true)
          ..lines([
            ...awayAt21,
            '[ffmpeg/demuxer] warn: dash: Failed to open fragment of playlist',
            back,
          ]);
        expect(film.play(30), isEmpty);
        final orders = film.pass(3, each: () => film.end = film.end! + 0.25);
        expect(verdicts(orders), [fetchedAgain]);
      });

      test('is fetched after the film has stood for it', () {
        final film = Film.playing(isInParts: true)..lines(awayAt21);
        expect(film.pass(30, each: () => film.time += 0.25), isEmpty);
        film
          ..waits = true
          ..line(leftOut(21));
        expect(verdicts(film.pass(20)), [troubles()]);
        film
          ..end = 140
          ..waits = false;
        expect(film.pass(0.25), isEmpty);
        film.line(leap);
        expect(verdicts(film.pass(1)), [fetchedAgain]);
      });

      test('is played over if it is there again', () {
        final film = Film.playing(isInParts: true)
          ..lines([...awayAt21, leftOut(21), back])
          ..play(30)
          ..line(leap);
        expect(verdicts(film.play(5)), [fetchedAgain]);
        film
          ..reopen()
          ..end = 131
          ..comeUp()
          ..lines([...awayAt21, leftOut(21), back]);
        expect(film.play(1), isEmpty);
        film
          ..time = 130
          ..line(leap);
        expect(verdicts(film.play(5)), [playedOver]);
      });

      // Picture and sound may have lost different parts by then.
      test('and what is lost while it opens again is fetched as well', () {
        final film = Film.playing(isInParts: true, ahead: 1);
        expect(film.play(30), isEmpty);
        film
          ..end = 131
          ..lines([...awayAt21, leftOut(21), back, leap]);
        expect(verdicts(film.pass(0.25)), [fetchedAgain]);
        film
          ..reopen()
          ..end = 131
          ..comeUp()
          ..end = 136
          ..lines([lost, gaveUp, leftOut(22), back]);
        expect(film.play(6), isEmpty);
        film
          ..end = 190
          ..line('[cplayer] warn: Invalid video timestamp: 136.0 -> 142.0');
        expect(verdicts(film.pass(0.25)), [
          isA<FilmOpensAgain>().having(
            (it) => it.at.inMilliseconds,
            'at',
            closeTo(136000, 500),
          ),
        ]);
      });

      test('is played over while the server is away once more', () {
        final film = Film.playing(isInParts: true)
          ..lines([...awayAt21, leftOut(21), back]);
        expect(film.play(29), isEmpty);
        film.line(lost);
        expect(film.pass(1, each: () => film.time += 0.25), isEmpty);
        film.line(leap);
        expect(verdicts(film.pass(1, each: () => film.time += 0.25)), [
          playedOver,
        ]);
      });

      test('is played over on a live stream, and where no seek goes', () {
        for (final isLive in [true, false]) {
          final film = Film.playing(isInParts: true, isLive: isLive)
            ..canSeek = isLive
            ..lines([...awayAt21, leftOut(21), back])
            ..play(30)
            ..line(leap);
          expect(verdicts(film.play(5)), [playedOver], reason: '$isLive');
        }
      });
    });

    test('with nothing behind it yet waits', () {
      final film = Film.playing(isInParts: true, isDash: true, ahead: 0)
        ..lines([refused404, leftOut(17)]);
      expect(film.pass(5), isEmpty);
    });

    test('a picture that stands elsewhere is left alone', () {
      final film = Film.playing(isInParts: true);
      expect(film.pass(8, each: () => film.end = film.end! + 0.25), isEmpty);
    });
  });

  test('the first 404 of a live DASH turns its read-ahead down', () {
    final film = Film.playing(
      length: null,
      isLive: true,
      isInParts: true,
      isDash: true,
    )..line(refused404);
    expect(verdicts(film.play(1)), [isA<FilmReadsTooFar>()]);
    film.line(refused404);
    expect(film.play(5), isEmpty);
    // A film asks for one fragment more than it has.
    final other = Film.playing(isInParts: true, isDash: true)..line(refused404);
    expect(other.play(1), isEmpty);
  });
}
