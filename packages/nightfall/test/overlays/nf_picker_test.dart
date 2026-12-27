import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart'
    show OffsetLayer, RenderParagraph, RenderRepaintBoundary;
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfContext, NfInfoNote, NfTokens, OverlayKind;
import 'package:nightfall/src/kit/icons/nf_icons.dart';
import 'package:nightfall/src/overlays/nf_menu.dart';
import 'package:nightfall/src/overlays/nf_picker.dart';
import 'package:nightfall/src/overlays/nf_surfaces.dart';
import 'package:sky_test/sky_test.dart';

import '../support/kit_harness.dart';
import '../support/overlay_support.dart';
import '../support/probes.dart';

/// As many languages as the app speaks, 43, in the order it lists them.
const List<String> languages = [
  'Arabic',
  'Arabic (Levantine)',
  'Assamese',
  'Azerbaijani',
  'Belarusian',
  'Bulgarian',
  'Bengali',
  'Czech',
  'German',
  'Greek',
  'English',
  'Spanish',
  'French',
  'Gujarati',
  'Hebrew',
  'Hindi',
  'Croatian',
  'Hungarian',
  'Indonesian',
  'Italian',
  'Japanese',
  'Kannada',
  'Korean',
  'Latvian',
  'Macedonian',
  'Malayalam',
  'Marathi',
  'Dutch',
  'Punjabi',
  'Polish',
  'Portuguese',
  'Portuguese (Brazil)',
  'Romanian',
  'Russian',
  'Swedish',
  'Tamil',
  'Telugu',
  'Turkish',
  'Ukrainian',
  'Urdu',
  'Vietnamese',
  'Chinese (Simplified)',
  'Chinese (Traditional)',
];

/// Where English is among [languages].
const int english = 10;

/// The place of the language [name] in [languages].
int placeOf(String name) => languages.indexOf(name);

/// A long picker: 43 options of one line each.
final List<NfPickerOption> many = [
  for (final name in languages) NfPickerOption(name),
];

/// 43 options whose rows differ in height: with no line, with a short one, and
/// with lines that wrap on to a second and a third.
final List<NfPickerOption> uneven = [
  for (final (index, name) in languages.indexed)
    NfPickerOption(
      name,
      line: switch (index % 4) {
        0 => null,
        1 => 'All of it.',
        2 =>
          'Menus, buttons and messages, and the titles of films where a source '
              'has them in this language.',
        _ =>
          'Menus and buttons. Messages, titles and descriptions stay in the '
              'language that a source gives them in, which is English for most, '
              'until it has them in this one.',
      },
    ),
];

/// A short picker: with a glyph and a line under each option, and one that
/// can't be picked.
const List<NfPickerOption> few = [
  NfPickerOption(
    'Below the poster',
    line: 'Every title is written under its poster.',
    icon: NfIcons.poster,
  ),
  NfPickerOption(
    'On the poster',
    line: 'Titles are written over the foot of the art, so more posters fit.',
    icon: NfIcons.film,
  ),
  NfPickerOption(
    'On a screen beside it',
    line: 'Needs a second screen.',
    icon: NfIcons.monitor,
    enabled: false,
  ),
];

/// What a picker says under its options: a sentence of a quality's note.
const String noteText =
    'Quality is not guaranteed. Sources are sorted by this preference, and '
    'playback depends on what the provider offers.';

/// A picker of colours, one of which can't be picked.
const List<NfPickerOption> colours = [
  NfPickerOption('White', swatch: Color(0xFFFFFFFF)),
  NfPickerOption('Black', swatch: Color(0xFF000000)),
  NfPickerOption('Yellow', swatch: Color(0xFFFFEB3B), enabled: false),
];

/// [many] with the options at [off] such that they can't be picked.
List<NfPickerOption> manyWithout(Set<int> off) => [
  for (final (index, name) in languages.indexed)
    NfPickerOption(name, enabled: !off.contains(index)),
];

/// Opens a picker of [options] from the one control of a page, by Enter on it,
/// or by a touch or a click when [by] names a pointer, and settles. It gives
/// what the picker answers, once it has: one entry for each answer.
Future<List<int?>> openPicker(
  WidgetTester tester,
  List<NfPickerOption> options, {
  int? current,
  Rect? anchor,
  PointerDeviceKind? by,
  bool waitUntilGone = false,
  String? note,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection direction = TextDirection.ltr,
  double textScale = 1.0,
}) async {
  final answers = <int?>[];
  void open(BuildContext context) => unawaited(
    showNfPicker(
      context,
      title: 'Language',
      options: options,
      current: current,
      anchor: anchor,
      waitUntilGone: waitUntilGone,
      note: note,
    ).then(answers.add),
  );
  if (by == null) {
    await openWith(
      tester,
      open,
      preset: preset,
      direction: direction,
      textScale: textScale,
    );
    return answers;
  }
  await pumpKit(
    tester,
    Builder(
      builder: (context) => Center(
        child: GestureDetector(
          onTap: () => open(context),
          child: const Text('Open'),
        ),
      ),
    ),
    preset: preset,
    direction: direction,
    textScale: textScale,
  );
  await tester.tap(find.text('Open'), kind: by);
  await tester.pumpAndSettle();
  return answers;
}

/// The row of the option at [index], one that shows.
Finder option(int index) => find.byWidgetPredicate(
  (widget) => widget is NfMenuRow && widget.stopId == 'picker.$index',
  description: 'the row of option $index',
);

/// How many rows are built, the ones past the list's edges included.
int built(WidgetTester tester) =>
    find.byType(NfMenuRow, skipOffstage: false).evaluate().length;

/// The surface a picker is in.
final Finder pickerSurface = find.byWidgetPredicate(
  (widget) =>
      widget is NfSheetSurface ||
      widget is NfPopoverSurface ||
      widget is NfDialogSurface ||
      widget is NfTvPanelSurface,
  description: 'the surface of the picker',
);

/// The box the list shows its rows in.
Rect listBox(WidgetTester tester) => tester.getRect(find.byType(ListView));

/// Where the list is scrolled to.
ScrollPosition positionOf(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

/// The index of the row that lies in the middle of the list.
int inMiddle(WidgetTester tester) {
  final middle = listBox(tester).center;
  return find
      .byType(NfMenuRow)
      .evaluate()
      .map((row) => (row.widget as NfMenuRow, row.renderObject! as RenderBox))
      .map(
        (row) => (
          int.parse(row.$1.stopId!.split('.').last),
          ((row.$2.localToGlobal(Offset.zero) & row.$2.size).center.dy -
                  middle.dy)
              .abs(),
        ),
      )
      .reduce((a, b) => a.$2 <= b.$2 ? a : b)
      .$1;
}

/// Checks that the row of the option at [index] shows from its top to its
/// bottom.
void expectWhole(WidgetTester tester, int index, {String? reason}) {
  final list = listBox(tester);
  final row = tester.getRect(option(index));
  expect(
    row.top >= list.top - .01 && row.bottom <= list.bottom + .01,
    isTrue,
    reason: '$reason: option $index at $row does not show whole in $list',
  );
}

/// Checks that the option at [index] shows whole, in the middle of the list, or
/// as near to it as the end of the list that is nearer lets it.
void expectInMiddle(WidgetTester tester, int index, {String? reason}) {
  expectWhole(tester, index, reason: reason);
  final off =
      tester.getRect(option(index)).center.dy - listBox(tester).center.dy;
  if (off.abs() <= .01) return;
  final at = positionOf(tester);
  expect(
    at.pixels,
    moreOrLessEquals(off < 0 ? at.minScrollExtent : at.maxScrollExtent),
    reason: '$reason: option $index is $off off the middle, away from the end',
  );
}

/// Checks that the list is seen to go on: its thumb is there, between the rows
/// and the edge of the surface with a dp free at each side of it, and the last
/// frame shows it on the surface's own colour. It gives where the thumb is.
Future<Rect> expectThumb(
  WidgetTester tester, {
  TextDirection direction = TextDirection.ltr,
  String? reason,
}) async {
  final thumb = scrollThumb(tester);
  expect(thumb, isNotNull, reason: '$reason: nothing shows that it goes on');
  final list = listBox(tester);
  final row = tester.getRect(find.byType(NfMenuRow).first);
  final edge = tester.getRect(pickerSurface).deflate(1);
  final room = Rect.fromLTRB(
    direction == TextDirection.ltr ? row.right : edge.left,
    list.top,
    direction == TextDirection.ltr ? edge.right : row.left,
    list.bottom,
  ).deflate(1);
  expect(
    room.expandToInclude(thumb!),
    rectMoreOrLessEquals(room, epsilon: .01),
    reason: '$reason: $thumb is not in the room beside the rows',
  );

  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find
        .ancestor(of: pickerSurface, matching: find.byType(RepaintBoundary))
        .first,
  );
  final (pixels, width) = (await tester.runAsync(() async {
    final image = await (boundary.debugLayer! as OffsetLayer).toImage(
      Offset.zero & boundary.size,
    );
    final pixels = (await image.toByteData())!;
    final width = image.width;
    image.dispose();
    return (pixels, width);
  }))!;
  for (final (name, x, color) in [
    // White at 34 % on #101010.
    ('the thumb', thumb.center.dx, 0xFF626262),
    ('left of it', thumb.left - 1, 0xFF101010),
    ('right of it', thumb.right + .9, 0xFF101010),
  ]) {
    final at = boundary.globalToLocal(Offset(x, thumb.center.dy));
    final pixel = (at.dy.floor() * width + at.dx.floor()) * 4;
    expectColor(
      Color.fromARGB(
        pixels.getUint8(pixel + 3),
        pixels.getUint8(pixel),
        pixels.getUint8(pixel + 1),
        pixels.getUint8(pixel + 2),
      ),
      color,
      reason: '$reason: $name',
    );
  }
  return thumb;
}

/// Checks that nothing a row that shows says is cut, and that no row is higher
/// than it needs to be: its text has all its lines, with 8 dp over and under
/// them, in a row of that height or of the least one.
void expectNothingCut(WidgetTester tester, {String? reason}) {
  expect(tester.takeException(), isNull, reason: reason);
  final sizes = tester.element(find.byType(NfMenuRow).first).nf.sizes;
  for (final element in find.byType(NfMenuRow).evaluate()) {
    final row = element.widget as NfMenuRow;
    final said = '$reason: ${row.label}';
    final boxes = <Rect>[];
    for (final text in [row.label, ?row.caption]) {
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byWidget(row),
          matching: find.descendant(
            of: find.text(text),
            matching: find.byType(RichText),
          ),
        ),
      );
      expect(paragraph.didExceedMaxLines, isFalse, reason: said);
      expect(
        paragraph.size.height,
        moreOrLessEquals(paragraph.getMaxIntrinsicHeight(paragraph.size.width)),
        reason: said,
      );
      boxes.add(paragraph.localToGlobal(Offset.zero) & paragraph.size);
    }
    final lines = boxes.reduce((a, b) => a.expandToInclude(b)).height;
    expect(
      (element.renderObject! as RenderBox).size.height,
      moreOrLessEquals(
        math.max(
          row.caption == null ? sizes.menuRow : sizes.listRow2,
          lines + 16,
        ),
      ),
      reason: said,
    );
  }
}

/// Types [key] and draws the frames that the move of focus takes.
Future<void> type(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pump();
  await tester.pump();
}

/// Gives the window the size [size], in dp, as a turn or a drag of its edge
/// does, and draws one frame.
Future<void> resize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size * tester.view.devicePixelRatio;
  await tester.pump();
}

/// Sets the text size of the system, and draws one frame.
Future<void> scaleText(WidgetTester tester, double scale) async {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  await tester.pump();
}

/// A text scale of 1 that keeps every size it is asked for: each text that is
/// measured or laid out asks, at the least once.
class _CountingScaler extends TextScaler {
  _CountingScaler();

  final List<double> asked = [];

  @override
  double scale(double fontSize) {
    asked.add(fontSize);
    return fontSize;
  }

  @override
  double get textScaleFactor => 1;
}

void main() {
  // A short picker and a long one, in the surfaces of each device.
  kitGolden('nf_picker', () => const _PickerSpecimen());
  kitGolden('nf_picker_note', () => const _PickerSpecimen(noted: true));

  group('picker: where it opens (plan 6A, Ruling 6A-R6)', () {
    testWidgets(
      'the current option has the focus and stands in the middle, on every device',
      (tester) async {
        for (final preset in FormFactorPreset.values) {
          await openPicker(tester, many, current: 20, preset: preset);
          expect(focusedStopId(), 'picker.20', reason: preset.name);
          expect(
            tester.getRect(option(20)).center.dy,
            moreOrLessEquals(listBox(tester).center.dy, epsilon: .01),
            reason: preset.name,
          );
        }
      },
    );

    testWidgets(
      'near an end the current option stands as near to the middle as the end lets it',
      (tester) async {
        for (final preset in FormFactorPreset.values) {
          for (final current in [0, 1, 41, 42]) {
            final reason = '${preset.name} $current';
            await openPicker(tester, many, current: current, preset: preset);
            expect(focusedStopId(), 'picker.$current', reason: reason);
            expectInMiddle(tester, current, reason: reason);
            final list = listBox(tester);
            // The list starts at its first row, or ends at its last: no room
            // is left past them.
            if (current < 2) {
              expect(tester.getRect(option(0)).top, list.top, reason: reason);
            } else {
              expect(
                tester.getRect(option(42)).bottom,
                moreOrLessEquals(list.bottom, epsilon: .01),
                reason: reason,
              );
            }
          }
        }
      },
    );

    testWidgets(
      'with no current option the first that can be picked has the focus, and none is ticked',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          await openPicker(tester, many, preset: preset);
          expect(focusedStopId(), 'picker.0', reason: preset.name);
          expect(find.byIcon(NfIcons.check), findsNothing);
          await openPicker(
            tester,
            manyWithout({for (var i = 0; i < 30; i++) i}),
            preset: preset,
          );
          expect(focusedStopId(), 'picker.30', reason: preset.name);
          expectInMiddle(tester, 30, reason: preset.name);
          // An index that no option has marks none, as what `indexOf` gives
          // for a stored value that is no longer offered.
          for (final gone in [-1, 43]) {
            await openPicker(tester, many, current: gone, preset: preset);
            expect(focusedStopId(), 'picker.0', reason: preset.name);
            expect(find.byIcon(NfIcons.check), findsNothing);
          }
        }
      },
    );

    testWidgets(
      'a current option that can\'t be picked stays marked and in the middle, and the nearest one that can has the focus',
      (tester) async {
        for (final (off, focused) in [
          // As near on both sides: the one after it.
          ({20}, 21),
          ({20, 21}, 19),
          ({18, 19, 20, 21}, 22),
          ({20, 21, 22, 19}, 18),
        ]) {
          await openPicker(
            tester,
            manyWithout(off),
            current: 20,
            preset: FormFactorPreset.tv,
          );
          expect(focusedStopId(), 'picker.$focused', reason: '$off');
          expectInMiddle(tester, 20, reason: '$off');
          expectWhole(tester, focused, reason: '$off');
          expect(
            find.descendant(
              of: option(20),
              matching: find.byIcon(NfIcons.check),
            ),
            findsOneWidget,
          );
        }
        // One that is too far off to show with it still shows whole: what has
        // the focus is never out of sight.
        for (final preset in FormFactorPreset.values) {
          await openPicker(
            tester,
            manyWithout({for (var i = 2; i < 39; i++) i}),
            current: 20,
            preset: preset,
          );
          expect(focusedStopId(), 'picker.39', reason: preset.name);
          expectWhole(tester, 39, reason: preset.name);
        }
      },
    );

    testWidgets(
      'options that differ in height open on the right one all the same, at any text size',
      (tester) async {
        for (final preset in FormFactorPreset.values) {
          for (final scale in [1.0, 2.0]) {
            for (final current in [0, 7, 20, 30, 42]) {
              final reason = '${preset.name} at $scale, on $current';
              await openPicker(
                tester,
                uneven,
                current: current,
                preset: preset,
                textScale: scale,
              );
              expect(focusedStopId(), 'picker.$current', reason: reason);
              expectInMiddle(tester, current, reason: reason);
              expect(tester.takeException(), isNull, reason: reason);
            }
          }
        }
        // In a popover too, of which the window shows a part alone.
        for (final current in [0, 5, 7]) {
          await openPicker(
            tester,
            uneven.sublist(0, 8),
            current: current,
            preset: FormFactorPreset.desktop,
            textScale: 2,
          );
          expect(find.byType(NfPopoverSurface), findsOneWidget);
          expect(positionOf(tester).maxScrollExtent, greaterThan(0));
          expect(focusedStopId(), 'picker.$current');
          expectInMiddle(tester, current, reason: 'a popover, on $current');
        }
      },
    );

    testWidgets(
      'the first frame has it right: the list does not move as the picker comes in',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          await pumpKit(
            tester,
            Builder(
              builder: (context) => GestureDetector(
                onTap: () => unawaited(
                  showNfPicker(
                    context,
                    title: 'Language',
                    options: uneven,
                    current: 20,
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
            preset: preset,
          );
          await tester.tap(find.text('Open'));
          await tester.pump();
          final first = positionOf(tester).pixels;
          for (var frame = 0; frame < 30; frame++) {
            await tester.pump(const Duration(milliseconds: 16));
            expect(positionOf(tester).pixels, first, reason: preset.name);
          }
          expectInMiddle(tester, 20, reason: preset.name);
        }
      },
    );

    testWidgets(
      'with no option that can be picked nothing has the focus, and Esc closes it',
      (tester) async {
        final answers = await openPicker(
          tester,
          const [
            NfPickerOption('Below the poster', enabled: false),
            NfPickerOption('On the poster', enabled: false),
          ],
          current: 1,
          preset: FormFactorPreset.desktop,
        );
        expect(focusedStopId(), isNot(startsWith('picker.')));
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(answers, [null]);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('picker: its surfaces (plan 6A, Ruling 6A-R6)', () {
    testWidgets(
      'up to eight options open in a menu\'s surface, more in a picker\'s',
      (tester) async {
        const surfaces = {
          FormFactorPreset.phonePortrait: (NfSheetSurface, NfSheetSurface),
          FormFactorPreset.phoneLandscape: (NfSheetSurface, NfSheetSurface),
          FormFactorPreset.tabletPortrait: (NfPopoverSurface, NfDialogSurface),
          FormFactorPreset.tabletLandscape: (NfPopoverSurface, NfDialogSurface),
          FormFactorPreset.desktop: (NfPopoverSurface, NfDialogSurface),
          FormFactorPreset.desktopNarrow: (NfSheetSurface, NfSheetSurface),
          FormFactorPreset.tv: (NfTvPanelSurface, NfTvPanelSurface),
        };
        for (final MapEntry(key: preset, value: (short, long))
            in surfaces.entries) {
          for (final count in [1, 8, 9, 43]) {
            await openPicker(
              tester,
              many.sublist(0, count),
              current: 0,
              preset: preset,
            );
            expect(
              find.byType(count <= 8 ? short : long),
              findsOneWidget,
              reason: '${preset.name}, $count options',
            );
          }
        }
      },
    );

    testWidgets(
      'the popover is 300 wide and opens under the box it is given; the dialog is 560, a TV\'s panel 360',
      (tester) async {
        const box = Rect.fromLTWH(400, 200, 500, 60);
        for (final preset in [
          FormFactorPreset.tabletLandscape,
          FormFactorPreset.desktop,
        ]) {
          await openPicker(tester, few, anchor: box, preset: preset);
          final popover = tester.getRect(find.byType(NfPopoverSurface));
          expect(
            [popover.topLeft, popover.width],
            [box.bottomLeft, 300],
            reason: preset.name,
          );
          await openPicker(tester, many, anchor: box, preset: preset);
          final dialog = tester.getRect(find.byType(NfDialogSurface));
          final window = Offset.zero & preset.logicalSize;
          expect(
            [dialog.center, dialog.width],
            [window.center, 560],
            reason: preset.name,
          );
        }
        // Right to left it starts at the box's right.
        await openPicker(
          tester,
          few,
          anchor: box,
          preset: FormFactorPreset.desktop,
          direction: TextDirection.rtl,
        );
        expect(
          tester.getRect(find.byType(NfPopoverSurface)).topRight,
          box.bottomRight,
        );
        await openPicker(tester, few, anchor: box, preset: FormFactorPreset.tv);
        expect(tester.getSize(find.byType(NfTvPanelSurface)).width, 360);
      },
    );

    testWidgets(
      'it opens over the whole window, also from a page of a navigator in a part of it',
      (tester) async {
        await pumpKit(
          tester,
          Align(
            alignment: AlignmentDirectional.bottomEnd,
            child: SizedBox(
              width: 700,
              height: 500,
              child: Navigator(
                onGenerateRoute: (_) => MaterialPageRoute<void>(
                  builder: (context) => GestureDetector(
                    onTap: () => unawaited(
                      showNfPicker(context, title: 'Language', options: many),
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(
          tester.getCenter(find.byType(NfDialogSurface)),
          FormFactorPreset.desktop.logicalSize.center(Offset.zero),
        );
      },
    );

    testWidgets(
      'the title heads a sheet, a dialog and a panel; a popover does not draw it, and is named by it',
      (tester) async {
        await withSemantics(tester, () async {
          for (final (preset, options, surface) in [
            (FormFactorPreset.phonePortrait, few, NfSheetSurface),
            (FormFactorPreset.desktop, many, NfDialogSurface),
            (FormFactorPreset.tv, few, NfTvPanelSurface),
          ]) {
            await openPicker(tester, options, current: 0, preset: preset);
            expect(
              find.descendant(
                of: find.byType(surface),
                matching: find.text('Language'),
              ),
              findsOneWidget,
            );
            expect(
              tester.getSemantics(find.text('Language')),
              isSemantics(isHeader: true, namesRoute: true, label: 'Language'),
              reason: preset.name,
            );
          }
          await openPicker(
            tester,
            few,
            current: 0,
            preset: FormFactorPreset.desktop,
          );
          expect(find.text('Language'), findsNothing);
          expect(
            tester.getSemantics(find.byType(NfPopoverSurface)),
            isSemantics(scopesRoute: true, namesRoute: true, label: 'Language'),
          );
        });
      },
    );

    testWidgets(
      'an option is a row of a menu: the current one is tinted and ticked, and each starts and ends where a menu\'s rows do',
      (tester) async {
        for (final (preset, surface, from, corner) in [
          // From the sheet's edge, the popover's and the panel's.
          (FormFactorPreset.phonePortrait, NfSheetSurface, 12.0, 12.0),
          (FormFactorPreset.desktop, NfPopoverSurface, 6.0, 10.0),
          (FormFactorPreset.tv, NfTvPanelSurface, 12.0, 9.0),
        ]) {
          await openPicker(tester, few, current: 1, preset: preset);
          final tokens = NfTokens.forDevice(preset.device);
          final reason = preset.name;
          final row = tester.getRect(option(0));
          final edge = tester.getRect(find.byType(surface));
          expect(
            [row.left - edge.left, edge.right - row.right],
            [from, from],
            reason: reason,
          );
          final paint = tester
              .widget<DecoratedBox>(
                find.descendant(
                  of: option(1),
                  matching: find.byKey(const ValueKey('nf.surface')),
                ),
              )
              .decoration;
          expect(
            (paint as BoxDecoration).borderRadius,
            BorderRadius.circular(corner),
            reason: reason,
          );
          for (final (index, current) in [(0, false), (1, true)]) {
            expect(
              find
                  .descendant(
                    of: option(index),
                    matching: find.byIcon(NfIcons.check),
                  )
                  .evaluate()
                  .length,
              current ? 1 : 0,
              reason: reason,
            );
          }
          for (final (index, choice) in few.indexed) {
            expect(
              find.descendant(
                of: option(index),
                matching: find.byIcon(choice.icon!),
              ),
              findsOneWidget,
              reason: reason,
            );
          }
          // Focus is on the current one, so it is the row under it that shows
          // how one at rest is painted: not at all.
          expect(surfaceColor(tester, option(0)), isNull, reason: reason);
          if (preset != FormFactorPreset.tv) {
            expect(
              surfaceColor(tester, option(1)),
              tokens.colors.accentTint,
              reason: reason,
            );
          }
        }
      },
    );

    testWidgets(
      'a surface is as high as a short picker\'s rows, and all of them show; a long one\'s dialog is ten rows and a half high, and is seen to go on',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
        ]) {
          // A phone with a notch and a home bar: their room is not the list's.
          tester.view.padding = const FakeViewPadding(top: 141, bottom: 102);
          addTearDown(tester.view.resetPadding);
          await openPicker(tester, few, current: 0, preset: preset);
          final list = listBox(tester);
          expect(
            [tester.getRect(option(0)).top, tester.getRect(option(2)).bottom],
            [list.top, moreOrLessEquals(list.bottom)],
            reason: preset.name,
          );
          expect(positionOf(tester).maxScrollExtent, 0, reason: preset.name);
          expect(scrollThumb(tester), isNull, reason: preset.name);
        }
        tester.view.resetPadding();
        for (final (preset, scale, row) in [
          (FormFactorPreset.desktop, 1.0, 40.0),
          (FormFactorPreset.tabletPortrait, 1.0, 48.0),
          // Rows of a larger text are higher, and so is the dialog.
          (FormFactorPreset.tabletPortrait, 2.0, 64.0),
        ]) {
          await openPicker(tester, many, preset: preset, textScale: scale);
          expect(tester.getSize(option(0)).height, row, reason: preset.name);
          expect(
            listBox(tester).height,
            10.5 * (row + 2),
            reason: '${preset.name} at $scale',
          );
          await expectThumb(tester, reason: '${preset.name} at $scale');
        }
      },
    );

    testWidgets(
      'an option says its line under its label, and nothing it says is cut, at any text size, on any device',
      (tester) async {
        const long = NfPickerOption(
          'Follow the device, by day and by night, wherever it is',
          line:
              'Incomprehensibilities, uncharacteristically, are written out in '
              'Donaudampfschifffahrtsgesellschaftskapitänskajütentürschlüssel.',
          icon: NfIcons.globe,
        );
        for (final preset in FormFactorPreset.values) {
          for (final scale in [1.0, 2.0]) {
            for (final options in [
              [...few, long],
              [...uneven.sublist(0, 9), long, ...uneven.sublist(9, 12)],
            ]) {
              final reason =
                  '${preset.name} at $scale, ${options.length} options';
              final current = options.indexOf(long);
              await openPicker(
                tester,
                options,
                current: current,
                preset: preset,
                textScale: scale,
              );
              expectNothingCut(tester, reason: reason);
              // The list ends with its last row: the heights add up, and the
              // list has known it from the first.
              final end = positionOf(tester).maxScrollExtent;
              if (end == 0) continue;
              positionOf(tester).jumpTo(end);
              await tester.pump();
              expectNothingCut(tester, reason: reason);
              expect(
                tester.getRect(option(options.length - 1)).bottom,
                moreOrLessEquals(listBox(tester).bottom, epsilon: .01),
                reason: reason,
              );
            }
          }
        }
      },
    );
  });

  group('picker: it is seen to go on (after the review of Task 6A-2)', () {
    testWidgets(
      'a list higher than its view has a thumb beside its rows, on every device and right to left too, from the top, in the middle and at the end',
      (tester) async {
        // As the languages start: the first option has a line.
        const system = NfPickerOption('Follow the system', line: 'English');
        for (final preset in FormFactorPreset.values) {
          for (final direction in TextDirection.values) {
            for (final current in [0, 22, languages.length]) {
              final reason = '${preset.name} ${direction.name}, on $current';
              await openPicker(
                tester,
                [system, ...many],
                current: current,
                preset: preset,
                direction: direction,
              );
              final thumb = await expectThumb(
                tester,
                direction: direction,
                reason: reason,
              );
              final list = listBox(tester);
              expect(
                [thumb.top - list.top, list.bottom - thumb.bottom],
                [
                  current == 0 ? moreOrLessEquals(2) : greaterThan(20),
                  current == languages.length
                      ? moreOrLessEquals(2)
                      : greaterThan(20),
                ],
                reason: reason,
              );
            }
          }
        }
      },
    );

    testWidgets(
      'a picker that shrinks until its rows no longer fit has the thumb from that frame on, and none once they fit again',
      (tester) async {
        for (final preset in FormFactorPreset.values) {
          await openPicker(tester, few, current: 0, preset: preset);
          expect(scrollThumb(tester), isNull, reason: preset.name);
          await resize(tester, Size(preset.logicalSize.width, 200));
          expect(tester.takeException(), isNull, reason: preset.name);
          expect(
            positionOf(tester).maxScrollExtent,
            greaterThan(0),
            reason: preset.name,
          );
          await expectThumb(tester, reason: preset.name);
          await resize(tester, preset.logicalSize);
          expect(positionOf(tester).maxScrollExtent, 0, reason: preset.name);
          expect(scrollThumb(tester), isNull, reason: preset.name);
        }
      },
    );

    testWidgets(
      'a mouse drags the list by it, in a dialog and in a popover, and the bar that a desktop puts on a list is not there',
      (tester) async {
        for (final options in [many, few]) {
          final answers = await openPicker(
            tester,
            options,
            current: 0,
            preset: FormFactorPreset.desktop,
          );
          if (options == few) {
            await resize(tester, const Size(1440, 200));
            await tester.pumpAndSettle();
          }
          expect(
            find.byWidgetPredicate(
              (widget) => widget is Scrollbar || widget is RawScrollbar,
            ),
            findsNothing,
          );
          await tester.dragFrom(
            scrollThumb(tester)!.center,
            const Offset(0, 600),
            kind: PointerDeviceKind.mouse,
          );
          await tester.pumpAndSettle();
          expect(
            [positionOf(tester).pixels, answers],
            [positionOf(tester).maxScrollExtent, isEmpty],
            reason: '${options.length} options',
          );
          expectWhole(tester, options.length - 1);
        }
      },
      variant: TargetPlatformVariant.desktop(),
    );
  });

  group('picker: picking (plan 6A, Ruling 6A-R6)', () {
    testWidgets(
      'a pick closes it and answers with the option\'s index, the current one\'s too, and the focus goes back',
      (tester) async {
        // A key on the current option, as it opens.
        var answers = await openPicker(
          tester,
          many,
          current: 20,
          preset: FormFactorPreset.desktop,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(answers, [20]);
        expect(find.byType(NfDialogSurface), findsNothing);
        expectFocus('opener');
        // OK on a TV, two rows on.
        answers = await openPicker(
          tester,
          many,
          current: 20,
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'D D O');
        await tester.pumpAndSettle();
        expect(answers, [22]);
        expectFocus('opener');
        // A tap.
        answers = await openPicker(tester, few, current: 0);
        await tester.tap(option(1));
        await tester.pumpAndSettle();
        expect(answers, [1]);
        expectFocus('opener');
      },
    );

    testWidgets(
      'two presses in one frame answer once, and close nothing under it',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          var answers = await openPicker(
            tester,
            many,
            current: 20,
            preset: preset,
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();
          expect(answers, [20], reason: preset.name);
          expect(find.text('Open'), findsOneWidget, reason: preset.name);

          answers = await openPicker(tester, many, current: 20, preset: preset);
          await tester.tap(option(21));
          await tester.tap(option(22), warnIfMissed: false);
          await tester.pumpAndSettle();
          expect(answers, [21], reason: preset.name);
          expect(find.text('Open'), findsOneWidget, reason: preset.name);

          // Flutter holds back the pointers that come in the frame of a pop, and
          // moves the focus at once. It holds back no tap of a screen reader's.
          await withSemantics(tester, () async {
            answers = await openPicker(
              tester,
              many,
              current: 20,
              preset: preset,
            );
            for (final index in [21, 22]) {
              tester.semantics.tap(find.semantics.byLabel(many[index].label));
            }
            await tester.pumpAndSettle();
            expect(answers, [21], reason: preset.name);
            expect(find.text('Open'), findsOneWidget, reason: preset.name);
          });

          // A press in the frame that Esc closes it in answers nothing more.
          answers = await openPicker(tester, many, current: 20, preset: preset);
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();
          expect(answers, [null], reason: preset.name);
          expect(find.text('Open'), findsOneWidget, reason: preset.name);
        }
      },
    );

    testWidgets(
      'Back, Esc and a press outside answer null, and the focus goes back',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tabletLandscape,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          for (final options in [few, many]) {
            for (final (name, leave) in <(String, Future<void> Function())>[
              ('Back', () => press(tester, 'B')),
              ('Esc', () => tester.sendKeyEvent(LogicalKeyboardKey.escape)),
              ('outside', () => tester.tapAt(const Offset(4, 4))),
            ]) {
              final reason = '${preset.name}, ${options.length}, $name';
              final answers = await openPicker(
                tester,
                options,
                current: 1,
                preset: preset,
              );
              await leave();
              await tester.pumpAndSettle();
              expect(answers, [null], reason: reason);
              expect(find.byType(NfMenuRow), findsNothing, reason: reason);
              expect(focusedStopId(), 'opener', reason: reason);
            }
          }
        }
      },
    );

    testWidgets(
      'it answers as it starts to close; one that is asked to wait answers once nothing of it is left on screen, with the pick or with null',
      (tester) async {
        for (final (preset, options) in [
          (FormFactorPreset.phonePortrait, many),
          (FormFactorPreset.desktop, few),
          (FormFactorPreset.desktop, many),
          (FormFactorPreset.tv, many),
        ]) {
          for (final (key, answer) in [
            (LogicalKeyboardKey.enter, 1),
            (LogicalKeyboardKey.escape, null),
          ]) {
            for (final wait in [false, true]) {
              final reason =
                  '${preset.name}, ${options.length} options, $answer, '
                  'waits: $wait';
              final answers = await openPicker(
                tester,
                options,
                current: 1,
                waitUntilGone: wait,
                preset: preset,
              );
              await tester.sendKeyEvent(key);
              var closing = 0;
              while (true) {
                await tester.pump(const Duration(milliseconds: 20));
                if (pickerSurface.evaluate().isEmpty) break;
                closing++;
                expect(answers, wait ? isEmpty : [answer], reason: reason);
              }
              expect(closing, greaterThan(2), reason: reason);
              await tester.pump();
              expect(answers, [answer], reason: reason);
              expect(focusedStopId(), 'opener', reason: reason);
            }
          }
        }
      },
    );

    testWidgets(
      'an option that can\'t be picked is passed over by the arrows, and a tap on it does nothing',
      (tester) async {
        final answers = await openPicker(
          tester,
          manyWithout({21, 22}),
          current: 20,
          preset: FormFactorPreset.desktop,
        );
        await tester.tap(option(21));
        await tester.pumpAndSettle();
        expect([answers, focusedStopId()], [isEmpty, 'picker.20']);
        await press(tester, 'D');
        expectFocus('picker.23');
        await press(tester, 'U');
        expectFocus('picker.20');
      },
    );
  });

  group('picker: letters (plan 6A, Ruling 6A-R6)', () {
    testWidgets(
      'a letter goes to the next option that starts with it, round the end, also to one that is not built yet',
      (tester) async {
        for (final preset in [
          FormFactorPreset.desktop,
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tv,
        ]) {
          await openPicker(tester, many, current: english, preset: preset);
          await type(tester, LogicalKeyboardKey.keyS);
          expect(focusedStopId(), 'picker.${placeOf('Spanish')}');
          final swedish = placeOf('Swedish');
          expect(
            find.text('Swedish', skipOffstage: false),
            findsNothing,
            reason: 'Swedish is built already, so this shows nothing',
          );
          await type(tester, LogicalKeyboardKey.keyS);
          expect(focusedStopId(), 'picker.$swedish', reason: preset.name);
          await tester.pumpAndSettle();
          expectInMiddle(tester, swedish, reason: preset.name);
          await type(tester, LogicalKeyboardKey.keyS);
          expect(focusedStopId(), 'picker.${placeOf('Spanish')}');
          await tester.pumpAndSettle();
          expectWhole(tester, placeOf('Spanish'), reason: preset.name);
          // None starts with it: nothing moves.
          await type(tester, LogicalKeyboardKey.keyX);
          expect(focusedStopId(), 'picker.${placeOf('Spanish')}');
        }
        // The arrows and Enter go on from the option a letter went to.
        final answers = await openPicker(
          tester,
          many,
          current: english,
          preset: FormFactorPreset.desktop,
        );
        await type(tester, LogicalKeyboardKey.keyU);
        await press(tester, 'D');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(answers, [placeOf('Ukrainian') + 1]);
      },
    );

    testWidgets(
      'a letter passes over an option that can\'t be picked, a held one goes no further, and with Ctrl it is no letter',
      (tester) async {
        await openPicker(
          tester,
          manyWithout({placeOf('Spanish')}),
          current: english,
          preset: FormFactorPreset.desktop,
        );
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await type(tester, LogicalKeyboardKey.keyS);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        expectFocus('picker.$english');
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyU);
        await tester.pump();
        await tester.pump();
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyU);
        await tester.pump();
        await tester.pump();
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyU);
        expectFocus('picker.${placeOf('Ukrainian')}');
        await type(tester, LogicalKeyboardKey.keyS);
        expectFocus('picker.${placeOf('Swedish')}');
        await type(tester, LogicalKeyboardKey.keyS);
        expectFocus('picker.${placeOf('Swedish')}');
      },
    );

    testWidgets(
      'keys that come faster than the frames lose nothing: Enter picks what a letter went to, and a second letter goes on from there',
      (tester) async {
        final u = placeOf('Ukrainian');
        final answers = await openPicker(
          tester,
          many,
          current: english,
          preset: FormFactorPreset.desktop,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.keyU);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(answers, [u]);
        expectFocus('opener');

        Future<List<int?>> typeAtOnce(List<LogicalKeyboardKey> keys) async {
          final answers = await openPicker(
            tester,
            many,
            current: english,
            preset: FormFactorPreset.desktop,
          );
          for (final key in keys) {
            await tester.sendKeyEvent(key);
          }
          await tester.pumpAndSettle();
          return answers;
        }

        await typeAtOnce([LogicalKeyboardKey.keyU, LogicalKeyboardKey.keyU]);
        expectFocus('picker.${placeOf('Urdu')}');
        expectWhole(tester, placeOf('Urdu'));
        // On to one that is built: the one before it does not take the focus
        // back.
        await typeAtOnce([LogicalKeyboardKey.keyU, LogicalKeyboardKey.keyF]);
        expectFocus('picker.${placeOf('French')}');
        expectWhole(tester, placeOf('French'));
        await typeAtOnce([LogicalKeyboardKey.keyJ, LogicalKeyboardKey.keyH]);
        expectFocus('picker.${placeOf('Hebrew')}');
        expectWhole(tester, placeOf('Hebrew'));
        final last = await typeAtOnce([
          LogicalKeyboardKey.keyU,
          LogicalKeyboardKey.keyF,
          LogicalKeyboardKey.enter,
        ]);
        expect(last, [placeOf('French')]);
        // A letter gives no focus to a picker that is closing, neither one
        // typed before the key that closes it nor one after.
        await typeAtOnce([LogicalKeyboardKey.keyU, LogicalKeyboardKey.escape]);
        expectFocus('opener');
        await typeAtOnce([LogicalKeyboardKey.escape, LogicalKeyboardKey.keyU]);
        expectFocus('opener');
        await typeAtOnce([LogicalKeyboardKey.escape, LogicalKeyboardKey.keyS]);
        expectFocus('opener');
      },
    );

    testWidgets(
      'a letter takes no focus from what opens over the picker in the same frame',
      (tester) async {
        await openPicker(
          tester,
          many,
          current: english,
          preset: FormFactorPreset.desktop,
        );
        final over = FocusNode();
        addTearDown(over.dispose);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyU);
        unawaited(
          Navigator.of(tester.element(option(english))).push(
            PageRouteBuilder<void>(
              opaque: false,
              pageBuilder: (_, _, _) => Focus(
                focusNode: over,
                autofocus: true,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Ukrainian', skipOffstage: false), findsOneWidget);
        expect(over.hasPrimaryFocus, isTrue);
      },
    );

    testWidgets(
      'a letter shows the focus after a click has opened the picker',
      (tester) async {
        await openPicker(
          tester,
          many,
          current: english,
          by: PointerDeviceKind.mouse,
          preset: FormFactorPreset.desktop,
        );
        expectFocus('picker.$english');
        expect(ringVisible(tester, option(english)), isFalse);
        await type(tester, LogicalKeyboardKey.keyU);
        await tester.pumpAndSettle();
        expectFocus('picker.${placeOf('Ukrainian')}');
        expect(ringVisible(tester, option(placeOf('Ukrainian'))), isTrue);
      },
    );

    testWidgets(
      'keys still find an option after the wheel has scrolled the one that had the focus far away',
      (tester) async {
        for (final by in [PointerDeviceKind.mouse, null]) {
          Future<void> openAndScroll() async {
            await openPicker(
              tester,
              many,
              current: 2,
              by: by,
              preset: FormFactorPreset.desktop,
            );
            final wheel = TestPointer(7, PointerDeviceKind.mouse);
            final list = listBox(tester);
            await tester.sendEventToBinding(wheel.hover(list.center));
            await tester.sendEventToBinding(wheel.scroll(const Offset(0, 800)));
            await tester.pumpAndSettle();
            expect(positionOf(tester).pixels, 800);
            // After a click the focus was not shown, and has gone with its row.
            expect(focusedStopId(), by == null ? 'picker.2' : null);
          }

          await openAndScroll();
          await type(tester, LogicalKeyboardKey.keyU);
          await tester.pumpAndSettle();
          expect(
            focusedStopId(),
            'picker.${placeOf('Ukrainian')}',
            reason: '$by',
          );
          expectWhole(tester, placeOf('Ukrainian'), reason: '$by');

          await openAndScroll();
          await press(tester, 'D');
          await tester.pumpAndSettle();
          expect(focusedStopId(), startsWith('picker.'), reason: '$by');
          expectWhole(
            tester,
            int.parse(focusedStopId()!.split('.').last),
            reason: '$by',
          );
        }
      },
    );

    testWidgets(
      'a letter typed outside the picker, in the window\'s own bar, stays there',
      (tester) async {
        final bar = FocusNode();
        addTearDown(bar.dispose);
        await pumpKit(
          tester,
          Builder(
            builder: (context) => GestureDetector(
              onTap: () => unawaited(
                showNfPicker(
                  context,
                  title: 'Language',
                  options: many,
                  current: english,
                ),
              ),
              child: const Text('Open'),
            ),
          ),
          around: (navigator) => Column(
            children: [
              Focus(focusNode: bar, child: const SizedBox(height: 40)),
              Expanded(child: navigator),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        bar.requestFocus();
        await tester.pump();
        await type(tester, LogicalKeyboardKey.keyU);
        expect(bar.hasPrimaryFocus, isTrue);
        expect(find.text('Ukrainian', skipOffstage: false), findsNothing);
      },
    );
  });

  group('picker: a long list (plan 6A, §8)', () {
    testWidgets('43 options build fewer than 20 rows, wherever it opens', (
      tester,
    ) async {
      // Runs of options that can't be picked, of one row each.
      final gaps = manyWithout({for (var i = 1; i < 42; i += 2) i});
      for (final preset in FormFactorPreset.values) {
        for (final options in [many, uneven, gaps]) {
          for (final current in [0, 20, 42]) {
            await openPicker(tester, options, current: current, preset: preset);
            expect(
              built(tester),
              inExclusiveRange(1, 20),
              reason: '${preset.name}, on $current',
            );
          }
        }
      }
    });

    testWidgets(
      'Down held on a TV goes through every option, one at a time, each of them in view, and Up back again',
      (tester) async {
        for (final options in [many, uneven]) {
          await openPicker(
            tester,
            options,
            current: 0,
            preset: FormFactorPreset.tv,
          );
          Future<List<String?>> held(String key) async {
            final seen = <String?>[];
            await hold(
              tester,
              key,
              repeats: 44,
              wait: (time) async {
                await tester.pump();
                await tester.pump(time);
                seen.add(focusedStopId());
                expectWhole(tester, int.parse(seen.last!.split('.').last));
              },
            );
            return seen;
          }

          expect(await held('D'), [
            for (var i = 1; i <= 45; i++) 'picker.${math.min(i, 42)}',
          ]);
          expect(await held('U'), [
            for (var i = 41; i >= -3; i--) 'picker.${math.max(i, 0)}',
          ]);
        }
      },
    );

    testWidgets(
      'on a TV the arrows pass over options that can\'t be picked also where these reach far past what shows: three in a row, twenty, and one with a long line',
      (tester) async {
        for (final (there, back, step, start) in [
          ('D', 'U', 1, 0),
          ('U', 'D', -1, languages.length - 1),
        ]) {
          // The last option that shows whole, on the way.
          await openPicker(
            tester,
            many,
            current: start,
            preset: FormFactorPreset.tv,
          );
          final list = listBox(tester).inflate(.01);
          var last = start;
          while (true) {
            final next = option(last + step);
            if (next.evaluate().isEmpty) break;
            final row = tester.getRect(next);
            if (row.top < list.top || row.bottom > list.bottom) break;
            last += step;
          }
          for (final (options, reached) in [
            for (final run in [3, 20])
              (
                manyWithout({for (var i = 1; i <= run; i++) last + i * step}),
                last + (run + 1) * step,
              ),
            (
              [
                for (final (index, choice) in many.indexed)
                  index == last + step
                      ? NfPickerOption(
                          choice.label,
                          line: 'It is not to be had here. ' * 20,
                          enabled: false,
                        )
                      : choice,
              ],
              last + 2 * step,
            ),
          ]) {
            await openPicker(
              tester,
              options,
              current: start,
              preset: FormFactorPreset.tv,
            );
            final opened = positionOf(tester).pixels;
            for (var i = start; i != last; i += step) {
              await press(tester, there);
            }
            expectFocus('picker.$last');
            expect(positionOf(tester).pixels, moreOrLessEquals(opened));
            await press(tester, there);
            expectFocus('picker.$reached');
            expectWhole(tester, reached);
            // It lay further past what showed than the two rows of 48 that are
            // kept built there, and is 42 high.
            expect(
              (positionOf(tester).pixels - opened).abs(),
              greaterThan(2 * 48 + 42),
            );
            await press(tester, back);
            expectFocus('picker.$last');
            expectWhole(tester, last);
          }
        }
      },
    );

    testWidgets(
      'presses that come faster than the frames go on past the ends of what shows, one option each',
      (tester) async {
        for (final (key, reached) in [
          (LogicalKeyboardKey.arrowDown, 24),
          (LogicalKeyboardKey.arrowUp, 16),
        ]) {
          await pumpKit(
            tester,
            Center(
              child: SizedBox(
                width: 336,
                // Five rows of 42 with 6 between them.
                height: 234,
                child: NfPickerList(
                  key: ValueKey(key),
                  options: many,
                  current: 20,
                  surface: OverlayKind.tvPanel720,
                ),
              ),
            ),
            preset: FormFactorPreset.tv,
          );
          expectFocus('picker.20');
          final list = listBox(tester);
          expect(tester.getRect(option(18)).top, list.top);
          expect(tester.getRect(option(22)).bottom, list.bottom);
          for (var press = 0; press < 4; press++) {
            await tester.sendKeyEvent(key);
          }
          await tester.pumpAndSettle();
          expectFocus('picker.$reached');
          expectWhole(tester, reached);
        }
      },
    );

    testWidgets(
      'a TV that draws a frame for every third repeat keeps the focus on an option too, and gets to the end',
      (tester) async {
        await openPicker(tester, many, current: 0, preset: FormFactorPreset.tv);
        var events = 0;
        await hold(
          tester,
          'D',
          repeats: 60,
          wait: (time) async {
            expect(focusedStopId(), startsWith('picker.'));
            if (++events % 3 == 0) await tester.pump(time * 3);
          },
        );
        await tester.pumpAndSettle();
        expectFocus('picker.42');
        expectWhole(tester, 42);
      },
    );

    testWidgets(
      'the options are measured once: not again as the window changes in height, and not as the picker closes, not even by a pick of another language',
      (tester) async {
        final scaler = _CountingScaler();
        final locale = ValueNotifier(const Locale('en', 'US'));
        addTearDown(locale.dispose);
        await pumpKit(
          tester,
          Builder(
            builder: (context) => GestureDetector(
              onTap: () async {
                final picked = await showNfPicker(
                  context,
                  title: 'Language',
                  options: many,
                  current: 20,
                );
                if (picked != null) locale.value = const Locale('en', 'GB');
              },
              child: const Text('Open'),
            ),
          ),
          around: (navigator) => Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: scaler),
              child: ValueListenableBuilder(
                valueListenable: locale,
                builder: (context, locale, _) => Localizations.override(
                  context: context,
                  locale: locale,
                  child: navigator,
                ),
              ),
            ),
          ),
        );

        /// How often a text asked for its size while [act] ran.
        Future<int> asked(Future<void> Function() act) async {
          scaler.asked.clear();
          await act();
          await tester.pumpAndSettle();
          return scaler.asked.length;
        }

        // A text asks twice as it is measured, and twice as it is laid out: the
        // 43 as it opens, and the rows that show. Measured a second time, the 43
        // alone would come to 172.
        final opening = inExclusiveRange(2 * 43, 4 * 43);
        expect(await asked(() => tester.tap(find.text('Open'))), opening);
        expect(
          await asked(() => resize(tester, const Size(390, 700))),
          lessThan(43),
        );
        expect(
          await asked(() => tester.sendKeyEvent(LogicalKeyboardKey.escape)),
          lessThan(43),
        );
        // The rows that show are laid out anew in the other language.
        expect(await asked(() => tester.tap(find.text('Open'))), opening);
        expect(
          await asked(() => tester.sendKeyEvent(LogicalKeyboardKey.enter)),
          lessThan(43),
        );
        expect(locale.value, const Locale('en', 'GB'));
      },
    );
  });

  group('picker: the window changes while it is open (plan 6A, §8)', () {
    testWidgets(
      'a window that shrinks and grows keeps the option that has the focus in view, from the first frame on, and answers once',
      (tester) async {
        for (final (preset, sizes) in [
          (
            FormFactorPreset.phonePortrait,
            // Half of a split screen, a turn, and back.
            const [Size(390, 420), Size(844, 390), Size(390, 844)],
          ),
          (
            FormFactorPreset.tabletLandscape,
            const [Size(834, 1194), Size(500, 834), Size(1194, 834)],
          ),
          (
            FormFactorPreset.desktop,
            const [Size(900, 400), Size(420, 300), Size(1440, 900)],
          ),
        ]) {
          for (final options in [many, uneven]) {
            for (final down in [0, 4]) {
              final answers = await openPicker(
                tester,
                options,
                current: 20,
                preset: preset,
              );
              for (var i = 0; i < down; i++) {
                await press(tester, 'D');
              }
              await tester.pumpAndSettle();
              for (final size in sizes) {
                final reason = '${preset.name} to $size, $down rows down';
                await resize(tester, size);
                expect(focusedStopId(), 'picker.${20 + down}', reason: reason);
                expectWhole(tester, 20 + down, reason: reason);
                expectNothingCut(tester, reason: reason);
                final first = positionOf(tester).pixels;
                await tester.pumpAndSettle();
                expect(positionOf(tester).pixels, first, reason: reason);
              }
              await tester.sendKeyEvent(LogicalKeyboardKey.enter);
              await tester.pumpAndSettle();
              expect(answers, [20 + down], reason: preset.name);
              expectFocus('opener');
            }
          }
        }
      },
    );

    testWidgets(
      'an option that has the focus low in the list stays as low in it as the window changes',
      (tester) async {
        for (final options in [many, uneven]) {
          await openPicker(tester, options, current: 20);
          await press(tester, 'D D D');
          await tester.pumpAndSettle();

          /// How far down the list the option stands, of its height.
          double down() {
            final list = listBox(tester);
            return (tester.getRect(option(23)).center.dy - list.top) /
                list.height;
          }

          final before = down();
          expect(before, greaterThan(.6));
          for (final size in const [Size(390, 700), Size(500, 844)]) {
            await resize(tester, size);
            expect(down(), moreOrLessEquals(before, epsilon: .001));
          }
        }
      },
    );

    testWidgets('an option that is higher than the list shows from its top', (
      tester,
    ) async {
      await pumpKit(
        tester,
        Center(
          child: SizedBox(
            width: 300,
            height: 120,
            child: NfPickerList(
              options: uneven,
              current: 19,
              surface: OverlayKind.dialog560,
            ),
          ),
        ),
        textScale: 2,
      );
      expect(tester.getSize(option(19)).height, greaterThan(120));
      expect(tester.getRect(option(19)).top, listBox(tester).top);
    });

    testWidgets(
      'a keyboard that comes up under a sheet, and goes again, keeps the option that has the focus in view too',
      (tester) async {
        final answers = await openPicker(tester, uneven, current: 20);
        final list = listBox(tester);
        addTearDown(tester.view.resetViewInsets);
        for (final keyboard in [120.0, 340.0, 500.0, 60.0, 0.0]) {
          tester.view.viewInsets = FakeViewPadding(
            bottom: keyboard * tester.view.devicePixelRatio,
          );
          await tester.pump();
          expect(
            listBox(tester).height,
            keyboard == 0 ? list.height : lessThan(list.height),
          );
          expectFocus('picker.20');
          expectInMiddle(tester, 20, reason: 'a keyboard $keyboard high');
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(answers, [20]);
      },
    );

    testWidgets(
      'a window with no room for the list, as a minimized one has none, gives it back as it was',
      (tester) async {
        final room = ValueNotifier<double>(400);
        addTearDown(room.dispose);
        await pumpKit(
          tester,
          Center(
            child: ValueListenableBuilder<double>(
              valueListenable: room,
              builder: (_, height, list) =>
                  SizedBox(width: 400, height: height, child: list),
              child: NfPickerList(
                options: uneven,
                current: 20,
                surface: OverlayKind.dialog560,
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        for (final height in [0.0, 400.0]) {
          room.value = height;
          await tester.pump();
          expect(tester.takeException(), isNull);
        }
        expectFocus('picker.20');
        expectInMiddle(tester, 20);
      },
    );

    testWidgets(
      'a text size that changes gives every row its new height at once, and keeps the option that has the focus in view',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
        ]) {
          for (final options in [few.sublist(0, 2), many, uneven]) {
            final current = options.length > 8 ? 20 : 1;
            await openPicker(tester, options, current: current, preset: preset);
            for (final scale in [2.0, 1.3, .5, 1.0]) {
              final reason =
                  '${preset.name}, ${options.length} options at $scale';
              await scaleText(tester, scale);
              expectNothingCut(tester, reason: reason);
              expect(focusedStopId(), 'picker.$current', reason: reason);
              expectInMiddle(tester, current, reason: reason);
            }
          }
        }
      },
    );

    testWidgets(
      'bold text that is turned on wraps some lines further, in a list that is as high as before',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tv,
        ]) {
          // Each line a word longer than the one before it, so that some are
          // a word short of the next line.
          final words = [for (final name in languages) name.split(' ').first];
          await openPicker(
            tester,
            [
              for (final (index, name) in languages.indexed)
                NfPickerOption(name, line: words.take(index + 1).join(' ')),
            ],
            current: 20,
            preset: preset,
          );
          final list = listBox(tester);
          final whole = positionOf(tester).maxScrollExtent;
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(boldText: true);
          addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
          );
          await tester.pump();
          expect(listBox(tester), list, reason: preset.name);
          expect(
            positionOf(tester).maxScrollExtent,
            greaterThan(whole),
            reason:
                '${preset.name}: no line wraps further, so this shows '
                'nothing',
          );
          expectNothingCut(tester, reason: preset.name);
          expectInMiddle(tester, 20, reason: preset.name);
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
        }
      },
    );

    testWidgets(
      'what a finger has scrolled to stays in view as the phone is turned, and not the current option far from it',
      (tester) async {
        await openPicker(
          tester,
          uneven,
          current: 5,
          by: PointerDeviceKind.touch,
        );
        await tester.drag(find.byType(ListView), const Offset(0, -900));
        await tester.pumpAndSettle();
        final seen = inMiddle(tester);
        expect(seen, greaterThan(12));
        await resize(tester, FormFactorPreset.phoneLandscape.logicalSize);
        expectWhole(tester, seen);
        expect(inMiddle(tester), seen);
        await tester.pumpAndSettle();
        expect(inMiddle(tester), seen);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'what the wheel has scrolled to stays in view as the window shrinks, though the current option has the focus still',
      (tester) async {
        await openPicker(
          tester,
          uneven,
          current: 5,
          preset: FormFactorPreset.desktop,
        );
        final wheel = TestPointer(7, PointerDeviceKind.mouse);
        await tester.sendEventToBinding(wheel.hover(listBox(tester).center));
        await tester.sendEventToBinding(wheel.scroll(const Offset(0, 1200)));
        await tester.pumpAndSettle();
        final seen = inMiddle(tester);
        expect(seen, greaterThan(15));
        await resize(tester, const Size(900, 420));
        expectFocus('picker.5');
        expectWhole(tester, seen);
        expect(inMiddle(tester), seen);
      },
    );

    testWidgets(
      'a window that changes as the list glides to the option that has the focus still ends on it',
      (tester) async {
        await openPicker(
          tester,
          many,
          current: 20,
          preset: FormFactorPreset.desktop,
        );
        final at = positionOf(tester);
        final opened = at.pixels;
        // Down to the first row that shows only in part: the list glides.
        var rows = 0;
        while (at.pixels == opened && rows < 12) {
          await tester.pumpAndSettle();
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 16));
          rows++;
        }
        expect(at.isScrollingNotifier.value, isTrue);
        await resize(tester, const Size(1440, 420));
        expectWhole(tester, 20 + rows);
        for (var frame = 0; frame < 40; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          expectFocus('picker.${20 + rows}');
          expectWhole(tester, 20 + rows, reason: 'frame $frame');
        }
      },
    );
  });

  group('picker: what a screen reader is told', () {
    testWidgets(
      'it can go on to the option after the last one that shows, which then comes in',
      (tester) async {
        await withSemantics(tester, () async {
          for (final preset in [
            FormFactorPreset.phonePortrait,
            FormFactorPreset.desktop,
          ]) {
            await openPicker(tester, many, current: 0, preset: preset);
            final list = listBox(tester);
            final next = many.indexWhere(
              (choice) => !list.overlaps(
                tester.getRect(find.text(choice.label, skipOffstage: false)),
              ),
            );
            final node = find.semantics.byLabel(many[next].label);
            expect(node, findsOne, reason: preset.name);
            // A node offers this to a screen reader without naming it.
            tester.semantics.performAction(
              node,
              SemanticsAction.showOnScreen,
              checkForAction: false,
            );
            await tester.pumpAndSettle();
            expectWhole(tester, next, reason: preset.name);
          }
        });
      },
    );

    // Android would count a place among the rows that are built (kNoListCount).
    testWidgets('no count of the options, of which a few are built', (
      tester,
    ) async {
      await withSemantics(tester, () async {
        await openPicker(tester, many, current: 20);
        expect(
          find.semantics.byPredicate(
            (node) => (node.scrollChildCount ?? 0) > 1,
          ),
          findsNothing,
        );
      });
    });

    testWidgets(
      'every option says whether it is the current one, and its line after its label, once',
      (tester) async {
        await withSemantics(tester, () async {
          for (final (preset, current) in [
            (FormFactorPreset.phonePortrait, 1),
            (FormFactorPreset.desktop, 1),
            (FormFactorPreset.tv, null),
          ]) {
            await openPicker(tester, few, current: current, preset: preset);
            for (final (index, choice) in few.indexed) {
              expect(
                tester.getSemantics(option(index)),
                isSemantics(
                  label: '${choice.label}, ${choice.line}',
                  isButton: true,
                  hasSelectedState: true,
                  isSelected: index == current,
                  hasEnabledState: true,
                  isEnabled: choice.enabled,
                  hasTapAction: choice.enabled,
                ),
                reason: '${preset.name} ${choice.label}',
              );
              expect(
                nodesWhere(tester, (said) => said.contains(choice.line!)),
                1,
                reason: '${preset.name} ${choice.label}',
              );
            }
          }
        });
      },
    );
  });

  // Plan 6B §3 and §4: the quality's note, and the colours.
  group('picker: a note under its options (plan 6B)', () {
    final said = find.byType(NfInfoNote);
    const presets = [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletLandscape,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ];

    testWidgets('stands after the last one, whole, and is no stop', (
      tester,
    ) async {
      for (final preset in presets) {
        final answers = await openPicker(
          tester,
          few,
          current: 0,
          note: noteText,
          preset: preset,
        );
        final box = tester.getRect(said);
        final last = tester.getRect(option(few.length - 1));
        expect(box.top, greaterThan(last.bottom + 7), reason: preset.name);
        // A TV's panel is as high as the screen, and its list with it. Anywhere
        // else the surface ends where the note does.
        final end = listBox(tester).bottom;
        expect(
          box.bottom,
          preset == FormFactorPreset.tv
              ? lessThan(end)
              : moreOrLessEquals(end, epsilon: .01),
          reason: preset.name,
        );
        expect(positionOf(tester).maxScrollExtent, 0, reason: preset.name);
        expect(find.text(noteText), findsOneWidget);
        await press(tester, 'D D D D');
        expectFocus('picker.1');
        await tester.tap(said, warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(answers, isEmpty, reason: 'a note is not picked');
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(answers, [1], reason: preset.name);
      }
    });

    testWidgets('a long list still opens with its current option in the '
        'middle, and the last one brings the note into view', (tester) async {
      for (final preset in presets) {
        await openPicker(
          tester,
          many,
          current: 20,
          note: noteText,
          preset: preset,
        );
        expectInMiddle(tester, 20, reason: preset.name);
        expect(said, findsNothing);
        // The very extent, and not a guess, before the note is built: the thumb
        // beside the rows is drawn by it.
        final list = positionOf(tester);
        final end = list.maxScrollExtent;
        await press(tester, 'D' * (many.length - 1 - 20));
        await tester.pumpAndSettle();
        expectFocus('picker.${many.length - 1}');
        expect(
          [list.pixels, list.maxScrollExtent],
          [moreOrLessEquals(end), moreOrLessEquals(end)],
          reason: preset.name,
        );
        expect(
          tester.getRect(said).bottom,
          moreOrLessEquals(listBox(tester).bottom, epsilon: .01),
          reason: preset.name,
        );
        final view = listBox(tester);
        expect(
          view.expandToInclude(tester.getRect(said)),
          rectMoreOrLessEquals(view, epsilon: .01),
          reason: '${preset.name}: the note is in view',
        );
        expect(
          view.expandToInclude(tester.getRect(option(many.length - 1))),
          rectMoreOrLessEquals(view, epsilon: .01),
          reason: '${preset.name}: and so is the option',
        );
        await press(tester, 'B');
        await tester.pumpAndSettle();
      }
    });

    testWidgets('it is in view too when the last option is the current one, or '
        'when those after it can not be picked', (tester) async {
      for (final preset in presets) {
        for (final (what, options, current) in [
          ('the last', many, many.length - 1),
          (
            'one before two that are off',
            manyWithout({many.length - 1, many.length - 2}),
            many.length - 3,
          ),
        ]) {
          await openPicker(
            tester,
            options,
            current: current,
            note: noteText,
            preset: preset,
          );
          final view = listBox(tester);
          expectFocus('picker.$current');
          for (final part in [said, option(current)]) {
            expect(
              view.expandToInclude(tester.getRect(part)),
              rectMoreOrLessEquals(view, epsilon: .01),
              reason: '${preset.name}, $what',
            );
          }
          await press(tester, 'B');
          await tester.pumpAndSettle();
        }
      }
    });

    testWidgets('one that is higher than the list never hides the option that '
        'has the focus', (tester) async {
      await openPicker(
        tester,
        many,
        current: many.length - 1,
        note: List.filled(30, noteText).join(' '),
        preset: FormFactorPreset.tv,
      );
      final view = listBox(tester);
      final last = option(many.length - 1);
      expect(view.expandToInclude(tester.getRect(last)), view);
      await press(tester, 'U D');
      await tester.pumpAndSettle();
      expectFocus('picker.${many.length - 1}');
      expect(view.expandToInclude(tester.getRect(last)), view);
    });

    testWidgets('its height is measured as it is drawn, at 200 % text and '
        'after the window has changed', (tester) async {
      for (final direction in TextDirection.values) {
        await openPicker(
          tester,
          few,
          note: noteText,
          direction: direction,
          textScale: 2,
        );
        final list = positionOf(tester);
        list.jumpTo(list.maxScrollExtent);
        await tester.pump();
        expect(
          tester.getRect(said).bottom,
          moreOrLessEquals(listBox(tester).bottom, epsilon: .01),
          reason: direction.name,
        );
        final text = tester.renderObject<RenderBox>(
          find.descendant(of: said, matching: find.byType(RichText)).last,
        );
        expect(
          text.size.height,
          moreOrLessEquals(
            text.getMaxIntrinsicHeight(text.size.width),
            epsilon: .01,
          ),
        );
        await press(tester, 'B');
        await tester.pumpAndSettle();
      }
    });

    testWidgets('a screen reader reads it by itself, and it is no option', (
      tester,
    ) async {
      await withSemantics(tester, () async {
        await openPicker(tester, few, current: 0, note: noteText);
        expect(tester.getSemantics(said), isSemantics(label: noteText));
        expect(
          tester.getSemantics(option(1)),
          isSemantics(
            label: '${few[1].label}, ${few[1].line}',
            isButton: true,
            hasTapAction: true,
          ),
        );
        expect(
          find.semantics.byPredicate(
            (node) => (node.scrollChildCount ?? 0) > 1,
          ),
          findsNothing,
        );
      });
    });
  });

  group('picker: a swatch (plan 6B §5)', () {
    BoxDecoration disc(WidgetTester tester, int index) =>
        tester
                .widget<DecoratedBox>(
                  find.descendant(
                    of: option(index),
                    matching: find.byWidgetPredicate(
                      (widget) =>
                          widget is DecoratedBox &&
                          (widget.decoration as BoxDecoration).shape ==
                              BoxShape.circle,
                    ),
                  ),
                )
                .decoration
            as BoxDecoration;

    testWidgets('stands before the label, and its rim goes with the ground', (
      tester,
    ) async {
      for (final (preset, across) in [
        (FormFactorPreset.phonePortrait, 22.0),
        (FormFactorPreset.desktop, 22.0),
        (FormFactorPreset.tv, 12.0),
      ]) {
        await openPicker(tester, colours, current: 0, preset: preset);
        final tv = preset == FormFactorPreset.tv;
        for (final (index, colour) in colours.indexed) {
          final box = find.descendant(
            of: option(index),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is DecoratedBox &&
                  widget.decoration == disc(tester, index),
            ),
          );
          final at = tester.getRect(box);
          expect(at.size, Size.square(across), reason: preset.name);
          expect(
            at.right,
            lessThan(tester.getRect(find.text(colour.label)).left),
          );
        }
        Color rim(int index) =>
            (disc(tester, index).border! as Border).top.color;
        // The focus is on the first, white on a TV.
        expect(
          rim(0),
          tv ? const Color(0x47000000) : const Color(0x52FFFFFF),
          reason: preset.name,
        );
        expect(rim(1), const Color(0x52FFFFFF), reason: preset.name);
        expect(disc(tester, 2).color!.a, moreOrLessEquals(.38));
        await press(tester, 'B');
        await tester.pumpAndSettle();
      }
    });

    testWidgets('leaves the label the room it is measured by', (tester) async {
      const long = [
        NfPickerOption(
          'A colour whose name is so long that it takes more than one line of '
          'its row, and then one line more',
          swatch: Color(0xFFFFEB3B),
        ),
        NfPickerOption('White', swatch: Color(0xFFFFFFFF)),
      ];
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        await openPicker(tester, long, current: 1, preset: preset);
        expectNothingCut(tester, reason: preset.name);
        // The slot is as high as the row in it wants to be.
        final row = tester.renderObject<RenderBox>(option(0));
        expect(
          row.size.height,
          moreOrLessEquals(
            row.getMinIntrinsicHeight(row.size.width),
            epsilon: .01,
          ),
          reason: preset.name,
        );
        await press(tester, 'B');
        await tester.pumpAndSettle();
      }
    });
  });

  testWidgets('a picker with no options is a mistake, caught in debug builds', (
    tester,
  ) async {
    late BuildContext page;
    await pumpKit(
      tester,
      Builder(
        builder: (context) {
          page = context;
          return const SizedBox();
        },
      ),
    );
    expect(
      () => showNfPicker(page, title: 'Language', options: const []),
      throwsAssertionError,
    );
  });
}

/// A short picker and a long one, each in the surface that opens it on the
/// device it is drawn for: two sheets on a phone, a popover and a dialog on a
/// desktop, and two panels on a TV. The short one's current option is its
/// second, with an option that can't be picked after it; the long one, of 43,
/// has opened on its eleventh, in the middle.
class _PickerSpecimen extends StatelessWidget {
  const _PickerSpecimen({this.noted = false});

  /// Whether the short one offers colours, with a note under them, and the long
  /// one has opened on its last option, with the note after it (plan 6B).
  final bool noted;

  /// [surface] in a window [size] big, with a hairline round it.
  static Widget _cell(Size size, AlignmentGeometry at, Widget surface) =>
      Padding(
        padding: const EdgeInsets.all(20),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0x14FFFFFF)),
          ),
          child: SizedBox.fromSize(
            size: size,
            child: Align(alignment: at, child: surface),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    // What showNfPicker asks of its surfaces.
    EdgeInsetsDirectional bleed(OverlayKind kind) =>
        NfPickerList.bleedOf(tokens, kind);
    NfPickerList list(OverlayKind kind, {required bool long}) => NfPickerList(
      options: long
          ? many
          : noted
          ? colours
          : few,
      current: !long
          ? 1
          : noted
          ? many.length - 1
          : english,
      surface: kind,
      note: noted ? noteText : null,
    );
    Widget sheet({required bool long}) => _cell(
      const Size(390, 640),
      Alignment.bottomCenter,
      NfSheetSurface(
        title: long
            ? 'Language'
            : noted
            ? 'Text colour'
            : 'Title position',
        bleed: bleed(OverlayKind.bottomSheet),
        scrollable: false,
        child: list(OverlayKind.bottomSheet, long: long),
      ),
    );
    Widget panel({required bool long}) => _cell(
      const Size(440, 540),
      AlignmentDirectional.centerEnd,
      NfTvPanelSurface(
        title: long
            ? 'Language'
            : noted
            ? 'Text colour'
            : 'Title position',
        bleed: bleed(OverlayKind.tvPanel720),
        scrollable: false,
        child: list(OverlayKind.tvPanel720, long: long),
      ),
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: switch (tokens.device) {
          DeviceClass.phone => [sheet(long: false), sheet(long: true)],
          DeviceClass.tv => [panel(long: false), panel(long: true)],
          DeviceClass.tablet || DeviceClass.desktop => [
            _cell(
              const Size(360, 640),
              Alignment.topCenter,
              NfPopoverSurface(
                width: tokens.sizes.menuWidthWide,
                bleed: bleed(OverlayKind.popover),
                scrollable: false,
                child: list(OverlayKind.popover, long: false),
              ),
            ),
            _cell(
              const Size(640, 640),
              Alignment.center,
              NfDialogSurface(
                title: 'Language',
                bleed: bleed(OverlayKind.dialog560),
                scrollable: false,
                child: list(OverlayKind.dialog560, long: true),
              ),
            ),
          ],
        },
      ),
    );
  }
}
