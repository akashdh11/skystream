import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/client/mpv_error.dart';
import 'package:sky_player_mpv/src/client/mpv_event.dart';
import 'package:sky_player_mpv/src/engine/film_judge.dart';
import 'package:sky_player_mpv/src/engine/film_reading.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

// A film from its first picture to its last, or to where it fails. What happens
// to its server and what the viewer does is left to chance. The same number is
// the same story each time. The checks go by what was true of the server and
// what the viewer saw, never by what the judge has noted.
void main() {
  test('whatever happens to the server, the film goes on if it can', () {
    for (var number = 0; number < 150; number++) {
      final story = _Story(number, _Fate.comesBack)..tell();
      story.check();
      expect(story.last, isA<FilmIsOver>(), reason: '$story');
    }
  });

  test('a server that is gone for good costs a minute', () {
    for (var number = 0; number < 100; number++) {
      final story = _Story(number, _Fate.goesForGood)..tell();
      story.check();
      final last = story.last;
      expect(last, isA<FilmHasFailed>(), reason: '$story');
      expect(
        (last as FilmHasFailed).failure.kind,
        FailureKind.network,
        reason: '$story',
      );
      // Silence counts after fifteen seconds, for each new request.
      final longest = 75 + 15 * story.soughtInVain;
      expect(
        story.stoodInVain,
        inInclusiveRange(45, longest),
        reason: '$story',
      );
    }
  });

  test('a link that runs out is never the end of the film', () {
    for (var number = 0; number < 100; number++) {
      final story = _Story(number, _Fate.runsOut)..tell();
      story.check();
      final last = story.last;
      expect(last, isA<FilmHasFailed>(), reason: '$story');
      expect(
        (last as FilmHasFailed).failure.kind,
        FailureKind.expired,
        reason: '$story',
      );
      expect(story.stoodInVain, lessThan(20), reason: '$story');
    }
  });
}

enum _Fate { comesBack, goesForGood, runsOut }

enum _Server { serves, isGone, isBusy, isSilent, refuses }

/// A film of ten minutes, its server, mpv and the viewer. mpv is one of three:
/// ours, one that says nothing in its log, or one without our patch, whose reader
/// gives up at once.
class _Story {
  _Story(this.number, this.fate) : random = Random(number * 3 + fate.index) {
    isMute = random.nextInt(5) == 0 && fate != _Fate.runsOut;
    // One that gives up and says nothing looks like a file that is cut off.
    isPatient = random.nextInt(4) > 0 || isMute;
    speed = 1.5 + random.nextInt(20);
    // When what happens to the server, one after the other.
    var at = 20.0 + random.nextInt(60);
    if (fate == _Fate.comesBack) {
      while (at < 500) {
        final long = 1.0 + random.nextInt(35);
        final how = _Server.values[1 + random.nextInt(3)];
        plan.addAll([(at, how), (at + long, _Server.serves)]);
        // It plays for a while before the next one.
        at += long + 40 + random.nextInt(100);
      }
    } else {
      at += random.nextInt(300);
      plan.add((
        at,
        fate == _Fate.runsOut
            ? _Server.refuses
            : _Server.values[1 + random.nextInt(3)],
      ));
    }
  }

  final int number;
  final _Fate fate;
  final Random random;
  late final bool isMute;
  late final bool isPatient;

  /// How many seconds of the film come in a second.
  late final double speed;
  final List<(double, _Server)> plan = [];

  final judge = FilmJudge(
    RemoteSource(
      uri: Uri.parse('https://host.example/film.m3u8?token=1'),
      mediaType: MediaType.hls,
    ),
  );

  static const length = 600.0;
  static const step = 0.25;
  static const ahead = 40.0;
  static const segment = 6.0;

  // What is true.
  double now = 0;
  _Server server = _Server.serves;
  double time = 0;
  double end = 5;
  bool hasGivenUp = false;
  bool waits = false;
  bool isPaused = false;
  double pausedUntil = 0;
  double? target;
  double landsAt = 0;

  /// How much is left out behind [end]. It is a hole once something comes in
  /// behind it.
  double skipped = 0;

  /// The holes in what mpv holds.
  final List<({double from, double to})> holes = [];
  bool standsAtHole = false;

  // mpv's way with its server.
  double? lostSince;
  double asksAt = 0;

  /// How many seconds of the film curl still has once the server is lost.
  double rest = 0;

  /// How often the viewer tried another place while the server said nothing.
  int soughtInVain = 0;
  int refusedParts = 0;

  // The file.
  int file = 0;
  int place = 0;
  bool wasHeld = false;
  bool isUp = true;
  MpvEndFile? ended;
  double comesUpAt = 0;

  int count = 0;
  FilmReading? seen;

  // What came of it.
  FilmVerdict? last;
  final List<String> log = [];

  /// How long the viewer has waited while the server gave nothing, since the film
  /// last played for ten seconds.
  double stoodInVain = 0;
  double playedFor = 0;
  double playedSinceTold = 100;
  final List<String> texts = [];

  @override
  String toString() =>
      'story $number, ${fate.name}, '
      '${isMute ? 'mute, ' : ''}${isPatient ? 'patient' : 'impatient'}, '
      'plan $plan\n${log.join('\n')}';

  bool get isAtEnd =>
      isUp &&
      ended == null &&
      target == null &&
      hasReadAll &&
      time >= end - 0.1;
  bool get hasReadAll => hasGivenUp || end >= length;
  bool get stands =>
      !isPaused && (!isUp || waits || target != null || ended != null);

  void say(String prefix, String level, String text) {
    if (isMute) return;
    judge.read(
      MpvLogMessage(prefix: prefix, level: level, text: text),
      number: ++count,
      file: file,
    );
  }

  void tell() {
    for (now = 0; now < 4000 && last == null; now += step) {
      while (plan.isNotEmpty && plan.first.$1 <= now) {
        server = plan.removeAt(0).$2;
        log.add('$now server ${server.name}, at $time of $end');
      }
      _view();
      _open();
      _load();
      _play();
      _judge();
    }
  }

  void check() {
    for (final text in texts) {
      expect(text, isNot(contains('://')));
      expect(text.length, inInclusiveRange(1, 300));
    }
    expect(last, isNotNull, reason: '$this');
    expect(judge.isOffline, isFalse);
    if (last is FilmIsOver) {
      expect(time, greaterThan(length - 6), reason: '$this');
    }
  }

  void _view() {
    if (isPaused && now >= pausedUntil) isPaused = false;
    if (isPaused || now < 5) return;
    switch (random.nextInt(1200)) {
      case 0:
        isPaused = true;
        pausedUntil = now + random.nextInt(100);
        log.add('$now paused until $pausedUntil');
      case 1 when isUp && ended == null:
        final to = min(length - 20, max(1, time + random.nextInt(80) - 40));
        log.add('$now seek from $time to $to');
        place++;
        if (server == _Server.isSilent) soughtInVain++;
        target = to.toDouble();
        wasHeld = to >= max(0, time - 20) && to < end - 1;
        landsAt = now + 0.3;
        waits = false;
        refusedParts = 0;
        if (wasHeld) break;
        // Forward of what an mpv that has given up holds it asks for nothing.
        if (to > end && hasGivenUp) break;
        hasGivenUp = false;
        end = to - 2;
        lostSince = null;
        holes.clear();
        skipped = 0;
      default:
    }
  }

  /// The file that was opened again comes up, or it doesn't.
  void _open() {
    if (isUp || ended != null || now < comesUpAt) return;
    switch (server) {
      case _Server.serves:
        isUp = true;
        end = time + 3;
        hasGivenUp = false;
        lostSince = null;
        target = null;
      case _Server.isSilent:
        break;
      case _Server.isGone || _Server.isBusy || _Server.refuses:
        say('curl', 'error', switch (server) {
          _Server.isGone => 'error: Could not connect to server',
          _Server.isBusy => 'HTTP error 503',
          _ => 'HTTP error 403',
        });
        ended = const MpvEndFile(
          entryId: 1,
          reason: MpvEndFileReason.error,
          error: MpvError.loadingFailed,
        );
    }
  }

  void _load() {
    if (!isUp || ended != null || hasReadAll) return;
    if (end >= time + ahead) return;
    if (server == _Server.serves) {
      if (lostSince case final since?) {
        // The next time it asks.
        if (now < asksAt) return;
        lostSince = null;
        say('curl', 'warn', 'The server is back after ${now - since} s');
      }
      refusedParts = 0;
      rest = random.nextBool() ? 0 : random.nextDouble() * 20;
      if (skipped > 0) holes.add((from: end, to: end + skipped));
      end = min(length, end + skipped + speed * step);
      skipped = 0;
      return;
    }
    if (server == _Server.refuses) {
      // Each part takes four answers.
      if (random.nextInt(3) > 0) return;
      say('curl', 'error', 'HTTP error 403');
      say(
        'ffmpeg/demuxer',
        'warn',
        'hls: Failed to open segment 7 of playlist 0',
      );
      if (++refusedParts % 4 != 0) return;
      say(
        'ffmpeg/demuxer',
        'warn',
        'hls: Segment 7 of playlist 0 failed too many times, skipping',
      );
      if (!isPatient && refusedParts > 40) hasGivenUp = true;
      return;
    }
    final since = lostSince;
    if (since == null) {
      if (server == _Server.isSilent && !isPatient) return;
      lostSince = now;
      asksAt = now + 1;
      if (!isPatient) {
        // It skips all that is left.
        say('curl', 'error', 'transfer failed: Could not connect to server');
        hasGivenUp = true;
      } else {
        final what = server == _Server.isBusy
            ? 'HTTP error 503'
            : 'Could not connect to server';
        say('curl', 'warn', 'Lost the server ($what), waiting for it');
      }
      return;
    }
    // What curl had fetched before.
    if (isPatient && rest > 0) {
      final more = min(rest, speed * step);
      rest -= more;
      end = min(length, end + more);
      return;
    }
    if (now >= asksAt) asksAt = now + 5;
    if (server != _Server.isBusy || now - since < 20) return;
    // One part is given up.
    say('curl', 'warn', 'Gave up on the server after 20.0 s');
    say(
      'ffmpeg/demuxer',
      'warn',
      'hls: Segment 7 of playlist 0 failed too many times, skipping',
    );
    lostSince = null;
    skipped += segment;
    if (end + skipped >= length) hasGivenUp = true;
  }

  void _play() {
    if (target case final to? when now >= landsAt && isUp && ended == null) {
      if (end >= to + 1 || end >= length) {
        target = null;
        time = to;
      } else if (hasReadAll) {
        // At the end of what it has.
        target = null;
        time = max(0, end);
      }
    }
    if (isPaused || !isUp || ended != null || target != null) return;
    waits = !hasReadAll && (waits ? end - time < 3 : end - time <= 0.25);
    if (waits || time >= end) return;
    standsAtHole = holes.any((hole) => time >= hole.from && time < hole.to);
    if (!standsAtHole) time = min(end, time + step);
  }

  void _judge() {
    final isPlaying =
        !isPaused && isUp && ended == null && target == null && !waits;
    if (isPlaying && time < end) {
      playedFor += step;
      playedSinceTold += step;
      if (playedFor >= 10) stoodInVain = 0;
    } else {
      if (stands) playedFor = 0;
      if (!isPaused && server != _Server.serves) stoodInVain += step;
    }

    // What mpv holds is from the last look. Lines came in since.
    final old = seen;
    final isThere = old != null && old.place == place;
    seen = FilmReading(
      file: file,
      place: place,
      asked: ++count,
      bufferEnd: end,
      hasReadAll: hasReadAll,
      isIdle: hasReadAll || end >= time + ahead,
    );
    final verdict = judge.judge(
      FilmReading(
        file: file,
        place: place,
        wasHeld: wasHeld,
        asked: isThere ? old.asked : null,
        bufferEnd: isThere ? old.bufferEnd : null,
        hasReadAll: isThere && old.hasReadAll,
        isIdle: isThere && old.isIdle,
        time: target ?? time,
        position: _position(target ?? time),
        length: const Duration(seconds: 600),
        mpvLength: length,
        end: ended,
        isUp: isUp,
        isPaused: isPaused,
        stands: stands,
        isPlaying: isPlaying && !isAtEnd,
        isAtEnd: isAtEnd,
        isInParts: true,
      ),
      (now * 1e6).round(),
    );
    switch (verdict) {
      case FilmGoesOn() || FilmWaits():
        break;
      case FilmIsOver():
        last = verdict;
        log.add('$now over at $time');
      case FilmHasFailed(:final failure):
        last = verdict;
        texts.add(failure.message);
        log.add('$now failed at $time: $failure');
      case FilmIsInTrouble(:final failure):
        texts.add(failure.message);
        log.add('$now told at $time: ${failure.message}');
        expect(failure.recoverable, isTrue);
        expect(playedSinceTold, greaterThanOrEqualTo(10), reason: '$this');
        expect(isPlaying && !isAtEnd, isFalse, reason: '$this');
        playedSinceTold = 0;
      case FilmOpensAgain(:final at):
        log.add('$now opens again at $at');
        file++;
        place++;
        wasHeld = isUp = waits = false;
        ended = target = null;
        time = at.inMicroseconds / 1e6;
        end = time;
        holes.clear();
        skipped = 0;
        hasGivenUp = false;
        refusedParts = 0;
        comesUpAt = now + 0.25 + random.nextInt(8) / 4;
      case FilmNeedsPush(:final to):
        log.add('$now pushed from $time to $to');
        final hole = holes
            .where((hole) => time >= hole.from - 1 && time < hole.to)
            .firstOrNull;
        time = max(to, hole?.to ?? to);
      case FilmReadsTooFar() || FilmIsSoughtBehind() || FilmIsSilent():
        fail('No such thing in a film.');
    }
  }

  static Duration _position(double time) =>
      Duration(milliseconds: (time * 1000).round());
}
