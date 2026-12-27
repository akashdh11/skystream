// The limits on the way of a film's bytes, in the test's own time.

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:sky_downloads/sky_downloads.dart';
import 'package:test/test.dart';

const _limits = EngineLimits(
  quietMost: Duration(seconds: 30),
  slowWithin: Duration(minutes: 5),
  slowBytes: 1000,
);

/// A site that sends [bytes] each time after [every], and stops doing so when
/// nobody reads.
Stream<List<int>> _site({required int bytes, required Duration every}) async* {
  while (true) {
    await Future<void>.delayed(every);
    yield List.filled(bytes, 7);
  }
}

FilmBody _body(Stream<List<int>> bytes) => FilmBody(bytes, limits: _limits);

void main() {
  /// How long a site is read until its line counts as cut, or null when it
  /// isn't within an hour. [disk] is what the reader takes for each piece.
  Duration? cutAfter(
    Stream<List<int>> Function() site, {
    Duration disk = Duration.zero,
  }) => fakeAsync((time) {
    Duration? cut;
    final body = _body(site());
    Future<void> read() async {
      try {
        while (await body.next() != null) {
          await Future<void>.delayed(disk);
        }
      } on CutLine {
        cut = time.elapsed;
      }
    }

    unawaited(read());
    time.elapse(const Duration(hours: 1));
    return cut;
  });

  test('half a minute without a byte is a cut line', () {
    expect(
      cutAfter(() => _site(bytes: 1000, every: const Duration(minutes: 2))),
      const Duration(seconds: 30),
    );
    expect(
      cutAfter(() => _site(bytes: 1000, every: const Duration(seconds: 29))),
      isNull,
    );
  });

  test('too little in five minutes is one too', () {
    // Never silent for long, and yet nothing comes of it.
    expect(
      cutAfter(() => _site(bytes: 10, every: const Duration(seconds: 10))),
      const Duration(minutes: 5),
    );
    expect(
      cutAfter(() => _site(bytes: 40, every: const Duration(seconds: 10))),
      isNull,
    );
  });

  test("a slow disk's time is none of the site's", () {
    expect(
      cutAfter(
        () => _site(bytes: 100, every: const Duration(seconds: 1)),
        disk: const Duration(minutes: 4),
      ),
      isNull,
    );
  });

  test('a body has just as many bytes as were promised', () async {
    Stream<List<int>> of(List<List<int>> pieces) => Stream.fromIterable(pieces);
    Future<List<int>> all(FilmBody body) async => [
      for (
        List<int>? piece = await body.next();
        piece != null;
        piece = await body.next()
      )
        ...piece,
    ];
    // More than that: the rest is none of the film.
    final long = _body(
      of([
        [1, 2],
        [3, 4],
        [5],
      ]),
    )..promise(3);
    expect(long.isEndSure, isTrue);
    expect(await all(long), [1, 2, 3]);
    // Fewer.
    final short = _body(
      of([
        [1, 2],
        [3],
      ]),
    )..promise(4);
    await expectLater(all(short), throwsA(isA<CutLine>()));
    // Nobody said how many: the end may be one, or a cut.
    final open = _body(
      of([
        [1, 2],
        [3],
      ]),
    );
    expect(open.isEndSure, isFalse);
    expect(await all(open), [1, 2, 3]);
  });

  test('what was looked at comes again, and closing ends a wait', () async {
    final site = StreamController<List<int>>();
    addTearDown(site.close);
    site
      ..add([1, 2])
      ..add([3, 4, 5]);
    final body = _body(site.stream);
    expect(await body.lookAt(3), [1, 2, 3]);
    expect(await body.next(), [1, 2]);
    expect(await body.next(), [3, 4, 5]);
    final waits = expectLater(body.next(), throwsA(isA<CutLine>()));
    await Future<void>.delayed(Duration.zero);
    await body.close();
    await waits;
    expect(site.hasListener, isFalse);
    await expectLater(body.next(), throwsA(isA<CutLine>()));
    // Once more does nothing.
    await body.close();
  });
}
