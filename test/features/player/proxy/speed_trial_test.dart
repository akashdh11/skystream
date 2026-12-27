// What a trial finds, on a clock of the test's own and with bytes that are only
// counted: nothing here waits for real time.
import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/proxy/several_reads.dart'
    show SlowWay, needOf;
import 'package:skystream/features/player/data/proxy/speed_trial.dart';

const _mb = 1000000;

/// Three hours of 4K, which needs 2.6 MB a second.
const _length = 28080 * _mb;
const _lasts = Duration(hours: 3);

/// How much a connection brings in its first second, its second, and so on, in
/// MB. The last one stays.
typedef _Curve = List<double>;

/// As it was measured on a file host on 27 December 2026.
const _Curve _slowStart = [0, 0.4, 2, 4.5, 9.9, 13.6];

/// A connection as [curve] has it, with [atOnce] bytes the moment it answers.
/// [share] is how much of that it gets now. With [lump] it comes in lumps, one
/// in so many tenths of a second.
final class _Read implements TrialRead {
  _Read(
    this.curve, {
    this.atOnce = 0,
    this.share = _whole,
    this.endsAfter,
    this.lump = 1,
    this.answers,
  });

  static double _whole() => 1;

  final _Curve curve;
  final int atOnce;
  final double Function() share;
  final int? endsAfter;
  final int lump;

  /// After what time it answers, if that is another than the others'.
  final Duration? answers;
  final Completer<Never> _end = Completer()..future.ignore();

  double _bytes = 0;
  int _come = 0;
  Timer? _timer;

  void begin() {
    var tenths = 0;
    _bytes = atOnce.toDouble();
    _come = atOnce;
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      final second = tenths++ ~/ 10;
      _bytes +=
          curve[second < curve.length ? second : curve.length - 1] *
          share() *
          _mb /
          10;
      if (tenths % lump == 0) _come = _bytes.floor();
      if (endsAfter case final most? when _bytes >= most) {
        leave();
        if (!_end.isCompleted) _end.completeError(const HttpException('over'));
      }
    });
  }

  void leave() => _timer?.cancel();

  @override
  int get length => _length;

  @override
  int get bytes => _come;

  @override
  Future<Never> get end => _end.future;
}

void main() {
  /// The parts that were asked for, and when.
  late List<({int from, int to, Duration at})> asked;
  late List<_Read> reads;

  setUp(() {
    asked = [];
    reads = [];
  });

  /// Runs a trial over [connections], in that order, each of which answers after
  /// [answers]. Null in the list is a refusal. Gives the result, and how long it
  /// took.
  (TrialResult?, Duration) run(
    List<_Read? Function()> connections, {
    Duration answers = const Duration(milliseconds: 300),
    Duration? lasts = _lasts,
    double at = 0.4,
    Duration? goneAfter,
  }) => fakeAsync((async) {
    final begun = clock.now();
    final trial = SpeedTrial(
      start: (_, _, from, to) async {
        // The film's length: any connection has that.
        if (to - from == 1) return _Read(const [1]);
        asked.add((from: from, to: to, at: clock.now().difference(begun)));
        final read = connections[asked.length - 1]();
        await Future<void>.delayed(read?.answers ?? answers);
        if (read == null) throw const HttpException('refused');
        reads.add(read..begin());
        return read;
      },
    );
    TrialResult? result;
    Duration? took;
    unawaited(
      trial
          .of(
            Uri.parse('http://127.0.0.1/film'),
            at: at,
            lasts: lasts,
            gone: goneAfter == null ? null : Future.delayed(goneAfter),
          )
          .then((found) {
            result = found;
            took = clock.now().difference(begun);
          }),
    );
    async.elapse(const Duration(seconds: 30));
    for (final read in reads) {
      read.leave();
    }
    expect(took, isNotNull);
    expect(async.periodicTimerCount, 0);
    return (result, took!);
  });

  List<_Read? Function()> three(_Read? Function() connection) =>
      List.filled(3, connection);

  test('a server that holds each connection back gives three of them three '
      'times as much, and says so within five seconds', () {
    final (result, took) = run(three(() => _Read(const [1])));
    expect(result!.length, _length);
    expect(result.one, closeTo(1.0 * _mb, 0.05 * _mb));
    expect(result.three, closeTo(3.0 * _mb, 0.15 * _mb));
    expect(took, lessThan(const Duration(seconds: 5)));
    expect(asked, hasLength(3));
  });

  test('one that sends in lumps is measured like any other', () {
    for (final lump in [2, 3, 7, 10]) {
      asked.clear();
      reads.clear();
      final (result, took) = run(three(() => _Read(const [1], lump: lump)));
      expect(result, isNotNull, reason: '$lump');
      expect(result!.one, closeTo(1.0 * _mb, 0.45 * _mb), reason: '$lump');
      expect(result.three, closeTo(3.0 * _mb, 1.0 * _mb), reason: '$lump');
      expect(took, lessThan(const Duration(seconds: 9)), reason: '$lump');
    }
  });

  test('one that starts each connection slowly is measured past that: one '
      'brings enough, and no second is asked for', () {
    final (result, took) = run(
      three(() => _Read(_slowStart, atOnce: 256 << 10)),
      answers: const Duration(seconds: 1),
    );
    expect(asked, hasLength(1));
    expect(result!.three, isNull);
    expect(
      result.one,
      greaterThanOrEqualTo(SlowWay.enough * needOf(_length, _lasts)!),
    );
    expect(took, lessThan(const Duration(seconds: 7)));
  });

  test('one that starts slowly and holds back too is measured where it holds '
      'back, for the new connections as well', () {
    final (result, took) = run(
      three(() => _Read(const [0, 0.2, 0.5, 0.8, 1], atOnce: 256 << 10)),
      answers: const Duration(seconds: 1),
    );
    expect(result!.one, closeTo(1.0 * _mb, 0.1 * _mb));
    expect(result.three, closeTo(3.0 * _mb, 0.3 * _mb));
    expect(took, lessThanOrEqualTo(const Duration(seconds: 12)));
  });

  test('it says how long a connection takes to get going, as what it loses to '
      'one that brings as much from the first moment on', () {
    for (final (curve, atOnce, answers, start) in [
      (const [1.0], 0, 20, 20),
      (const [1.0], 0, 1500, 1500),
      // A second and a half's worth is missing from the first three.
      (const [0.0, 0.5, 1.0], 0, 300, 1800),
      // It begins with more than it brings later.
      (const [1.0], 2 * _mb, 300, 0),
    ]) {
      asked.clear();
      reads.clear();
      final (result, _) = run(
        three(() => _Read(curve, atOnce: atOnce)),
        answers: Duration(milliseconds: answers),
      );
      expect(
        result!.start!.inMilliseconds,
        closeTo(start, 110),
        reason: '$curve after $answers ms',
      );
      expect(result.wayFor(_lasts)!.start, result.start);
    }
  });

  test('where all share a line three bring no more than that', () {
    // The film's own connection takes its share too.
    double share() => 1 / (reads.length + 1);
    final (result, _) = run(three(() => _Read(const [2], share: share)));
    expect(result!.one, closeTo(1.0 * _mb, 0.05 * _mb));
    expect(result.three, closeTo(1.5 * _mb, 0.05 * _mb));
  });

  group('where the line stands still on the way', () {
    /// A server that holds each connection back, on a line where nothing comes
    /// for [lasts] milliseconds, [from] so many after the first was asked for.
    /// Then each connection makes up for that at twice its speed, and the film's
    /// does so last. The later ones answer after [answers].
    List<_Read? Function()> broken({
      required int from,
      required int lasts,
      Duration? answers,
    }) {
      DateTime? begun;
      double shareOf(int number) {
        final now = clock.now().difference(begun!).inMilliseconds;
        final makesUp = from + lasts + (number == 0 ? 1200 : 0);
        return switch (now) {
          _ when now < from => 1,
          _ when now < from + lasts => 0,
          _ when now >= makesUp && now < makesUp + lasts => 2,
          _ => 1,
        };
      }

      return [
        for (var i = 0; i < 3; i++)
          () {
            begun ??= clock.now();
            return _Read(
              const [1],
              share: () => shareOf(i),
              answers: i == 0 ? null : answers,
            );
          },
      ];
    }

    test('a no is not sure, as it was measured on a TV on 28 December '
        '2026', () {
      // Once one connection still makes up for it when all are measured, and
      // once the first bytes after it look like the last ones before.
      for (final (lasts, least, most) in [(1500, 1.8, 2.2), (1700, 0.3, 1.2)]) {
        asked.clear();
        reads.clear();
        final (result, _) = run(broken(from: 2350, lasts: lasts));
        final gain = result!.three! / result.one;
        expect(gain, inInclusiveRange(least, most), reason: '$lasts');
        expect(result.wayFor(_lasts), isNull, reason: '$lasts');
        expect(result.isUnsure, isTrue, reason: '$lasts');
      }
    });

    test('nor is one where that was while the others were asked for', () {
      // They were asked for after 1.8 seconds, and are there after 3.7.
      final (result, _) = run(
        broken(
          from: 1950,
          lasts: 1600,
          answers: const Duration(milliseconds: 1900),
        ),
      );
      expect(result!.isUnsure, isTrue);
    });

    test('for good nothing is known, and that is not sure either', () {
      final (result, took) = run(broken(from: 2450, lasts: 60000));
      expect(result!.isUnsure, isTrue);
      expect(result.wayFor(_lasts), isNull);
      expect(took, const SpeedTrial().patience);
    });

    test('and nowhere else', () {
      double share() => 1 / (reads.length + 1);
      for (final (what, read) in <(String, _Read Function())>[
        ('even', () => _Read(const [2], share: share)),
        ('lumps', () => _Read(const [2], share: share, lump: 7)),
        ('large lumps', () => _Read(const [2], share: share, lump: 10)),
        (
          'a good lot, and then a slow start',
          () => _Read(const [0, 0.4, 1, 2], share: share, atOnce: 256 << 10),
        ),
      ]) {
        for (final answers in [100, 300, 450, 700, 1000]) {
          asked.clear();
          reads.clear();
          final (result, _) = run(
            three(read),
            answers: Duration(milliseconds: answers),
          );
          expect(result!.isUnsure, isFalse, reason: '$what, $answers');
        }
      }
    });

    test('nor where a connection has ended while the others were asked '
        'for', () {
      final (result, _) = run([
        () => _Read(const [1], endsAfter: 17 * _mb ~/ 10),
        for (var i = 0; i < 2; i++)
          () => _Read(const [1], answers: const Duration(seconds: 3)),
      ]);
      expect(result, isNull);
    });

    test('nothing is said of a film that was left', () {
      final (result, took) = run(
        broken(from: 2350, lasts: 60000),
        goneAfter: const Duration(seconds: 6),
      );
      expect(result, isNull);
      expect(took, const Duration(seconds: 6));
    });
  });

  test('a connection that has drawn a good lot ends it, the first or a later '
      'one', () {
    for (final fast in [0, 1, 2]) {
      asked.clear();
      reads.clear();
      final (result, _) = run([
        for (var i = 0; i < 3; i++) () => _Read(i == fast ? [35] : [0.4]),
      ]);
      expect(result!.one, closeTo(35.0 * _mb, _mb), reason: '$fast');
      expect(result.three, isNull);
      expect(asked, hasLength(fast == 0 ? 1 : 3));
    }
  });

  test('nobody says what is enough where the length in time is not known', () {
    final (result, _) = run(three(() => _Read(const [35])), lasts: null);
    expect(result!.one, closeTo(35.0 * _mb, _mb));
    expect(result.three, closeTo(105.0 * _mb, 3 * _mb));
  });

  test('a connection that is silent has not started: what it brings is not '
      'known, and there is no result', () {
    final (result, took) = run(three(() => _Read(const [0])));
    expect(result, isNull);
    expect(took, const SpeedTrial().patience);
    expect(asked, hasLength(1));
  });

  for (final (status, isRefused) in [
    (429, true),
    (503, true),
    (509, true),
    // The link may have run out.
    (403, false),
    (404, false),
  ]) {
    test('a $status says ${isRefused ? 'that' : 'nothing of whether'} the '
        'server takes no trial', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) {
        expect(request.headers.value(tryHeader), isNotNull);
        request.response.statusCode = status;
        unawaited(request.response.close());
      });
      final found = await const SpeedTrial().of(
        Uri.parse('http://127.0.0.1:${server.port}/film.mp4'),
        at: 0,
        lasts: _lasts,
      );
      expect(found?.wasRefused ?? false, isRefused);
      expect(found?.isFirst ?? false, isRefused);
      expect(found?.wayFor(_lasts), isNull);
      if (!isRefused) expect(found, isNull);
    });
  }

  test('a server that takes the film and one more has refused a later '
      'one', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    const length = 30 * _mb;
    var asked = 0;
    server.listen((request) async {
      final response = request.response;
      if (++asked > 2) {
        response.statusCode = 429;
        return unawaited(response.close());
      }
      final range = request.headers.value(HttpHeaders.rangeHeader)!;
      final [from, last] = [
        for (final place in range.substring('bytes='.length).split('-'))
          int.parse(place),
      ];
      response
        ..statusCode = 206
        ..bufferOutput = false
        ..contentLength = last + 1 - from
        ..headers.set('Content-Range', 'bytes $from-$last/$length');
      if (last == from) {
        response.add([0]);
        return unawaited(response.close());
      }
      response.done.ignore();
      final beat = Timer.periodic(
        const Duration(milliseconds: 5),
        (_) => response.add(List.filled(500, 0)),
      );
      addTearDown(beat.cancel);
    });
    final found = await const SpeedTrial(window: Duration(milliseconds: 50))
        .of(Uri.parse('http://127.0.0.1:${server.port}/film.mp4'), at: 0);
    expect(found!.wasRefused, isTrue);
    expect(found.isFirst, isFalse);
  });

  test('a refusal and a part that ends give no result, at once', () {
    final (refused, took) = run([
      () => _Read(const [1]),
      () => null,
      () => null,
    ]);
    expect(refused, isNull);
    expect(took, lessThan(const Duration(seconds: 3)));

    asked.clear();
    final (short, _) = run(three(() => _Read(const [1], endsAfter: _mb ~/ 2)));
    expect(short, isNull);
  });

  test('it reads near the place that plays, and in each third of the film', () {
    for (final (at, first) in [(0.0, 0), (0.4, 1), (0.9, 2), (1.0, 2)]) {
      asked.clear();
      reads.clear();
      run(three(() => _Read(const [1])), at: at);
      const third = _length ~/ 3;
      expect(asked.first.from ~/ third, first, reason: '$at');
      if (at < 1) {
        expect((asked.first.from - at * _length).abs(), lessThan(third / 2));
      }
      expect({for (final part in asked) part.from ~/ third}, {0, 1, 2});
      for (final part in asked) {
        expect(part.to - part.from, third ~/ 2);
        expect(part.to, lessThanOrEqualTo(_length));
      }
    }
  });
}
