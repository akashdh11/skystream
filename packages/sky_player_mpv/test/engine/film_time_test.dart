import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/engine/film_time.dart';

void main() {
  late FilmTime time;
  setUp(() => time = FilmTime());

  /// mpv says each of these times, a quarter of a second after the one before.
  /// Answers the positions, in seconds.
  List<double> positionsOf(List<double> times, {bool moving = true}) => [
    for (final (i, now) in times.indexed)
      (() {
        time.follow(now, at: i * 250000, rate: 1, moving: moving);
        return time.positionOf(now).inMicroseconds / 1e6;
      })(),
  ];

  test('mpv\'s time is the position, and back', () {
    expect(time.positionOf(12.5), const Duration(milliseconds: 12500));
    expect(time.timeOf(const Duration(milliseconds: 12500)), 12.5);
    expect(time.begin, Duration.zero);
  });

  test('a time before the beginning is the beginning', () {
    expect(time.positionOf(-0.02), Duration.zero);
  });

  test('a leap by hours leaves the position where the film is', () {
    expect(positionsOf([10, 10.25, 7200, 7200.25]), [
      10,
      10.25,
      closeTo(10.5, 1e-6),
      closeTo(10.75, 1e-6),
    ]);
    // What lies before it is on the old clock.
    expect(time.begin, const Duration(milliseconds: 10500));
    expect(time.timeOf(const Duration(milliseconds: 11500)), 7201);
  });

  test('a leap over a hole takes the position along', () {
    // The picture is behind the hole before anybody could say so, or not yet.
    for (final seen in [
      [10.0, 10.25, 17.0],
      [10.0, 10.25],
    ]) {
      time = FilmTime();
      positionsOf(seen);
      time.jumpTo(17);
      expect(time.positionOf(17), const Duration(seconds: 17));
      expect(time.begin, Duration.zero);
    }
    // A cut that was there before stays one.
    positionsOf([20, 20.25, 7200, 7200.25]);
    time.jumpTo(17);
    expect(time.positionOf(7200), const Duration(milliseconds: 20500));
  });

  test('nor is it a cut when mpv first says where the last seek went', () {
    time
      ..follow(71.5, at: 0, rate: 1, moving: true)
      ..follow(60, at: 250000, rate: 1, moving: false);
    expect(time.positionOf(60), const Duration(milliseconds: 71500));
    time.follow(80, at: 400000, rate: 1, moving: true);
    expect(time.positionOf(80), const Duration(milliseconds: 71650));
    time.jumpTo(78);
    expect(time.positionOf(80), const Duration(seconds: 80));
    expect(time.begin, Duration.zero);
  });

  test('so does a leap back to zero, where the time stands for a while', () {
    expect(positionsOf([3600, 3600.25, 0, 0, 0, 0.2, 0.45]), [
      3600,
      3600.25,
      for (final position in [3600.5, 3600.75, 3601.0, 3601.25, 3601.5])
        closeTo(position, 1e-6),
    ]);
    expect(time.begin, const Duration(milliseconds: 3601250));
  });

  test('a film that stands still does not go on behind a leap', () {
    expect(positionsOf([10, 7200, 7200], moving: false), [10, 10, 10]);
  });

  test('a computer that slept is no leap', () {
    time
      ..follow(10, at: 0, rate: 1, moving: true)
      ..follow(10.25, at: 3600 * 1000000, rate: 1, moving: true);
    expect(time.positionOf(10.25), const Duration(milliseconds: 10250));
  });

  test('a picture that stands while the sound plays on is no leap', () {
    final stands = List.filled(48, 9.0);
    // It catches up in one step: there was a hole in the video, or a slide.
    expect(positionsOf([...stands, 21, 21.25]).skip(47), [9, 21, 21.25]);

    // A real leap behind it still counts what was heard meanwhile.
    time.restart();
    expect(positionsOf([...stands, 7200]).last, closeTo(21, 1e-6));
  });

  test('nor is it one when the film was paused in the middle', () {
    var at = 0;
    void stand({required int looks, required bool moving}) {
      for (var i = 0; i < looks; i++) {
        time.follow(9, at: at += 250000, rate: 1, moving: moving);
      }
    }

    stand(looks: 25, moving: true);
    stand(looks: 2400, moving: false);
    stand(looks: 24, moving: true);
    time.follow(21.25, at: at += 250000, rate: 1, moving: true);
    expect(time.positionOf(21.25), const Duration(milliseconds: 21250));
  });

  test('playing fast is no leap', () {
    time
      ..follow(10, at: 0, rate: 4, moving: true)
      ..follow(26, at: 4 * 1000000, rate: 4, moving: true);
    expect(time.positionOf(26), const Duration(seconds: 26));
  });

  test('a seek is no leap', () {
    time
      ..follow(10, at: 0, rate: 1, moving: true)
      ..forget()
      ..follow(300, at: 250000, rate: 1, moving: true);
    expect(time.positionOf(300), const Duration(minutes: 5));
  });

  test('a stream that was opened again goes on where it is told to', () {
    time.goOn(time: 0.5, position: const Duration(seconds: 90));
    expect(time.positionOf(1.5), const Duration(seconds: 91));
    expect(time.begin, const Duration(seconds: 90));

    time.restart();
    expect(time.positionOf(1.5), const Duration(milliseconds: 1500));
    expect(time.begin, Duration.zero);
  });
}
