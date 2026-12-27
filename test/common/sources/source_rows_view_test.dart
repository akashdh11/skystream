// Plan 4A (Task 4A-3a, 4A-R2): a link as a row of the player's Sources tab: its
// name and one quiet line, its inks, how high it is, that it fits everybody,
// and what a change of it costs. How the list round the rows keeps still is
// held_list_test's to show; here a note comes and goes on real ones.
import 'dart:ui' show Tristate;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfColors, NfContext, NfIcons, NfInteractionState, NfSpinner;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press;
import 'package:skystream/common/sources/source_labels.dart';
import 'package:skystream/common/sources/source_row_face.dart';
import 'package:skystream/common/widgets/quiet_row.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/app_golden.dart';
import '../../support/own_way.dart' show expectOwnWay;
import 'source_list_support.dart';

/// A link as the player gives it.
SourceRow _source(
  int id, {
  String? title,
  String? provider = 'Heron',
  SourceReach reach = SourceReach.reachable,
  String? reason,
  String? note,
  bool playing = false,
  bool unplayable = false,
}) => SourceRow(
  id: id,
  title: title ?? 'Source $id',
  provider: provider,
  height: 1080,
  reach: reach,
  reason: reason,
  note: note,
  playing: playing,
  unplayable: unplayable,
);

/// The sources from [from] to [to], both of them there, but [other] in place of
/// the one with its number.
List<SourceRow> _sources(int from, int to, {SourceRow? other}) => [
  for (var id = from; id <= to; id++) id == other?.id ? other! : _source(id),
];

ListPage _tab(
  List<SourceRow> rows, {
  int? entry,
  bool busy = false,
  double? width,
}) => ListPage(
  look: SourceLook.rows,
  sections: tab(rows),
  entry: entry,
  busy: busy,
  width: width,
);

/// Every text of the row of the link [id], as it is drawn.
Finder _textsOf(int id) =>
    find.descendant(of: tileOf(id), matching: find.byType(Text));

/// The name of the link [id], as it is drawn.
Text _nameOf(WidgetTester tester, int id) => tester
    .widgetList<Text>(_textsOf(id))
    .singleWhere((text) => text.data != null);

/// What fills the row of the link [id].
Color? _fillOf(WidgetTester tester, int id) => tester
    .widgetList<DecoratedBox>(
      find.descendant(of: tileOf(id), matching: find.byType(DecoratedBox)),
    )
    .map((box) => box.decoration)
    .whereType<ShapeDecoration>()
    .single
    .color;

/// What stands at the end of the row of the link [id]. Null for nothing.
Icon? _signOf(WidgetTester tester, int id) => tester
    .widgetList<Icon>(
      find.descendant(of: tileOf(id), matching: find.byType(Icon)),
    )
    .singleOrNull;

/// The links whose rows are built while [act] runs, one for each time.
Future<List<int>> _built(Future<void> Function() act) async {
  final built = <int>[];
  debugOnRebuildDirtyWidget = (element, _) {
    if (element.widget case final SourceRowTile tile) built.add(tile.row.id);
  };
  try {
    await act();
  } finally {
    debugOnRebuildDirtyWidget = null;
  }
  return built;
}

SourceRow _checking(int id) => _source(id, reach: SourceReach.checking);

void main() {
  setUpAll(loadAppTestFonts);
  const colors = NfColors();
  const phone = FormFactorPreset.phonePortrait;

  testWidgets('a row says what the link is, and in one line what people choose '
      'by, who found it, and the rest', (tester) async {
    await pumpPage(
      tester,
      _tab(const [
        SourceRow(
          id: 1,
          title: 'The.Saltmarsh.S01E01.2160p',
          provider: 'Heron',
          detail: 'Low orbit',
          height: 2160,
          bytes: 8 * 1024 * 1024 * 1024,
          seeders: 210,
          language: 'Hindi',
          tags: {SourceTag.hdr, SourceTag.torrent, SourceTag.cached},
          system: 'Stremio',
          reach: SourceReach.unseekable,
          note: 'Trying…',
          playing: true,
        ),
        SourceRow(id: 2, title: 'Heron 4K', provider: 'Heron', opensApp: true),
        SourceRow(id: 3, title: 'Heron'),
      ]),
      preset: phone,
    );
    expect(_nameOf(tester, 1).data, nameInParts('The.Saltmarsh.S01E01.2160p'));
    expect(factsOf(tester, 1), [
      '4K',
      'HDR',
      'Torrent',
      'Cached',
      '8 GB',
      "Can't seek",
      'Heron',
      'Stremio',
      '210 seeders',
      'Hindi',
      'Trying…',
      'Low orbit',
    ]);
    expect(
      [
        for (final id in [1, 2, 3]) isTicked(id),
      ],
      [true, false, false],
    );
    // Its title says who found it.
    expect(_nameOf(tester, 2).data, 'Heron 4K');
    expect(factsOf(tester, 2), ['Opens app']);
    expect(factsOf(tester, 3), isEmpty, reason: 'nothing is known of it');
  });

  testWidgets('a check that found the link is a dot, what matters has a word, '
      'and what helps nobody to choose has none', (tester) async {
    for (final (reach, dot, facts) in [
      (SourceReach.notChecked, null, ['1080p', 'Heron']),
      (SourceReach.checking, null, ['1080p', 'Heron', 'Checking…']),
      (SourceReach.reachable, colors.success, ['1080p', 'Heron']),
      (SourceReach.unseekable, null, ['1080p', "Can't seek", 'Heron']),
      (SourceReach.unreachable, null, ['1080p', 'Heron']),
      (SourceReach.notVideo, null, ['Not a video', '1080p', 'Heron']),
    ]) {
      await pumpPage(tester, _tab([_source(1, reach: reach)]), preset: phone);
      expect(dotOf(tester, 1), dot, reason: reach.name);
      expect(factsOf(tester, 1), facts, reason: reach.name);
    }
  });

  testWidgets('a check on its way turns nothing over the film', (tester) async {
    for (final preset in [
      phone,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      await pumpPage(
        tester,
        _tab([for (var id = 1; id <= 4; id++) _checking(id)]),
        preset: preset,
      );
      await tester.pumpAndSettle();
      expect(find.byType(NfSpinner), findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse, reason: 'at rest');
    }
  });

  group('the inks', () {
    testWidgets('the one that is on now lies on grey and has a tick; one that '
        "can't be used is set back, and says why in danger", (tester) async {
      await pumpPage(
        tester,
        _tab([
          _source(1, playing: true, note: 'Trying…'),
          _source(2, unplayable: true, note: 'Blocked (403)'),
          _source(3, reason: 'Blocked (403)', note: 'Trying…'),
          _source(4, unplayable: true),
          _source(5, reach: SourceReach.notVideo),
          _source(6),
        ]),
        preset: phone,
      );
      expect(_fillOf(tester, 1), colors.surface4);
      expect(_signOf(tester, 1)!.icon, NfIcons.check);
      expect(_signOf(tester, 1)!.color, colors.text1);
      expect(_nameOf(tester, 1).style!.color, colors.text1);
      expect(factInksOf(tester, 1), {
        '1080p': colors.text1,
        'Heron': colors.text2,
        'Trying…': colors.text2,
      });

      for (final (id, facts) in [
        (2, ['Blocked (403)', '1080p', 'Heron']),
        // A reason says more than a note, which follows.
        (3, ['Blocked (403)', '1080p', 'Heron', 'Trying…']),
        (4, ['Unplayable', '1080p', 'Heron']),
        (5, ['Not a video', '1080p', 'Heron']),
      ]) {
        expect(_fillOf(tester, id), isNull);
        expect(_signOf(tester, id), isNull);
        expect(_nameOf(tester, id).style!.color, colors.text2);
        expect(factInksOf(tester, id), {
          for (final (i, fact) in facts.indexed)
            fact: i == 0 ? colors.dangerText : colors.text3,
        });
      }
      expect(_nameOf(tester, 6).style!.color, colors.text1);
      expect(factInksOf(tester, 6), {
        '1080p': colors.text1,
        'Heron': colors.text2,
      });
      // A layer of its own, over the film, on every frame.
      expect(
        find.descendant(
          of: find.byType(SourceRowTile),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
    });

    testWidgets("a TV's focus writes the whole row for its white fill", (
      tester,
    ) async {
      await pumpPage(
        tester,
        _tab([
          _source(1, playing: true),
          _source(2, unplayable: true, note: 'Blocked (403)'),
        ], entry: 1),
      );
      expectFocus('links.1');
      expect(_fillOf(tester, 1), colors.text1);
      expect(_nameOf(tester, 1).style!.color, colors.onWhite1);
      expect(factInksOf(tester, 1), {
        '1080p': colors.onWhite1,
        'Heron': colors.onWhite2,
      });
      expect(_signOf(tester, 1)!.color, colors.onWhite1);
      // The usual green can't be seen on white.
      final dot = dotOf(tester, 1)!;
      expect(dot, isNot(colors.success));
      expect(
        (colors.text1.computeLuminance() + .05) /
            (dot.computeLuminance() + .05),
        greaterThan(4.5),
      );
      expect(_fillOf(tester, 2), isNull);

      await press(tester, 'D');
      await tester.pumpAndSettle();
      expectFocus('links.2');
      expect(_fillOf(tester, 1), colors.surface4, reason: 'still on');
      expect(dotOf(tester, 1), colors.success);
      expect(_fillOf(tester, 2), colors.text1);
      expect(_nameOf(tester, 2).style!.color, colors.onWhite2);
      expect(factInksOf(tester, 2), {
        'Blocked (403)': colors.dangerOnWhite,
        '1080p': colors.onWhite2,
        'Heron': colors.onWhite2,
      });
    });
  });

  for (final (preset, name, line) in const [
    (FormFactorPreset.phonePortrait, 20.0, 18.0),
    (FormFactorPreset.tabletPortrait, 20.0, 18.0),
    (FormFactorPreset.desktop, 20.0, 18.0),
    (FormFactorPreset.tv, 18.0, 17.0),
  ]) {
    testWidgets("rows are as high as the drawings' on $preset, and higher by a "
        'line for each more', (tester) async {
      final long = List.filled(12, 'Saltmarsh').join(' ');
      await pumpPage(
        tester,
        _tab([
          _source(1),
          _source(2, title: long),
          _source(3, note: long),
          _source(4, title: long, unplayable: true, note: long),
        ], width: 360),
        preset: preset,
      );
      for (final (id, names, lines) in const [
        (1, 1, 1),
        (2, 2, 1),
        (3, 1, 2),
        (4, 2, 2),
      ]) {
        expect(
          tester.getSize(tileOf(id)).height,
          moreOrLessEquals(16 + names * name + 2 + lines * line),
          reason: 'row $id',
        );
      }
    });
  }

  testWidgets('a list that asks how high a row will be is told right', (
    tester,
  ) async {
    final long = List.filled(9, 'Saltmarsh').join(' ');
    final rows = [
      _source(1, title: long, playing: true),
      _source(2, title: long, reason: long),
      _source(3, title: long, note: long),
      _source(4, reach: SourceReach.unseekable),
      const SourceRow(id: 5, title: 'One'),
    ];
    for (final preset in [
      phone,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        for (final whileOpening in [false, true]) {
          final said = <int, double>{};
          await pumpAppScreen(
            tester,
            Builder(
              builder: (context) {
                final look = QuietRowLook(context.nf);
                final labels = SourceLabels(AppLocalizations.of(context)!);
                return OverflowBox(
                  maxHeight: double.infinity,
                  alignment: AlignmentDirectional.topStart,
                  child: SizedBox(
                    width: 320,
                    child: Column(
                      children: [
                        for (final row in rows)
                          Builder(
                            key: ValueKey(row.id),
                            builder: (context) {
                              said[row.id] = SourceRowFace.heightOf(
                                context,
                                row,
                                look: look,
                                labels: labels,
                                width: 320,
                                whileOpening: whileOpening,
                              );
                              return SourceRowFace(
                                row,
                                look: look,
                                labels: labels,
                                state: const NfInteractionState(),
                                whileOpening: whileOpening,
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
            preset: preset,
            around: (navigator) => Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: navigator,
              ),
            ),
          );
          for (final row in rows) {
            expect(
              tester.getSize(find.byKey(ValueKey(row.id))).height,
              moreOrLessEquals(said[row.id]!, epsilon: .01),
              reason: '${row.id}, $preset, $scale, while opening $whileOpening',
            );
          }
        }
      }
    }
  });

  testWidgets(
    'a note that takes a line comes, changes and goes on the row with '
    'the focus and on the one over it, and that row stays where it is',
    (tester) async {
      const trying =
          'The server has not answered yet, so the next one is asked';
      const blocked =
          'The server refused it (403), as it does for this country';
      for (final preset in [FormFactorPreset.tv, FormFactorPreset.desktop]) {
        final page = await pumpPage(
          tester,
          _tab(_sources(1, 40), entry: 20, width: 360),
          preset: preset,
        );
        // On a desktop the first key shows the focus.
        if (preset == FormFactorPreset.desktop) await press(tester, 'D U');
        await tester.pumpAndSettle();
        expectFocus('links.20');
        final at = tester.getRect(tileOf(20));
        final over = tester.getRect(tileOf(19));
        final line = preset == FormFactorPreset.tv ? 17.0 : 18.0;

        for (final (note, unplayable) in const [
          (trying, false),
          (blocked, true),
          (null, false),
        ]) {
          await change(
            tester,
            page,
            () => page.sections = tab(
              _sources(
                1,
                40,
                other: _source(20, note: note, unplayable: unplayable),
              ),
            ),
          );
          expectFocus('links.20');
          final now = tester.getRect(tileOf(20));
          expect(now.top, moreOrLessEquals(at.top), reason: 'note $note');
          expect(
            now.height,
            moreOrLessEquals(at.height + (note == null ? 0 : line)),
          );
          if (note != null) expect(factsOf(tester, 20), contains(note));
          await change(
            tester,
            page,
            () => page.sections = tab(
              _sources(1, 40, other: _source(19, note: note)),
            ),
          );
          expect(tester.getRect(tileOf(20)), rectMoreOrLessEquals(at));
          final above = tester.getRect(tileOf(19));
          expect(
            above.bottom,
            moreOrLessEquals(over.bottom),
            reason: 'it grows upwards',
          );
          expect(
            above.height,
            moreOrLessEquals(over.height + (note == null ? 0 : line)),
          );
        }
      }
    },
  );

  testWidgets('it opens with its entry in the middle, and the focus is there '
      'only where it is asked for', (tester) async {
    for (final autofocus in [true, false]) {
      await pumpPage(
        tester,
        ListPage(
          look: SourceLook.rows,
          sections: tab(_sources(1, 60)),
          entry: 30,
          autofocus: autofocus,
        ),
        preset: phone,
      );
      expect(
        tester.getCenter(tileOf(30)).dy,
        moreOrLessEquals(viewOf(tester).center.dy, epsilon: 2),
      );
      expect(
        FocusManager.instance.primaryFocus?.context
                ?.findAncestorWidgetOfExactType<SourceRowTile>()
                ?.row
                .id ==
            30,
        autofocus,
      );
    }
  });

  testWidgets('OK, a tap and a click pick the row, and none does while a pick '
      'is being worked on', (tester) async {
    final page = await pumpPage(
      tester,
      _tab(_sources(1, 5), entry: 2, busy: true),
    );
    await press(tester, 'O');
    await tester.tap(tileOf(3));
    await tester.pump();
    expect(page.picks, isEmpty);
    await change(tester, page, () => page.busy = false);
    expectFocus('links.2');
    await press(tester, 'O');
    await tester.tap(tileOf(3));
    await tester.pump();
    expect(page.picks, [2, 3]);
  });

  group('for everybody', () {
    testWidgets('a row runs from right to left where people read so', (
      tester,
    ) async {
      await pumpPage(
        tester,
        _tab([_source(1, title: 'مصدر', playing: true)]),
        preset: phone,
        locale: const Locale('ar'),
      );
      final row = tester.getRect(tileOf(1));
      final name = tester.getRect(find.text('مصدر'));
      final line = tester.getRect(
        find.byWidgetPredicate((w) => w is Text && w.textSpan != null),
      );
      final tick = tester.getRect(
        find.descendant(of: tileOf(1), matching: find.byType(Icon)),
      );
      expect(row.right - name.right, 10);
      expect(tick.left - row.left, 10);
      // The dot, and the facts after it.
      expect(row.right - line.right, 10 + 6 + 7);
      expect(line.left, greaterThan(tick.right));
    });

    testWidgets(
      'a link is cut at its own end there, and each fact is read in its own '
      'direction',
      (tester) async {
        final long = List.filled(12, 'Harbour').join(' ');
        await pumpPage(
          tester,
          _tab([_source(1, title: long, provider: 'Heron', note: 'ملاحظة')]),
          preset: phone,
          locale: const Locale('ar'),
        );
        expectOwnWay(tester, 'Harbour');
        final line = tester
            .widgetList<Text>(_textsOf(1))
            .singleWhere((text) => text.textSpan != null);
        expect(
          line.textDirection,
          isNull,
          reason:
              'they follow each other in the '
              "page's",
        );
        final words = line.textSpan!.toPlainText();
        expect(words, contains('\u2068Heron\u2069'));
        expect(words, endsWith(' ملاحظة'), reason: 'the words of the page');
      },
    );

    testWidgets('at twice the text size, 372 wide, all of it is there and '
        'inside the row, whatever its length', (tester) async {
      final long = List.filled(30, 'Saltmarsh').join(' ');
      for (final preset in [phone, FormFactorPreset.tv]) {
        await pumpPage(
          tester,
          _tab([
            _source(1, title: long, provider: '$long Heron', note: long),
            const SourceRow(
              id: 2,
              title: 'One',
              height: 2160,
              bytes: 700 * 1024 * 1024,
              seeders: 1210,
              language: 'Português (Brasil), legendado em português',
              reach: SourceReach.unseekable,
              playing: true,
              unplayable: true,
            ),
          ], width: 372),
          preset: preset,
          scale: 2,
        );
        expect(tester.takeException(), isNull);
        for (final id in [1, 2]) {
          final row = tester.getRect(tileOf(id));
          for (final element in _textsOf(id).evaluate()) {
            final text = element.widget as Text;
            final box = tester.getRect(find.byWidget(text));
            expect(
              box.left >= row.left && box.right <= row.right,
              isTrue,
              reason: '${text.data ?? text.textSpan} on $preset',
            );
          }
        }
        // Each on more lines than at the normal size.
        RenderParagraph paragraph(int index) => tester
            .renderObjectList<RenderParagraph>(
              find.descendant(
                of: _textsOf(1).at(index),
                matching: find.byType(RichText),
              ),
            )
            .single;
        final title = paragraph(0), line = paragraph(1);
        for (final (text, style) in [
          (title, _nameOf(tester, 1).style!),
          (line, tester.widget<Text>(_textsOf(1).at(1)).style!),
        ]) {
          expect(text.didExceedMaxLines, isTrue);
          expect(
            text.size.height,
            moreOrLessEquals(
              text.maxLines! *
                  text.textScaler.scale(style.fontSize!) *
                  style.height!,
              epsilon: 1,
            ),
          );
          expect(text.maxLines, greaterThan(2));
        }
      }
    });

    testWidgets('a screen reader hears a row as one button and one sentence, '
        'and which one is on', (tester) async {
      await pumpPage(
        tester,
        _tab([_source(1, playing: true, note: 'Trying…'), _source(2)]),
        preset: phone,
      );
      final heard = [
        for (final node in tester.semantics.simulatedAccessibilityTraversal())
          if (node.getSemanticsData() case final data
              when data.label.startsWith('Source '))
            (
              data.label,
              data.flagsCollection.isButton,
              data.hasAction(SemanticsAction.tap),
              data.flagsCollection.isSelected,
            ),
      ];
      expect(heard, [
        (
          'Source 1, Heron, Trying…, 1080p, Now playing, Reachable',
          true,
          true,
          Tristate.isTrue,
        ),
        ('Source 2, Heron, 1080p, Reachable', true, true, Tristate.isFalse),
      ]);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });
  });

  testWidgets('of three hundred rows only those near the screen are built, and '
      'a change builds the row that changed', (tester) async {
    late ListPageState page;
    final built = await _built(() async {
      page = await pumpPage(tester, _tab(_sources(1, 300), entry: 150));
    });
    expect(built, hasLength(lessThan(25)));
    expect(built.toSet(), hasLength(built.length), reason: 'each once');
    expect(
      await _built(
        () => change(
          tester,
          page,
          () => page.sections = tab(
            _sources(1, 300, other: _source(151, note: 'Trying…')),
          ),
        ),
      ),
      [151],
    );
    // The same again, one that went far over it, and something over them all.
    for (final act in <VoidCallback>[
      () => page.sections = tab(
        _sources(1, 300, other: _source(151, note: 'Trying…')),
      ),
      () => page.sections = tab(
        _sources(2, 300, other: _source(151, note: 'Trying…')),
      ),
      () => page.leading = const [Text('Nothing matched')],
    ]) {
      final there = {
        for (final tile in tester.widgetList<SourceRowTile>(
          find.byType(SourceRowTile, skipOffstage: false),
        ))
          tile.row.id,
      };
      // One that goes brings one in at the end, and that is all.
      final again = await _built(() => change(tester, page, act));
      expect(again, hasLength(lessThan(2)));
      expect(again, everyElement(isNot(isIn(there))));
    }
  });

  test('what only the cards have is refused', () {
    void pick(SourceRow _) {}
    expect(
      () => SourceList(
        id: 'links',
        look: SourceLook.rows,
        sections: const [],
        onPick: pick,
        waiting: true,
      ),
      throwsAssertionError,
    );
    expect(
      () => SourceList(
        id: 'links',
        look: SourceLook.rows,
        sections: const [],
        onPick: pick,
        onDownload: pick,
      ),
      throwsAssertionError,
    );
  });
}
