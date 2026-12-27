import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

// Plan 3S, Task 3S-6: the title of a page that a press opens a picker from.

const String _title = 'Movies & Shows';
const String _eyebrow = 'Explore';
const Color _white = Color(0xFFF5F5F5);

final Finder _control = find.byType(NfPickerTitle);
final Finder _words = find.text(_title);
final Finder _small = find.text('EXPLORE');
final Finder _glyph = find.byIcon(NfIcons.film);
final Finder _chevron = find.byIcon(NfIcons.chevronDown);

void _none() {}

/// The control at its own width, or in a room [room] wide.
Widget _host(Widget control, {double? room}) => Center(
  child: SizedBox(
    width: room,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [Flexible(child: control)],
    ),
  ),
);

/// The paragraph that lays out the words [of].
RenderParagraph _paragraph(WidgetTester tester, Finder of) =>
    tester.renderObject<RenderParagraph>(
      find.descendant(of: of, matching: find.byType(RichText)),
    );

/// The style that the words [of] are drawn in.
TextStyle _style(WidgetTester tester, Finder of) =>
    _paragraph(tester, of).text.style!;

void main() {
  testWidgets(
    'the small line stands over the glyph, the title and the chevron, 8 dp apart, and the control reaches 8 dp past them',
    (tester) async {
      for (final preset in FormFactorPreset.values) {
        for (final direction in TextDirection.values) {
          for (final textScale in [1.0, 2.0]) {
            final why = '${preset.name} ${direction.name} at $textScale';
            await pumpKit(
              tester,
              _host(
                const NfPickerTitle(
                  title: _title,
                  eyebrow: _eyebrow,
                  icon: NfIcons.film,
                  onPressed: _none,
                ),
                room: 640,
              ),
              preset: preset,
              direction: direction,
              textScale: textScale,
            );
            expect(tester.takeException(), isNull, reason: why);
            final box = tester.getRect(_control);
            double fromStart(Finder of) => direction == TextDirection.ltr
                ? tester.getRect(of).left - box.left
                : box.right - tester.getRect(of).right;
            double width(Finder of) => tester.getSize(of).width;
            expect(
              [
                fromStart(_small),
                fromStart(_glyph),
                fromStart(_words) - fromStart(_glyph) - width(_glyph),
                fromStart(_chevron) - fromStart(_words) - width(_words),
                box.width - fromStart(_chevron) - width(_chevron),
              ],
              [
                NfPickerTitle.reach,
                NfPickerTitle.reach,
                8,
                8,
                NfPickerTitle.reach,
              ],
              reason: why,
            );
            // One block, in the middle of the control.
            final small = tester.getRect(_small);
            final words = tester.getRect(_words);
            expect(small.bottom, words.top, reason: why);
            expect(
              (small.top + words.bottom) / 2,
              moreOrLessEquals(box.center.dy),
              reason: why,
            );
            expect(
              tester.getRect(_glyph).center.dy,
              moreOrLessEquals(words.center.dy, epsilon: .51),
              reason: why,
            );
            // The height a header holds for it, and the room of a thumb, which
            // a TV has no need of.
            final context = tester.element(_control);
            final held = NfPickerTitle.heightOf(context);
            expect(
              [box.height, held],
              [
                held,
                math.max(
                  context.nf.sizes.touchTarget,
                  small.height + words.height + 8,
                ),
              ],
              reason: why,
            );
          }
        }
      }
    },
  );

  testWidgets(
    'with no small line it is the title in the middle of a tap target',
    (tester) async {
      await pumpKit(
        tester,
        _host(const NfPickerTitle(title: _title, onPressed: _none)),
      );
      final box = tester.getRect(_control);
      expect(
        [
          box.height,
          NfPickerTitle.heightOf(tester.element(_control), eyebrow: false),
          tester.getRect(_words).center.dy,
        ],
        [48, 48, box.center.dy],
      );
      expect(_glyph, findsNothing);
    },
  );

  testWidgets(
    'where the line is too long the glyph goes, then large text gets smaller, then the title is cut, and the chevron stays whole inside the room',
    (tester) async {
      Future<(bool, bool)> at(double room, {double textScale = 1}) async {
        await pumpKit(
          tester,
          _host(
            const NfPickerTitle(
              title: _title,
              eyebrow: _eyebrow,
              icon: NfIcons.film,
              onPressed: _none,
            ),
            room: room,
          ),
          textScale: textScale,
        );
        expect(tester.takeException(), isNull, reason: '$room');
        final box = tester.getRect(_control);
        expect(box.width, lessThanOrEqualTo(room));
        final chevron = tester.getRect(_chevron);
        expect(chevron.width, tester.getSize(_chevron).height);
        expect(
          box.right - NfPickerTitle.reach,
          moreOrLessEquals(chevron.right),
        );
        return (
          _glyph.evaluate().isNotEmpty,
          _paragraph(tester, _words).didExceedMaxLines,
        );
      }

      // How wide the line is with its glyph, as it lies with room to spare.
      expect(await at(400), (true, false));
      final whole = tester.getSize(_control).width;
      expect(await at(whole), (true, false));
      expect(await at(whole - 1), (false, false));
      final bare = tester.getSize(_control).width;
      expect(await at(bare - 1), (false, true));
      // At 200 % the words get as small as at 100 % before one is lost (plan 7C, R5).
      expect(await at(whole, textScale: 2), (false, false));
      expect(await at(bare - 1, textScale: 2), (false, true));
    },
  );

  testWidgets(
    'in large text it has the lines that the longest title needs, and is as high for each of them',
    (tester) async {
      const titles = [_title, 'Anime', 'Stremio add-ons'];
      for (final (room, scale, lines) in [
        (278.0, 1.0, 1),
        (278.0, 2.0, 2),
        // Two words that fit on one line, and one under the size of large text.
        (640.0, 2.0, 1),
        (140.0, 1.3, 1),
      ]) {
        final heights = <double>{};
        for (final title in titles) {
          final why = '"$title" x$scale in $room';
          await pumpKit(
            tester,
            Builder(
              builder: (context) => _host(
                NfPickerTitle(
                  title: title,
                  eyebrow: _eyebrow,
                  icon: NfIcons.film,
                  lines: NfPickerTitle.linesOf(context, titles, room: room),
                  onPressed: _none,
                ),
                room: room,
              ),
            ),
            textScale: scale,
          );
          expect(tester.takeException(), isNull, reason: why);
          final control = tester.widget<NfPickerTitle>(_control);
          expect(control.lines, lines, reason: why);
          final box = tester.getRect(_control);
          heights.add(box.height);
          expect(
            box.height,
            NfPickerTitle.heightOf(tester.element(_control), lines: lines),
            reason: why,
          );
          if (scale == 2) {
            final words = _paragraph(tester, find.text(title));
            expect(words.didExceedMaxLines, isFalse, reason: why);
            // The chevron stands after the longest line, not after the room. The
            // blank that a line ends on isn't drawn, but has a box.
            final ends = [
              for (final word in RegExp(r'\S+').allMatches(title))
                for (final box in words.getBoxesForSelection(
                  TextSelection(baseOffset: word.start, extentOffset: word.end),
                ))
                  box.right,
            ];
            expect(
              tester.getRect(_chevron).left -
                  tester.getRect(find.text(title)).left,
              closeTo(ends.reduce(math.max) + 8, 1),
              reason: why,
            );
          }
          // Its words and the chevron lie in it.
          for (final part in [find.text(title), _small, _chevron]) {
            expect(box.expandToInclude(tester.getRect(part)), box, reason: why);
          }
        }
        expect(heights, hasLength(1), reason: 'x$scale in $room');
      }
      // Three at the most.
      await pumpKit(tester, const SizedBox(), textScale: 2);
      final page = tester.element(find.byType(SizedBox).last);
      expect(
        [
          for (final title in [
            'Movies Series',
            'Movies Series Shorts',
            'Movies Series Shorts Sports',
          ])
            NfPickerTitle.linesOf(page, [title, 'Anime'], room: 190),
        ],
        [2, 3, 3],
      );
    },
  );

  testWidgets(
    'its words are white, since a page may lay them over artwork, and in a script with no capitals the small line is not tracked',
    (tester) async {
      await pumpKit(
        tester,
        _host(
          const NfPickerTitle(
            title: _title,
            eyebrow: _eyebrow,
            icon: NfIcons.film,
            onPressed: _none,
          ),
        ),
      );
      expect(
        [
          _style(tester, _small).color,
          _style(tester, _words).color,
          tester.widget<Icon>(_glyph).color,
          tester.widget<Icon>(_chevron).color,
          surfaceColor(tester, _control),
        ],
        [_white, _white, _white, _white, null],
      );
      expect(_style(tester, _small).letterSpacing, greaterThan(1));

      const devanagari = 'एक्सप्लोर';
      await pumpKit(
        tester,
        _host(
          const NfPickerTitle(
            title: _title,
            eyebrow: devanagari,
            onPressed: _none,
          ),
        ),
      );
      expect(_style(tester, find.text(devanagari)).letterSpacing, 0);
    },
  );

  testWidgets(
    'off a TV a tap and Enter open the picker, with a ring round the words that lies in the control',
    (tester) async {
      var pressed = 0;
      await pumpKit(
        tester,
        _host(
          NfPickerTitle(
            title: _title,
            eyebrow: _eyebrow,
            stopId: 'title',
            onPressed: () => pressed++,
          ),
        ),
      );
      await tester.tap(_small);
      expect(pressed, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump(const Duration(milliseconds: 200));
      expectFocus('title');
      expect(ringVisible(tester, _control), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(pressed, 2);
      final shape = tester
          .widget<NfInteractive>(
            find.descendant(of: _control, matching: find.byType(NfInteractive)),
          )
          .shape;
      final box = Offset.zero & tester.getSize(_control);
      expect(shape.getOuterPath(box).getBounds(), box);
    },
  );

  testWidgets('on a TV focus fills it white with black words, and it grows', (
    tester,
  ) async {
    var pressed = 0;
    await pumpKit(
      tester,
      _host(
        NfPickerTitle(
          title: _title,
          eyebrow: _eyebrow,
          stopId: 'title',
          autofocus: true,
          onPressed: () => pressed++,
        ),
      ),
      preset: FormFactorPreset.tv,
    );
    await tester.pump(const Duration(milliseconds: 200));
    expectFocus('title');
    const black = Color(0xFF000000);
    expect(
      [
        surfaceColor(tester, _control),
        _style(tester, _small).color,
        _style(tester, _words).color,
        visualScale(tester, _control),
        ringVisible(tester, _control),
      ],
      [_white, black, black, 1.1, isFalse],
    );
    await press(tester, 'O');
    expect(pressed, 1);
  });

  testWidgets(
    'a screen reader hears one button, by the title whole or by its own name, and never the small line',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final (own, said) in [
        (null, _title),
        ('Explore source: $_title', 'Explore source: $_title'),
      ]) {
        await pumpKit(
          tester,
          _host(
            NfPickerTitle(
              title: _title,
              eyebrow: _eyebrow,
              icon: NfIcons.film,
              semanticLabel: own,
              onPressed: _none,
            ),
            room: 120,
          ),
        );
        expect(
          tester.getSemantics(_control),
          isSemantics(
            label: said,
            isButton: true,
            hasTapAction: true,
            hasEnabledState: true,
            isEnabled: true,
            isFocusable: true,
          ),
        );
        expect(find.bySemanticsLabel('EXPLORE'), findsNothing);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      }
      handle.dispose();
    },
  );

  testWidgets('with no onPressed it is dimmed, and no key reaches it', (
    tester,
  ) async {
    await pumpKit(
      tester,
      _host(
        const NfPickerTitle(title: _title, eyebrow: _eyebrow, onPressed: null),
      ),
    );
    final dim = _white.withValues(alpha: .38);
    expect(
      [_style(tester, _small).color, _style(tester, _words).color],
      [dim, dim],
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(ringVisible(tester, _control), isFalse);
  });

  kitGolden('nf_picker_title', () => const _Specimen());

  testWidgets(
    'the golden specimen is drawn on every preset, in both directions, inside the window, and rests',
    (tester) async {
      for (final preset in const [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final direction in TextDirection.values) {
          final why = '${preset.name} ${direction.name}';
          final shot = await pumpSpecimen(
            tester,
            const _Specimen(),
            preset: preset,
            direction: direction,
          );
          expect(tester.takeException(), isNull, reason: why);
          expect(_control, findsNWidgets(4), reason: why);
          final window =
              tester.view.physicalSize / tester.view.devicePixelRatio;
          expect(
            (Offset.zero & window).intersect(tester.getRect(shot)),
            tester.getRect(shot),
            reason: why,
          );
          expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
        }
      }
    },
  );
}

/// The title with its small line and glyph, focused; without them; cut in a
/// narrow room; and disabled.
class _Specimen extends StatelessWidget {
  const _Specimen();

  @override
  Widget build(BuildContext context) => const Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 16,
    children: [
      NfPickerTitle(
        title: _title,
        eyebrow: _eyebrow,
        icon: NfIcons.film,
        autofocus: true,
        onPressed: _none,
      ),
      NfPickerTitle(title: 'Anime', onPressed: _none),
      SizedBox(
        width: 120,
        child: NfPickerTitle(
          title: _title,
          eyebrow: _eyebrow,
          icon: NfIcons.film,
          onPressed: _none,
        ),
      ),
      NfPickerTitle(title: _title, eyebrow: _eyebrow, onPressed: null),
    ],
  );
}
