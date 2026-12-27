// The questions that every screen of the app is asked (plan 7C, Task 3):
// `every_screen_test.dart` and `every_setting_test.dart` name the screens.
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart' show GoRouter;
import 'package:material_ui/material_ui.dart' show InputDecorator;
import 'package:nightfall/nightfall.dart'
    show
        KeyEntryFocus,
        NfArtwork,
        NfBottomPill,
        NfButton,
        NfContext,
        NfDock,
        NfExtensionRow,
        NfExtensionTile,
        NfExtensionTone,
        NfFieldButton,
        NfIconButton,
        NfIcons,
        NfMediaRow,
        NfPageHeader,
        NfPagePill,
        NfPickerPill,
        NfPickerTitle,
        NfPosterCard,
        NfTextField,
        NfTopPill;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, findStop, focusedStopId, press, stopNode;
import 'package:skystream/app/desktop/desktop_window.dart'
    show kMinimumWindowSize;
import 'package:skystream/app/settings/subtitle_preview.dart'
    show SubtitlePreview;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/widgets/wordmark.dart';
import 'package:skystream/features/title/presentation/sources_panel_header.dart'
    show SourcesPanelHeader;

import 'arrow_reach.dart';
import 'contrast.dart';
import 'readable.dart';

/// Opens a screen, in Arabic if it is asked for.
typedef OpenScreen = Future<void> Function(
  WidgetTester tester,
  FormFactorPreset preset, {
  bool arabic,
});

/// A screen: what opens it, and what it is called as it opens. [inPanes] is its
/// name where it stands beside the list it was picked from. [titled] says that it
/// shows its name, or a title's: that is its first heading. A tab whose name
/// stands in the pill alone has none of its own.
/// [inMiddle] says that its content stands in the middle of a window that is wider
/// than it, as a form's. [isOver] says that it is a surface over a page, as a
/// sheet, which has a padding of its own and not the page's gutter.
typedef Screen = ({
  String name,
  String? inPanes,
  bool titled,
  bool inMiddle,
  bool isOver,
  OpenScreen open,
});

Screen screen(
  String name,
  OpenScreen open, {
  String? inPanes,
  bool titled = true,
  bool inMiddle = false,
  bool isOver = false,
}) => (
  name: name,
  inPanes: inPanes,
  titled: titled,
  inMiddle: inMiddle,
  isOver: isOver,
  open: open,
);

const arabicLocale = Locale('ar');

TextDirection directionOf({required bool arabic}) =>
    arabic ? TextDirection.rtl : TextDirection.ltr;

/// Whose words may be cut, since they stand whole one step further (R5). What
/// else is said there, as why a download failed, may not.
bool _mayCut(Widget above, String text) => switch (above) {
  // On the title's page, and as the first line of the card's menu.
  NfPosterCard() => true,
  NfMediaRow(:final title) => text == title,
  // On the extension's page, or the repository's: what it is, and in a sentence
  // what a badge means. Not why something failed, nor what it waits for.
  NfExtensionRow(:final line, :final note, :final badges) =>
    [line, note].any(
          (it) =>
              it != null &&
              it.tone == NfExtensionTone.quiet &&
              withoutMarks(it.text) == text,
        ) ||
        badges.any((it) => it.label.toUpperCase() == text),
  // On the title's page, which the panel lies over. Not what stands before it, as
  // how far its download is.
  SourcesPanelHeader(:final request) => text == request.title.item.title,
  // What stands for a picture that isn't there, with the name beside it.
  NfArtwork(:final fallbackTitle?) => text == fallbackTitle.toUpperCase(),
  // A field's hint says again what its name says, which a screen reader hears.
  InputDecorator() => true,
  _ => false,
};

/// The windows of a computer that every screen is asked in, in dp: the smallest
/// that the app allows, monitors of 16:9 up to 4K, wide ones of 21:9, very wide
/// and low ones of 32:9, and one on its side.
const List<Size> desktopWindows = [
  kMinimumWindowSize,
  Size(1280, 720),
  Size(1920, 1080),
  Size(2560, 1440),
  Size(3008, 1692),
  Size(3840, 2160),
  Size(2560, 1080),
  Size(3440, 1440),
  Size(3840, 1080),
  Size(5120, 1440),
  Size(1080, 1920),
];

/// How far in from the start line the first words of a card begin, at the most.
const double _cardPadding = 32;

/// What scrolls down on the page.
List<ScrollableState> _lists(WidgetTester tester) => [
  for (final list in tester.stateList<ScrollableState>(find.byType(Scrollable)))
    if (list.widget.axis == Axis.vertical) list,
];

/// How far the first and the last of the page's words and signs lie in from its
/// start line and its end line: the gutters, in from the window's sides or the
/// shell's rail; and which they are. What a person scrolls sideways runs past
/// them, and the shell's own pill and wordmark aren't the page's. A pushed page's
/// bar begins with its Back, which has a place of its own ([_barWindows]), and ends
/// at the window's gutter, also where the page stands in the middle. A dock has its
/// own sides: its words have to be in the window.
({double start, double end, String first, String last}) _textsBetween(
  WidgetTester tester,
) {
  final window = tester.view.physicalSize.width / tester.view.devicePixelRatio;
  double? start, end;
  var first = '', last = '';
  for (final element in find.byType(RichText).evaluate()) {
    final drawn = element.renderObject! as RenderParagraph;
    if (!drawn.hasSize || drawn.size.isEmpty) continue;
    if (element.findAncestorWidgetOfExactType<NfTopPill>() != null ||
        element.findAncestorWidgetOfExactType<NfBottomPill>() != null ||
        element.findAncestorWidgetOfExactType<Wordmark>() != null) {
      continue;
    }
    final list = element.findAncestorStateOfType<ScrollableState>();
    if (list?.widget.axis == Axis.horizontal) continue;
    final at = MatrixUtils.transformRect(
      drawn.getTransformTo(null),
      Offset.zero & drawn.size,
    );
    final words = drawn.text.toPlainText();
    if (element.findAncestorWidgetOfExactType<NfDock>() != null) {
      expect(at.left, greaterThanOrEqualTo(0), reason: words);
      expect(at.right, lessThanOrEqualTo(window), reason: words);
      continue;
    }
    final page = list?.context ?? element;
    final sides = ShellInsets.sidesOf(page);
    final gutter = page.nf.spacing.gutter;
    final inBar =
        element.findAncestorWidgetOfExactType<NfPageHeader>()?.isBar ??
        element.findAncestorWidgetOfExactType<NfIconButton>()?.icon ==
            NfIcons.back;
    final from = inBar ? 0.0 : at.left - sides.start - gutter;
    // The bar goes on to the window's side where the page stands in the middle.
    final to = window - (inBar ? 0 : sides.end) - gutter - at.right;
    if (start == null || from < start) (start, first) = (from, words);
    if (end == null || to < end) (end, last) = (to, words);
  }
  return (start: start!, end: end!, first: first, last: last);
}

/// Each of the words on the kit's surface on top stands between its two sides.
void _expectWithinSurface(WidgetTester tester, String reason) {
  // Its cards and buttons have surfaces of their own: it is the largest of them.
  final surface =
      [
            for (final it
                in find.byKey(const ValueKey<String>('nf.surface')).evaluate())
              if (!isCovered(it))
                tester.getRect(find.byElementPredicate((e) => e == it)),
          ]
          .reduce((a, b) => a.width * a.height >= b.width * b.height ? a : b)
          .inflate(.1);
  for (final element in find.byType(RichText).evaluate()) {
    final drawn = element.renderObject! as RenderParagraph;
    if (!drawn.hasSize || drawn.size.isEmpty || isCovered(element)) continue;
    final list = element.findAncestorStateOfType<ScrollableState>();
    if (list?.widget.axis == Axis.horizontal) continue;
    final at = MatrixUtils.transformRect(
      drawn.getTransformTo(null),
      Offset.zero & drawn.size,
    );
    expect(
      at.left >= surface.left && at.right <= surface.right,
      isTrue,
      reason:
          '$reason: "${drawn.text.toPlainText()}" at $at is on the surface '
          '$surface',
    );
  }
}

/// Opens [screen] and lets it land.
Future<void> _open(
  WidgetTester tester,
  Screen screen,
  FormFactorPreset preset, {
  bool arabic = false,
}) async {
  await screen.open(tester, preset, arabic: arabic);
  await tester.pump(const Duration(milliseconds: 600));
}

/// Goes from the screen to another tab and back by the router, with an arrow in
/// between, so that it is entered as a key enters it. False where there is no router:
/// a page put up by itself.
Future<bool> _openAgainByKey(WidgetTester tester) async {
  final page = tester.elementList(find.byType(KeyEntryFocus)).lastOrNull;
  final router = page == null ? null : GoRouter.maybeOf(page);
  if (router == null) return false;
  final here = router.routerDelegate.currentConfiguration;
  router.go(here.uri.path.startsWith('/library') ? '/explore' : '/library');
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await press(tester, 'D');
  router.restore(here);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  return true;
}

/// What Tab stops at and the arrows needn't, since they do the same without it.
const _otherwiseByArrows = {
  'range.less': "the slider's own arrows, which set its value",
};

/// Presses [stop] with OK, which opens something over the screen.
Future<void> _pressForMore(WidgetTester tester, String stop) async {
  final node = stopNode(stop);
  expect(node, isNotNull, reason: '$stop is there');
  node!.requestFocus();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await press(tester, 'O');
  // What a page is made of comes in more than one frame.
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Scrolls each list on the screen that goes down to its end, a window at a time,
/// and looks at each stop.
Future<void> _downEach(
  WidgetTester tester,
  Future<void> Function() look,
) async {
  for (final list in _lists(tester)) {
    for (var stop = 0; stop < 30 && list.mounted; stop++) {
      final at = list.position;
      if (at.pixels >= at.maxScrollExtent) break;
      at.jumpTo(
        math.min(at.maxScrollExtent, at.pixels + at.viewportDimension * .8),
      );
      // What the scroll starts begins with the next frame, as the fade of the
      // app's name does.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await look();
    }
  }
}

/// The least size of what a finger hits (Android's guideline; WCAG has 24).
const double _finger = 48;

/// What a tap reaches on the screen, links left out: how many there are, and
/// those that are smaller than [_finger] either way.
///
/// Flutter's `androidTapTargetGuideline` measures what shows of each, so it
/// blames a row that a list has scrolled half out of view, and passes over one at
/// the window's edge. This measures the whole of it.
({int count, List<String> small}) _targetsOn(WidgetTester tester) {
  final small = <String>[];
  var count = 0;
  for (final element in tester.allElements.whereType<RenderObjectElement>()) {
    final drawn = element.renderObject;
    final node = drawn.debugSemantics;
    if (node == null || !node.attached || node.isMergedIntoParent) continue;
    final said = node.getSemanticsData();
    if (said.flagsCollection.isHidden || said.flagsCollection.isLink) continue;
    if (!said.hasAction(SemanticsAction.tap) &&
        !said.hasAction(SemanticsAction.longPress)) {
      continue;
    }
    count++;
    final size = MatrixUtils.transformRect(
      drawn.getTransformTo(null),
      drawn.semanticBounds,
    ).size;
    if (size.width > _finger - .01 && size.height > _finger - .01) continue;
    // The phone's pill is smaller for as long as its page is scrolled down.
    final pill = element.findAncestorWidgetOfExactType<NfBottomPill>();
    if (pill?.compact ?? false) continue;
    small.add('"${said.label}" is $size');
  }
  return (count: count, small: small);
}

/// What [rule] finds wrong on the screen, a line for each.
Future<Iterable<String>> _wrongBy(
  AccessibilityGuideline rule,
  WidgetTester tester,
) async => [
  for (final line
      in (await rule.evaluate(tester)).reason?.split('\n') ?? const <String>[])
    if (line.contains('SemanticsNode'))
      line.replaceAll(RegExp(r'SemanticsNode#\d+|traversal\w+: \S+ '), ''),
];

/// The stop with the focus, which has to be there and in the window.
void _expectFocusInSight(WidgetTester tester, String reason) {
  final stop = focusedStopId();
  expect(stop, isNotNull, reason: '$reason: something has the focus');
  final window =
      Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
  final box = tester.getRect(findStop(stop!));
  expect(
    window.expandToInclude(box),
    window,
    reason: '$reason: $stop is in the window',
  );
}

/// A window the bar at a page's top is measured in: what the system [keeps] of it, a
/// status bar or a notch at the side; how high the bar is that Windows and Linux lay
/// over a window's top, which moves nothing ([lies]); and in which direction it is
/// read. Then how far from the window's side Back's disc stands ([side]).
typedef _BarWindow = ({
  FormFactorPreset preset,
  EdgeInsets keeps,
  double lies,
  bool arabic,
  double side,
});

_BarWindow _barWindow(
  FormFactorPreset preset,
  double side, {
  EdgeInsets keeps = EdgeInsets.zero,
  double lies = 0,
  bool arabic = false,
}) => (preset: preset, keeps: keeps, lies: lies, arabic: arabic, side: side);

final _barWindows = <_BarWindow>[
  for (final top in [24.0, 59.0])
    _barWindow(
      FormFactorPreset.phonePortrait,
      20,
      keeps: EdgeInsets.only(top: top),
    ),
  _barWindow(FormFactorPreset.phonePortrait, 20, arabic: true),
  _barWindow(FormFactorPreset.desktopNarrow, 48),
  _barWindow(FormFactorPreset.desktopNarrow, 48, lies: 48),
  _barWindow(FormFactorPreset.phoneLandscape, 32),
  // A notch on the side where the page begins, and on the other.
  for (final arabic in [false, true])
    for (final (left, right, side) in [(59.0, 0.0, 59.0), (0.0, 59.0, 32.0)])
      _barWindow(
        FormFactorPreset.phoneLandscape,
        side,
        keeps: arabic
            ? EdgeInsets.only(left: right, right: left)
            : EdgeInsets.only(left: left, right: right),
        arabic: arabic,
      ),
  for (final preset in [
    FormFactorPreset.tabletPortrait,
    FormFactorPreset.tabletLandscape,
  ])
    _barWindow(preset, 32, keeps: const EdgeInsets.only(top: 24)),
  _barWindow(FormFactorPreset.desktop, 32),
  _barWindow(FormFactorPreset.desktop, 32, lies: 48),
];

/// What stands in the bar at the page's top, down to [foot]: the shell's pill and
/// the page's own, the app's name, the page's, its Back, its field and its buttons,
/// each with where its middle is.
Map<String, double> _middlesInBar(WidgetTester tester, double foot) {
  final middles = <String, double>{};
  for (final element
      in find
          .byWidgetPredicate(
            (it) => switch (it) {
              NfTopPill() ||
              NfPagePill() ||
              Wordmark() ||
              NfIconButton() ||
              NfPickerPill() ||
              NfPickerTitle() ||
              NfFieldButton() ||
              NfTextField() => true,
              Semantics(:final properties) => properties.headingLevel == 1,
              _ => false,
            },
          )
          .evaluate()) {
    final box = element.renderObject! as RenderBox;
    if (!box.hasSize || box.size.isEmpty) continue;
    // The field that Settings' list begins with goes up under the bar as the list
    // is scrolled to the row it opens at.
    if (element.widget is NfFieldButton &&
        (Scrollable.maybeOf(element, axis: Axis.vertical)?.position.pixels ??
                0) >
            0) {
      continue;
    }
    // A name with a line under it: the two have their middle there together.
    if (element.findAncestorWidgetOfExactType<NfPageHeader>()?.subtitle !=
        null) {
      if (element.widget is Semantics) continue;
    }
    final at = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    if (at.top >= foot) continue;
    middles['${element.widget.runtimeType} ${middles.length + 1}'] =
        at.center.dy;
  }
  return middles;
}

/// Asks each of [screens], by its place:
/// - whether it fits every window that a computer's screen can hold, and keeps its
///   place as it is dragged from one to the next;
/// - whether at the largest text nothing is cut (R5) and no control lies outside
///   the window, down to its end;
/// - whether a screen reader hears its name as it opens, and one first heading;
/// - whether a finger hits each button, each has a name, and each text can be
///   told from what is behind it;
/// - whether the focus is where a remote and the Tab key need it, and where a page
///   that a key opened needs it;
/// - whether it stands in Arabic, from right to left;
/// - whether what the bar at its top holds stands on one line, where every page has
///   it, and nothing scrolls into it.
///
/// Those of [noBar] have none, as a page that stands scrolled down, and none has a
/// surface over a page, as a sheet or a form.
/// [bare] are put up without the app's shell: in a window with two panes they stand
/// under a pill that isn't there, and their places are asked with it in Settings.
///
/// [opens] are stops of a screen whose press puts a menu, a sheet or a form over it:
/// there too the arrows have to reach all that Tab does.
void askScreens(
  Map<String, Screen> screens, {
  Set<String> noBar = const {},
  Set<String> bare = const {},
  Map<String, List<String>> opens = const {},
}) {
  assert(opens.keys.every(screens.containsKey), 'Each is a screen here');
  for (final MapEntry(key: name, value: screen) in screens.entries) {
    testWidgets('$name: what its bar holds stands on one line in every window', (
      tester,
    ) async {
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      final wrong = <String>[];
      for (final (:preset, :keeps, :lies, :arabic, :side) in _barWindows) {
        if (bare.contains(name) && preset.logicalSize.width > 1000) continue;
        // Over a phone's bottom pill it lies right under the status bar, and
        // else on the top pill's line (the owner, 27 December 2026).
        final upright =
            preset == FormFactorPreset.phonePortrait ||
            preset == FormFactorPreset.desktopNarrow;
        final (middle, foot) = upright ? (28.0, 56.0) : (52.0, 80.0);
        final window =
            '${preset.name}, $keeps${lies == 0 ? '' : ' under $lies'}'
            '${arabic ? ', Arabic' : ''}';
        FakeViewPadding padding(double top) => FakeViewPadding(
          left: keeps.left * preset.devicePixelRatio,
          top: top * preset.devicePixelRatio,
          right: keeps.right * preset.devicePixelRatio,
        );
        tester.view
          ..padding = padding(keeps.top + lies)
          ..viewPadding = padding(keeps.top);
        await _open(tester, screen, preset, arabic: arabic);
        final middles = _middlesInBar(tester, keeps.top + foot);
        if (middles.isEmpty) wrong.add('$window: there is no bar');
        for (final MapEntry(key: what, value: at) in middles.entries) {
          if ((at - keeps.top - middle).abs() < .6) continue;
          wrong.add('$window: $what is at ${at - keeps.top}, not at $middle');
        }
        Rect? bar;
        for (final back
            in find
                .byWidgetPredicate(
                  (it) => it is NfIconButton && it.icon == NfIcons.back,
                )
                .evaluate()) {
          final disc = tester.getRect(
            find.descendant(
              of: find.byElementPredicate((it) => it == back),
              matching: find.byKey(const ValueKey('nf.surface')),
            ),
          );
          if (disc.top >= keeps.top + foot) {
            // One of two panes has it under the pill.
            if (upright) wrong.add('$window: Back is at ${disc.top}');
            continue;
          }
          final header = back.findAncestorWidgetOfExactType<NfPageHeader>();
          bar = header != null && header.isBar
              ? tester.getRect(find.byWidget(header))
              : disc;
          final from = arabic
              ? preset.logicalSize.width - disc.right
              : disc.left;
          if ((from - side).abs() < .1) continue;
          wrong.add('$window: Back is $from from the side, not $side');
        }
        // What scrolls on a pushed page ends at the bar's foot or lower, or it
        // holds the bar, or stands beside it, as a series' episodes do.
        for (final list in _lists(tester)) {
          if (bar == null) break;
          final box = list.context.findRenderObject()! as RenderBox;
          final at = box.localToGlobal(Offset.zero) & box.size;
          if (at.left >= bar.right || at.right <= bar.left) continue;
          final top = at.top - keeps.top;
          if (top <= .1 || top > foot - .1) continue;
          wrong.add('$window: a list begins at $top, not at $foot');
        }
        await tester.pumpWidget(const SizedBox());
      }
      expect(wrong, isEmpty);
    }, skip: screen.isOver || noBar.contains(name));

    testWidgets(
      '$name: it fits every window of a computer, and keeps its place as one is dragged to the next',
      (tester) async {
        await _open(tester, screen, FormFactorPreset.desktop);
        for (final Size(:width, :height) in desktopWindows) {
          final window = '${width.round()} x ${height.round()}';
          void expectWhole(String where) => expect(
            tester.takeException(),
            isNull,
            reason: '$window, $where: nothing runs over',
          );
          for (final list in _lists(tester)) {
            list.position.jumpTo(list.position.maxScrollExtent / 2);
          }
          await tester.pump(const Duration(milliseconds: 300));
          final down = [
            for (final list in _lists(tester))
              if (list.position.pixels > 0) list,
          ];
          tester.view.physicalSize = Size(width, height);
          await tester.pump(const Duration(milliseconds: 600));
          expectWhole('as it is dragged there');
          for (final list in down) {
            // Where all of it shows, there is no place to keep.
            if (!list.mounted || list.position.maxScrollExtent == 0) continue;
            expect(
              list.position.pixels,
              isPositive,
              reason: '$window: the page goes on where it was',
            );
          }

          for (final list in _lists(tester)) {
            list.position.jumpTo(0);
          }
          await tester.pump(const Duration(milliseconds: 300));
          if (screen.isOver) {
            _expectWithinSurface(tester, window);
          } else {
            final (:start, :end, :first, :last) = _textsBetween(tester);
            expect(
              start,
              inInclusiveRange(
                -.1,
                screen.inMiddle ? double.infinity : _cardPadding,
              ),
              reason:
                  '$window: its first words are at the start line: "$first"',
            );
            expect(
              end,
              greaterThanOrEqualTo(-.1),
              reason: '$window: nothing runs past the end line: "$last"',
            );
          }
          await _downEach(tester, () async => expectWhole('further down'));
        }
      },
    );

    testWidgets('$name: on a computer the arrows reach all that Tab does', (
      tester,
    ) async {
      for (final (preset, stop) in [
        (FormFactorPreset.desktop, null),
        (FormFactorPreset.desktopNarrow, null),
        for (final stop in opens[name] ?? const <String>[])
          (FormFactorPreset.desktop, stop),
      ]) {
        final where = stop ?? preset.name;
        Future<void> open() async {
          await tester.pumpWidget(const SizedBox());
          await _open(tester, screen, preset);
          if (stop != null) await _pressForMore(tester, stop);
        }

        await open();
        final byTab = await stopsByTab(tester);
        if (stop != null) {
          expect(byTab, isNot(contains(stop)), reason: '$where opens nothing');
        }
        await open();
        final (:missing, :lost) = await beyondArrows(
          tester,
          byTab.difference(_otherwiseByArrows.keys.toSet()),
        );
        expect(missing, isEmpty, reason: '$where; not gone back to: $lost');
      }
    });

    testWidgets('$name: at 200 % nothing is cut', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final cut = <String, List<String>>{};
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.phoneLandscape,
        FormFactorPreset.tabletPortrait,
        FormFactorPreset.tabletLandscape,
        FormFactorPreset.desktop,
      ]) {
        await _open(tester, screen, preset);
        expect(tester.takeException(), isNull, reason: preset.name);
        // A title's name in its page's bar grows less than the rest.
        expect(
          [
            for (final text in find.byType(Text).evaluate())
              MediaQuery.textScalerOf(text).scale(10),
          ],
          contains(20),
          reason: '${preset.name}: it stands there at 200 %',
        );
        // A name that the page's bar cuts further down stood whole at its top.
        final (cut: texts, :whole) = textsOn(tester, mayCut: _mayCut);
        final outside = {...outOfReach(tester)};
        await _downEach(tester, () async {
          expect(tester.takeException(), isNull, reason: preset.name);
          final here = textsOn(tester, mayCut: _mayCut);
          texts.addAll(here.cut);
          whole.addAll(here.whole);
          outside.addAll(outOfReach(tester));
        });
        final lost = texts.toSet().difference(whole)..addAll(outside);
        if (lost.isNotEmpty) cut[preset.name] = [...lost];
        await tester.pumpWidget(const SizedBox());
      }
      expect(cut, isEmpty);
    });

    testWidgets(
      '$name: a screen reader hears its name, and one first heading',
      (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          for (final preset in [
            FormFactorPreset.phonePortrait,
            FormFactorPreset.desktop,
            FormFactorPreset.tv,
          ]) {
            await _open(tester, screen, preset);
            final inPanes = preset != FormFactorPreset.phonePortrait;
            expectNamedPage(
              tester,
              inPanes ? screen.inPanes ?? screen.name : screen.name,
              titled: screen.titled,
              reason: '$name, ${preset.name}',
            );
            await tester.pumpWidget(const SizedBox());
          }
        } finally {
          semantics.dispose();
        }
      },
    );

    testWidgets(
      '$name: a finger hits each button, each has a name, and each text stands '
      'out',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final wrong = <String>{};
        try {
          for (final preset in [
            FormFactorPreset.phonePortrait,
            FormFactorPreset.phoneLandscape,
            FormFactorPreset.tabletLandscape,
            FormFactorPreset.desktop,
            FormFactorPreset.tv,
          ]) {
            var buttons = 0, texts = 0;
            Future<void> look() async {
              final (:count, :small) = _targetsOn(tester);
              final found = [
                // A mouse and a remote hit what is smaller.
                if (!preset.isDesktopOs && !preset.isTv) ...small,
                ...await _wrongBy(labeledTapTargetGuideline, tester),
              ];
              buttons += count;
              final (:faint, :judged) = await faintTexts(
                tester,
                besides: find.byWidgetPredicate(
                  // Its picture tells nothing of the letters on it, which are as
                  // the person sets them, nor of the rows that go under it.
                  // And a tile's letter stands for a logo, beside the name.
                  // A button that is switched off is dimmed to say so (WCAG
                  // 1.4.3).
                  (it) =>
                      it is SubtitlePreview ||
                      it is NfExtensionTile ||
                      it is NfButton && it.onPressed == null ||
                      it is NfIconButton && it.onPressed == null,
                ),
              );
              texts += judged;
              wrong.addAll([
                for (final line in [...found, ...faint])
                  '${preset.name}: $line',
              ]);
            }

            await _open(tester, screen, preset);
            await look();
            await _downEach(tester, look);
            // It asked about something.
            expect(
              [buttons > 0, texts > 0],
              [true, true],
              reason: '${preset.name}: $buttons buttons, $texts texts',
            );
            await tester.pumpWidget(const SizedBox());
          }
        } finally {
          semantics.dispose();
        }
        expect(wrong, isEmpty);
      },
    );

    testWidgets(
      '$name: a TV has the focus on one thing as it opens, and a desktop at the '
      'first Tab',
      (tester) async {
        await _open(tester, screen, FormFactorPreset.tv);
        _expectFocusInSight(tester, 'TV');
        await tester.pumpWidget(const SizedBox());

        await _open(tester, screen, FormFactorPreset.desktop);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        // What the page scrolls to show it begins with the next frame.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        _expectFocusInSight(tester, 'desktop');
      },
    );

    testWidgets(
      '$name: opened by a key, it has the focus on one thing in sight',
      (tester) async {
        // A surface over a page takes it as it opens, which its own tests ask.
        if (screen.isOver) return;
        for (final preset in [
          FormFactorPreset.desktop,
          FormFactorPreset.phonePortrait,
        ]) {
          await _open(tester, screen, preset);
          // One that is put up without the app's router is no page here.
          if (!await _openAgainByKey(tester)) return;
          _expectFocusInSight(tester, preset.name);
          await tester.pumpWidget(const SizedBox());
        }
      },
    );

    testWidgets('$name: in Arabic it goes from right to left', (tester) async {
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final scale in [1.0, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.phoneLandscape,
          FormFactorPreset.tabletLandscape,
          FormFactorPreset.desktop,
          if (scale == 1) FormFactorPreset.tv,
        ]) {
          final reason = '${preset.name} at $scale';
          await _open(tester, screen, preset, arabic: true);
          expect(tester.takeException(), isNull, reason: reason);
          expect(
            Directionality.of(tester.element(find.byType(Text).first)),
            TextDirection.rtl,
            reason: reason,
          );
          await _downEach(tester, () async {
            expect(tester.takeException(), isNull, reason: reason);
          });
          await tester.pumpWidget(const SizedBox());
        }
      }
    });
  }
}
