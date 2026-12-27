import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

// Plan 3C, Task 3C-6 (Ruling 3C-22; AA §3, R3-50, R3-51): the pushed page's
// header. Off a TV a floating Back, 12 dp, then the title; on a TV the title
// alone, 28 dp from the top, as the remote has the Back.

const Color _text1 = Color(0xFFF5F5F5);
const Color _text2 = Color(0xFFABABAB);
const Color _surface2 = Color(0xFF141414);

/// The hairline: white at 8 %.
const Color _hairline = Color(0x14FFFFFF);

const String _title = 'Trending on Nimbus';
const String _subtitle = 'Cinemeta';

/// The header at the top of the page, as wide as the page: titled [title],
/// with [subtitle], and with a Back that calls [onBack] where [back] says so,
/// named [backLabel] and registered as `page.back`.
Widget _header({
  String title = _title,
  String? subtitle = _subtitle,
  bool back = true,
  VoidCallback? onBack,
  String? backLabel = 'Back',
}) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    NfPageHeader(
      title: title,
      subtitle: subtitle,
      onBack: back ? onBack ?? () {} : null,
      backLabel: backLabel,
      backStopId: 'page.back',
    ),
  ],
);

/// The disc of the header's Back.
final Finder _disc = find.descendant(
  of: find.byType(NfIconButton),
  matching: find.byKey(const ValueKey('nf.surface')),
);

/// The glyph of the header's Back.
final Finder _glyph = find.descendant(
  of: find.byType(NfIconButton),
  matching: find.byType(Icon),
);

/// How far the Back's focus ring has grown in: 0 hidden, 1 all there.
double _ringProgress(WidgetTester tester) =>
    (tester
                .widget<CustomPaint>(
                  find
                      .descendant(
                        of: find.descendant(
                          of: find.byType(NfIconButton),
                          matching: find.byType(NfFocusRing),
                        ),
                        matching: find.byType(CustomPaint),
                      )
                      .first,
                )
                .foregroundPainter!
            as NfRingPainter)
        .progress;

/// Which way the Back's glyph is drawn: the sign of its horizontal scale on
/// the screen, 1 as the glyph is and -1 mirrored.
double _way(WidgetTester tester) => tester
    .renderObject<RenderBox>(
      find.descendant(of: _glyph, matching: find.byType(RichText)),
    )
    .getTransformTo(null)
    .entry(0, 0)
    .sign;

/// An icon button of size m at the header's end, named and registered as [id].
/// A widget of its own builds it, as a page's does that follows a title's
/// bookmark.
NfPageHeaderPart _button(String id, {VoidCallback? onPressed}) =>
    NfPageHeaderPart.iconButton(
      Builder(
        builder: (context) => NfIconButton(
          key: ValueKey(id),
          icon: NfIcons.bookmark,
          tooltip: id,
          onPressed: onPressed ?? _none,
          style: NfIconButtonStyle.tonal,
          stopId: id,
        ),
      ),
    );

/// A labelled button at the header's end, named and registered as [id].
NfPageHeaderPart _pill(String id) => NfPageHeaderPart(
  NfButton(
    key: ValueKey(id),
    label: id,
    onPressed: _none,
    style: NfButtonStyle.tonal,
    size: NfButtonSize.m,
    stopId: id,
  ),
);

/// What is drawn of the button [id]: its disc or its pill, without the room
/// round it that takes a tap.
Rect _drawn(WidgetTester tester, String id) => tester.getRect(
  find.descendant(
    of: find.byKey(ValueKey(id)),
    matching: find.byKey(const ValueKey('nf.surface')),
  ),
);

/// Pumps a header [width] wide, or as wide as the page, at the top of the page,
/// with [end] at its end and a Back that registers `page.back`.
Future<void> _pumpEnd(
  WidgetTester tester,
  List<NfPageHeaderPart> end, {
  String title = _title,
  String? subtitle,
  bool back = true,
  double? width,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection direction = TextDirection.ltr,
  double textScale = 1,
}) => pumpKit(
  tester,
  Align(
    alignment: Alignment.topLeft,
    child: SizedBox(
      width: width ?? preset.logicalSize.width,
      child: NfPageHeader(
        title: title,
        subtitle: subtitle,
        onBack: back ? _none : null,
        backLabel: 'Back',
        backStopId: 'page.back',
        end: end,
      ),
    ),
  ),
  preset: preset,
  direction: direction,
  textScale: textScale,
  // The app's Localizations tells a screen reader which way people read, above
  // every page. The harness gives the direction alone, below them.
  around: (navigator) =>
      Semantics(container: true, textDirection: direction, child: navigator),
);

/// How far [a] ends before [b] begins, as people read in [direction].
double _between(TextDirection direction, Rect a, Rect b) => switch (direction) {
  TextDirection.ltr => b.left - a.right,
  TextDirection.rtl => a.left - b.right,
};

/// How far [a] ends before the end of the header.
double _toTheEnd(WidgetTester tester, TextDirection direction, Rect a) {
  final header = tester.getRect(find.byType(NfPageHeader));
  return switch (direction) {
    TextDirection.ltr => header.right - a.right,
    TextDirection.rtl => a.left - header.left,
  };
}

/// An assertion whose message names [right], what to give instead.
Matcher _says(String right) => isA<AssertionError>().having(
  (error) => error.message,
  'message',
  contains(right),
);

const String _long = 'A title that goes on for longer than any header has room';

void main() {
  testWidgets(
    'off a TV: a floating Back of 40 dp, 12 dp, then the title in titleL, with the subtitle under it in body text-2',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tabletLandscape,
        FormFactorPreset.desktop,
      ]) {
        final why = preset.name;
        await pumpKit(tester, _header(), preset: preset);
        final type = NfType.forDevice(preset.device);
        final gutter = NfSpacing.forDevice(preset.device).gutter;
        final disc = tester.getRect(_disc);
        final title = tester.getRect(find.text(_title));
        final subtitle = tester.getRect(find.text(_subtitle));
        // The disc on the gutter, the title 12 dp from it, and the subtitle
        // under the title at its start.
        expect(
          [
            disc.size,
            disc.left,
            title.left - disc.right,
            subtitle.left,
            subtitle.top,
          ],
          [const Size(40, 40), gutter, 12, title.left, title.bottom],
          reason: why,
        );
        // Floating: #141414 with a hairline, and the M glyph, Back.
        final border = surfaceBorder(tester, _disc)! as Border;
        final glyph = tester.widget<Icon>(_glyph);
        expect(
          [
            surfaceColor(tester, _disc),
            border.top.color,
            border.top.width,
            glyph.icon,
            glyph.size,
          ],
          [_surface2, _hairline, 1, NfIcons.back, 20],
          reason: why,
        );
        // The title in titleL on one line, a heading; the subtitle in body.
        final heading = tester.widget<Text>(find.text(_title));
        expect(
          [
            heading.style,
            heading.maxLines,
            heading.overflow,
            tester.widget<Text>(find.text(_subtitle)).style,
          ],
          [
            type.titleL.copyWith(color: _text1),
            1,
            TextOverflow.ellipsis,
            type.body.copyWith(color: _text2),
          ],
          reason: why,
        );
        final node = tester.getSemantics(find.text(_title));
        expect(node, isSemantics(isHeader: true, label: _title), reason: why);
        // Android and iOS know a heading by its level alone.
        expect(node.getSemanticsData().headingLevel, 1, reason: why);
      }
      // The heading is the title alone, also where it shares its item of a list
      // with a row and has no Back beside it, as in Settings.
      await pumpKit(
        tester,
        Semantics(
          container: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const NfPageHeader(title: _title),
              NfRow(title: 'General', onTap: () {}),
            ],
          ),
        ),
      );
      expect(
        tester.getSemantics(find.text(_title)).rect.size,
        tester.getSize(find.text(_title)),
      );
      // A title too long for the row keeps its one line and ends in an
      // ellipsis; the subtitle wraps.
      final long = List.filled(12, 'Trending on Nimbus').join(' ');
      await pumpKit(tester, _header(title: long, subtitle: long));
      final paragraph = tester.renderObject<RenderParagraph>(
        find.text(long).first,
      );
      expect(
        [
          paragraph.didExceedMaxLines,
          tester.getSize(find.text(long).first).height,
          tester.getSize(find.text(long).last).height > 22,
        ],
        [true, 30, true],
      );
      handle.dispose();
    },
  );

  testWidgets(
    'a title may take more lines: as many as it needs, up to titleLines or to no end, with the Back centred on them',
    (tester) async {
      for (final (preset, line) in const [
        (FormFactorPreset.phonePortrait, 30.0),
        (FormFactorPreset.tv, 24.0),
      ]) {
        for (final (words, most, lines, cut) in [
          (1, 3, 1, false),
          (60, 3, 3, true),
          (60, null, greaterThan(3), false),
        ]) {
          final title = List.filled(words, _title).join(' ');
          final why = '${preset.name}, $words, $most';
          await pumpKit(
            tester,
            NfPageHeader(
              title: title,
              titleLines: most,
              onBack: _none,
              backLabel: 'Back',
            ),
            preset: preset,
          );
          final paragraph = tester.renderObject<RenderParagraph>(
            find.text(title),
          );
          expect(paragraph.size.height / line, lines, reason: why);
          expect(paragraph.didExceedMaxLines, cut, reason: why);
          if (preset == FormFactorPreset.tv) continue;
          expect(
            tester.getCenter(_disc).dy,
            tester.getCenter(find.text(title)).dy,
            reason: why,
          );
        }
      }
      // Two lines when it needs two: "Integrations & Metadata" on a phone in a
      // long language.
      const long = '$_title $_title';
      await pumpKit(
        tester,
        const NfPageHeader(
          title: long,
          titleLines: 3,
          onBack: _none,
          backLabel: 'Back',
        ),
      );
      expect(tester.getSize(find.text(long)).height, 60);
    },
  );

  // Plan 6A, Task 6A-7: a page that stands beside the list it belongs to.
  testWidgets(
    'a page inside another shows the way to it: as many of its parents as fit '
    'on the line, the nearest first, and its own name whole',
    (tester) async {
      final handle = tester.ensureSemantics();
      const parents = ['App Data & Developer', 'Developer options'];
      for (final (width, title, drawn, lines) in const [
        (900.0, 'Logs', 'App Data & Developer › Developer options › Logs', 1),
        (600.0, 'Logs', '… › Developer options › Logs', 1),
        (320.0, 'Logs', '… › Logs', 1),
        (230.0, 'Logs', 'Logs', 1),
        (320.0, 'Clear everything', 'Clear everything', 2),
      ]) {
        await pumpKit(
          tester,
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: NfPageHeader(
                title: title,
                parents: parents,
                titleLines: 3,
                onBack: _none,
                backLabel: 'Back',
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        final why = '$width $title';
        final text = find.textContaining(title);
        final paragraph = tester.renderObject<RenderParagraph>(text);
        expect(paragraph.text.toPlainText(), drawn, reason: why);
        expect(paragraph.size.height, 34 * lines, reason: why);
        expect(paragraph.didExceedMaxLines, isFalse, reason: why);
        // A screen reader hears every name, drawn or not.
        final data = tester.getSemantics(text).getSemanticsData();
        expect(
          (data.label, data.headingLevel, data.flagsCollection.isHeader),
          ('App Data & Developer, Developer options, $title', 1, true),
          reason: why,
        );
      }
      handle.dispose();
    },
  );

  testWidgets(
    'Back calls onBack, is named by backLabel, and registers backStopId',
    (tester) async {
      final handle = tester.ensureSemantics();
      var backs = 0;
      await pumpKit(
        tester,
        _header(onBack: () => backs++, backLabel: 'Go back'),
        preset: FormFactorPreset.desktop,
      );
      expect(
        tester.getSemantics(find.byType(NfIconButton)),
        isSemantics(isButton: true, label: 'Go back', hasTapAction: true),
      );
      await tester.tap(find.byType(NfIconButton));
      expect(backs, 1);
      // An arrow that finds nothing focused lands on the page's one stop, and
      // OK on it goes back.
      await press(tester, 'D');
      expectFocus('page.back');
      await press(tester, 'O');
      expect(backs, 2);
      handle.dispose();
    },
  );

  // Found on a phone in Kannada, whose "Extensions" is wider than the line: its
  // last vowel sign stood on a line by itself (plan 7C, R5).
  testWidgets(
    'in large text a title that may wrap is set smaller where a word of it is wider than the line, and none is broken',
    (tester) async {
      for (final parents in [
        const <String>[],
        const ['App Data & Developer'],
      ]) {
        for (final (scale, title, lines, set) in [
          (2.0, 'CloudStreamplugins', null, null),
          (2.0, 'All CloudStreamplugins', 3, null),
          (1.5, 'CloudStreamplugins', null, null),
          // Its words have room, or it has one line and may be cut.
          (2.0, 'All plugins', null, 2.0),
          (2.0, 'CloudStreamplugins', 1, 2.0),
          (1.0, 'CloudStreamplugins', null, 1.0),
          // Not even at 100 %: it is better read large.
          (2.0, 'CloudStreamextensionsandscrapers', null, 2.0),
        ]) {
          await pumpKit(
            tester,
            Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 360,
                child: NfPageHeader(
                  title: title,
                  parents: parents,
                  titleLines: lines,
                  onBack: _none,
                  backLabel: 'Back',
                ),
              ),
            ),
            textScale: scale,
          );
          final why = '"$title" x$scale on $lines lines, in $parents';
          expect(tester.takeException(), isNull, reason: why);
          // At 100 % the way to the page stands before its title.
          final text = tester.renderObject<RenderParagraph>(
            find.textContaining(title),
          );
          final size = text.textScaler.scale(24) / 24;
          expect(
            size,
            set == null ? inExclusiveRange(1, scale) : closeTo(set, .001),
            reason: why,
          );
          if (set == null) {
            expect(
              text.getMinIntrinsicWidth(double.infinity),
              inInclusiveRange(
                text.constraints.maxWidth - 3,
                text.constraints.maxWidth,
              ),
              reason: why,
            );
            expect(text.didExceedMaxLines, isFalse, reason: why);
          }
        }
      }
    },
  );

  testWidgets('on a TV: no Back, and the title 28 dp from the top', (
    tester,
  ) async {
    // Given onBack, and with no backLabel, which a TV does not need.
    await pumpKit(
      tester,
      _header(backLabel: null),
      preset: FormFactorPreset.tv,
    );
    expect(tester.takeException(), isNull);
    final type = NfType.forDevice(DeviceClass.tv);
    final title = tester.getRect(find.text(_title));
    final subtitle = tester.getRect(find.text(_subtitle));
    expect(
      [
        find.byType(NfIconButton).evaluate().length,
        title.top,
        title.left,
        subtitle.top,
        subtitle.left,
      ],
      [0, 28, 48, title.bottom, 48],
    );
    expect(
      [
        tester.widget<Text>(find.text(_title)).style,
        tester.widget<Text>(find.text(_subtitle)).style,
      ],
      [type.titleL.copyWith(color: _text1), type.body.copyWith(color: _text2)],
    );
    // No stop: an arrow finds none to land on.
    await press(tester, 'D');
    expect(focusedStopId(), isNull);
  });

  testWidgets('Back sits at the right in RTL, its arrow mirrored', (
    tester,
  ) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
    ]) {
      for (final direction in TextDirection.values) {
        final why = '${preset.name} ${direction.name}';
        final rtl = direction == TextDirection.rtl;
        await pumpKit(tester, _header(), preset: preset, direction: direction);
        final width = preset.logicalSize.width;
        final gutter = NfSpacing.forDevice(preset.device).gutter;
        final disc = tester.getRect(_disc);
        final title = tester.getRect(find.text(_title));
        final subtitle = tester.getRect(find.text(_subtitle));
        expect(
          rtl
              ? [width - disc.right, disc.left - title.right, subtitle.right]
              : [disc.left, title.left - disc.right, subtitle.left],
          rtl ? [gutter, 12, title.right] : [gutter, 12, title.left],
          reason: why,
        );
        // NfIcons.back points to the start: drawn as it is in LTR, mirrored
        // in RTL.
        expect(_way(tester), rtl ? -1 : 1, reason: why);
      }
    }
  });

  testWidgets(
    "under Reduce Motion the header's Back shows its focus ring at once",
    (tester) async {
      controllersAtFullLength();
      for (final reduceMotion in [true, false]) {
        await pumpKit(
          tester,
          _header(),
          preset: FormFactorPreset.desktop,
          reduceMotion: reduceMotion,
        );
        await tester.sendKeyEvent(
          LogicalKeyboardKey.arrowDown,
          platform: 'android',
        );
        await tester.pump();
        expectFocus('page.back');
        expect(ringVisible(tester, find.byType(NfIconButton)), isTrue);
        // Under Reduce Motion it is all there in the frame of the key;
        // without, it grows in over 150 ms.
        expect(
          _ringProgress(tester),
          reduceMotion ? 1 : lessThan(1),
          reason: 'Reduce Motion $reduceMotion',
        );
      }
    },
  );

  kitGolden(
    'nf_page_header',
    () => const _HeaderSpecimen(),
  ); // with a subtitle, then without; the Back off a TV

  kitGolden(
    'nf_page_header_way',
    () => const NfPageHeader(
      title: 'Developer options',
      parents: ['App Data & Developer'],
      titleLines: 3,
      onBack: _none,
      backLabel: 'Back',
    ),
  ); // a page inside another: too long for a phone, on one line on the others

  // Plan 4B, Task 4B-3: what stands at the header's end.

  testWidgets(
    'off a TV the last icon button at the end has its disc on the gutter, '
    'under a finger and under a pointer: 12 from the title to the first disc, '
    '8 from disc to disc, all on the middle line of the title and the Back',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.phoneLandscape,
        FormFactorPreset.tabletLandscape,
        FormFactorPreset.desktop,
      ]) {
        for (final direction in TextDirection.values) {
          for (final ids in [
            ['end.a'],
            ['end.a', 'end.b', 'end.c'],
          ]) {
            final why = '${preset.name}, ${direction.name}, ${ids.length}';
            await _pumpEnd(
              tester,
              [for (final id in ids) _button(id)],
              preset: preset,
              direction: direction,
            );
            final gutter = NfSpacing.forDevice(preset.device).gutter;
            final title = tester.getRect(find.text(_title));
            final discs = [for (final id in ids) _drawn(tester, id)];
            expect(
              _toTheEnd(tester, direction, discs.last),
              gutter,
              reason: why,
            );
            expect(_between(direction, title, discs.first), 12, reason: why);
            for (var i = 1; i < discs.length; i++) {
              expect(
                _between(direction, discs[i - 1], discs[i]),
                8,
                reason: why,
              );
            }
            expect(find.byMaterialTooltip('Back'), findsOneWidget, reason: why);
            final middle = tester.getRect(_disc.first).center.dy;
            expect(title.center.dy, middle, reason: why);
            for (final (i, disc) in discs.indexed) {
              expect(disc.size, const Size(40, 40), reason: why);
              expect(disc.center.dy, middle, reason: why);
              // Its room for a finger is all there, past the gutter too.
              expect(
                tester.getSize(find.byKey(ValueKey(ids[i]))),
                const Size(48, 48),
                reason: why,
              );
            }
          }
        }
      }
    },
  );

  testWidgets(
    'a tap beside the last disc, on the room that lies in the gutter, presses '
    'it',
    (tester) async {
      for (final direction in TextDirection.values) {
        var presses = 0;
        await _pumpEnd(tester, [
          _button('end.a', onPressed: () => presses++),
        ], direction: direction);
        final disc = _drawn(tester, 'end.a');
        await tester.tapAt(switch (direction) {
          TextDirection.ltr => disc.centerRight + const Offset(3, 0),
          TextDirection.rtl => disc.centerLeft - const Offset(3, 0),
        });
        await tester.pump();
        expect(presses, 1, reason: direction.name);
      }
    },
  );

  testWidgets(
    'a title too long beside one and three buttons gives way to them, on a 320 '
    'wide phone at 200 % text too: it ends in an ellipsis 12 before them, and '
    'they stay whole, with the Back on the middle of title and subtitle',
    (tester) async {
      for (final direction in TextDirection.values) {
        for (final textScale in [1.0, 2.0]) {
          for (final ids in [
            ['end.a'],
            ['end.a', 'end.b', 'end.c'],
          ]) {
            final why = '${direction.name}, $textScale, ${ids.length}';
            await _pumpEnd(
              tester,
              [for (final id in ids) _button(id)],
              title: _long,
              subtitle: _subtitle,
              width: 320,
              direction: direction,
              textScale: textScale,
            );
            expect(tester.takeException(), isNull, reason: why);
            final title = tester.renderObject<RenderParagraph>(
              find.descendant(
                of: find.text(_long),
                matching: find.byType(RichText),
              ),
            );
            expect(title.didExceedMaxLines, isTrue, reason: why);
            expect(title.size.width, greaterThan(0), reason: why);
            final discs = [for (final id in ids) _drawn(tester, id)];
            expect(
              discs.map((disc) => disc.size),
              everyElement(const Size(40, 40)),
              reason: why,
            );
            expect(
              _between(
                direction,
                tester.getRect(find.text(_long)),
                discs.first,
              ),
              12,
              reason: why,
            );
            expect(_toTheEnd(tester, direction, discs.last), 20, reason: why);
            // In large text the title is drawn smaller, in the middle of a line
            // that is as high as before.
            final line = find.ancestor(
              of: find.text(_long),
              matching: find.byType(NfFitLine),
            );
            expect(line, textScale == 1 ? findsNothing : findsOneWidget);
            final text = tester
                .getRect(textScale == 1 ? find.text(_long) : line)
                .expandToInclude(tester.getRect(find.text(_subtitle)));
            expect(
              [
                for (final disc in [tester.getRect(_disc.first), ...discs])
                  disc.center.dy,
              ],
              everyElement(moreOrLessEquals(text.center.dy)),
              reason: why,
            );
          }
        }
      }
    },
  );

  testWidgets(
    'what is no icon button has no such room, so its own edges count: a pill '
    'alone ends on the gutter 12 from the title, and before an icon button it '
    'is 12 from the title and 8 from the disc',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phoneLandscape,
        FormFactorPreset.desktop,
      ]) {
        for (final direction in TextDirection.values) {
          final why = '${preset.name}, ${direction.name}';
          final gutter = NfSpacing.forDevice(preset.device).gutter;
          await _pumpEnd(
            tester,
            [_pill('end.a')],
            preset: preset,
            direction: direction,
          );
          var title = tester.getRect(find.text(_title));
          var pill = _drawn(tester, 'end.a');
          expect(
            [
              _between(direction, title, pill),
              _toTheEnd(tester, direction, pill),
            ],
            [12, gutter],
            reason: why,
          );
          await _pumpEnd(
            tester,
            [_pill('end.a'), _button('end.b')],
            preset: preset,
            direction: direction,
          );
          title = tester.getRect(find.text(_title));
          pill = _drawn(tester, 'end.a');
          final disc = _drawn(tester, 'end.b');
          expect(
            [
              _between(direction, title, pill),
              _between(direction, pill, disc),
              _toTheEnd(tester, direction, disc),
            ],
            [12, 8, gutter],
            reason: why,
          );
        }
      }
    },
  );

  testWidgets(
    'on a TV the buttons at the end stand on the line of the title, which '
    'keeps its place: the last on the gutter, 12 between them and to the title',
    (tester) async {
      for (final direction in TextDirection.values) {
        for (final subtitle in [null, _subtitle]) {
          final why = '${direction.name}, subtitle: $subtitle';
          Future<void> pump(List<NfPageHeaderPart> end, String title) =>
              _pumpEnd(
                tester,
                end,
                title: title,
                subtitle: subtitle,
                preset: FormFactorPreset.tv,
                direction: direction,
              );
          Rect? under() =>
              subtitle == null ? null : tester.getRect(find.text(subtitle));
          await pump(const [], _title);
          final alone = (tester.getRect(find.text(_title)), under());
          await pump([_button('end.a'), _button('end.b')], _title);
          final title = tester.getRect(find.text(_title));
          expect(find.byKey(const ValueKey('end.a')), findsOneWidget);
          expect(find.byMaterialTooltip('Back'), findsNothing, reason: why);
          expect(
            [
              title.top,
              title.height,
              direction == TextDirection.ltr ? title.left : 960 - title.right,
              under(),
            ],
            [28, 24, 48, alone.$2],
            reason: why,
          );
          final (a, b) = (_drawn(tester, 'end.a'), _drawn(tester, 'end.b'));
          expect([a.size, b.size], everyElement(const Size(30, 30)));
          expect(
            [
              _toTheEnd(tester, direction, b),
              _between(direction, a, b),
              a.center.dy,
              b.center.dy,
            ],
            [48, 12, title.center.dy, title.center.dy],
            reason: why,
          );
          final header = tester.getRect(find.byType(NfPageHeader));
          expect(header.expandToInclude(a), header, reason: why);
          // A title too long gives way.
          await pump([_button('end.a'), _button('end.b')], _long * 3);
          expect(
            _between(
              direction,
              tester.getRect(find.text(_long * 3)),
              _drawn(tester, 'end.a'),
            ),
            12,
            reason: why,
          );
          expect(tester.takeException(), isNull, reason: why);
        }
      }
    },
  );

  testWidgets('a TV header has no stop of its own beside those at its end', (
    tester,
  ) async {
    await _pumpEnd(tester, [
      _button('end.a'),
      _button('end.b'),
    ], preset: FormFactorPreset.tv);
    await press(tester, 'D');
    expectFocus('end.a');
    await press(tester, 'L');
    expectFocus('end.a');
    await press(tester, 'R');
    expectFocus('end.b');
    await press(tester, 'R');
    expectFocus('end.b');
  });

  testWidgets(
    'with a key a part comes and goes in front of the one that has the focus, '
    'which keeps it',
    (tester) async {
      for (final (preset, key) in [
        (FormFactorPreset.desktop, LogicalKeyboardKey.tab),
        (FormFactorPreset.tv, LogicalKeyboardKey.arrowDown),
      ]) {
        final installs = ValueNotifier(false);
        addTearDown(installs.dispose);
        await pumpKit(
          tester,
          Align(
            alignment: Alignment.topLeft,
            child: ValueListenableBuilder(
              valueListenable: installs,
              builder: (context, installs, _) => NfPageHeader(
                title: _title,
                end: [if (installs) _pill('end.install'), _pill('end.refresh')],
              ),
            ),
          ),
          preset: preset,
        );
        await tester.sendKeyEvent(key);
        await tester.pump();
        expectFocus('end.refresh');
        installs.value = true;
        await tester.pumpAndSettle();
        expect(find.text('end.install'), findsOneWidget, reason: preset.name);
        expectFocus('end.refresh');
        installs.value = false;
        await tester.pumpAndSettle();
        expect(find.text('end.install'), findsNothing, reason: preset.name);
        expectFocus('end.refresh');
      }
    },
  );

  testWidgets(
    'Back, title, end: that is the order a screen reader, Tab and the arrows '
    'of a remote go in, either way people read',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
      ]) {
        for (final direction in TextDirection.values) {
          for (final subtitle in [null, _subtitle]) {
            final why = '${preset.name}, ${direction.name}, $subtitle';
            await _pumpEnd(
              tester,
              [_button('end.a'), _button('end.b')],
              subtitle: subtitle,
              preset: preset,
              direction: direction,
            );
            expect(
              [
                for (final node
                    in tester.semantics.simulatedAccessibilityTraversal())
                  node.label,
              ],
              ['Back', _title, ?subtitle, 'end.a', 'end.b'],
              reason: why,
            );
            final walk = <String?>[];
            for (var i = 0; i < 3; i++) {
              await tester.sendKeyEvent(LogicalKeyboardKey.tab);
              await tester.pump();
              walk.add(focusedStopId());
            }
            expect(walk, ['page.back', 'end.a', 'end.b'], reason: why);
            final (on, back) = switch (direction) {
              TextDirection.ltr => ('R', 'L'),
              TextDirection.rtl => ('L', 'R'),
            };
            await press(tester, back);
            expectFocus('end.a');
            await press(tester, back);
            expectFocus('page.back');
            await press(tester, on);
            expectFocus('end.a');
            await press(tester, on);
            expectFocus('end.b');
          }
        }
      }
      handle.dispose();
    },
  );

  testWidgets(
    'a screen reader hears Back, title, subtitle, either way people read, with '
    'nothing at the end: under a longer title, and where the subtitle has four '
    'lines',
    (tester) async {
      final handle = tester.ensureSemantics();
      // As many as put the title above the whole of the Back.
      final fourLines = List.filled(4, _subtitle).join('\n');
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final direction in TextDirection.values) {
          for (final subtitle in [_subtitle, fourLines]) {
            await _pumpEnd(
              tester,
              const [],
              subtitle: subtitle,
              preset: preset,
              direction: direction,
            );
            expect(
              [
                for (final node
                    in tester.semantics.simulatedAccessibilityTraversal())
                  node.label,
              ],
              [if (preset != FormFactorPreset.tv) 'Back', _title, subtitle],
              reason: '${preset.name}, ${direction.name}',
            );
          }
        }
      }
      handle.dispose();
    },
  );

  testWidgets(
    'off a TV without a Back the title begins on the gutter and the end is '
    'where it is with one',
    (tester) async {
      for (final direction in TextDirection.values) {
        await _pumpEnd(
          tester,
          [_button('end.a')],
          back: false,
          direction: direction,
        );
        final title = tester.getRect(find.text(_title));
        final disc = _drawn(tester, 'end.a');
        expect(find.byMaterialTooltip('Back'), findsNothing);
        expect(
          [
            direction == TextDirection.ltr ? title.left : 390 - title.right,
            _between(direction, title, disc),
            _toTheEnd(tester, direction, disc),
            title.center.dy,
          ],
          [20, 12, 20, disc.center.dy],
          reason: direction.name,
        );
      }
    },
  );

  kitGolden(
    'nf_page_header_end',
    () => const _EndSpecimen(),
  ); // one button, three beside a long title, and a pill before a button

  // Beyond the brief: the header without a Back, and what it asserts.

  testWidgets('off a TV a header given no onBack is the title on the gutter', (
    tester,
  ) async {
    await pumpKit(tester, _header(back: false, backLabel: null));
    expect(
      [
        find.byType(NfIconButton).evaluate().length,
        tester.getRect(find.text(_title)).left,
        tester.getRect(find.text(_title)).top,
      ],
      [0, 20, 0],
    );
  });

  // The extension pages of 26 December 2026: a system's switch after its name.
  testWidgets('what stands after the title is on its line, and is never pushed '
      'out, however long the title is', (tester) async {
    const after = ValueKey('after');
    for (final direction in TextDirection.values) {
      for (final (title, scale, width) in [
        ('Shelf', 1.0, 1000.0),
        ('Shelf', 2.0, 400.0),
        (_long, 1.0, 400.0),
        ('Erweiterungsverwaltungseinstellungen', 2.0, 400.0),
      ]) {
        await pumpKit(
          tester,
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: SizedBox(
                  width: width,
                  child: NfPageHeader(
                    title: title,
                    titleLines: null,
                    titleEnd: const SizedBox(key: after, width: 52, height: 32),
                    subtitle: _subtitle,
                    end: [_button('end.add')],
                  ),
                ),
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
          direction: direction,
        );
        final why = '"$title" at $scale, ${direction.name}';
        expect(tester.takeException(), isNull, reason: why);
        final name = tester.getRect(find.text(title));
        final at = tester.getRect(find.byKey(after));
        final line = tester.getRect(find.text(_subtitle));
        final header = tester.getRect(find.byType(NfPageHeader));
        expect(at.size, const Size(52, 32), reason: why);
        expect(header.expandToInclude(at), header, reason: why);
        expect(
          direction == TextDirection.ltr
              ? at.left - name.right
              : name.left - at.right,
          closeTo(12, 0.01),
          reason: why,
        );
        expect(at.center.dy, closeTo(name.center.dy, 0.51), reason: why);
        expect(line.top, greaterThanOrEqualTo(at.bottom), reason: why);
      }
    }
  });

  testWidgets('a title that is no heading looks the same, and a screen reader '
      'hears it as a text', (tester) async {
    final semantics = tester.ensureSemantics();
    final places = <Rect>{};
    for (final isHeading in [true, false]) {
      await pumpKit(
        tester,
        Column(
          children: [
            NfPageHeader(
              title: _title,
              titleIsHeading: isHeading,
              onBack: () {},
              backLabel: 'Back',
            ),
          ],
        ),
      );
      final node = tester.getSemantics(find.text(_title));
      expect(node.label, _title);
      expect(node.getSemanticsData().headingLevel, isHeading ? 1 : 0);
      expect(node.getSemanticsData().flagsCollection.isHeader, isHeading);
      places.add(tester.getRect(find.text(_title)));
    }
    expect(places, hasLength(1));
    semantics.dispose();
  });

  testWidgets('without a title it is Back alone, where it is with one', (
    tester,
  ) async {
    final places = <Rect>[];
    for (final title in ['Nimbus', null]) {
      await pumpKit(
        tester,
        Align(
          alignment: Alignment.topCenter,
          child: NfPageHeader(
            title: title,
            onBack: () {},
            backLabel: 'Back',
            backStopId: 'back',
          ),
        ),
      );
      places.add(tester.getRect(find.byType(NfIconButton)));
    }
    expect(places.last, places.first);
    expect(find.byType(Text), findsNothing);
  });

  // The owner, 27 December 2026: one bar for every page.
  group('as the bar at the window\'s top', () {
    Widget bar({
      String title = 'Nimbus',
      String? subtitle,
      List<NfPageHeaderPart> end = const [],
    }) => Align(
      alignment: Alignment.topCenter,
      child: NfPageHeader(
        isBar: true,
        title: title,
        titleLines: null,
        subtitle: subtitle,
        onBack: () {},
        backLabel: 'Back',
        backStopId: 'back',
        end: end,
      ),
    );

    testWidgets('it is 56 dp high with Back and the name in its middle: at the '
        'top over the bottom pill, on the top pill\'s line in other windows', (
      tester,
    ) async {
      for (final (preset, top, side) in [
        (FormFactorPreset.phonePortrait, 0.0, 20.0),
        (FormFactorPreset.phoneLandscape, 24.0, 32.0),
        (FormFactorPreset.tabletPortrait, 24.0, 32.0),
        (FormFactorPreset.desktop, 24.0, 32.0),
        (FormFactorPreset.desktopNarrow, 0.0, 48.0),
      ]) {
        for (final direction in TextDirection.values) {
          for (final subtitle in [null, 'Two lines']) {
            await pumpKit(
              tester,
              bar(subtitle: subtitle),
              preset: preset,
              direction: direction,
            );
            final disc = tester.getRect(_disc);
            final width = preset.logicalSize.width;
            expect(
              [
                tester.getSize(find.byType(NfPageHeader)).height,
                disc.center.dy,
                direction == TextDirection.ltr ? disc.left : width - disc.right,
              ],
              [top + 56, top + 28, side],
              reason: '${preset.name}, ${direction.name}, $subtitle',
            );
            if (subtitle != null) continue;
            expect(
              tester.getCenter(find.text('Nimbus')).dy,
              closeTo(top + 28, .6),
              reason: preset.name,
            );
          }
        }
      }
    });

    testWidgets('beside a notch Back\'s disc begins where the room does, and '
        'takes a tap', (tester) async {
      tester.view.viewPadding = const FakeViewPadding(left: 59 * 3);
      addTearDown(tester.view.resetViewPadding);
      var taps = 0;
      await pumpKit(
        tester,
        Align(
          alignment: Alignment.topCenter,
          child: Padding(
            // As the page keeps it clear.
            padding: const EdgeInsets.only(left: 59),
            child: NfPageHeader(
              isBar: true,
              title: 'Nimbus',
              onBack: () => taps++,
              backLabel: 'Back',
            ),
          ),
        ),
        preset: FormFactorPreset.phoneLandscape,
      );
      final disc = tester.getRect(_disc);
      expect([disc.left, disc.center.dy], [59, 52]);
      expect(tester.getRect(find.text('Nimbus')).left, 59 + 40 + 16);
      await tester.tapAt(disc.centerLeft + const Offset(1, 0));
      await tester.pump();
      expect(taps, 1);
    });

    testWidgets(
      'a long name is drawn smaller before it takes a second line, and '
      'the bar stays as high',
      (tester) async {
        const long = 'CloudStream Extensions';
        for (final (end, lines) in [
          (const <String>[], 1),
          (const ['one', 'two'], 1),
          (const ['one', 'two', 'three'], 2),
        ]) {
          await pumpKit(
            tester,
            bar(title: long, end: [for (final id in end) _button(id)]),
          );
          final reason = '${end.length} buttons';
          final text = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.text(long),
              matching: find.byType(RichText),
            ),
          );
          expect(
            text
                .getBoxesForSelection(
                  const TextSelection(baseOffset: 0, extentOffset: long.length),
                )
                .map((box) => box.top)
                .toSet(),
            hasLength(lines),
            reason: reason,
          );
          expect(text.didExceedMaxLines, isFalse, reason: reason);
          expect(
            tester.getSize(find.byType(NfPageHeader)).height,
            56,
            reason: reason,
          );
        }
      },
    );

    testWidgets('on a TV nothing changes', (tester) async {
      final places = <Rect>[];
      for (final isBar in [false, true]) {
        await pumpKit(
          tester,
          Align(
            alignment: Alignment.topCenter,
            child: NfPageHeader(isBar: isBar, title: 'Nimbus'),
          ),
          preset: FormFactorPreset.tv,
        );
        places.add(tester.getRect(find.text('Nimbus')));
      }
      expect(places.last, places.first);
    });
  });

  testWidgets('off a TV onBack needs backLabel', (tester) async {
    // On its own, so the error that stands in for it fills the page.
    await pumpKit(tester, const NfPageHeader(title: _title, onBack: _none));
    expect(tester.takeException(), isAssertionError);
  });

  test('an icon button at the end is a part of its own kind', () {
    const button = NfIconButton(
      icon: NfIcons.more,
      tooltip: 'More',
      onPressed: _none,
    );
    expect(
      () => NfPageHeaderPart(button),
      throwsA(_says('NfPageHeaderPart.iconButton')),
    );
  });

  test('a labelled button at the end is no icon button', () {
    const button = NfButton(label: 'Update', onPressed: _none);
    expect(
      () => NfPageHeaderPart.iconButton(button),
      throwsA(_says('NfPageHeaderPart(')),
    );
  });

  testWidgets('an icon button at the end is of size m', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      for (final size in NfButtonSize.values) {
        await _pumpEnd(tester, [
          NfPageHeaderPart.iconButton(
            NfIconButton(
              icon: NfIcons.more,
              tooltip: 'More',
              onPressed: _none,
              size: size,
            ),
          ),
        ], preset: preset);
        expect(
          tester.takeException(),
          size == NfButtonSize.m ? isNull : _says('NfButtonSize.m'),
          reason: '${preset.name}, $size',
        );
      }
    }
  });
}

/// The golden's specimen (Ruling 3C-22): a header with a subtitle over one
/// without, each with a Back off a TV, as a pushed page draws it.
class _HeaderSpecimen extends StatelessWidget {
  const _HeaderSpecimen();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const NfPageHeader(
          title: 'Popular movies',
          subtitle: 'Cinemeta',
          onBack: _none,
          backLabel: 'Back',
          backStopId: 'specimen.back',
        ),
        SizedBox(height: context.nf.spacing.s32),
        const NfPageHeader(
          title: 'Trending on Nimbus',
          onBack: _none,
          backLabel: 'Back',
          backStopId: 'specimen.back2',
        ),
      ],
    );
  }
}

/// The specimen of the header's end: one icon button, three beside a title that
/// gives way to them, and a labelled button before one.
class _EndSpecimen extends StatelessWidget {
  const _EndSpecimen();

  @override
  Widget build(BuildContext context) {
    NfPageHeaderPart button(IconData icon) => NfPageHeaderPart.iconButton(
      NfIconButton(
        icon: icon,
        tooltip: '',
        onPressed: _none,
        style: NfIconButtonStyle.tonal,
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.nf.spacing.s32,
      children: [
        for (final (title, subtitle, end) in [
          ('Neon Ronin', null, [button(NfIcons.bookmark)]),
          (
            _long,
            null,
            [
              button(NfIcons.search),
              button(NfIcons.refresh),
              button(NfIcons.more),
            ],
          ),
          (
            'Nimbus',
            'Cinemeta',
            [
              const NfPageHeaderPart(
                NfButton(
                  label: 'Install all',
                  onPressed: _none,
                  style: NfButtonStyle.tonal,
                  size: NfButtonSize.m,
                ),
              ),
              button(NfIcons.more),
            ],
          ),
        ])
          NfPageHeader(
            title: title,
            subtitle: subtitle,
            onBack: _none,
            backLabel: 'Back',
            end: end,
          ),
      ],
    );
  }
}

void _none() {}
