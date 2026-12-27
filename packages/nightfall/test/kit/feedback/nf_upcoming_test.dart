import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/contrast.dart';
import '../../support/kit_harness.dart';
import '../../support/probes.dart';

// Plan 4B, Task 4B-3: one card for a title that is still to come and for the
// next episode's airing time. The looks are the boards': `Details`,
// `Details-states-phone`, `Phone-landscape-details` and `TV-details`.

const Color _text1 = Color(0xFFF5F5F5);
const Color _text2 = Color(0xFFABABAB);
const Color _text3 = Color(0xFF808080);
const Color _surface1 = Color(0xFF0D0D0D);

/// The hairline: white at 8 %.
const Color _hairline = Color(0x14FFFFFF);

const String _label = 'Episode 1 of Season 2 in';
const String _time = '2 days 14:06:31';
const String _date = 'Fri · 21:00';

final Finder _card = find.byType(NfUpcoming);
final Finder _icon = find.descendant(of: _card, matching: find.byType(Icon));

/// Pumps [card] at the top of the page, with room for [width] at the most.
Future<void> _pump(
  WidgetTester tester,
  NfUpcoming card, {
  double width = 350,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection direction = TextDirection.ltr,
  double textScale = 1,
}) => pumpKit(
  tester,
  Align(
    alignment: Alignment.topLeft,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: card,
    ),
  ),
  preset: preset,
  direction: direction,
  textScale: textScale,
);

RenderParagraph _paragraph(WidgetTester tester, String text) =>
    tester.renderObject<RenderParagraph>(
      find.descendant(of: find.text(text), matching: find.byType(RichText)),
    );

/// How far down the page the line [text] stands on is.
double _baseline(WidgetTester tester, String text) {
  final paragraph = _paragraph(tester, text);
  return tester.getRect(find.text(text)).top +
      paragraph.getDryBaseline(paragraph.constraints, TextBaseline.alphabetic)!;
}

/// That every text of the card shows whole, inside it.
void _expectWhole(WidgetTester tester, Iterable<String> texts, String why) {
  expect(tester.takeException(), isNull, reason: why);
  final card = tester.getRect(_card);
  for (final text in texts) {
    expect(
      _paragraph(tester, text).didExceedMaxLines,
      isFalse,
      reason: '$text, $why',
    );
    final box = tester.getRect(find.text(text));
    expect(card.expandToInclude(box), card, reason: '$text, $why');
  }
}

void main() {
  testWidgets(
    'it is a card of surface 1 in a hairline, as wide as it is given',
    (tester) async {
      for (final (preset, radius, line) in [
        (FormFactorPreset.phonePortrait, 12.0, 1.0),
        (FormFactorPreset.desktop, 12.0, 1.0),
        (FormFactorPreset.tv, 9.0, 0.75),
      ]) {
        for (final card in const [
          NfUpcoming(label: 'Coming soon'),
          NfUpcoming(label: _label, time: _time, date: _date),
          NfUpcoming(label: _label, time: _time, date: _date, oneLine: true),
        ]) {
          await _pump(tester, card, width: 380, preset: preset);
          final why = '${preset.name}, $card';
          expect(tester.getSize(_card).width, 380, reason: why);
          expect(surfaceColor(tester, _card), _surface1, reason: why);
          expect(
            surfaceBorder(tester, _card),
            Border.all(color: _hairline, width: line),
            reason: why,
          );
          expect(
            (tester
                        .widget<DecoratedBox>(
                          find.descendant(
                            of: _card,
                            matching: find.byKey(const ValueKey('nf.surface')),
                          ),
                        )
                        .decoration
                    as BoxDecoration)
                .borderRadius,
            BorderRadius.circular(radius),
            reason: why,
          );
        }
      }
    },
  );

  testWidgets(
    'a label alone stands behind a clock of 22, 8 from it, in titleM: 14 from '
    'the top and 16 from the start; three quarters of that on a TV',
    (tester) async {
      for (final (preset, glyph, gap, down, across, line) in [
        (FormFactorPreset.phonePortrait, 22.0, 8.0, 14.0, 16.0, 24.0),
        (FormFactorPreset.desktop, 22.0, 8.0, 14.0, 16.0, 28.0),
        (FormFactorPreset.tv, 16.5, 6.0, 10.5, 12.0, 20.0),
      ]) {
        for (final direction in TextDirection.values) {
          final why = '${preset.name}, ${direction.name}';
          final rtl = direction == TextDirection.rtl;
          await _pump(
            tester,
            const NfUpcoming(label: 'Coming soon'),
            preset: preset,
            direction: direction,
          );
          final card = tester.getRect(_card);
          final icon = tester.getRect(_icon);
          final label = tester.getRect(find.text('Coming soon'));
          expect(icon.size, Size(glyph, glyph), reason: why);
          expect(
            rtl
                ? [card.right - icon.right, icon.left - label.right]
                : [icon.left - card.left, label.left - icon.right],
            [across, gap],
            reason: why,
          );
          expect(
            [label.top - card.top, label.height, card.bottom - label.bottom],
            [down, line, down],
            reason: why,
          );
          expect(
            icon.center.dy,
            moreOrLessEquals(label.center.dy),
            reason: why,
          );
          expect(
            [
              tester.widget<Text>(find.text('Coming soon')).style,
              tester.widget<Icon>(_icon).icon,
              tester.widget<Icon>(_icon).color,
            ],
            [
              NfType.forDevice(preset.device).titleM.copyWith(color: _text1),
              NfIcons.clock,
              _text1,
            ],
            reason: why,
          );
        }
      }
    },
  );

  testWidgets(
    'with a time the label stands behind a glyph of 18 in text-2; 4 under it '
    'the time, and on its line, at the end, the date; three quarters of that on '
    'a TV',
    (tester) async {
      for (final (preset, glyph, gap, under, down, across) in [
        (FormFactorPreset.phonePortrait, 18.0, 8.0, 4.0, 14.0, 16.0),
        (FormFactorPreset.desktop, 18.0, 8.0, 4.0, 14.0, 16.0),
        (FormFactorPreset.tv, 13.5, 6.0, 3.0, 10.5, 12.0),
      ]) {
        for (final direction in TextDirection.values) {
          final why = '${preset.name}, ${direction.name}';
          final rtl = direction == TextDirection.rtl;
          await _pump(
            tester,
            const NfUpcoming(
              label: _label,
              time: _time,
              date: _date,
              icon: NfIcons.timer,
            ),
            preset: preset,
            direction: direction,
          );
          final type = NfType.forDevice(preset.device);
          final card = tester.getRect(_card);
          final icon = tester.getRect(_icon);
          final label = tester.getRect(find.text(_label));
          final time = tester.getRect(find.text(_time));
          final date = tester.getRect(find.text(_date));
          expect(icon.size, Size(glyph, glyph), reason: why);
          expect(
            rtl
                ? [
                    card.right - icon.right,
                    icon.left - label.right,
                    card.right - time.right,
                    date.left - card.left,
                  ]
                : [
                    icon.left - card.left,
                    label.left - icon.right,
                    time.left - card.left,
                    card.right - date.right,
                  ],
            [across, gap, across, across],
            reason: why,
          );
          // The first line is as high as what stands on it, glyph or label.
          final first = icon.height > label.height ? icon : label;
          expect(
            [
              first.top - card.top,
              time.top - first.bottom,
              card.bottom - time.bottom,
            ],
            [down, under, down],
            reason: why,
          );
          expect(
            icon.center.dy,
            moreOrLessEquals(label.center.dy),
            reason: why,
          );
          expect(
            _baseline(tester, _date),
            moreOrLessEquals(_baseline(tester, _time), epsilon: 0.01),
            reason: why,
          );
          expect(
            [
              for (final text in [_label, _time, _date])
                tester.widget<Text>(find.text(text)).style,
              tester.widget<Icon>(_icon).icon,
              tester.widget<Icon>(_icon).color,
            ],
            [
              type.label.copyWith(color: _text1),
              type.titleM.copyWith(
                color: _text1,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              type.caption.copyWith(color: _text3),
              NfIcons.timer,
              _text2,
            ],
            reason: why,
          );
          _expectWhole(tester, [_label, _time, _date], why);
        }
      }
    },
  );

  testWidgets(
    'the date goes under the time where the two have no room side by side, 8 '
    'between them at the least, and nothing is cut',
    (tester) async {
      for (final direction in TextDirection.values) {
        final rtl = direction == TextDirection.rtl;
        const card = NfUpcoming(label: _label, time: _time, date: _date);
        await _pump(tester, card, direction: direction);
        final room =
            tester.getSize(find.text(_time)).width +
            tester.getSize(find.text(_date)).width +
            8 +
            32;
        // Just enough, and a little less.
        await _pump(tester, card, direction: direction, width: room);
        expect(
          _baseline(tester, _date),
          moreOrLessEquals(_baseline(tester, _time), epsilon: 0.01),
          reason: direction.name,
        );
        _expectWhole(tester, [_label, _time, _date], direction.name);
        await _pump(tester, card, direction: direction, width: room - 1);
        final time = tester.getRect(find.text(_time));
        final date = tester.getRect(find.text(_date));
        expect(date.top, greaterThanOrEqualTo(time.bottom));
        expect(
          rtl ? date.right : date.left,
          rtl ? time.right : time.left,
          reason: direction.name,
        );
        _expectWhole(tester, [_label, _time, _date], direction.name);
      }
    },
  );

  testWidgets(
    'on a 320 wide phone at 200 % text nothing is cut in any form: what is too '
    'long wraps',
    (tester) async {
      for (final card in const [
        NfUpcoming(label: 'Coming soon to a phone near you'),
        NfUpcoming(label: _label, time: _time, date: _date),
        NfUpcoming(label: _label, time: _time),
        NfUpcoming(label: _label, time: _time, date: _date, oneLine: true),
        NfUpcoming(label: 'Coming soon to a phone near you', oneLine: true),
      ]) {
        await _pump(tester, card, width: 280, textScale: 2);
        _expectWhole(tester, [card.label, ?card.time, ?card.date], '$card');
        expect(
          tester.getSize(find.text(card.label)).height,
          greaterThanOrEqualTo(72),
          reason: 'the label wraps in $card',
        );
      }
    },
  );

  testWidgets(
    'on one line it is 40 high: a glyph of 16, the label, and at the end the '
    'time and the date, 8 between them and 14 from the ends; the texts stand on '
    'one line, and the glyph on the middle of its label; three quarters of that '
    'on a TV',
    (tester) async {
      for (final (preset, high, glyph, gap, across) in [
        (FormFactorPreset.phoneLandscape, 40.0, 16.0, 8.0, 14.0),
        (FormFactorPreset.desktop, 40.0, 16.0, 8.0, 14.0),
        (FormFactorPreset.tv, 30.0, 12.0, 6.0, 10.5),
      ]) {
        for (final direction in TextDirection.values) {
          final why = '${preset.name}, ${direction.name}';
          final rtl = direction == TextDirection.rtl;
          double glyphOverLine() =>
              _baseline(tester, _label) - tester.getCenter(_icon).dy;
          await _pump(
            tester,
            const NfUpcoming(label: _label, time: _time, date: _date),
            width: 480,
            preset: preset,
            direction: direction,
          );
          final onTwo = glyphOverLine();
          await _pump(
            tester,
            const NfUpcoming(
              label: _label,
              time: _time,
              date: _date,
              oneLine: true,
            ),
            width: 480,
            preset: preset,
            direction: direction,
          );
          final card = tester.getRect(_card);
          final icon = tester.getRect(_icon);
          final label = tester.getRect(find.text(_label));
          final time = tester.getRect(find.text(_time));
          final date = tester.getRect(find.text(_date));
          expect(card.height, high, reason: why);
          expect(icon.size, Size(glyph, glyph), reason: why);
          expect(
            rtl
                ? [
                    card.right - icon.right,
                    icon.left - label.right,
                    time.left - date.right,
                    date.left - card.left,
                  ]
                : [
                    icon.left - card.left,
                    label.left - icon.right,
                    date.left - time.right,
                    card.right - date.right,
                  ],
            [across, gap, gap, across],
            reason: why,
          );
          expect(time.center.dy, moreOrLessEquals(card.center.dy), reason: why);
          expect(
            glyphOverLine(),
            moreOrLessEquals(onTwo, epsilon: 0.01),
            reason: why,
          );
          for (final text in [_label, _date]) {
            expect(
              _baseline(tester, text),
              moreOrLessEquals(_baseline(tester, _time), epsilon: 0.01),
              reason: '$text, $why',
            );
          }
          // The engine draws a text a whole number of dp under the top of its
          // box, so only two boxes that are alike put theirs on one line to the
          // pixel, and these two stand side by side.
          expect([date.top, date.height], [time.top, time.height], reason: why);
          _expectWhole(tester, [_label, _time, _date], why);
        }
      }
      // Without a time, and without a date: still one line.
      for (final card in const [
        NfUpcoming(label: 'Coming soon', oneLine: true),
        NfUpcoming(label: _label, time: _time, oneLine: true),
      ]) {
        await _pump(
          tester,
          card,
          width: 420,
          preset: FormFactorPreset.phoneLandscape,
        );
        expect(tester.getSize(_card).height, 40, reason: '$card');
        expect(tester.getSize(_icon), const Size(16, 16), reason: '$card');
        _expectWhole(tester, [card.label, ?card.time], '$card');
      }
    },
  );

  testWidgets(
    'what does not fit on one line takes two, as without oneLine; it asks for '
    'the room its texts take and no more',
    (tester) async {
      const one = NfUpcoming(
        label: _label,
        time: _time,
        date: _date,
        oneLine: true,
      );
      const two = NfUpcoming(label: _label, time: _time, date: _date);
      for (final textScale in [1.0, 2.0]) {
        for (final direction in TextDirection.values) {
          final why = 'at $textScale, ${direction.name}';
          await _pump(
            tester,
            one,
            width: 844,
            textScale: textScale,
            direction: direction,
            preset: FormFactorPreset.phoneLandscape,
          );
          final glyph = tester.getSize(_icon).width;
          double wide(String text) =>
              _paragraph(tester, text).getMaxIntrinsicWidth(double.infinity);
          final room =
              14 +
              glyph +
              8 +
              wide(_label) +
              8 +
              wide(_time) +
              8 +
              wide(_date) +
              14;
          await _pump(
            tester,
            one,
            width: room,
            textScale: textScale,
            direction: direction,
            preset: FormFactorPreset.phoneLandscape,
          );
          expect(
            _baseline(tester, _label),
            moreOrLessEquals(_baseline(tester, _time), epsilon: 0.01),
            reason: why,
          );
          _expectWhole(tester, [_label, _time, _date], why);
          final size = tester.getSize(_card);
          await _pump(
            tester,
            one,
            width: room - 1,
            textScale: textScale,
            direction: direction,
            preset: FormFactorPreset.phoneLandscape,
          );
          List<Rect> boxes() => [
            tester.getRect(_card),
            tester.getRect(_icon),
            for (final text in [_label, _time, _date])
              tester.getRect(find.text(text)),
          ];
          expect(tester.getSize(_card).height, greaterThan(size.height));
          _expectWhole(tester, [_label, _time, _date], why);
          final fallen = boxes();
          await _pump(
            tester,
            two,
            width: room - 1,
            textScale: textScale,
            direction: direction,
            preset: FormFactorPreset.phoneLandscape,
          );
          expect(fallen, boxes(), reason: why);
        }
      }
    },
  );

  testWidgets(
    'the time takes the same room whatever its figures, so the date and the '
    'label stay where they are as it counts',
    (tester) async {
      for (final oneLine in [false, true]) {
        final seen = <Object>{};
        for (final time in ['1 day 11:11:11', '8 day 00:48:06']) {
          await _pump(
            tester,
            NfUpcoming(
              label: _label,
              time: time,
              date: _date,
              oneLine: oneLine,
            ),
            width: 420,
            preset: FormFactorPreset.phoneLandscape,
          );
          seen.add((
            tester.getRect(find.text(time)),
            tester.getRect(find.text(_date)),
            tester.getRect(find.text(_label)),
          ));
        }
        expect(seen, hasLength(1), reason: 'oneLine: $oneLine');
      }
    },
  );

  testWidgets(
    'a screen reader hears one thing: its texts in their order, or the name it '
    'was given',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final oneLine in [false, true]) {
        for (final (name, heard) in [
          (null, '$_label\n$_time\n$_date'),
          (
            'Episode 1 of season 2 airs on Friday at 21:00',
            'Episode 1 of season 2 airs on Friday at 21:00',
          ),
        ]) {
          await _pump(
            tester,
            NfUpcoming(
              label: _label,
              time: _time,
              date: _date,
              semanticLabel: name,
              oneLine: oneLine,
            ),
            width: 420,
            preset: FormFactorPreset.phoneLandscape,
          );
          expect(
            [
              for (final node
                  in tester.semantics.simulatedAccessibilityTraversal())
                node.label,
            ],
            [heard],
            reason: 'oneLine: $oneLine',
          );
          expect(
            tester.getSemantics(_card),
            isSemantics(isButton: false, hasTapAction: false, label: heard),
          );
        }
      }
      handle.dispose();
    },
  );

  testWidgets('it asks for no frame at rest, and is no stop', (tester) async {
    for (final card in const [
      NfUpcoming(label: 'Coming soon'),
      NfUpcoming(label: _label, time: _time, date: _date),
      NfUpcoming(label: _label, time: _time, date: _date, oneLine: true),
    ]) {
      await _pump(tester, card);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse, reason: '$card');
      expect(
        find.descendant(of: _card, matching: find.byType(FocusStop)),
        findsNothing,
        reason: '$card',
      );
    }
  });

  test('all of its texts read on the card', () {
    const colors = NfColors();
    for (final ink in [colors.text1, colors.text2, colors.text3]) {
      expect(
        contrastRatio(ink, colors.surface1),
        greaterThanOrEqualTo(4.5),
        reason: '$ink',
      );
    }
  });

  test('a date stands beside a time', () {
    expect(() => NfUpcoming(label: _label, date: _date), throwsAssertionError);
  });

  kitGolden(
    'nf_upcoming',
    () => const _Specimen(),
    presets: const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ],
  ); // a label alone, a time with its date, the date under it, one line
}

/// A label alone, a time with its date beside it and under it, and all on one
/// line.
class _Specimen extends StatelessWidget {
  const _Specimen();

  @override
  Widget build(BuildContext context) => const Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 16,
    children: [
      SizedBox(width: 350, child: NfUpcoming(label: 'Coming soon')),
      SizedBox(
        width: 350,
        child: NfUpcoming(
          label: _label,
          time: _time,
          date: _date,
          icon: NfIcons.timer,
        ),
      ),
      SizedBox(
        width: 200,
        child: NfUpcoming(
          label: _label,
          time: _time,
          date: _date,
          icon: NfIcons.timer,
        ),
      ),
      SizedBox(
        width: 350,
        child: NfUpcoming(
          label: 'Episode 9 in',
          time: '05:12:44',
          date: _date,
          icon: NfIcons.timer,
          oneLine: true,
        ),
      ),
    ],
  );
}
