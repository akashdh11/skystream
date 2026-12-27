import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/engine/line_speed.dart';
import 'package:sky_player_mpv/src/engine/start_pace.dart';

/// A film of which something comes now and then, four looks a second.
final class _Coming {
  final pace = StartPace();
  int _now = 1000 * 1000000;
  double _until = 0;
  double _bytes = 0;

  /// [looks] that each find so many seconds more of the film, at 4 Mbit each.
  void comes(int looks, double seconds, {Loading loading = Loading.runs}) {
    for (var look = 0; look < looks; look++) {
      _now += 250000;
      _until += seconds;
      _bytes += seconds * 500000;
      pace.look(
        _now,
        BufferState(
          loading: loading,
          ahead: Duration.zero,
          until: _time(_until),
          bytes: _bytes.round(),
          bytesPerSecond: 0,
        ),
      );
    }
  }

  /// mpv reads from this second on, and has nothing of it yet.
  void readsFrom(double second) {
    _until = second;
    _bytes = 0;
  }

  /// Whether a quality that needs [share] of this one's line is worth it, for a
  /// picture that comes with so many seconds more.
  bool isWorth(double share, {required double lacks}) =>
      pace.isWorth(share, awaited: _time(_until + lacks));

  static Duration _time(double seconds) =>
      Duration(microseconds: (seconds * 1e6).round());
}

void main() {
  test('three quarters of a second tell how fast the line is', () {
    final it = _Coming()..readsFrom(96);
    it.comes(3, 0.125);
    expect(it.pace.tooSlowFor(1), isNull);
    it.comes(1, 0.125);
    // Half a second of the film in each: 2 Mbit.
    expect(it.pace.tooSlowFor(1), 2000000);
  });

  test('a film that comes as fast as it plays is not too slow', () {
    final it = _Coming()..comes(8, 0.25);
    expect(it.pace.tooSlowFor(1), isNull);
    expect(it.pace.tooSlowFor(2), 4000000);
    expect(it.pace.tooSlowFor(0.5), isNull);
  });

  test('looks that find nothing new say nothing', () {
    final it = _Coming()..comes(2, 0.3);
    it.comes(20, 0);
    expect(it.pace.tooSlowFor(1), isNull);
    // The burst behind them belongs to all that time.
    it.comes(1, 6);
    expect(it.pace.tooSlowFor(1), isNull);
  });

  test('one pause of the server is not the line', () {
    final it = _Coming()
      ..comes(3, 0.5)
      ..comes(8, 0)
      ..comes(1, 0.5);
    expect(it.pace.tooSlowFor(1), isNull);
    it.comes(4, 0.5);
    expect(it.pace.tooSlowFor(1), isNull);
    // On a slow line it isn't counted either.
    final slow = _Coming()
      ..comes(3, 0.125)
      ..comes(8, 0)
      ..comes(2, 0.125);
    expect(slow.pace.tooSlowFor(1), 2000000);
  });

  test('more of them are', () {
    final it = _Coming()..comes(1, 0.5);
    for (var i = 0; i < 4; i++) {
      it
        ..comes(3, 0)
        ..comes(1, 0.5);
    }
    // Two seconds of the film in four, one pause left out.
    expect(it.pace.tooSlowFor(1), 8000000 * 4 ~/ 13);
  });

  test('it begins anew where mpv reads somewhere else', () {
    final it = _Coming()
      ..readsFrom(90)
      ..comes(8, 0.1);
    expect(it.pace.tooSlowFor(1), 1600000);
    it
      ..readsFrom(60)
      ..comes(3, 0.2);
    expect(it.pace.tooSlowFor(1), isNull);
    it.comes(1, 0.2);
    expect(it.pace.tooSlowFor(1), 3200000);
    it.pace.restart();
    expect(it.pace.tooSlowFor(1), isNull);
  });

  test('a reader that has enough waits for nothing', () {
    final it = _Coming()..comes(8, 0.1);
    it.comes(1, 0.1, loading: Loading.rests);
    expect(it.pace.tooSlowFor(1), isNull);
  });

  test('a change is worth it from four seconds on, and if the picture then comes '
      'sooner', () {
    // Half a second of the film comes in a second.
    final it = _Coming()
      ..readsFrom(96)
      ..comes(5, 0.125);
    expect(it.isWorth(0.25, lacks: 1.9), isFalse);
    expect(it.isWorth(0.25, lacks: 2.1), isTrue);
    // Four seconds more take eight. Anew it is four and a half, and one second
    // for the change.
    expect(it.isWorth(0.75, lacks: 4), isTrue);
    expect(it.isWorth(0.8, lacks: 4), isFalse);
  });
}
