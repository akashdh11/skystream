// How the card of the next episode is drawn in each window: always in its corner,
// clear of what one touches, with whole answers, and saying less where it has
// less room.
import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/presentation/view_models/next_card.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_prompts.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

/// Letters that are all as wide as each other.
class _Letters implements WordsMeasure {
  const _Letters(this.scale, {this.wide = 0.55});

  final double scale;

  /// How wide one is, of its size.
  final double wide;

  @override
  Size text(
    String text,
    TextStyle style, {
    required double width,
    int lines = 1,
  }) {
    final size = style.fontSize! * scale;
    final whole = text.length * size * wide;
    final needed = width.isFinite && width > 0 ? (whole / width).ceil() : 1;
    return Size(
      math.min(whole, width),
      math.min(needed, lines) * size * (style.height ?? 1.3),
    );
  }
}

const _next = UpNextPrompt(
  title: 'The Hollow',
  number: 'S1 E4',
  length: '48 min',
  still: 'https://site.test/still.jpg',
);
const _long = UpNextPrompt(
  title: 'The One Where Everybody Finds Out That The Title Of It Runs On',
  number: 'S1 E4',
  length: '1 h 48 min',
  still: 'https://site.test/still.jpg',
);
const _passes = UpNextPrompt(
  title: 'The Hollow',
  number: 'S1 E4',
  length: '48 min',
  passes: 'Skips 2 filler episodes',
);

/// Windows people have, the smallest that has controls among them.
const _windows = <(DeviceClass, Size, EdgeInsets)>[
  (DeviceClass.phone, Size(568, 320), EdgeInsets.zero),
  (DeviceClass.phone, Size(640, 360), EdgeInsets.zero),
  (DeviceClass.phone, Size(740, 360), EdgeInsets.zero),
  (DeviceClass.phone, Size(800, 360), EdgeInsets.zero),
  (DeviceClass.phone, Size(844, 390), EdgeInsets.fromLTRB(47, 0, 47, 21)),
  (DeviceClass.phone, Size(932, 430), EdgeInsets.fromLTRB(59, 0, 59, 21)),
  (DeviceClass.phone, Size(320, 568), EdgeInsets.zero),
  (DeviceClass.phone, Size(360, 780), EdgeInsets.zero),
  (DeviceClass.phone, Size(390, 844), EdgeInsets.fromLTRB(0, 47, 0, 34)),
  (DeviceClass.phone, Size(430, 932), EdgeInsets.fromLTRB(0, 59, 0, 34)),
  (DeviceClass.tablet, Size(800, 1280), EdgeInsets.zero),
  (DeviceClass.tablet, Size(1180, 820), EdgeInsets.only(top: 24, bottom: 20)),
  (DeviceClass.desktop, Size(480, 400), EdgeInsets.zero),
  (DeviceClass.desktop, Size(720, 480), EdgeInsets.zero),
  (DeviceClass.desktop, Size(1440, 810), EdgeInsets.zero),
  (DeviceClass.tv, Size(960, 540), EdgeInsets.zero),
];

PlayerMetrics _of(
  DeviceClass device,
  Size window, {
  EdgeInsets safeArea = EdgeInsets.zero,
  double scale = 1,
}) => PlayerMetrics(
  device: device,
  window: window,
  safeArea: safeArea,
  textScaler: TextScaler.linear(scale),
);

NextCardForm _form(
  PlayerMetrics metrics,
  UpNextPrompt prompt, {
  double scale = 1,
  double wide = 0.55,
  bool pictures = true,
  AppLocalizations? l10n,
}) => NextCardForm(
  _Letters(scale, wide: wide),
  metrics,
  prompt,
  l10n ?? AppLocalizationsEn(),
  pictures: pictures,
);

void main() {
  test('it lies on nothing one touches, in any window, and its answers are '
      'whole', () {
    for (final (device, window, safeArea) in _windows) {
      for (final prompt in const [_next, _long, _passes]) {
        for (final (scale, wide) in const [
          (1.0, 0.55),
          // Words as long as in the longest of our languages.
          (1.0, 0.95),
          (1.3, 0.55),
          (2.0, 0.55),
        ]) {
          final metrics = _of(device, window, safeArea: safeArea, scale: scale);
          final form = _form(metrics, prompt, scale: scale, wide: wide);
          final why = '$device $window x $scale, $wide: ${prompt.title}';
          for (final direction in TextDirection.values) {
            for (final bars in [true, false]) {
              final place = NextCardForm.placeOf(
                Size(form.width, math.min(form.height, form.most)),
                metrics,
                bottom: metrics.askBottom(bars: bars),
                direction: direction,
              );
              expect(
                direction == TextDirection.ltr
                    ? window.width - place.right
                    : place.left,
                moreOrLessEquals(metrics.side),
                reason: why,
              );
              expect(place.left, greaterThanOrEqualTo(0), reason: why);
              expect(place.right, lessThanOrEqualTo(window.width), reason: why);
              if (!bars) continue;
              expect(metrics.clearsDiscs(place), isTrue, reason: why);
              expect(
                place.top,
                greaterThanOrEqualTo(metrics.titleBand.bottom),
                reason: why,
              );
              expect(
                place.bottom,
                moreOrLessEquals(window.height - metrics.askBottom(bars: true)),
                reason: why,
              );
            }
          }
          // The answers have the room that they need, unless the card is as wide
          // as the window lets it be.
          final inner = form.width - 2 * metrics.nextInset;
          final needed = form.says.answersBeside
              ? form.answers.reduce((a, b) => a + b) + metrics.nextBetween
              : form.answers.reduce(math.max);
          if (needed > inner + 0.001) {
            expect(
              scale * wide > 0.9 || window.width <= 640,
              isTrue,
              reason: '$why, $needed',
            );
          }
        }
      }
    }
  });

  test('on a phone held sideways it is small, and stands beside the discs', () {
    for (final window in const [Size(844, 390), Size(915, 412)]) {
      final metrics = _of(DeviceClass.phone, window);
      final form = _form(metrics, _next);
      expect(form.width, 236);
      // What it is called and when it starts, and its picture.
      expect(form.says.picture, isTrue);
      expect(form.says.facts, isFalse);
      expect(form.says.answersBeside, isTrue);
    }
  });

  test('it says on a small card, too, what it passes over', () {
    final metrics = _of(DeviceClass.phone, const Size(844, 390));
    expect(_form(metrics, _passes).says.facts, isTrue);
  });

  test('on an upright phone it is as wide as the seek bar', () {
    for (final window in const [Size(320, 568), Size(390, 844)]) {
      final metrics = _of(DeviceClass.phone, window);
      final form = _form(metrics, _next);
      expect(form.width, metrics.seekTrack.width);
      // On the smallest there is room for the title and the answers.
      expect(form.says.facts, window.height > 600);
      expect(form.height, lessThanOrEqualTo(form.most));
    }
    // Not on one as wide as a tablet, opened up.
    final open = _of(DeviceClass.phone, const Size(700, 900));
    expect(_form(open, _next).width, 420);
  });

  test('without a picture nothing keeps its room', () {
    final metrics = _of(DeviceClass.tablet, const Size(1180, 820));
    const without = UpNextPrompt(title: 'The Hollow', number: 'S1 E4');
    for (final form in [
      _form(metrics, without),
      _form(metrics, _next, pictures: false),
    ]) {
      expect(form.picture, Size.zero);
      expect(form.says.picture, isFalse);
    }
    expect(_form(metrics, _next).picture, metrics.nextPicture);
  });

  test(
    'as it gets tighter it says less, in this order: a smaller picture, no '
    'picture, no facts, one line of the title, one answer under the other',
    () {
      final metrics = _of(DeviceClass.phone, const Size(390, 844));
      var before = double.infinity;
      int said(NextCardForm form) =>
          (form.says.picture ? 8 : 0) +
          (form.says.facts ? 4 : 0) +
          form.says.titleLines;
      // The letters get wider, so that less and less has room.
      for (var wide = 0.4; wide < 1.6; wide += 0.05) {
        final form = _form(metrics, _long, scale: 1.3, wide: wide);
        expect(said(form), lessThanOrEqualTo(before), reason: '$wide');
        before = said(form).toDouble();
        final full = metrics.nextPicture;
        if (form.says.picture) {
          expect(form.picture.width, greaterThanOrEqualTo(full.width * 2 / 3));
          expect(form.picture.aspectRatio, closeTo(full.aspectRatio, 0.001));
        }
      }
      expect(before, lessThan(8));
    },
  );

  test('it keeps its form while its time runs: the longest count decides', () {
    final l10n = AppLocalizationsEn();
    final metrics = _of(DeviceClass.phone, const Size(640, 360));
    final form = _form(metrics, _next);
    expect(form, isNotNull);
    expect(
      _next.countText(l10n, 9).length,
      lessThan(_next.countText(l10n, UpNextPrompt.seconds).length),
    );
  });

  test('an answer is as wide as its words, and "Play now" has its glyph', () {
    final metrics = _of(DeviceClass.phone, const Size(844, 390));
    final l10n = AppLocalizationsEn();
    double wide(PlayerStop answer) =>
        nextAnswerWidth(const _Letters(1), metrics, _next, answer, l10n);
    double words(PlayerStop answer) =>
        _next.label(answer, l10n).length * metrics.nextLabel.fontSize! * 0.55;
    expect(
      wide(PlayerStop.notNext) - words(PlayerStop.notNext),
      moreOrLessEquals(2 * metrics.nextAnswerInset + 1),
    );
    expect(
      wide(PlayerStop.playNext) - words(PlayerStop.playNext),
      moreOrLessEquals(
        2 * metrics.nextAnswerInset +
            metrics.nextAnswerGlyph +
            metrics.nextAnswerGap +
            1,
      ),
    );
  });
}
