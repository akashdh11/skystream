// The head of a season's episodes and its tools (plan 4C, Task 4C-3): Sub and
// Dub, the range and the order, where each stands in every width, and the page
// that uses them.
import 'dart:ui' show BoxHeightStyle, Tristate;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfChip, NfIcons, NfMenuRow;
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/domain/episode_shelf.dart';
import 'package:skystream/features/title/presentation/episode_list.dart'
    show nextEpisodesStop;
import 'package:skystream/features/title/presentation/episode_tools.dart';
import 'package:skystream/features/title/presentation/second_press.dart';

import '../../support/app_golden.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';

const _sub = 'title-kind.subbed', _dub = 'title-kind.dubbed';

/// [count] episodes, the first of them [from], of [kind].
List<Episode> _episodes(
  int count, {
  int from = 1,
  DubStatus kind = DubStatus.none,
}) => [
  for (var number = from; number < from + count; number++)
    Episode(
      name: 'Name $number',
      url: 'https://site.test/${kind.name}/$number',
      season: 1,
      episode: number,
      dubStatus: kind,
    ),
];

/// The tools alone, with a shelf that they change.
class _Tools extends StatefulWidget {
  const _Tools(
    this.episodes, {
    this.range = 0,
    this.isLoading = false,
    this.undo,
    this.canSelect = false,
    this.skipsFillers,
    super.key,
  });

  final List<Episode> episodes;
  final int range;
  final bool isLoading;

  /// What there is to take back.
  final String? undo;

  final bool canSelect;

  /// Whether filler is passed, on a title that has some.
  final bool? skipsFillers;

  @override
  State<_Tools> createState() => _ToolsState();
}

class _ToolsState extends State<_Tools> {
  late int range = widget.range;
  DubStatus? kind;
  bool ascending = true;
  late bool isLoading = widget.isLoading;
  late String? undo = widget.undo;
  late bool? skipsFillers = widget.skipsFillers;
  var undone = 0;
  var isSelecting = false;

  void show(VoidCallback change) => setState(change);

  final _second = SecondPress();

  EpisodeShelf get shelf => EpisodeShelf.of(
    isLoading ? const [] : widget.episodes,
    range: range,
    ascending: ascending,
    kind: kind,
  );

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: EpisodeTools(
      shelf: shelf,
      isLoading: isLoading,
      onRange: (index) => show(() => range = index),
      onKind: (it) => show(() => kind = it),
      onTurn: () => show(() => ascending = !ascending),
      second: _second,
      undo: undo,
      onUndo: () => show(() {
        undone++;
        undo = null;
      }),
      isSelecting: isSelecting,
      onSelect: widget.canSelect
          ? () => show(() => isSelecting = !isSelecting)
          : null,
      skipsFillers: skipsFillers,
      onSkipFillers: skipsFillers == null
          ? null
          : (skips) => show(() => skipsFillers = skips),
    ),
  );
}

Future<_ToolsState> _pump(
  WidgetTester tester,
  _Tools tools, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  double textScale = 1,
  double? width,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await pumpAppScreen(tester, tools, preset: preset, locale: locale);
  if (width != null) await resizeTo(tester, Size(width, 900));
  return tester.state<_ToolsState>(find.byType(_Tools));
}

/// 45 episodes to read and 45 to hear.
final List<Episode> _both = [
  ..._episodes(45, kind: DubStatus.subbed),
  ..._episodes(45, kind: DubStatus.dubbed),
];

String _heading(WidgetTester tester) => find.semantics
    .byPredicate((node) => node.getSemanticsData().headingLevel == 2)
    .evaluate()
    .single
    .getSemanticsData()
    .label;

bool _isLive(WidgetTester tester) => find.semantics
    .byPredicate((node) => node.getSemanticsData().headingLevel == 2)
    .evaluate()
    .single
    .getSemanticsData()
    .flagsCollection
    .isLiveRegion;

void main() {
  setUpAll(loadAppTestFonts);

  group('which tools there are:', () {
    testWidgets('one episode has a head alone', (tester) async {
      await _pump(tester, _Tools(_episodes(1)));
      expect(
        find.textContaining(RegExp(r'^Episodes\s+1$'), findRichText: true),
        findsOneWidget,
      );
      expect(findStop(titleOrderStop), findsNothing);
      expect(findStop(titleRangeStop), findsNothing);
      expect(findStop(_sub), findsNothing);
    });

    testWidgets('twenty have their order, twenty-one a range as well', (
      tester,
    ) async {
      await _pump(tester, _Tools(_episodes(20)));
      expect(findStop(titleOrderStop), findsOneWidget);
      expect(findStop(titleRangeStop), findsNothing);
      await _pump(tester, _Tools(_episodes(21)));
      expect(findStop(titleRangeStop), findsOneWidget);
      expect(find.text('1–20'), findsOneWidget);
    });

    testWidgets('a season that both can be heard and read has Sub and Dub', (
      tester,
    ) async {
      final tools = await _pump(tester, _Tools(_both, range: 2));
      expect(findStop(_sub), findsOneWidget);
      expect(find.text('41–45'), findsOneWidget);
      await tester.tap(findStop(_dub));
      await tester.pump();
      expect(tools.shelf.kind, DubStatus.dubbed);
      expect(find.text('41–45'), findsOneWidget, reason: 'the same range');
    });

    testWidgets('one that is on its way has no count, and keeps its order', (
      tester,
    ) async {
      await _pump(tester, _Tools(_episodes(30), isLoading: true));
      expect(find.textContaining('0', findRichText: true), findsNothing);
      expect(findStop(titleOrderStop), findsOneWidget);
    });
  });

  testWidgets('beside the word stands the number alone, on its line or in one '
      'piece on the next', (tester) async {
    const count = '45';
    for (final (locale, title) in [
      (const Locale('en'), 'Episodes'),
      (const Locale('hi'), 'एपिसोड'),
      (const Locale('kn'), 'ಸಂಚಿಕೆಗಳು'),
      (const Locale('nl'), 'Afleveringen'),
    ]) {
      for (final width in [320.0, 360.0, 411.0, 599.0]) {
        for (final scale in [1.0, 1.5, 2.0]) {
          final at = '$locale, $width dp, x$scale';
          await _pump(
            tester,
            _Tools(_episodes(45)),
            locale: locale,
            textScale: scale,
            width: width,
          );
          final head = tester.renderObject<RenderParagraph>(
            find.textContaining('45', findRichText: true).first,
          );
          final text = head.text.toPlainText();
          expect(text, '$title  $count', reason: at);
          Iterable<double> linesOf(int from, int to) => {
            for (final box in head.getBoxesForSelection(
              TextSelection(baseOffset: from, extentOffset: to),
              boxHeightStyle: BoxHeightStyle.max,
            ))
              box.top.roundToDouble(),
          };
          expect(linesOf(0, title.length), hasLength(1), reason: at);
          expect(
            linesOf(text.length - count.length, text.length),
            hasLength(1),
            reason: at,
          );
        }
      }
    }
  });

  testWidgets('in large text Undo in the count’s place moves nothing under '
      'it, and the heading beside it stays on one line', (tester) async {
    for (final locale in [null, const Locale('hi'), const Locale('kn')]) {
      for (final width in [320.0, 360.0, 411.0]) {
        for (final scale in [1.0, 1.5, 2.0]) {
          final at = '${locale ?? 'en'}, $width dp, x$scale';
          Future<Size> tools(String? undo) async {
            await _pump(
              tester,
              _Tools(_episodes(12), undo: undo),
              locale: locale,
              textScale: scale,
              width: width,
            );
            expect(tester.takeException(), isNull, reason: at);
            return tester.getSize(find.byType(EpisodeTools));
          }

          final before = await tools(null);
          expect(await tools('Undo'), before, reason: at);
          final heading = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.byType(EpisodeTools),
              matching: find.byWidgetPredicate(
                (it) =>
                    it is RichText &&
                    it.text.toPlainText().length > 1 &&
                    !it.text.toPlainText().contains('12'),
              ),
            ),
          );
          expect(heading.didExceedMaxLines, isFalse, reason: at);
          expect(
            heading.size.height,
            lessThan(1.6 * heading.textScaler.scale(20)),
            reason: '$at: one line',
          );
        }
      }
    }
  });

  group('where they stand', () {
    for (final (preset, widths) in [
      (FormFactorPreset.phonePortrait, [320.0, 360.0, 390.0, 599.0]),
      (FormFactorPreset.tabletPortrait, [600.0, 840.0, 1200.0]),
      (FormFactorPreset.desktop, [500.0, 840.0, 1200.0]),
    ]) {
      for (final locale in [null, const Locale('hi'), const Locale('kn')]) {
        for (final scale in [1.0, 2.0]) {
          testWidgets('${preset.name}, ${locale ?? 'en'}, text x$scale', (
            tester,
          ) async {
            for (final width in widths) {
              await _pump(
                tester,
                _Tools(_both),
                preset: preset,
                locale: locale,
                textScale: scale,
                width: width,
              );
              expect(tester.takeException(), isNull, reason: '$width');
              final gutter = tester
                  .getRect(find.textContaining('45', findRichText: true).first)
                  .left;
              final order = tester.getRect(findStop(titleOrderStop));
              final head = tester.getRect(
                find.textContaining('45', findRichText: true).first,
              );
              final pill = tester.getRect(findStop(titleRangeStop));
              final tabs = tester
                  .getRect(findStop(_sub))
                  .expandToInclude(tester.getRect(findStop(_dub)));
              // The order ends the heading's line, wherever the others are.
              expect(order.right, closeTo(width - gutter + 4, .1));
              expect(order.top, lessThan(head.bottom), reason: '$width');
              for (final (what, tool) in [('tabs', tabs), ('pill', pill)]) {
                expect(
                  tool.left,
                  greaterThanOrEqualTo(gutter - .1),
                  reason: '$what at $width',
                );
                expect(
                  tool.right,
                  lessThanOrEqualTo(order.left + .1),
                  reason: '$what at $width',
                );
                expect(
                  tool.overlaps(head),
                  isFalse,
                  reason: '$what on the heading at $width',
                );
              }
              expect(tabs.overlaps(pill), isFalse, reason: '$width');
              if (scale > 1) continue;
              final isOneLine = (pill.center.dy - order.center.dy).abs() < 1;
              // The Hindi word is short enough for one line on less.
              final least = locale?.languageCode == 'hi' ? 500 : 599;
              expect(isOneLine, width >= least, reason: '$width');
              // Side by side, where they have room to be.
              if (tabs.width + 8 + pill.width <= order.left - gutter - 8) {
                expect(tabs.center.dy, closeTo(pill.center.dy, .1));
              }
            }
          });
        }
      }
    }

    testWidgets('from right to left it is the mirror image, and a range keeps '
        'its direction', (tester) async {
      await _pump(tester, _Tools(_both), width: 390);
      final pill = tester.getRect(findStop(titleRangeStop));
      final order = tester.getRect(findStop(titleOrderStop));
      await _pump(
        tester,
        _Tools(_both),
        locale: const Locale('ar'),
        width: 390,
      );
      expect(
        tester.getRect(findStop(titleOrderStop)).left,
        closeTo(390 - order.right, .1),
      );
      expect(tester.getRect(findStop(titleRangeStop)).top, pill.top);
      expect(find.text('\u20681–20\u2069'), findsOneWidget);
    });
  });

  group('the range', () {
    testWidgets('opens the list at the open one, and a pick shows it', (
      tester,
    ) async {
      final tools = await _pump(
        tester,
        _Tools(_episodes(1200), range: 41),
        preset: FormFactorPreset.desktop,
      );
      expect(find.text('821–840'), findsOneWidget);
      await tester.tap(findStop(titleRangeStop));
      await tester.pumpAndSettle();
      expect(find.text('Episodes'), findsOneWidget, reason: 'its title');
      expect(find.widgetWithText(NfMenuRow, '821–840'), findsOneWidget);
      expect(find.byType(NfMenuRow).evaluate().length, lessThan(30));
      expectFocus('picker.41');
      await tester.tap(find.widgetWithText(NfMenuRow, '841–860'));
      await tester.pumpAndSettle();
      expect(tools.range, 42);
      expect(find.text('841–860'), findsOneWidget);
    });

    testWidgets('of episodes that begin at 62 is called by their numbers, and '
        'a last one alone by its own', (tester) async {
      final tools = await _pump(tester, _Tools(_episodes(21, from: 62)));
      expect(find.text('62–81'), findsOneWidget);
      await tester.tap(findStop(titleRangeStop));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NfMenuRow, '82'));
      await tester.pumpAndSettle();
      expect(tools.range, 1);
      expect(find.text('82'), findsOneWidget);
    });

    testWidgets('left as it was changes nothing, and the focus is on the pill '
        'again', (tester) async {
      final tools = await _pump(
        tester,
        _Tools(_episodes(100)),
        preset: FormFactorPreset.desktop,
      );
      await tabTo(tester, titleRangeStop);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus('picker.0');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(tools.range, 0);
      expectFocus(titleRangeStop);
    });
  });

  testWidgets('the order says which way it is, and a press turns it', (
    tester,
  ) async {
    final tools = await _pump(tester, _Tools(_episodes(8)));
    expect(find.byIcon(NfIcons.sortAscending), findsOneWidget);
    expect(find.byMaterialTooltip('Sort episodes, ascending'), findsOneWidget);
    await tester.tap(findStop(titleOrderStop));
    await tester.pump();
    expect(tools.ascending, isFalse);
    expect(find.byIcon(NfIcons.sortDescending), findsOneWidget);
    expect(find.byMaterialTooltip('Sort episodes, descending'), findsOneWidget);
  });

  group('on a title with filler episodes', () {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      testWidgets(
        'the button that selects is a menu in the same place, with the '
        'switch in it, ${preset.name}',
        (tester) async {
          await _pump(
            tester,
            _Tools(_episodes(8), canSelect: true),
            preset: preset,
          );
          final place = tester.getRect(findStop(titleSelectStop));
          final tools = await _pump(
            tester,
            _Tools(
              _episodes(8),
              key: UniqueKey(),
              canSelect: true,
              skipsFillers: false,
            ),
            preset: preset,
          );
          expect(tester.getRect(findStop(titleSelectStop)), place);
          // A TV shows no tooltip to find it by.
          expect(find.byIcon(NfIcons.filter), findsOneWidget);
          // The title's own button above is called "More options" as well.
          expect(
            find.bySemanticsLabel('More options\nEpisodes'),
            findsOneWidget,
          );

          await tabTo(tester, titleSelectStop);
          await press(tester, 'O');
          await tester.pumpAndSettle();
          expect(find.text('Skip filler episodes'), findsOneWidget);
          expect(find.text('Filler and recaps'), findsOneWidget);
          await press(tester, 'DO');
          await tester.pumpAndSettle();
          expect(tools.skipsFillers, isTrue);
          expect(find.text('Filler and recaps'), findsOneWidget);
          await press(tester, 'O');
          await tester.pumpAndSettle();
          expect(tools.skipsFillers, isFalse);

          // Back closes it, and the focus is on the button again.
          await press(tester, 'B');
          await tester.pumpAndSettle();
          expect(find.text('Filler and recaps'), findsNothing);
          expect(tools.isSelecting, isFalse);
          expectFocus(titleSelectStop);
        },
      );
    }

    testWidgets('it begins to select from there, and the button ends that', (
      tester,
    ) async {
      final tools = await _pump(
        tester,
        _Tools(_episodes(8), canSelect: true, skipsFillers: true),
      );
      await tester.tap(findStop(titleSelectStop));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select episodes'));
      await tester.pumpAndSettle();
      expect(tools.isSelecting, isTrue);
      expect(find.byMaterialTooltip('Stop selecting'), findsOneWidget);
      await tester.tap(findStop(titleSelectStop));
      await tester.pumpAndSettle();
      expect(tools.isSelecting, isFalse);
      expect(find.byMaterialTooltip('More options'), findsOneWidget);
    });
  });

  testWidgets('the arrow keys go through all of them in one row', (
    tester,
  ) async {
    await _pump(tester, _Tools(_both), preset: FormFactorPreset.desktop);
    await tabTo(tester, _sub);
    for (final (key, stop) in [
      ('R', _dub),
      ('R', titleRangeStop),
      ('R', titleOrderStop),
      ('R', titleOrderStop),
      ('L', titleRangeStop),
      // Back into a switch is to the one that is on.
      ('L', _sub),
    ]) {
      await press(tester, key);
      expectFocus(stop);
    }
  });

  group('Undo', () {
    const what = 'Undo: 3 episodes marked as watched';

    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      for (final locale in [null, const Locale('ar')]) {
        testWidgets('stands beside the heading in the place of the count, '
            '${preset.name}, ${locale ?? 'en'}', (tester) async {
          final tools = await _pump(
            tester,
            _Tools(_both),
            preset: preset,
            locale: locale,
          );
          final stops = [_sub, titleRangeStop, titleOrderStop];
          final before = [for (final it in stops) tester.getRect(findStop(it))];
          final size = tester.getSize(find.byType(EpisodeTools));
          tools.show(() => tools.undo = what);
          await tester.pumpAndSettle();
          final undo = tester.getRect(findStop(titleUndoStop));
          expect([
            for (final it in stops) tester.getRect(findStop(it)),
          ], before);
          expect(tester.getSize(find.byType(EpisodeTools)), size);
          for (final other in before) {
            expect(undo.overlaps(other), isFalse);
          }
          await tester.tap(findStop(titleUndoStop));
          await tester.pumpAndSettle();
          expect(tools.undone, 1);
          expect(findStop(titleUndoStop), findsNothing);
        });
      }
    }

    testWidgets('says what it takes back, and the heading is what it was', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        final tools = await _pump(tester, _Tools(_both));
        final heading = _heading(tester);
        tools.show(() => tools.undo = what);
        await tester.pump();
        expect(_heading(tester), heading);
        expect(_isLive(tester), isFalse, reason: 'the toast has said it');
        expect(find.bySemanticsLabel(what), findsOneWidget);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('is the first for the keys, and when it goes the focus is on '
        'the next', (tester) async {
      await _pump(
        tester,
        _Tools(_both, undo: what),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'D');
      expectFocus(titleUndoStop);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(findStop(titleUndoStop), findsNothing);
      expectFocus(_sub);
    });
  });

  testWidgets('a long season has its number as the language writes it, to be '
      'seen and to be heard', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      for (final (locale, count) in [
        (const Locale('en'), '1,200'),
        (const Locale('de'), '1.200'),
        (const Locale('hi'), '1,200'),
      ]) {
        await _pump(tester, _Tools(_episodes(1200)), locale: locale);
        final head = find.textContaining(count, findRichText: true);
        expect(head, findsOneWidget, reason: '$locale');
        expect(_heading(tester), contains(count), reason: '$locale');
      }
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('a screen reader hears the range and the count as one heading, '
      'again once they are others, and each tool by what it does', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      final tools = await _pump(tester, _Tools(_both));
      expect(_heading(tester), 'Episodes 1 to 20, 45 Episodes');
      expect(_isLive(tester), isFalse);
      expect(
        find.bySemanticsLabel('Episodes 1 to 20, change range'),
        findsOneWidget,
      );
      final sub = tester.getSemantics(find.text('Sub')).getSemanticsData();
      expect(sub.flagsCollection.isSelected, Tristate.isTrue);
      tools.show(() => tools.ascending = false);
      await tester.pump();
      expect(_isLive(tester), isFalse, reason: 'the order changes no episode');
      tools.show(() => tools.range = 2);
      await tester.pump();
      expect(_heading(tester), 'Episodes 41 to 45, 45 Episodes');
      expect(_isLive(tester), isTrue);
      tools.show(() => tools.isLoading = true);
      await tester.pump();
      expect(_heading(tester), 'Episodes');
      expect(_isLive(tester), isFalse);
      tools.show(() => tools.isLoading = false);
      await tester.pump();
      expect(_isLive(tester), isTrue);
    } finally {
      semantics.dispose();
    }
  });

  group('on the page', () {
    LoadedTitle anime({int subs = 45, int dubs = 45}) => skyLoaded(
      type: MultimediaContentType.anime,
      episodes: [
        ..._episodes(subs, kind: DubStatus.subbed),
        ..._episodes(dubs, kind: DubStatus.dubbed),
      ],
    );

    testWidgets('a range, a kind and the order change the cards, and only '
        'another episode goes to the top', (tester) async {
      final page = await openTitle(tester, anime());
      await page.land();
      await tester.pumpAndSettle();
      final position = tester
          .state<ScrollableState>(
            find
                .byWidgetPredicate(
                  (it) =>
                      it is Scrollable &&
                      it.axisDirection == AxisDirection.down,
                )
                .first,
          )
          .position;
      position.jumpTo(
        position.pixels +
            tester.getRect(findStop(titleRangeStop, skipOffstage: false)).top -
            300,
      );
      await tester.pump();
      final before = position.pixels;
      await tester.tap(findStop(titleOrderStop));
      await tester.pumpAndSettle();
      expect(position.pixels, before);
      expect(findStop('title-episode-1-20'), findsOneWidget);
      await tester.tap(findStop(titleOrderStop));
      await tester.tap(findStop(_dub));
      await tester.pumpAndSettle();
      expect(position.pixels, before, reason: 'its head is in view');
      await tester.tap(findStop(titleRangeStop));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NfMenuRow, '21–40'));
      await tester.pumpAndSettle();
      expect(findStop('title-episode-1-21'), findsOneWidget);
      expect(findStop('title-episode-1-1'), findsNothing);
    });

    testWidgets('a kind of fewer than twenty has no range, and the focus stays '
        'on the switch', (tester) async {
      final page = await openTitle(
        tester,
        anime(dubs: 12),
        preset: FormFactorPreset.desktop,
      );
      await page.land();
      await tester.pumpAndSettle();
      await tabTo(tester, _sub, max: 40);
      await press(tester, 'R O');
      await tester.pumpAndSettle();
      expect(findStop(titleRangeStop), findsNothing);
      expectFocus(_dub);
      await press(tester, 'L O');
      await tester.pumpAndSettle();
      expect(find.text('1–20'), findsOneWidget);
      expectFocus(_sub);
    });

    testWidgets('the way on is the full row on a phone and as wide as its '
        'words elsewhere, and goes back once the order is turned', (
      tester,
    ) async {
      for (final (preset, isFull) in [
        (FormFactorPreset.phonePortrait, true),
        (FormFactorPreset.tabletPortrait, false),
      ]) {
        final page = await openTitle(
          tester,
          skyLoaded(episodes: _episodes(45)),
          preset: preset,
        );
        await page.land();
        await tester.pumpAndSettle();
        final list = find
            .byWidgetPredicate(
              (it) =>
                  it is Scrollable && it.axisDirection == AxisDirection.down,
            )
            .first;
        await tester.scrollUntilVisible(
          findStop(nextEpisodesStop),
          300,
          scrollable: list,
        );
        await tester.pump();
        final way = tester.getRect(findStop(nextEpisodesStop));
        final window = preset.logicalSize.width;
        expect(
          way.width,
          isFull ? closeTo(window - 40, .1) : lessThan(window / 2),
        );
        await tester.tap(findStop(nextEpisodesStop));
        await tester.pumpAndSettle();
        await tester.tap(findStop(titleOrderStop));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          findStop(nextEpisodesStop),
          300,
          scrollable: list,
        );
        expect(find.text('Episodes 1–20'), findsOneWidget);
        // The order holds for every title: the next page has it as it was.
        final position = tester.state<ScrollableState>(list).position;
        position.jumpTo(
          position.pixels +
              tester
                  .getRect(findStop(titleOrderStop, skipOffstage: false))
                  .top -
              300,
        );
        await tester.pump();
        await tester.tap(findStop(titleOrderStop));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('the chips say what the provider calls its seasons', (
      tester,
    ) async {
      final loaded = skyLoaded(
        type: MultimediaContentType.series,
        episodes: [
          ...episodesAt('https://site.test', 3),
          ...episodesAt('https://site.test', 3, season: 2),
        ],
      );
      final page = await openTitle(tester, loaded);
      await page.land(
        LoadedTitle(
          loaded.item.copyWith(
            seasonNames: const [
              SeasonName(season: 1, name: 'Floodline', displaySeason: 1),
              SeasonName(season: 2, name: 'The Ridge'),
            ],
          ),
          loaded.origin,
        ),
      );
      expect(
        tester.widgetList<NfChip>(find.byType(NfChip)).map((it) => it.label),
        ['Season 1: Floodline', 'The Ridge'],
      );
    });
  });
}
