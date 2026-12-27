// Where that stands which comes over the picture for a while: never on a disc
// one touches while the discs are up. How large each of it is, and that it is
// drawn there, is in the tests of what draws it.
import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/subtitle_style.dart'
    show LinesPlace, SubtitleRoom, subtitleWeight;
import 'package:skystream/features/player/presentation/view_models/next_card.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_places.dart';
import 'package:skystream/features/player/presentation/view_models/player_prompts.dart';
import 'package:skystream/features/settings/settings.dart' show PlayerSettings;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../support/android_text.dart';

const _stats = Size(240, 150);
const _chip = Size(130, 48);

PlayerMetrics _of(
  Size window, {
  DeviceClass device = DeviceClass.phone,
  double textScale = 1,
  TextScaler? scaler,
  EdgeInsets safeArea = EdgeInsets.zero,
}) => PlayerMetrics(
  device: device,
  window: window,
  safeArea: safeArea,
  textScaler: scaler ?? TextScaler.linear(textScale),
);

Rect _linesAt(Size window, LinesPlace place) => Rect.fromLTWH(
  (window.width - place.cue.width) / 2,
  window.height - place.bottom - place.cue.height,
  place.cue.width,
  place.cue.height,
);

/// Something as large as [size] in the corner where what is asked stands.
Rect _corner(PlayerMetrics metrics, Size size, {required bool bars}) =>
    Rect.fromLTWH(
      metrics.window.width - metrics.side - size.width,
      metrics.window.height - metrics.askBottom(bars: bars) - size.height,
      size.width,
      size.height,
    );

/// What a line of a film may say. Two of them have as many letters as a line may
/// have, and one is a whole cue in a single line, as many files have it.
const _said = <String, String>{
  'one line': 'and the lamp was still burning at the pier',
  'two lines':
      'Nobody on the quay had seen the ferry go,\n'
      'and the lamp was still burning at the pier',
  // One letter more, as in many a file.
  'two lines, one of them a little longer':
      'Nobody on the quay had seen the ferry go 36\n'
      'and the lamp by the door was still burning',
  'one long line':
      'Nobody on the quay had seen the ferry go, and the lamp was still '
      'burning 35',
};

/// Words in the app's own letters, as they are drawn and not as anybody reckoned.
class _Words implements WordsMeasure {
  const _Words([this.scaler = TextScaler.noScaling]);

  final TextScaler scaler;

  @override
  Size text(String text, TextStyle style, {required double width, int? lines}) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(fontFamily: 'packages/nightfall/Instrument Sans'),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: lines,
    )..layout(maxWidth: math.max(0, width));
    final drawn = Size(painter.width, painter.height);
    painter.dispose();
    return drawn;
  }
}

void main() {
  // The font is read through it.
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(loadAppTestFonts);

  test('the discs stand round the middle, the step back on the left', () {
    final metrics = _of(const Size(640, 360));
    expect(metrics.playDisc.center, const Offset(320, 180));
    expect(metrics.backDisc.right, metrics.playDisc.left - metrics.middleGap);
    expect(
      metrics.forwardDisc.left,
      metrics.playDisc.right + metrics.middleGap,
    );
    expect(_of(const Size(960, 540), device: DeviceClass.tv).discs, isEmpty);
    expect(
      _of(const Size(1440, 810), device: DeviceClass.desktop).discs,
      isEmpty,
    );
  });

  group('the figures of a torrent', () {
    Rect? place(
      Size window, {
      bool discsUp = true,
      bool ltr = true,
      bool noticeUp = false,
    }) {
      final metrics = _of(window);
      return metrics.statsPlace(
        Size(metrics.statsWidth, _stats.height),
        direction: ltr ? TextDirection.ltr : TextDirection.rtl,
        discsUp: discsUp,
        noticeUp: noticeUp,
      );
    }

    test('stand below what the film waits for on an upright phone', () {
      for (final window in const [Size(360, 780), Size(390, 844)]) {
        final metrics = _of(window);
        for (final discsUp in [true, false]) {
          final card = place(window, discsUp: discsUp, noticeUp: true)!;
          final pill = metrics.pillTop(titleUp: discsUp) + metrics.pillHeight;
          expect(card.top, greaterThan(pill), reason: '$window, $discsUp');
          expect(card.bottom, lessThan(metrics.seekTarget.top));
        }
      }
    });

    test('and on an upright tablet whose large letters reach them', () {
      final metrics = _of(
        const Size(1000, 1400),
        device: DeviceClass.tablet,
        scaler: const AndroidText.at200(),
      );
      final card = metrics.statsPlace(
        Size(metrics.statsWidth, _stats.height),
        direction: TextDirection.ltr,
        discsUp: true,
        noticeUp: true,
      )!;
      final pill = metrics.pillTop(titleUp: true) + metrics.pillHeight;
      expect(card.top, greaterThan(pill));
    });

    test('stay where they are for it where there is no room below, or it is '
        'beside them', () {
      for (final window in const [
        Size(320, 568),
        Size(640, 360),
        Size(844, 390),
        Size(915, 412),
      ]) {
        for (final discsUp in [true, false]) {
          expect(
            place(window, discsUp: discsUp, noticeUp: true),
            place(window, discsUp: discsUp),
            reason: '$window, $discsUp',
          );
        }
      }
    });

    test('give way to the discs on a phone held sideways', () {
      for (final window in const [
        Size(568, 320),
        Size(640, 360),
        Size(800, 360),
      ]) {
        for (final ltr in [true, false]) {
          expect(place(window, ltr: ltr), isNull, reason: '$window');
          expect(place(window, ltr: ltr, discsUp: false), isNotNull);
        }
      }
    });

    test('stand beside or above them everywhere else', () {
      for (final window in const [
        Size(844, 390),
        Size(915, 412),
        Size(360, 780),
        Size(390, 844),
      ]) {
        final (up, gone) = (place(window), place(window, discsUp: false));
        expect(up, isNotNull, reason: '$window');
        // They don't jump as the controls go.
        expect(up, gone);
      }
    });
  });

  group('what people say who watch together', () {
    for (final (window, device) in const [
      (Size(844, 390), DeviceClass.phone),
      (Size(640, 360), DeviceClass.phone),
      (Size(390, 844), DeviceClass.phone),
      (Size(1180, 820), DeviceClass.tablet),
      (Size(1280, 720), DeviceClass.desktop),
      (Size(960, 540), DeviceClass.tv),
    ]) {
      for (final (bars, discsUp) in const [
        (false, false),
        (true, false),
        (true, true),
      ]) {
        test('$device $window, bars $bars, discs $discsUp', () {
          final metrics = _of(window, device: device);
          final chip = metrics.chipPlace(
            _chip,
            direction: TextDirection.ltr,
            bars: bars,
            discsUp: discsUp,
          );
          for (final chip in [null, chip]) {
            final room = metrics.partyRoom(
              direction: TextDirection.ltr,
              bars: bars,
              discsUp: discsUp,
              chip: chip,
            );
            expect(room.right, window.width - metrics.side);
            // Beside the discs of a small phone it is no wider.
            expect(room.width, greaterThan(140));
            expect(room.height, greaterThanOrEqualTo(36));
            expect(
              room.bottom,
              lessThanOrEqualTo(
                bars
                    ? metrics.seekTrack.center.dy - metrics.askGap
                    : window.height,
              ),
            );
            if (chip != null) expect(room.overlaps(chip), isFalse);
            if (discsUp) expect(metrics.clearsDiscs(room), isTrue);
            expect(
              metrics.partyRoom(
                direction: TextDirection.rtl,
                bars: bars,
                discsUp: discsUp,
                chip: chip,
              ),
              Rect.fromLTRB(
                window.width - room.right,
                room.top,
                window.width - room.left,
                room.bottom,
              ),
            );
          }
        });
      }
    }
  });

  group('what is beside the card of the next episode', () {
    /// The card in its corner, as large as it is there.
    Rect card(PlayerMetrics metrics, {required bool bars}) => _corner(
      metrics,
      metrics.twoRows
          ? Size(metrics.window.width - 2 * metrics.side, 150)
          : metrics.device == DeviceClass.phone
          ? const Size(236, 113)
          : const Size(372, 150),
      bars: bars,
    );

    /// Where a full line stands and how wide it may be, while [place] is there.
    void isClear(
      PlayerMetrics metrics,
      Rect place, {
      required SubtitleRoom lines,
      required bool up,
      required String reason,
    }) {
      final window = metrics.window;
      final bars = up ? window.height - metrics.seekTarget.top : 0.0;
      final kept = metrics.linesBeside(
        place,
        lines: lines,
        bars: bars,
        discsUp: up,
      );
      final (:bottom, :cue, size: _) = lines.place(
        bars: kept.bars,
        between: kept.between,
      );
      final room = window.width - kept.left - kept.right;
      final width = math.min(cue.width, room);
      final drawn = Rect.fromLTWH(
        kept.left + (room - width) / 2,
        window.height - bottom - cue.height,
        width,
        cue.height,
      );
      final why = '$reason, bars: $up: $kept';
      expect(drawn.overlaps(place), isFalse, reason: why);
      if (up) expect(drawn.top, greaterThan(0), reason: why);
      expect(kept.bars, greaterThanOrEqualTo(bars), reason: why);
      // It leaves enough of a line to be read.
      expect(room, greaterThanOrEqualTo(window.width / 2), reason: why);
    }

    test('a line of the film is never on it nor under it', () {
      for (final (window, device) in const [
        (Size(844, 390), DeviceClass.phone),
        (Size(740, 360), DeviceClass.phone),
        (Size(390, 844), DeviceClass.phone),
        (Size(1180, 820), DeviceClass.tablet),
        (Size(1440, 810), DeviceClass.desktop),
        (Size(960, 540), DeviceClass.tv),
      ]) {
        for (final up in [false, true]) {
          final metrics = _of(window, device: device);
          isClear(
            metrics,
            card(metrics, bars: up),
            lines: SubtitleRoom.app(const PlayerSettings(), window),
            up: up,
            reason: '$device $window',
          );
        }
      }
    });

    // Android's letters are as large on a phone held upright as on one that lies,
    // so a full line has four rows there. It once stood in a column one word wide.
    test('nor is one that Android draws, on a phone held upright', () {
      for (final window in const [
        Size(360, 640),
        Size(360, 800),
        Size(411, 914),
        Size(432, 960),
      ]) {
        for (final scaler in const [
          TextScaler.noScaling,
          TextScaler.linear(1.3),
          AndroidText.at200(),
        ]) {
          for (final size in const [14.0, 22.0, 50.0]) {
            for (final up in [false, true]) {
              final metrics = _of(window, scaler: scaler);
              isClear(
                metrics,
                card(metrics, bars: up),
                lines: SubtitleRoom.android(
                  PlayerSettings(subtitleSize: size),
                  window,
                  scaler,
                ),
                up: up,
                reason: '$window, text $scaler, $size',
              );
            }
          }
        }
      }
    });

    // Beside the card a line has less room and is broken once more. The rows were
    // once counted by the whole window, and the upper one ran behind the discs.
    test('with the controls up a long line is clear of the discs as well', () {
      final l10n = AppLocalizationsEn();
      final behind = <(Size, TextScaler)>{};
      var cases = 0;
      for (final (window, device, safeArea) in const [
        (Size(640, 360), DeviceClass.phone, EdgeInsets.zero),
        (Size(740, 360), DeviceClass.phone, EdgeInsets.zero),
        (Size(800, 360), DeviceClass.phone, EdgeInsets.zero),
        (Size(844, 390), DeviceClass.phone, EdgeInsets.zero),
        (Size(874, 402), DeviceClass.phone, EdgeInsets.fromLTRB(62, 0, 62, 20)),
        (Size(914, 411), DeviceClass.phone, EdgeInsets.zero),
        (Size(360, 640), DeviceClass.phone, EdgeInsets.zero),
        (Size(375, 667), DeviceClass.phone, EdgeInsets.only(top: 20)),
        (Size(360, 780), DeviceClass.phone, EdgeInsets.zero),
        (Size(390, 844), DeviceClass.phone, EdgeInsets.fromLTRB(0, 47, 0, 34)),
        (Size(411, 914), DeviceClass.phone, EdgeInsets.zero),
        (Size(1180, 820), DeviceClass.tablet, EdgeInsets.zero),
        (Size(820, 1180), DeviceClass.tablet, EdgeInsets.zero),
      ]) {
        for (final scaler in const [
          TextScaler.noScaling,
          TextScaler.linear(1.3),
          AndroidText.at200(),
        ]) {
          final metrics = _of(
            window,
            device: device,
            scaler: scaler,
            safeArea: safeArea,
          );
          final form = NextCardForm(
            _Words(scaler),
            metrics,
            const UpNextPrompt(
              title: 'The One Where Everybody Finds Out',
              number: 'S1 E4',
              length: '48 min',
              still: 'https://site.test/still.jpg',
            ),
            l10n,
          );
          for (final direction in TextDirection.values) {
            final place = NextCardForm.placeOf(
              Size(form.width, form.height),
              metrics,
              bottom: metrics.askBottom(bars: true),
              direction: direction,
            );
            for (final byEngine in [false, true]) {
              for (final (size, bold) in const [
                (22.0, false),
                (22.0, true),
                (28.0, false),
                (40.0, false),
                (40.0, true),
                (80.0, false),
                (80.0, true),
              ]) {
                final settings = PlayerSettings(
                  subtitleSize: size,
                  subtitleBold: bold,
                );
                final lines = metrics.roomOf((
                  settings: settings,
                  byEngine: byEngine,
                ))!;
                final (:bars, :left, :right, :between) = metrics.linesBeside(
                  place,
                  lines: lines,
                  bars: window.height - metrics.seekTarget.top,
                  discsUp: true,
                );
                final at = lines.place(
                  bars: bars,
                  between: between,
                  left: left,
                  right: right,
                );
                // The app keeps a rim beside what is covered at a side, and
                // Android's engine at least a rim. Each has a little more round
                // the words.
                final rim = window.width * .05;
                final (letters, from, to, round) = byEngine
                    ? (
                        scaler.scale(25 * at.size) *
                            math.min(1, window.shortestSide / 320),
                        math.max(left, rim),
                        math.max(right, rim),
                        .125,
                      )
                    : (at.size, left + rim, right + rim, .3);
                final room = window.width - from - to;
                for (final MapEntry(key: name, value: text) in _said.entries) {
                  final words = const _Words().text(
                    text,
                    TextStyle(
                      fontSize: letters,
                      height: 1.2,
                      fontWeight: subtitleWeight(settings),
                    ),
                    width: room - 2 * round * letters,
                  );
                  final high = words.height + (byEngine ? 0 : .1 * letters);
                  final drawn = Rect.fromLTWH(
                    from + (room - words.width) / 2,
                    window.height - at.bottom - high,
                    words.width,
                    high,
                  );
                  final why =
                      '$window, text $scaler, engine $byEngine, size $size, '
                      'bold $bold, '
                      '$name at $drawn in letters of $letters, card $place';
                  cases++;
                  expect(drawn.overlaps(place), isFalse, reason: why);
                  // But for what is lost in the sums.
                  if (metrics.clearsDiscs(drawn.deflate(.001))) continue;
                  // Only where no letter one can read has room.
                  expect(letters, lessThanOrEqualTo(11), reason: why);
                  behind.add((window, scaler));
                }
              }
            }
          }
        }
      }
      expect(cases, greaterThan(1000));
      // Upright the lines have what is left between the card and the discs. On a
      // short phone that is nothing, and in the largest text it is less than two
      // lines: there they run over the lower edge of the discs, as small as they
      // get, until the controls go.
      expect(behind, {
        for (final window in const [Size(360, 640), Size(375, 667)])
          for (final scaler in const [
            TextScaler.noScaling,
            TextScaler.linear(1.3),
            AndroidText.at200(),
          ])
            (window, scaler),
        for (final window in const [Size(360, 780), Size(390, 844)])
          (window, const AndroidText.at200()),
      });
    });

    test('what a party says stands above it', () {
      for (final (window, device) in const [
        (Size(1180, 820), DeviceClass.tablet),
        (Size(1440, 810), DeviceClass.desktop),
        (Size(960, 540), DeviceClass.tv),
      ]) {
        final metrics = _of(window, device: device);
        final place = card(metrics, bars: true);
        final room = metrics.partyRoom(
          direction: TextDirection.ltr,
          bars: true,
          discsUp: true,
          chip: place,
        );
        expect(room.bottom, lessThan(place.top));
        expect(room.height, greaterThanOrEqualTo(metrics.pillHeight));
      }
    });
  });

  group('the chip that skips', () {
    Rect place(
      Size window, {
      bool ltr = true,
      bool discsUp = true,
      Size chip = _chip,
    }) => _of(window).chipPlace(
      chip,
      direction: ltr ? TextDirection.ltr : TextDirection.rtl,
      bars: discsUp,
      discsUp: discsUp,
    );

    test('stands over the seek bar where that is below the discs', () {
      for (final window in const [Size(360, 780), Size(390, 844)]) {
        final metrics = _of(window);
        final chip = place(window);
        expect(metrics.clearsDiscs(chip), isTrue);
        expect(chip.top, greaterThan(metrics.playDisc.bottom));
      }
    });

    test('stands over the seek bar beside them too', () {
      for (final (window, size) in const [
        (Size(844, 390), _chip),
        (Size(640, 360), _chip),
        (Size(568, 320), _chip),
        // With large type.
        (Size(844, 390), Size(230, 48)),
        (Size(640, 360), Size(230, 48)),
        (Size(568, 320), Size(230, 48)),
      ]) {
        final metrics = _of(window);
        for (final ltr in [true, false]) {
          final chip = place(window, ltr: ltr, chip: size);
          expect(
            ltr ? window.width - chip.right : chip.left,
            moreOrLessEquals(metrics.side),
          );
          expect(metrics.discs.any(chip.overlaps), isFalse);
          expect(chip.bottom, lessThan(metrics.seekTrack.top));
          expect(
            window.height - chip.bottom,
            anyOf(
              moreOrLessEquals(metrics.askBottom(bars: true)),
              moreOrLessEquals(metrics.askLowest),
            ),
          );
        }
      }
    });

    test('a press right below it is not the seek bar\'s, down to half of the '
        'way to the line', () {
      for (final MapEntry(key: device, value: window) in const {
        DeviceClass.phone: Size(844, 390),
        DeviceClass.tablet: Size(1180, 820),
        DeviceClass.desktop: Size(1440, 810),
        DeviceClass.tv: Size(960, 540),
      }.entries) {
        final metrics = _of(window, device: device);
        double below(double bottom) =>
            metrics.missBelow(Rect.fromLTRB(600, bottom - 40, 700, bottom));
        final line = metrics.seekTrack.center.dy;
        final over = window.height - metrics.askBottom(bars: true);
        expect(below(over), moreOrLessEquals(metrics.askGap / 2));
        expect(below(over - 100), moreOrLessEquals(metrics.askGap / 2));
        // As low as it may be over the line.
        expect(
          below(window.height - metrics.askLowest),
          moreOrLessEquals(math.min(4, metrics.askGap / 2)),
        );
        expect(below(line + 1), 0);
        expect(below(window.height - metrics.askBottom(bars: false)), 0);
      }
    });

    test('stands in the corner with the controls gone', () {
      const window = Size(640, 360);
      final metrics = _of(window);
      final chip = place(window, discsUp: false);
      expect(chip.bottom, window.height - metrics.askBottom(bars: false));
    });

    group('while subtitles are on,', () {
      Rect over(
        Size window,
        SubtitleRoom? subtitles, {
        required bool bars,
        DeviceClass device = DeviceClass.phone,
      }) => _of(window, device: device).chipPlace(
        _chip,
        direction: TextDirection.ltr,
        bars: bars,
        discsUp: bars,
        subtitles: subtitles,
      );

      const settings = PlayerSettings();

      /// Where two full lines of 42 letters of this [size] are drawn, [bottom] from
      /// the lower edge. In a narrow window each goes on below.
      Rect cue(
        Size window,
        double size, {
        required double bottom,
        required double line,
      }) {
        final full = 21 * size;
        final most = window.width * .9;
        final width = math.min(full, most);
        final height = 2 * (full / most).ceil() * line * size;
        return Rect.fromLTWH(
          (window.width - width) / 2,
          window.height - bottom - height,
          width,
          height,
        );
      }

      /// That nothing lies on what is [drawn] over bars that are so high, nor
      /// much further off than need be.
      ///
      /// Upright, a narrow phone has no room between the discs and the seek bar
      /// for the chip and [large] letters.
      void keepsClear(
        Size window,
        DeviceClass device,
        SubtitleRoom subtitles,
        Rect Function(double bar) drawn, {
        required bool large,
      }) {
        for (final bars in [false, true]) {
          final reason = '$device $window, bars: $bars, large: $large';
          final metrics = _of(window, device: device);
          final bar = bars ? window.height - metrics.seekTarget.top : 0.0;
          final place = subtitles.place(
            bars: bar,
            between: bars ? metrics.linesRoom : null,
          );
          // Where the discs leave them too little room, they make way
          // themselves: subtitle_room_test.dart.
          final lines = place == subtitles.place(bars: bar)
              ? drawn(bar)
              : _linesAt(window, place);
          final low = window.height - metrics.askBottom(bars: bars);
          final chip = over(window, subtitles, bars: bars, device: device);
          final isNarrow = device == DeviceClass.phone && window.width < 400;
          if (!(bars && isNarrow && large)) {
            expect(chip.overlaps(lines), isFalse, reason: '$reason, $chip');
          }
          expect(chip.bottom, lessThanOrEqualTo(low), reason: reason);
          expect(!bars || metrics.clearsDiscs(chip), isTrue, reason: reason);
          if (chip.bottom < low) {
            expect(
              chip.bottom,
              greaterThan(lines.top - 40 - lines.height / 2),
              reason: reason,
            );
          }
        }
      }

      test('it keeps clear of those that the app draws', () {
        for (final (window, device) in const [
          (Size(360, 780), DeviceClass.phone),
          (Size(390, 844), DeviceClass.phone),
          (Size(844, 390), DeviceClass.phone),
          (Size(820, 1180), DeviceClass.tablet),
          (Size(1024, 1366), DeviceClass.tablet),
          (Size(1440, 810), DeviceClass.desktop),
          (Size(960, 540), DeviceClass.tv),
        ]) {
          // A twenty-fourth of the shorter side, and also where larger letters
          // need more lines.
          for (final chosen in [22.0, 25.0, 28.0]) {
            final edge = window.shortestSide * .06;
            keepsClear(
              window,
              device,
              SubtitleRoom.app(PlayerSettings(subtitleSize: chosen), window),
              (bar) => cue(
                window,
                window.shortestSide / 24 * chosen / 22,
                bottom: math.max(edge, bar + edge / 2),
                line: 1.2,
              ),
              large: chosen > 22,
            );
          }
        }
      });

      test("and of those of Android's engine, whose letters are as large in "
          'every window', () {
        for (final (window, device) in const [
          (Size(360, 780), DeviceClass.phone),
          (Size(411, 914), DeviceClass.phone),
          (Size(800, 360), DeviceClass.phone),
          (Size(914, 411), DeviceClass.phone),
          (Size(800, 1280), DeviceClass.tablet),
          (Size(1280, 800), DeviceClass.tablet),
          (Size(960, 540), DeviceClass.tv),
        ]) {
          // Also as large as the system makes them for somebody.
          for (final (chosen, scale) in [
            (22.0, 1.0),
            (28.0, 1.0),
            (22.0, 1.3),
          ]) {
            keepsClear(
              window,
              device,
              SubtitleRoom.android(
                PlayerSettings(subtitleSize: chosen),
                window,
                TextScaler.linear(scale),
              ),
              (bar) => cue(
                window,
                25 * scale * chosen / 22,
                bottom: math.max(window.height * .08, bar),
                line: 1.18,
              ),
              large: chosen * scale > 22,
            );
          }
        }
      });

      test("and of mpv's, also in a window higher than wide", () {
        for (final (window, device) in const [
          (Size(1440, 810), DeviceClass.desktop),
          (Size(1280, 720), DeviceClass.desktop),
          (Size(960, 1040), DeviceClass.desktop),
          (Size(500, 900), DeviceClass.desktop),
          (Size(960, 540), DeviceClass.tv),
        ]) {
          for (final chosen in [22.0, 28.0]) {
            keepsClear(
              window,
              device,
              SubtitleRoom.mpv(PlayerSettings(subtitleSize: chosen), window),
              (bar) => cue(
                window,
                window.height / 24 * chosen / 22,
                bottom: window.height * .08 + bar,
                line: 1.336,
              ),
              large: chosen > 22,
            );
          }
        }
      });

      test('it stays below the discs of a small phone, as high as those '
          'allow', () {
        for (final window in const [Size(320, 568), Size(360, 640)]) {
          final metrics = _of(window);
          final lines = SubtitleRoom.app(settings, window);
          final chip = over(window, lines, bars: true);
          expect(chip.top, greaterThan(metrics.playDisc.bottom));
          expect(metrics.clearsDiscs(chip), isTrue);
          final low = window.height - metrics.askBottom(bars: true);
          expect(chip.bottom, lessThan(low), reason: '$window');
        }
      });

      test('it stays beside them where the window is wide enough', () {
        for (final (window, device) in const [
          (Size(844, 390), DeviceClass.phone),
          (Size(1440, 810), DeviceClass.desktop),
          (Size(960, 540), DeviceClass.tv),
        ]) {
          for (final bars in [false, true]) {
            final [on, off] = [
              for (final lines in [SubtitleRoom.app(settings, window), null])
                over(window, lines, bars: bars, device: device),
            ];
            expect(on, off, reason: '$window, bars: $bars');
          }
        }
      });

      test('it goes over letters so large that a line fills a wide one', () {
        const window = Size(960, 540);
        final chip = over(
          window,
          SubtitleRoom.app(const PlayerSettings(subtitleSize: 44), window),
          bars: false,
          device: DeviceClass.tv,
        );
        // Each of the two goes on in another.
        expect(chip.bottom, lessThan(540 * .94 - 4 * 1.2 * 45));
      });

      test('it stays below them where Settings have raised them that far', () {
        const window = Size(820, 1180);
        // The engine's lines are above it already.
        for (final (room, raises) in [
          (
            (PlayerSettings it) => SubtitleRoom.app(it, window),
            const [(0.02, false), (0.3, true)],
          ),
          (
            (PlayerSettings it) =>
                SubtitleRoom.android(it, window, TextScaler.noScaling),
            const [(0.0, true), (0.3, true)],
          ),
        ]) {
          for (final (raise, stays) in raises) {
            final [low, now] = [
              for (final lines in [
                null,
                room(PlayerSettings(subtitleRaise: raise)),
              ])
                over(window, lines, bars: false, device: DeviceClass.tablet),
            ];
            expect(now == low, stays, reason: '$raise');
          }
        }
      });

      test('it never goes as high as the title', () {
        const window = Size(480, 320);
        final metrics = _of(window);
        final chip = over(
          window,
          SubtitleRoom.app(const PlayerSettings(subtitleSize: 80), window),
          bars: false,
        );
        expect(chip.top, greaterThanOrEqualTo(metrics.titleBand.bottom));
        expect(chip.bottom, lessThan(window.height));
      });

      test('it has a place in a window without any room', () {
        for (final window in const [Size.zero, Size(40, 20)]) {
          for (final lines in [
            SubtitleRoom.app(settings, window),
            SubtitleRoom.android(settings, window, TextScaler.noScaling),
            SubtitleRoom.mpv(settings, window),
          ]) {
            expect(over(window, lines, bars: true).size, _chip);
          }
        }
      });
    });
  });
}
