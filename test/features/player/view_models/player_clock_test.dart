// What the clock beside the buttons says, of a film and of a live channel.
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/presentation/view_models/player_clock.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

Duration _t(int hours, int minutes, int seconds, [int milliseconds = 0]) =>
    Duration(
      hours: hours,
      minutes: minutes,
      seconds: seconds,
      milliseconds: milliseconds,
    );

final AppLocalizations _en = lookupAppLocalizations(const Locale('en'));

void main() {
  // The font is read through it.
  TestWidgetsFlutterBinding.ensureInitialized();

  group('a film:', () {
    // Where it is, how long it is, and what the clock says before the length:
    // the time that has passed, and after a tap the time that is left.
    final table = <String, (Duration, Duration, String, String)>{
      'in the middle': (
        _t(0, 31, 4),
        _t(0, 52, 10),
        '31:04 / 52:10',
        '-21:06 / 52:10',
      ),
      'at the start': (
        Duration.zero,
        _t(0, 52, 10),
        '0:00 / 52:10',
        '-52:10 / 52:10',
      ),
      'in the first minute': (
        _t(0, 0, 7),
        _t(0, 3, 5),
        '0:07 / 3:05',
        '-2:58 / 3:05',
      ),
      'before the first hour is over': (
        _t(0, 43, 30),
        _t(1, 57, 40),
        '43:30 / 1:57:40',
        '-1:14:10 / 1:57:40',
      ),
      'after it': (
        _t(1, 2, 3),
        _t(1, 52, 10),
        '1:02:03 / 1:52:10',
        '-50:07 / 1:52:10',
      ),
      'at the end': (
        _t(0, 52, 10),
        _t(0, 52, 10),
        '52:10 / 52:10',
        '-0:00 / 52:10',
      ),
      // As today (`progress_bar_live_test.dart`): the second that runs isn't
      // counted, neither as passed nor as left.
      'between two seconds': (
        _t(0, 0, 1, 200),
        _t(1, 30, 0),
        '0:01 / 1:30:00',
        '-1:29:58 / 1:30:00',
      ),
      'a little past the end, as an engine may report it': (
        _t(0, 52, 12),
        _t(0, 52, 10),
        '52:10 / 52:10',
        '-0:00 / 52:10',
      ),
      'a little before the start': (
        -_t(0, 0, 1),
        _t(0, 52, 10),
        '0:00 / 52:10',
        '-52:10 / 52:10',
      ),
      'before the length is known there is nothing to count down from': (
        _t(0, 0, 1),
        Duration.zero,
        '0:01 / --:--',
        '0:01 / --:--',
      ),
    };
    table.forEach((name, row) {
      final (position, length, passed, left) = row;
      test(name, () {
        FilmClock clock({required bool remaining}) =>
            FilmClock(position: position, length: length, remaining: remaining);
        expect(clock(remaining: false).text, passed);
        expect(clock(remaining: true).text, left);
      });
    });

    test('its parts, for the length is written quieter', () {
      final clock = FilmClock(position: _t(0, 31, 4), length: _t(0, 52, 10));
      expect((clock.time, clock.total), ('31:04', '52:10'));
    });

    test('a tap switches it, but not on a TV nor without a length', () {
      final clock = FilmClock(position: _t(0, 31, 4), length: _t(0, 52, 10));
      expect(clock.stopOn(DeviceClass.phone), PlayerStop.clock);
      expect(clock.stopOn(DeviceClass.tablet), PlayerStop.clock);
      expect(clock.stopOn(DeviceClass.desktop), PlayerStop.clock);
      expect(clock.stopOn(DeviceClass.tv), isNull);

      final early = FilmClock(position: _t(0, 0, 1), length: Duration.zero);
      expect(early.stopOn(DeviceClass.phone), isNull);
    });
  });

  group('a live channel:', () {
    LiveClock clock({Duration? behind, Duration? window, String? language}) =>
        LiveClock(
          behind: behind,
          window: window,
          l10n: language == null
              ? _en
              : lookupAppLocalizations(Locale(language)),
        );

    test('without a window it only says LIVE, in red', () {
      final live = clock();
      expect(live.live, 'LIVE');
      expect(live.atEdge, isTrue);
      expect(live.behind, isNull);
      expect(live.goLive, isNull);
      expect(live.stopOn(DeviceClass.phone), isNull);
      expect(live.stopOn(DeviceClass.tv), isNull);
    });

    test('at the edge of its window LIVE is red, and goes to the edge', () {
      final live = clock(window: _t(1, 0, 0));
      expect(live.atEdge, isTrue);
      expect(live.behind, isNull);
      expect(live.goLive, 'Go to live');
      expect(live.stopOn(DeviceClass.phone), PlayerStop.goLive);
      expect(live.stopOn(DeviceClass.tv), PlayerStop.goLive);
    });

    final table = <String, (Duration, String, String)>{
      'less than a minute behind': (
        _t(0, 0, 42, 900),
        '−0:42',
        '0:42 behind live',
      ),
      'minutes behind': (_t(0, 12, 5), '−12:05', '12:05 behind live'),
      'hours behind': (_t(1, 2, 3), '−1:02:03', '1:02:03 behind live'),
    };
    table.forEach((name, row) {
      final (behind, says, spoken) = row;
      test('$name it says so, LIVE is grey, and goes to the edge', () {
        final live = clock(behind: behind, window: _t(2, 0, 0));
        expect(live.behind, says);
        expect(live.spoken, spoken);
        expect(live.atEdge, isFalse);
        expect(live.goLive, 'Go to live');
        expect(live.stopOn(DeviceClass.tv), PlayerStop.goLive);
      });
    });

    test('in Hindi and Kannada too', () {
      final behind = _t(0, 0, 42);
      final window = _t(1, 0, 0);
      final hindi = clock(behind: behind, window: window, language: 'hi');
      expect(
        [hindi.behind, hindi.spoken, hindi.live, hindi.goLive],
        ['−0:42', 'लाइव से 0:42 पीछे', 'लाइव', 'लाइव पर जाएँ'],
      );
      final kannada = clock(behind: behind, window: window, language: 'kn');
      expect(
        [kannada.behind, kannada.spoken, kannada.live, kannada.goLive],
        ['−0:42', 'ಲೈವ್‌ಗಿಂತ 0:42 ಹಿಂದೆ', 'ಲೈವ್', 'ಲೈವ್‌ಗೆ ಹೋಗಿ'],
      );
    });
  });

  group('its room', () {
    setUpAll(() async {
      final font = FontLoader('packages/nightfall/Instrument Sans')
        ..addFont(
          rootBundle.load('packages/nightfall/fonts/InstrumentSans-Bold.ttf'),
        );
      await font.load();
    });

    double widthOf(String text) {
      const metrics = PlayerMetrics(
        device: DeviceClass.phone,
        window: Size(844, 390),
      );
      final painter = TextPainter(
        text: TextSpan(text: text, style: metrics.clock),
        textDirection: PlayerClock.direction,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    for (final length in [
      _t(0, 3, 5),
      _t(0, 9, 59),
      _t(0, 52, 10),
      _t(1, 52, 10),
      _t(11, 11, 11),
    ]) {
      test('holds every time of a film of $length, passed or left', () {
        final room = widthOf(
          FilmClock(position: Duration.zero, length: length).widest,
        );
        for (var s = 0; s <= length.inSeconds; s += 37) {
          for (final remaining in [false, true]) {
            final clock = FilmClock(
              position: Duration(seconds: s),
              length: length,
              remaining: remaining,
            );
            expect(widthOf(clock.text), lessThanOrEqualTo(room));
            // It never changes, so the buttons beside it stand still.
            expect(widthOf(clock.widest), room);
          }
        }
      });
    }

    test(
      'is one all through a film whose length is not known, whatever hour',
      () {
        final room = widthOf(
          FilmClock(position: Duration.zero, length: Duration.zero).widest,
        );
        for (var s = 0; s < 10 * 3600; s += 37) {
          final clock = FilmClock(
            position: Duration(seconds: s),
            length: Duration.zero,
          );
          expect(widthOf(clock.text), lessThanOrEqualTo(room));
          // The bar is built anew whenever it changes.
          expect(widthOf(clock.widest), room, reason: clock.text);
        }
        final late = FilmClock(position: _t(12, 0, 0), length: Duration.zero);
        expect(widthOf(late.text), lessThanOrEqualTo(widthOf(late.widest)));
      },
    );

    test('without the length holds every time too', () {
      for (final length in [_t(0, 52, 10), _t(1, 52, 10), Duration.zero]) {
        for (var s = 0; s <= 52 * 60; s += 37) {
          for (final remaining in [false, true]) {
            final clock = FilmClock(
              position: Duration(seconds: s),
              length: length,
              remaining: remaining,
            );
            expect(
              widthOf(clock.time),
              lessThanOrEqualTo(widthOf(clock.widestShort)),
            );
          }
        }
      }
    });

    test('holds how far behind live one can be in the window', () {
      final window = _t(2, 0, 0);
      final edge = LiveClock(window: window, l10n: _en);
      for (var s = 0; s <= window.inSeconds; s += 37) {
        final clock = LiveClock(
          behind: Duration(seconds: s),
          window: window,
          l10n: _en,
        );
        expect(widthOf(clock.behind!), lessThanOrEqualTo(widthOf(edge.widest)));
      }
      expect(LiveClock(l10n: _en).widest, isEmpty);
    });

    test('is the same for each second: the digits are equally wide', () {
      expect(widthOf('11:11 / 11:11'), widthOf('08:08 / 48:48'));
    });
  });

  test('is written from left to right in Arabic too', () {
    // In a right-to-left line "31:04 / 52:10" would stand as "52:10 / 31:04".
    final clock = FilmClock(position: _t(0, 31, 4), length: _t(0, 52, 10));
    double left(int offset, TextDirection direction) {
      final painter = TextPainter(
        text: TextSpan(text: clock.text),
        textDirection: direction,
      )..layout();
      final box = painter
          .getBoxesForSelection(
            TextSelection(baseOffset: offset, extentOffset: offset + 1),
          )
          .single;
      painter.dispose();
      return box.left;
    }

    final total = clock.text.indexOf('52');
    expect(
      left(0, TextDirection.rtl),
      greaterThan(left(total, TextDirection.rtl)),
    );
    expect(
      left(0, PlayerClock.direction),
      lessThan(left(total, PlayerClock.direction)),
    );
  });

  test('is equal by value', () {
    FilmClock film({int second = 4, int length = 52, bool remaining = false}) =>
        FilmClock(
          position: _t(0, 31, second),
          length: _t(0, length, 10),
          remaining: remaining,
        );
    expect(film(), film());
    expect(film().hashCode, film().hashCode);
    expect({
      film(),
      film(second: 5),
      film(length: 53),
      film(remaining: true),
    }, hasLength(4));
    // Within one second it is the same clock, so nothing is drawn again.
    expect(
      FilmClock(position: _t(0, 31, 4, 100), length: _t(0, 52, 10)),
      FilmClock(position: _t(0, 31, 4, 900), length: _t(0, 52, 10)),
    );

    LiveClock live({
      Duration? behind,
      Duration? window,
      String language = 'en',
    }) => LiveClock(
      behind: behind,
      window: window,
      l10n: lookupAppLocalizations(Locale(language)),
    );
    expect(live(), live());
    expect(live().hashCode, live().hashCode);
    expect({
      live(),
      live(window: _t(1, 0, 0)),
      live(window: _t(2, 0, 0)),
      live(window: _t(1, 0, 0), behind: _t(0, 1, 0)),
      live(language: 'hi'),
    }, hasLength(5));
  });
}
