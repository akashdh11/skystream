import 'dart:math' as math;

import 'package:flutter/gestures.dart'
    show GestureBinding, PointerAddedEvent, PointerDeviceKind;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart'
    show RenderParagraph, RenderSliverMultiBoxAdaptor;
import 'package:flutter/semantics.dart'
    show DebugSemanticsDumpOrder, SemanticsNode;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusGroup,
        FocusGroupKind,
        FocusStop,
        NfCardBadge,
        NfCardBadgeTone,
        NfContext,
        NfMotion,
        RevealPolicy,
        nfCaps;
import 'package:nightfall/src/kit/cards/nf_caption_lines.dart';
import 'package:nightfall/src/kit/cards/nf_card.dart';
import 'package:nightfall/src/kit/cards/nf_rail.dart';
import 'package:nightfall/src/kit/cards/nf_section_header.dart'
    show NfAction, NfSectionHeader;
import 'package:nightfall/src/kit/controls/nf_button.dart';
import 'package:nightfall/src/kit/controls/nf_icon_button.dart';
import 'package:nightfall/src/kit/icons/nf_icons.dart';
import 'package:nightfall/src/kit/interaction/nf_focus_ring.dart'
    show NfFocusRing;
import 'package:nightfall/src/kit/interaction/nf_interactive.dart'
    show NfInteractive;
import 'package:nightfall/src/tokens/nf_type.dart' show scaledLineHeight;
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

NfRail rail({
  int count = 6,
  int maxItems = 20,
  NfRailEnd? end,
  List<int>? built,
}) => NfRail(
  id: 'trending',
  title: 'Trending',
  itemCount: count,
  maxItems: maxItems,
  art: NfRailArt.poster,
  end: end,
  itemBuilder: (c, i) {
    built?.add(i);
    return NfPosterCard(
      artwork: const ColoredBox(color: Color(0xFF223344)),
      title: 'Card $i',
      stopId: 'card.$i',
      order: i,
      onTap: () {},
    );
  },
);
Finder card(int i) => find.widgetWithText(NfPosterCard, 'Card $i');
void main() {
  testWidgets(
    'lazy and capped; fixed extent; the list\'s own RepaintBoundary per item; ring room; gutter',
    (tester) async {
      final built = <int>[];
      // A capped rail has an end, the way to the rest (spec §5.6).
      await pumpKit(
        tester,
        rail(
          count: 1000,
          built: built,
          end: NfRailEnd(label: 'View all', onPressed: () {}),
        ),
      );
      expect(built.reduce(math.max), lessThan(8));
      final list = tester.widget<ListView>(
        find.descendant(
          of: find.byType(NfRail),
          matching: find.byType(ListView),
        ),
      );
      expect(
        [
          list.clipBehavior,
          (list.childrenDelegate as SliverChildBuilderDelegate).childCount,
          list.itemExtentBuilder != null,
        ],
        [Clip.none, 20, true],
      );
      expect(
        [
          tester.getTopLeft(card(1)).dx - tester.getTopLeft(card(0)).dx,
          tester.getTopLeft(card(0)).dx,
        ],
        [112 + 10, 20],
      );
      expect(tester.getTopLeft(find.text('Trending')).dx, 20); // the header carries the gutter itself; the rail never pads it again (1C-12)
      expect(
        find.ancestor(
          of: card(0),
          matching: find.descendant(
            of: find.byType(ListView),
            matching: find.byType(RepaintBoundary),
          ),
        ),
        findsOneWidget,
      );
      expect(
        tester
                .widget<Padding>(find.byKey(const ValueKey('nf.ringRoom')))
                .padding
                .vertical /
            2,
        greaterThanOrEqualTo(5),
      );
    },
  );
  test('a rail that shows fewer cards than it has asserts an end, the way to the rest (spec §5.6; 1C Ruling 158)', () {
    expect(() => rail(count: 21), throwsAssertionError);
    expect(() => rail(count: 21, maxItems: 30), returnsNormally);
    expect(() => rail(count: 20), returnsNormally);
    expect(
      () => rail(
        count: 21,
        end: NfRailEnd(label: 'View all', onPressed: () {}),
      ),
      returnsNormally,
    );
  });
  testWidgets(
    'the row is as high as the art, a title of two lines and a caption line in whole dp: at 110 % on a desktop 22, 22 and 20, not 23 (precisionErrorTolerance)',
    (tester) async {
      await pumpKit(
        tester,
        Align(
          alignment: AlignmentDirectional.topStart,
          child: SizedBox(width: 1440, child: rail(count: 6)),
        ),
        preset: FormFactorPreset.desktop,
        textScale: 1.1,
      );
      final room = tester.widget<Padding>(
        find.byKey(const ValueKey('nf.ringRoom')),
      );
      // 264 of art, 8 of gap, each of the label's two lines, 22.000000000000004,
      // set in 22 and the caption's 19.8 set in 20.
      expect((room.child! as SizedBox).height, 264 + 8 + 2 * 22 + 20);
    },
  );
  testWidgets(
    'TV: Right walks the row, the end tile is its last stop, Right on it stays; the row remembers its card (IX-18, TVN-10)',
    (tester) async {
      await pumpKit(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NfButton(
              label: 'Above',
              onPressed: () {},
              stopId: 'above',
              autofocus: true,
            ),
            rail(
              count: 3,
              end: NfRailEnd(label: 'View all', onPressed: () {}),
            ),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'D R R R R');
      expect(focusedStopId(), 'trending.end');
      final tile = find.byKey(const ValueKey('nf.endTile'));
      expect(
        [
          tester.getSize(tile),
          surfaceColor(tester, tile),
          visualScale(tester, tile),
          ringVisible(tester, tile),
        ],
        [const Size(112, 168), const Color(0xFFF5F5F5), 1.0, false],
      );
      await press(tester, 'L L U D');
      expect(focusedStopId(), 'card.1');
      expect(
        find.text('View all'),
        findsOneWidget,
      ); // one tile, and a header that is text on a TV
    },
  );
  testWidgets(
    'desktop: the heading opens the page of the row; pointer arrows show on hover, never at the start, never a stop',
    (tester) async {
      await pumpKit(
        tester,
        rail(
          count: 20,
          end: NfRailEnd(label: 'View all', onPressed: () {}),
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(find.byKey(const ValueKey('nf.viewAll')), findsOneWidget);
      await hover(tester, card(0));
      await tester.pump();
      expect(
        [
          find.byKey(const ValueKey('nf.arrowStart')).evaluate().length,
          find.byKey(const ValueKey('nf.arrowEnd')).evaluate().length,
        ],
        [0, 1],
      );
      for (var i = 0; i < 30; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        expect(
          FocusManager.instance.primaryFocus!.context!
              .findAncestorWidgetOfExactType<NfIconButton>(),
          isNull,
        );
      }
      final row = tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byType(NfRail),
              matching: find.byType(Scrollable),
            ),
          )
          .position;
      final before = row.pixels;
      await tester.tap(find.byKey(const ValueKey('nf.arrowEnd')));
      await tester.pumpAndSettle();
      expect(row.pixels - before, closeTo(1440 - 2 * 48 - (176 + 16), 1)); // one viewport less both gutters, less one card and its gap; card 0 is off screen by then (1C Ruling 88)
    },
  );
  testWidgets(
    'RTL starts at the right gutter; Reduce Motion makes the arrow jump',
    (tester) async {
      await pumpKit(
        tester,
        rail(count: 20),
        preset: FormFactorPreset.desktop,
        direction: TextDirection.rtl,
        reduceMotion: true,
      );
      expect(tester.getTopRight(card(0)).dx, 1440 - 48);
      await hover(tester, card(0));
      await tester.tap(find.byKey(const ValueKey('nf.arrowEnd')));
      final row = tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byType(NfRail),
              matching: find.byType(Scrollable),
            ),
          )
          .position;
      expect(
        [row.pixels, row.activity],
        [1440 - 2 * 48 - (176 + 16), isA<IdleScrollActivity>()],
      ); // the jump is final before the next frame and nothing animates; the card now under the mouse may schedule its hover frame (1C Ruling 88)
    },
  );
  kitGolden(
    'nf_rail',
    () => const _RailSpecimen(),
  ); // poster and wide rails, with the TV end tile and the desktop arrows

  // Plan 3C, Task 3C-3 (Rulings 3C-18 and 3C-34): one- and two-line rails, and
  // the text-button end.

  testWidgets(
    'a one-line rail is as high as the art, the caption gap and one label line, or two off a TV, and its cards draw no subtitle',
    (tester) async {
      const line = 'Series · 2025 · ★ 7.4';
      for (final (preset, textScale, height) in [
        (FormFactorPreset.phonePortrait, 1.0, 168.0 + 8 + 2 * 18),
        (FormFactorPreset.phonePortrait, 2.0, 168.0 + 8 + 2 * 36),
        (FormFactorPreset.desktop, 1.0, 264.0 + 8 + 2 * 20),
        (FormFactorPreset.desktop, 2.0, 264.0 + 8 + 2 * 40),
        // A TV keeps its text at 100 %.
        (FormFactorPreset.tv, 1.0, 168.0 + 6 + 15),
        (FormFactorPreset.tv, 2.0, 168.0 + 6 + 15),
      ]) {
        final why = '${preset.name} at ${textScale * 100} %';
        await pumpKit(
          tester,
          _rail(
            NfRailArt.poster,
            subtitle: 'Series · 2025',
            hoverLine: line,
            captionLines: 1,
          ),
          preset: preset,
          textScale: textScale,
        );
        expect(tester.takeException(), isNull, reason: why);
        expect(
          [
            tester.getSize(find.byType(ListView)).height,
            tester.getSize(_card(NfRailArt.poster, 0)).height,
            find.text('Card 0').evaluate().length,
            find.text('Series · 2025').evaluate().length,
          ],
          [height, height, 1, 0],
          reason: why,
        );
      }
      // Nor the hover line, under a pointer.
      await pumpKit(
        tester,
        _rail(
          NfRailArt.poster,
          subtitle: 'Series · 2025',
          hoverLine: line,
          captionLines: 1,
        ),
        preset: FormFactorPreset.desktop,
      );
      await hover(tester, _card(NfRailArt.poster, 1));
      await tester.pumpAndSettle();
      expect(
        [
          visualScale(
            tester,
            find.descendant(
              of: _card(NfRailArt.poster, 1),
              matching: find.byKey(const ValueKey('nf.art')),
            ),
          ),
          find.text(line).evaluate().length,
        ],
        [1.05, 0],
      );
    },
  );
  testWidgets(
    "a rail with subtitles has the room of its art, of two lines of a title off a TV and one on it, and of a subtitle",
    (tester) async {
      for (final captionLines in [null, 2]) {
        for (final (preset, height) in [
          (FormFactorPreset.phonePortrait, 168.0 + 8 + 2 * 18 + 16),
          (FormFactorPreset.desktop, 264.0 + 8 + 2 * 20 + 18),
          (FormFactorPreset.tv, 168.0 + 6 + 15 + 14),
        ]) {
          final why = '${preset.name}, captionLines: $captionLines';
          await pumpKit(
            tester,
            _rail(
              NfRailArt.poster,
              subtitle: 'Series · 2025',
              captionLines: captionLines,
            ),
            preset: preset,
          );
          expect(
            [
              tester.getSize(find.byType(ListView)).height,
              find.text('Series · 2025').evaluate().isNotEmpty,
            ],
            [height, true],
            reason: why,
          );
        }
      }
    },
  );
  testWidgets(
    "a text-button end is the header's small text button off a TV, stop '<id>.action', and the end tile on a TV",
    (tester) async {
      final handle = tester.ensureSemantics();
      var cleared = 0;
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
      ]) {
        final why = preset.name;
        await pumpKit(
          tester,
          _rail(NfRailArt.poster, end: _textEnd(() => cleared++)),
          preset: preset,
        );
        final header = find.byType(NfSectionHeader);
        expect(
          tester.widget<NfSectionHeader>(header).opens,
          isNull,
          reason: why,
        );
        final button = find.descendant(
          of: header,
          matching: find.byType(NfButton),
        );
        final drawn = tester.widget<NfButton>(button);
        expect(
          [drawn.label, drawn.style, drawn.size, drawn.stopId],
          ['Clear all', NfButtonStyle.text, NfButtonSize.s, 'row.action'],
          reason: why,
        );
        expect(
          tester
              .widget<FocusStop>(
                find.descendant(of: button, matching: find.byType(FocusStop)),
              )
              .id,
          'row.action',
          reason: why,
        );
        // Named by its own label, as the header's text button is.
        expect(
          tester.getSemantics(button),
          isSemantics(label: 'Clear all', isButton: true, hasTapAction: true),
          reason: why,
        );
        expect(
          [
            find.byKey(const ValueKey('nf.viewAll')).evaluate().length,
            find.byKey(const ValueKey('nf.endTile')).evaluate().length,
          ],
          [0, 0],
          reason: why,
        );
        await tester.tap(button);
        await tester.pumpAndSettle();
      }
      expect(cleared, 2);
      // A TV: the header is plain text, and the end is the row's tile.
      await pumpKit(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NfButton(
              label: 'Above',
              onPressed: () {},
              stopId: 'above',
              autofocus: true,
            ),
            _rail(NfRailArt.poster, count: 2, end: _textEnd(() => cleared++)),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      expect(
        find.descendant(
          of: find.byType(NfSectionHeader),
          matching: find.byType(NfButton),
        ),
        findsNothing,
      );
      final tile = find.byKey(const ValueKey('nf.endTile'));
      expect(tile, findsOneWidget);
      await press(tester, 'D R R');
      expect(focusedStopId(), 'row.end');
      expect(
        tester.getSemantics(
          find.ancestor(of: tile, matching: find.byType(NfInteractive)),
        ),
        isSemantics(label: 'Clear all, Trending', isButton: true),
      );
      await press(tester, 'O');
      expect(cleared, 3);
      handle.dispose();
    },
  );
  testWidgets(
    "a page is opened by the heading, stop '<id>.viewAll', also where the end says so",
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final end in [
        NfRailEnd(label: 'View all', onPressed: () {}),
        NfRailEnd(label: 'View all', onPressed: () {}, isPage: true),
      ]) {
        await pumpKit(
          tester,
          _rail(NfRailArt.poster, end: end),
          preset: FormFactorPreset.desktop,
        );
        final heading = find.byKey(const ValueKey('nf.viewAll'));
        expect(heading, findsOneWidget);
        expect(
          [
            tester
                    .widget<NfSectionHeader>(find.byType(NfSectionHeader))
                    .action ==
                null,
            tester
                .widget<FocusStop>(
                  find.descendant(
                    of: heading,
                    matching: find.byType(FocusStop),
                  ),
                )
                .id,
            find
                .descendant(
                  of: find.byType(NfSectionHeader),
                  matching: find.byType(NfButton),
                )
                .evaluate()
                .length,
          ],
          [true, 'row.viewAll', 0],
        );
        expect(
          tester.getSemantics(heading),
          isSemantics(
            label: 'Trending, View all',
            isHeader: true,
            isButton: true,
            hasTapAction: true,
          ),
        );
      }
      handle.dispose();
    },
  );
  testWidgets('a text-button end sits at the left end in RTL', (tester) async {
    for (final direction in TextDirection.values) {
      await pumpKit(
        tester,
        _rail(NfRailArt.poster, end: _textEnd()),
        preset: FormFactorPreset.desktop,
        direction: direction,
      );
      final label = tester.getRect(find.text('Clear all'));
      final title = tester.getRect(find.text('Trending'));
      // The label ends on the gutter, and the title starts on the other.
      expect(
        direction == TextDirection.ltr
            ? [label.right, title.left]
            : [label.left, title.right],
        direction == TextDirection.ltr ? [1440 - 48, 48] : [48, 1440 - 48],
        reason: direction.name,
      );
    }
  });
  kitGolden(
    'nf_rail_lines',
    () => const _RailLinesSpecimen(),
  ); // a one-line poster rail over a two-line rail whose end is a text button

  // Beyond the brief.

  group('layout', () {
    testWidgets(
      'each card takes its art and the gap after it, the gap outside its box; the row is as high as the art, a title of two lines off a TV and a subtitle (CARD-06)',
      (tester) async {
        for (final (preset, art, width, gap, height) in [
          (
            FormFactorPreset.phonePortrait,
            NfRailArt.poster,
            112.0,
            10.0,
            168.0 + 8 + 2 * 18 + 16,
          ),
          (
            FormFactorPreset.phonePortrait,
            NfRailArt.wide,
            200.0,
            12.0,
            113.0 + 8 + 2 * 18 + 16,
          ),
          (
            FormFactorPreset.phonePortrait,
            NfRailArt.continueWatching,
            232.0,
            12.0,
            130.0 + 8 + 2 * 18 + 16,
          ),
          (
            FormFactorPreset.desktop,
            NfRailArt.poster,
            176.0,
            16.0,
            264.0 + 8 + 2 * 20 + 18,
          ),
          (
            FormFactorPreset.desktop,
            NfRailArt.wide,
            300.0,
            16.0,
            169.0 + 8 + 2 * 20 + 18,
          ),
          (
            FormFactorPreset.desktop,
            NfRailArt.continueWatching,
            304.0,
            16.0,
            171.0 + 8 + 2 * 20 + 18,
          ),
          (
            FormFactorPreset.tv,
            NfRailArt.poster,
            112.0,
            16.0,
            168.0 + 6 + 15 + 14,
          ),
          (
            FormFactorPreset.tv,
            NfRailArt.wide,
            192.0,
            16.0,
            108.0 + 6 + 15 + 14,
          ),
          (
            FormFactorPreset.tv,
            NfRailArt.continueWatching,
            200.0,
            16.0,
            112.5 + 6 + 15 + 14,
          ),
        ]) {
          final why = '${preset.name} ${art.name}';
          await pumpKit(tester, _rail(art), preset: preset);
          final gutter = preset == FormFactorPreset.phonePortrait ? 20.0 : 48.0;
          final first = tester.getRect(_card(art, 0));
          final second = tester.getRect(_card(art, 1));
          // The card's own box is its art's width: the gap lies outside it.
          expect(
            [first.left, second.left - first.left, first.size],
            [gutter, width + gap, Size(width, height)],
            reason: why,
          );
          expect(
            tester.getSize(find.byType(ListView)).height,
            height,
            reason: why,
          );
        }
      },
    );

    testWidgets(
      'a tap in the gap after a card reaches no card (the 1C-13 carry)',
      (tester) async {
        final taps = <int>[];
        await pumpKit(
          tester,
          _rail(NfRailArt.poster, onTap: taps.add),
          preset: FormFactorPreset.desktop,
        );
        final first = tester.getRect(_card(NfRailArt.poster, 0));
        await tester.tapAt(Offset(first.right + 8, first.top + 100));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tapAt(Offset(first.right - 8, first.top + 100));
        await tester.pump(const Duration(milliseconds: 500));
        expect(taps, [0]);
      },
    );

    testWidgets(
      'the last card, or a TV end tile, stops on the gutter at the far side, in right-to-left too',
      (tester) async {
        for (final direction in [TextDirection.ltr, TextDirection.rtl]) {
          await pumpKit(
            tester,
            _rail(NfRailArt.poster, count: 12),
            preset: FormFactorPreset.desktop,
            direction: direction,
          );
          _row(tester).jumpTo(_row(tester).maxScrollExtent);
          await tester.pump();
          final last = tester.getRect(_card(NfRailArt.poster, 11));
          expect(
            direction == TextDirection.ltr ? 1440 - last.right : last.left,
            48,
            reason: direction.name,
          );
        }
        await pumpKit(
          tester,
          _rail(NfRailArt.poster, count: 12, end: _end()),
          preset: FormFactorPreset.tv,
        );
        // Until the tile is built, the list reckons its length from the cards it
        // has built, 16 dp too long: the jump lands there, and the row settles
        // back to its end once the tile is laid out.
        _row(tester).jumpTo(_row(tester).maxScrollExtent);
        await tester.pumpAndSettle();
        final tile = tester.getRect(find.byKey(const ValueKey('nf.endTile')));
        final last = tester.getRect(_card(NfRailArt.poster, 11));
        expect([960 - tile.right, tile.left - last.right], [48, 16]);
      },
    );

    testWidgets(
      'the row grows with the text, and no card overflows at any scale up to 200 %; a TV keeps its height (Global Constraint)',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tabletPortrait,
          FormFactorPreset.desktop,
        ]) {
          for (var percent = 100; percent <= 200; percent += 5) {
            await pumpKit(
              tester,
              _rail(NfRailArt.poster, subtitle: 'Series · 2025'),
              preset: preset,
              textScale: percent / 100,
            );
            expect(
              tester.takeException(),
              isNull,
              reason: '${preset.name} $percent %',
            );
          }
        }
        // A desktop at 200 %: lines of 28 × 20/14 and 26 × 18/13 dp, two of them
        // for the title.
        expect(
          tester.getSize(find.byType(ListView)).height,
          264 + 8 + 2 * 40 + 36,
        );
        await pumpKit(
          tester,
          _rail(NfRailArt.poster, subtitle: 'Series · 2025'),
          preset: FormFactorPreset.tv,
          textScale: 2,
        );
        expect(tester.getSize(find.byType(ListView)).height, 168 + 6 + 15 + 14);
      },
    );

    testWidgets(
      'the ring room is the ring\'s gap and width round the row\'s group, and nothing clips between the row and the page',
      (tester) async {
        await pumpKit(
          tester,
          _rail(NfRailArt.poster),
          preset: FormFactorPreset.desktop,
        );
        final room = find.byKey(const ValueKey('nf.ringRoom'));
        expect(
          tester.widget<Padding>(room).padding,
          const EdgeInsetsDirectional.symmetric(vertical: 2 + 3),
        );
        expect(
          find.descendant(of: room, matching: find.byType(FocusGroup)),
          findsOneWidget,
        );
        expect(
          find.ancestor(
            of: find.byType(ListView),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is ClipRect ||
                  w is ClipRRect ||
                  w is ClipPath ||
                  w is ClipOval,
            ),
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'the header: off a TV the heading is stop "<id>.viewAll", named "Trending, View all"; a TV header is the title alone; the art lies headerToCards below the header',
      (tester) async {
        final handle = tester.ensureSemantics();
        var opened = 0;
        for (final (preset, gap) in [
          (FormFactorPreset.phonePortrait, 14.0),
          (FormFactorPreset.desktop, 14.0),
          (FormFactorPreset.tv, 12.0),
        ]) {
          await pumpKit(
            tester,
            _rail(NfRailArt.poster, end: _end(() => opened++)),
            preset: preset,
          );
          final header = tester.getRect(find.byType(NfSectionHeader));
          final art = tester.getRect(
            find.descendant(
              of: _card(NfRailArt.poster, 0),
              matching: find.byKey(const ValueKey('nf.art')),
            ),
          );
          expect(art.top - header.bottom, gap, reason: preset.name);
        }
        expect(
          find.byKey(const ValueKey('nf.viewAll')),
          findsNothing,
        ); // the TV
        await pumpKit(
          tester,
          _rail(NfRailArt.poster, end: _end(() => opened++)),
          preset: FormFactorPreset.desktop,
        );
        final heading = find.byKey(const ValueKey('nf.viewAll'));
        expect(
          tester
              .widget<FocusStop>(
                find.descendant(of: heading, matching: find.byType(FocusStop)),
              )
              .id,
          'row.viewAll',
        );
        expect(
          tester.getSemantics(heading),
          isSemantics(
            label: 'Trending, View all',
            isButton: true,
            hasTapAction: true,
          ),
        );
        await tester.tap(heading);
        expect(opened, 1);
        handle.dispose();
      },
    );
  });

  group('the TV end tile', () {
    testWidgets(
      'at rest #141414 with a 0.75 dp hairline, its label the label style at 600, 11 dp, text-2 with a chevron (1C Ruling 91); focused white with black content; #DDDDDD while OK is held; OK opens it once (KC-VIEWALL)',
      (tester) async {
        var opened = 0;
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfButton(
                label: 'Above',
                onPressed: () {},
                stopId: 'above',
                autofocus: true,
              ),
              _rail(NfRailArt.poster, count: 2, end: _end(() => opened++)),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        final tile = find.byKey(const ValueKey('nf.endTile'));
        TextStyle label() => tester
            .widget<Text>(
              find.descendant(of: tile, matching: find.text('View all')),
            )
            .style!;
        Color? glyph() => tester
            .widget<Icon>(
              find.descendant(
                of: tile,
                matching: find.byIcon(NfIcons.chevronForward),
              ),
            )
            .color;
        final rest = surfaceBorder(tester, tile)! as Border;
        expect(
          [surfaceColor(tester, tile), rest.top.width, rest.top.color],
          [const Color(0xFF141414), 0.75, const Color(0x14FFFFFF)],
        );
        expect(
          [label().fontSize, label().fontWeight, label().color, glyph()],
          [
            11,
            FontWeight.w600,
            const Color(0xFFABABAB),
            const Color(0xFFABABAB),
          ],
        );
        // The chevron follows the label 4 dp after it.
        expect(
          tester
                  .getTopLeft(
                    find.descendant(
                      of: tile,
                      matching: find.byIcon(NfIcons.chevronForward),
                    ),
                  )
                  .dx -
              tester
                  .getTopRight(
                    find.descendant(of: tile, matching: find.text('View all')),
                  )
                  .dx,
          4,
        );
        await press(tester, 'D R R');
        expect(focusedStopId(), 'row.end');
        expect(
          [
            surfaceColor(tester, tile),
            surfaceBorder(tester, tile),
            label().color,
            glyph(),
          ],
          [
            const Color(0xFFF5F5F5),
            null,
            const Color(0xFF000000),
            const Color(0xFF000000),
          ],
        );
        await tester.sendKeyDownEvent(
          LogicalKeyboardKey.select,
          platform: 'android',
          physicalKey: PhysicalKeyboardKey.enter,
        );
        await tester.pump();
        expect(
          [surfaceColor(tester, tile), opened],
          [const Color(0xFFDDDDDD), 1],
        );
        await tester.sendKeyUpEvent(
          LogicalKeyboardKey.select,
          platform: 'android',
          physicalKey: PhysicalKeyboardKey.enter,
        );
        await tester.pumpAndSettle();
        expect(
          [surfaceColor(tester, tile), opened],
          [const Color(0xFFF5F5F5), 1],
        );
      },
    );

    testWidgets(
      'a screen reader hears the tile as one button, "View all, Trending" (1C Ruling 77)',
      (tester) async {
        final handle = tester.ensureSemantics();
        await pumpKit(
          tester,
          _rail(NfRailArt.poster, count: 2, end: _end()),
          preset: FormFactorPreset.tv,
        );
        expect(
          tester.getSemantics(
            find.ancestor(
              of: find.byKey(const ValueKey('nf.endTile')),
              matching: find.byType(NfInteractive),
            ),
          ),
          isSemantics(
            label: 'View all, Trending',
            isButton: true,
            hasTapAction: true,
            children: const [],
          ),
        );
        handle.dispose();
      },
    );

    testWidgets(
      'maxItems caps the row, and the tile is the stop after the cap; off a TV there is no tile (TVN-10)',
      (tester) async {
        final built = <int>[];
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfButton(
                label: 'Above',
                onPressed: () {},
                stopId: 'above',
                autofocus: true,
              ),
              _rail(
                NfRailArt.poster,
                count: 30,
                maxItems: 3,
                end: _end(),
                built: built,
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        int places() =>
            (tester.widget<ListView>(find.byType(ListView)).childrenDelegate
                    as SliverChildBuilderDelegate)
                .childCount!;
        expect([places(), built.reduce(math.max)], [4, 2]);
        expect(
          tester
              .widget<FocusStop>(
                find.ancestor(
                  of: find.byKey(const ValueKey('nf.endTile')),
                  matching: find.byType(FocusStop),
                ),
              )
              .order,
          3,
        );
        await press(tester, 'D R R R R');
        expect(focusedStopId(), 'row.end');
        await pumpKit(
          tester,
          _rail(NfRailArt.poster, count: 30, maxItems: 3, end: _end()),
          preset: FormFactorPreset.desktop,
        );
        expect(
          [
            places(),
            find.byKey(const ValueKey('nf.endTile')).evaluate().length,
          ],
          [3, 0],
        );
      },
    );
  });

  group('focus', () {
    testWidgets(
      'TV: the row keeps the focused card on the 30 % line, and stops at the end gutter (TVN-07)',
      (tester) async {
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfButton(
                label: 'Above',
                onPressed: () {},
                stopId: 'above',
                autofocus: true,
              ),
              _rail(NfRailArt.poster, count: 20),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        const glide = Duration(milliseconds: 400);
        await press(tester, 'D R R R R R', between: glide);
        expect(
          [focusedStopId(), tester.getTopLeft(_card(NfRailArt.poster, 5)).dx],
          ['row.card.5', closeTo(0.30 * 960, .01)],
        );
        await press(tester, 'R' * 14, between: glide);
        expect(
          [focusedStopId(), tester.getTopRight(_card(NfRailArt.poster, 19)).dx],
          ['row.card.19', closeTo(960 - 48, .01)],
        );
      },
    );

    // Plan 3S, decision 13. The page is Home's on a TV: the hero ends at 356
    // dp, and the first row's slot is the row gap, 28 dp, and the rail.
    testWidgets(
      "TV: a page's first row near the page start has its title, its card with ring and scale and the lines under it inside the safe area, and moves the page by no more than that",
      (tester) async {
        for (final (art, textScale) in [
          (NfRailArt.poster, 1.0),
          (NfRailArt.poster, 1.3),
          (NfRailArt.continueWatching, 1.0),
          (NfRailArt.continueWatching, 1.3),
        ]) {
          final why = '$art at $textScale';
          final page = ScrollController();
          addTearDown(page.dispose);
          await pumpKit(
            tester,
            FocusGroup(
              id: 'page',
              kind: FocusGroupKind.list,
              reveal: const RevealPolicy.browseKeyline(48),
              child: ListView(
                controller: page,
                children: [
                  SizedBox(
                    height: 356,
                    child: Center(
                      child: NfButton(
                        label: 'Hero',
                        onPressed: () {},
                        stopId: 'hero',
                        order: 0,
                        autofocus: true,
                      ),
                    ),
                  ),
                  FocusGroup(
                    id: 'first',
                    kind: FocusGroupKind.band,
                    order: 1,
                    bandReveal: const RevealPolicy.nearPageStart(27),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 28),
                      child: _rail(art, subtitle: 'Season 1'),
                    ),
                  ),
                  const SizedBox(height: 1000),
                ],
              ),
            ),
            preset: FormFactorPreset.tv,
            textScale: textScale,
          );
          await press(tester, 'D', between: const Duration(milliseconds: 400));
          expect(focusedStopId(), 'row.card.0', reason: why);
          final ring = find.byWidgetPredicate(
            (widget) => widget is NfFocusRing && widget.visible,
          );
          // The card's own box is drawn ×1.1, and its ring 5 dp outside it.
          for (final (part, rect) in [
            ('the title', tester.getRect(find.text('Trending'))),
            ('the card', tester.getRect(ring).inflate(5 * 1.1)),
            ('the lines', tester.getRect(find.text('Card 0'))),
            ('the lines', tester.getRect(find.text('Season 1').first)),
          ]) {
            expect(rect.top, greaterThanOrEqualTo(27), reason: '$part, $why');
            expect(rect.bottom, lessThanOrEqualTo(513), reason: '$part, $why');
          }
          final rail = tester.getRect(find.byType(NfRail));
          expect(rail.bottom, closeTo(513, .01), reason: why);
          expect(
            page.offset,
            closeTo(356 + 28 + rail.height - 513, .01),
            reason: why,
          );
        }
      },
    );

    testWidgets(
      'right-to-left on a TV: the row starts at the right, Left walks it, and the tile is its leftmost stop',
      (tester) async {
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfButton(
                label: 'Above',
                onPressed: () {},
                stopId: 'above',
                autofocus: true,
              ),
              _rail(NfRailArt.poster, count: 3, end: _end()),
            ],
          ),
          preset: FormFactorPreset.tv,
          direction: TextDirection.rtl,
        );
        await press(tester, 'D L L L L');
        expect(focusedStopId(), 'row.end');
        expect(
          [
            tester.getTopRight(_card(NfRailArt.poster, 0)).dx,
            tester.getTopLeft(find.byKey(const ValueKey('nf.endTile'))).dx,
          ],
          [960 - 48, 960 - 48 - 3 * 128 - 112],
        );
        await press(tester, 'R');
        expect(focusedStopId(), 'row.card.2');
      },
    );

    testWidgets(
      'a rail its page builds anew keeps its offset, and entering the row returns to the remembered card past the first screen (IX-18, TVN-10; 1C Ruling 89)',
      (tester) async {
        final shown = ValueNotifier<bool>(true);
        addTearDown(shown.dispose);
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfButton(
                label: 'Above',
                onPressed: () {},
                stopId: 'above',
                autofocus: true,
              ),
              ValueListenableBuilder<bool>(
                valueListenable: shown,
                builder: (context, on, _) => on
                    ? _rail(NfRailArt.poster, count: 20)
                    : const SizedBox.shrink(),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'D${'R' * 12}');
        final offset = _row(tester).pixels;
        // Card 12 on the 30 % line, 48 + 12 × 128 − 288 dp in: past the first
        // screen, where a row at its start does not build it.
        expect([focusedStopId(), offset], ['row.card.12', closeTo(1296, .01)]);
        await press(tester, 'U');
        expect(focusedStopId(), 'above');
        final first = tester.state<State<StatefulWidget>>(find.byType(NfRail));
        // The page lets the rail go and builds a new one on the same route, as a
        // page of rails does when it comes back to one.
        shown.value = false;
        await tester.pump();
        expect(find.byType(NfRail), findsNothing);
        shown.value = true;
        await tester.pump();
        expect(
          tester.state<State<StatefulWidget>>(find.byType(NfRail)),
          isNot(same(first)),
        );
        expect(_row(tester).pixels, offset);
        await press(tester, 'D');
        expect([focusedStopId(), _row(tester).pixels], ['row.card.12', offset]);
      },
    );

    // d20 (Ruling 3B-31): a card the row has let go of is brought back by
    // the rail's own jump, and entry lands on it.

    testWidgets(
      'Up out of a rail from a card far along, after a pointer scroll unmounts it, then Down back in, scrolls it back and lands on it',
      (tester) async {
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfButton(
                label: 'Above',
                onPressed: () {},
                stopId: 'above',
                autofocus: true,
              ),
              _rail(NfRailArt.poster, count: 20),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        // A keyboard centres card 12's place, 176 + 16 dp, in the 1,440 dp
        // row: 48 + 12 × 192 + 96 − 720 dp in.
        await press(tester, 'D${'R' * 12}');
        expect([focusedStopId(), _row(tester).pixels], ['row.card.12', 1728]);
        await press(tester, 'U');
        expect(focusedStopId(), 'above');
        // A pointer drags the row back to its start, which lets card 12 go.
        await tester.drag(_rowScrollable(), const Offset(3000, 0));
        await tester.pumpAndSettle();
        expect([_row(tester).pixels, _built(12)], [0, findsNothing]);
        final offsets = recordOffsets(_row(tester));
        await press(tester, 'D');
        // The rail jumps card 12's place to its start, 12 × 192 dp in; once
        // that frame has built it, focus lands on it, and the row centres it
        // with a jump.
        expect(
          [focusedStopId(), offsets],
          [
            'row.card.12',
            [12 * 192.0, 1728.0],
          ],
        );
      },
    );

    testWidgets(
      'in right to left the rail scrolls back to the remembered card and lands on it',
      (tester) async {
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfButton(
                label: 'Above',
                onPressed: () {},
                stopId: 'above',
                autofocus: true,
              ),
              _rail(NfRailArt.poster, count: 20),
            ],
          ),
          preset: FormFactorPreset.tv,
          direction: TextDirection.rtl,
        );
        // Left walks the row in right to left, to its last card, which ends
        // on the far gutter: the row's end, 48 + 20 × 128 + 32 − 960 dp in.
        await press(tester, 'D${'L' * 19}');
        expect([focusedStopId(), _row(tester).pixels], ['row.card.19', 1680]);
        await press(tester, 'U');
        expect(focusedStopId(), 'above');
        // A drag to the left takes a right-to-left row back to its start.
        await tester.drag(_rowScrollable(), const Offset(-3000, 0));
        await tester.pumpAndSettle();
        expect([_row(tester).pixels, _built(19)], [0, findsNothing]);
        final offsets = recordOffsets(_row(tester));
        await press(tester, 'D');
        // Card 19's place, 19 × 128 dp in, lies past the row's end, so the
        // row jumps to its end, and nowhere past it; card 19 lands there, its
        // 30 % line short of the end too.
        expect(
          [focusedStopId(), offsets],
          [
            'row.card.19',
            [1680.0],
          ],
        );
      },
    );

    // Fix round 1 (Ruling 3B-38, M2): a remembered order past the row's last
    // place brings nothing back, and entry falls back to the first card (the
    // review's probe K5).
    testWidgets(
      "a card remembered past the row's end brings nothing back: entry lands on card 0, with no scroll",
      (tester) async {
        final count = ValueNotifier<int>(20);
        addTearDown(count.dispose);
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfButton(
                label: 'Above',
                onPressed: () {},
                stopId: 'above',
                autofocus: true,
              ),
              ValueListenableBuilder<int>(
                valueListenable: count,
                builder: (_, n, _) => _rail(NfRailArt.poster, count: n),
              ),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        await press(tester, 'D${'R' * 15}');
        expect(focusedStopId(), 'row.card.15');
        await press(tester, 'U');
        // The row is cut to ten cards, and a pointer drags it to its start.
        count.value = 10;
        await tester.pump();
        await tester.drag(_rowScrollable(), const Offset(3000, 0));
        await tester.pumpAndSettle();
        expect(_row(tester).pixels, 0);
        final offsets = recordOffsets(_row(tester));
        await press(tester, 'D');
        expect([focusedStopId(), offsets], ['row.card.0', isEmpty]);
      },
    );

    // The 3B-3 re-review's K10 (N2; Ruling 3B-42): the bound at its edge. A
    // row cut to ten has places 0 to 9, so order 10, the eleventh card, is
    // past its end: `order >= places` brings nothing back. Read as `>`, the
    // row would jump and entry land on card 1, round 0's K5.
    testWidgets(
      "a card remembered just past the row's end, the eleventh of a row cut to ten, brings nothing back: entry lands on card 0, with no scroll",
      (tester) async {
        final count = ValueNotifier<int>(20);
        addTearDown(count.dispose);
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfButton(
                label: 'Above',
                onPressed: () {},
                stopId: 'above',
                autofocus: true,
              ),
              ValueListenableBuilder<int>(
                valueListenable: count,
                builder: (_, n, _) => _rail(NfRailArt.poster, count: n),
              ),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        await press(tester, 'D${'R' * 10}');
        expect(focusedStopId(), 'row.card.10');
        await press(tester, 'U');
        count.value = 10;
        await tester.pump();
        await tester.drag(_rowScrollable(), const Offset(3000, 0));
        await tester.pumpAndSettle();
        expect(_row(tester).pixels, 0);
        final offsets = recordOffsets(_row(tester));
        await press(tester, 'D');
        expect([focusedStopId(), offsets], ['row.card.0', isEmpty]);
      },
    );

    // Fix round 1 (Ruling 3B-38, M2): on a TV the end tile is the row's last
    // place, after the last card, so its order is no order past the end.
    testWidgets(
      'on a TV the end tile, remembered, comes back with the row\'s end, and entry lands on it',
      (tester) async {
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfButton(
                label: 'Above',
                onPressed: () {},
                stopId: 'above',
                autofocus: true,
              ),
              _rail(NfRailArt.poster, count: 20, end: _end()),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        // The tile is the row's 21st place, order 20, ending on the gutter:
        // the row's end, 48 + 20 × 128 + 112 + 48 − 960 dp in.
        await press(tester, 'D${'R' * 20}');
        expect([focusedStopId(), _row(tester).pixels], ['row.end', 1808]);
        await press(tester, 'U');
        await tester.drag(_rowScrollable(), const Offset(3000, 0));
        await tester.pumpAndSettle();
        expect(
          [
            _row(tester).pixels,
            find.byKey(const ValueKey('nf.endTile'), skipOffstage: false),
          ],
          [0, findsNothing],
        );
        final offsets = recordOffsets(_row(tester));
        await press(tester, 'D');
        // The row jumps to its end. Until the tile is laid out, the list puts
        // its end where a 21st card's place, 128 dp, would end, not the
        // tile's 112, so the jump aims at 1824. The frame that lays the jump
        // out paints the row there, 16 dp past its end and out of range: the
        // physics leaves it, as the pixels changed since the last dimensions.
        // The landing's reveal, in the microtask after that frame, jumps to
        // 1808, and the next frame paints the tile on the gutter. So one frame
        // overshoots by 16 dp, near a TV rail's end; the rail does not clamp
        // the jump, which would need the tile's true extent (Ruling 3B-67).
        expect(
          [focusedStopId(), offsets],
          [
            'row.end',
            [1824.0, 1808.0],
          ],
        );
      },
    );
  });

  group('arrows', () {
    List<int> arrows() => [
      find.byKey(const ValueKey('nf.arrowStart')).evaluate().length,
      find.byKey(const ValueKey('nf.arrowEnd')).evaluate().length,
    ];

    testWidgets('none on a TV, even under an air mouse', (tester) async {
      await pumpKit(
        tester,
        _rail(NfRailArt.poster, count: 20),
        preset: FormFactorPreset.tv,
      );
      await hover(tester, _card(NfRailArt.poster, 1));
      expect(find.byType(NfIconButton), findsNothing);
    });

    testWidgets(
      'each disc is 40 dp, #141414 at 90 % with a hairline and an 18 dp chevron, 8 dp inside the row\'s edge and centred on the art; they are named Previous page and Next page; each chevron points its way, in right-to-left too (KC-ARROWS)',
      (tester) async {
        for (final direction in [TextDirection.ltr, TextDirection.rtl]) {
          final ltr = direction == TextDirection.ltr;
          await pumpKit(
            tester,
            _rail(NfRailArt.poster, count: 20),
            preset: FormFactorPreset.desktop,
            direction: direction,
          );
          _row(tester).jumpTo(192);
          await tester.pump();
          await hover(tester, _card(NfRailArt.poster, 3));
          final start = find.byKey(const ValueKey('nf.arrowStart'));
          final end = find.byKey(const ValueKey('nf.arrowEnd'));
          Rect disc(Finder arrow) => tester.getRect(
            find.descendant(
              of: arrow,
              matching: find.byKey(const ValueKey('nf.surface')),
            ),
          );
          final art = tester.getRect(
            find.descendant(
              of: _card(NfRailArt.poster, 3),
              matching: find.byKey(const ValueKey('nf.art')),
            ),
          );
          expect(
            [
              ltr ? disc(start).left : 1440 - disc(start).right,
              ltr ? 1440 - disc(end).right : disc(end).left,
              disc(start).size,
              disc(end).size,
              disc(start).center.dy,
              disc(end).center.dy,
            ],
            [
              8,
              8,
              const Size(40, 40),
              const Size(40, 40),
              art.center.dy,
              art.center.dy,
            ],
            reason: direction.name,
          );
          String name(Finder arrow) => tester
              .widget<NfIconButton>(
                find.descendant(of: arrow, matching: find.byType(NfIconButton)),
              )
              .tooltip;
          expect([name(start), name(end)], ['Previous page', 'Next page']);
          // KC-ARROWS: #141414 at 90 % with a hairline, and an 18 dp chevron:
          // the start one is chevronBack and the end one chevronForward.
          for (final (arrow, icon) in [
            (start, NfIcons.chevronBack),
            (end, NfIcons.chevronForward),
          ]) {
            final disc = find.descendant(
              of: arrow,
              matching: find.byKey(const ValueKey('nf.surface')),
            );
            expect(
              [
                surfaceColor(tester, disc),
                (surfaceBorder(tester, disc)! as Border).top.color,
                tester
                    .widget<Icon>(
                      find.descendant(of: arrow, matching: find.byType(Icon)),
                    )
                    .size,
                tester
                    .widget<Icon>(
                      find.descendant(of: arrow, matching: find.byType(Icon)),
                    )
                    .icon,
              ],
              [const Color(0xE6141414), const Color(0x14FFFFFF), 18, icon],
            );
          }
          // Which way a glyph is drawn: the sign of its horizontal scale on the
          // screen. chevronBack points left as drawn and chevronForward right,
          // and each mirrors itself in right-to-left, so the start arrow points
          // to the start and the end arrow to the end in both directions.
          double way(Finder arrow) => tester
              .renderObject<RenderBox>(
                find.descendant(of: arrow, matching: find.byType(RichText)),
              )
              .getTransformTo(null)
              .entry(0, 0)
              .sign;
          expect(
            [way(start), way(end)],
            ltr ? [1, 1] : [-1, -1],
            reason: direction.name,
          );
          // No arrow is mirrored as a whole, so its tooltip, which the overlay
          // draws, reads the right way round.
          await hover(tester, start);
          await tester.pump(const Duration(milliseconds: 600));
          await tester.pump(const Duration(milliseconds: 200));
          final tip = find.text('Previous page');
          expect(
            tester
                .renderObject<RenderBox>(tip)
                .getTransformTo(null)
                .entry(0, 0),
            1,
            reason: direction.name,
          );
        }
      },
    );

    testWidgets(
      'an arrow shows only towards a side the row can scroll to, follows the scroll while the pointer stays, and leaves with it; a row that fits has none',
      (tester) async {
        await pumpKit(
          tester,
          _rail(NfRailArt.poster, count: 20),
          preset: FormFactorPreset.desktop,
        );
        expect(arrows(), [0, 0]);
        await hover(tester, _card(NfRailArt.poster, 1));
        expect(arrows(), [0, 1]);
        _row(tester).jumpTo(600);
        await tester.pump();
        expect(arrows(), [1, 1]);
        _row(tester).jumpTo(_row(tester).maxScrollExtent);
        await tester.pump();
        expect(arrows(), [1, 0]);
        await hover(tester, find.text('Trending'));
        expect(arrows(), [0, 0]);
        await pumpKit(
          tester,
          _rail(NfRailArt.poster, count: 3),
          preset: FormFactorPreset.desktop,
        );
        await hover(tester, _card(NfRailArt.poster, 1));
        expect(arrows(), [0, 0]);
      },
    );

    testWidgets(
      'a click pages the row by its view less both gutters and one card, over NfMotion.enter on its curve, and stops at the ends; Tab never lands on an arrow',
      (tester) async {
        const page = 1440 - 2 * 48 - (176 + 16);
        // 20 cards: 48 + 20 × 192 − 16 + 48 = 3920 dp long, in a 1440 dp view.
        const max = 3920 - 1440;
        await pumpKit(
          tester,
          _rail(NfRailArt.poster, count: 20),
          preset: FormFactorPreset.desktop,
        );
        await hover(tester, _card(NfRailArt.poster, 1));
        await tester.tap(find.byKey(const ValueKey('nf.arrowEnd')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          _row(tester).pixels,
          closeTo(page * const NfMotion().enterCurve.transform(.5), .01),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(_row(tester).pixels, page);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('nf.arrowEnd')));
        await tester.pumpAndSettle();
        expect(_row(tester).pixels, 2 * page);
        await tester.tap(find.byKey(const ValueKey('nf.arrowEnd')));
        await tester.pumpAndSettle();
        expect(
          [_row(tester).pixels, arrows()],
          [
            max,
            [1, 0],
          ],
        );
        await tester.tap(find.byKey(const ValueKey('nf.arrowStart')));
        await tester.pumpAndSettle();
        expect(_row(tester).pixels, max - page);
        // With both arrows showing, Tab walks the heading and the cards and never
        // an arrow: they are never in the keyboard's order (KC-ARROWS).
        expect(find.byType(NfIconButton), findsNWidgets(2));
        for (var i = 0; i < 24; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          expect(
            FocusManager.instance.primaryFocus?.context
                ?.findAncestorWidgetOfExactType<NfIconButton>(),
            isNull,
            reason: 'Tab $i',
          );
        }
      },
    );

    testWidgets(
      'a phone held upright has no arrows, even with a mouse; held sideways it has them, as a tablet does (1C Ruling 90)',
      (tester) async {
        for (final (preset, shown) in [
          (FormFactorPreset.phonePortrait, false),
          (FormFactorPreset.phoneLandscape, true),
          (FormFactorPreset.tabletPortrait, true),
        ]) {
          await pumpKit(
            tester,
            SingleChildScrollView(child: _rail(NfRailArt.poster, count: 20)),
            preset: preset,
          );
          await hover(tester, _card(NfRailArt.poster, 1));
          expect(arrows(), shown ? [0, 1] : [0, 0], reason: preset.name);
        }
      },
    );

    testWidgets(
      'a row whose view is narrower than a card and the gutters pages one card a click',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: _rail(NfRailArt.poster, count: 20),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await hover(tester, _card(NfRailArt.poster, 0));
        await tester.tap(find.byKey(const ValueKey('nf.arrowEnd')));
        await tester.pumpAndSettle();
        // 300 less both gutters and a card is 12: a page is one card, 192.
        expect(_row(tester).pixels, 176 + 16);
      },
    );

    testWidgets(
      'a row that grows under the pointer shows its arrow though it has not scrolled (ScrollMetricsNotification)',
      (tester) async {
        final count = ValueNotifier<int>(3);
        addTearDown(count.dispose);
        await pumpKit(
          tester,
          ValueListenableBuilder<int>(
            valueListenable: count,
            builder: (_, n, _) => _rail(NfRailArt.poster, count: n),
          ),
          preset: FormFactorPreset.desktop,
        );
        await hover(tester, _card(NfRailArt.poster, 1));
        expect(arrows(), [0, 0]);
        count.value = 20;
        await tester.pump();
        await tester.pump();
        expect(_row(tester).pixels, 0);
        expect(arrows(), [0, 1]);
      },
    );

    testWidgets(
      'once the pointer has left, a scroll of the row rebuilds nothing of the arrows: they no longer listen',
      (tester) async {
        await pumpKit(
          tester,
          _rail(NfRailArt.poster, count: 20),
          preset: FormFactorPreset.desktop,
        );
        await hover(tester, _card(NfRailArt.poster, 1));
        await hover(tester, find.text('Trending'));
        expect(arrows(), [0, 0]);
        var rebuilt = 0;
        debugOnRebuildDirtyWidget = (element, _) {
          if (element.widget.runtimeType.toString() == '_RailArrows') rebuilt++;
        };
        addTearDown(() => debugOnRebuildDirtyWidget = null);
        _row(tester).jumpTo(600);
        await tester.pump();
        _row(tester).jumpTo(_row(tester).maxScrollExtent);
        await tester.pump();
        debugOnRebuildDirtyWidget = null;
        expect(rebuilt, 0);
      },
    );

    testWidgets(
      'under Reduce Motion a click jumps: the row is at its page before the next frame, and no scroll animates',
      (tester) async {
        await pumpKit(
          tester,
          _rail(NfRailArt.poster, count: 20),
          preset: FormFactorPreset.desktop,
          reduceMotion: true,
        );
        await hover(tester, _card(NfRailArt.poster, 1));
        await tester.tap(find.byKey(const ValueKey('nf.arrowEnd')));
        expect(
          [_row(tester).pixels, _row(tester).activity],
          [1440 - 2 * 48 - (176 + 16), isA<IdleScrollActivity>()],
        );
      },
    );

    testWidgets(
      'the row only watches the pointer: a region behind the row still hears it',
      (tester) async {
        var behind = 0;
        await pumpKit(
          tester,
          Stack(
            children: [
              Positioned.fill(child: MouseRegion(onEnter: (_) => behind++)),
              _rail(NfRailArt.poster, count: 20),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        final first = tester.getRect(_card(NfRailArt.poster, 0));
        // In the gap after the first card: over the row, and over no card.
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.addPointer(
          location: Offset(first.right + 8, first.top + 100),
        );
        await tester.pump();
        expect(
          [behind, arrows()],
          [
            1,
            [0, 1],
          ],
        );
      },
    );

    testWidgets(
      'a pointer coming and going rebuilds the arrows alone, never the cards',
      (tester) async {
        final built = <int>[];
        await pumpKit(
          tester,
          _rail(NfRailArt.poster, count: 20, built: built),
          preset: FormFactorPreset.desktop,
        );
        built.clear();
        await hover(tester, _card(NfRailArt.poster, 1));
        await hover(tester, find.text('Trending'));
        await hover(tester, _card(NfRailArt.poster, 2));
        expect(
          [built, arrows()],
          [
            isEmpty,
            [0, 1],
          ],
        );
      },
    );
  });

  group('cost', () {
    testWidgets(
      'a TV row builds the cards in view and one more past each edge, holds none alive, and lets the rest go',
      (tester) async {
        await pumpKit(
          tester,
          _rail(NfRailArt.poster, count: 20),
          preset: FormFactorPreset.tv,
        );
        expect(
          find.descendant(
            of: find.byType(ListView),
            matching: find.byType(AutomaticKeepAlive, skipOffstage: false),
          ),
          findsNothing,
        );
        List<int> mounted() => [
          for (final card in tester.widgetList<NfPosterCard>(
            find.byType(NfPosterCard, skipOffstage: false),
          ))
            card.order!,
        ]..sort();
        // A 960 dp row of cards that lead at 48 + 128 i: 0 to 7 are in view,
        // and 8 is the one past the end.
        expect(mounted(), [for (var i = 0; i <= 8; i++) i]);
        // From 640 to 1600: cards 4 to 12 are in view, with 3 and 13 past the
        // edges.
        _row(tester).jumpTo(640);
        await tester.pump();
        expect(mounted(), [for (var i = 3; i <= 13; i++) i]);
      },
    );

    testWidgets('a rail at rest schedules no frame', (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        await pumpKit(
          tester,
          _rail(NfRailArt.poster, count: 20, end: _end()),
          preset: preset,
        );
        expect(tester.binding.hasScheduledFrame, isFalse, reason: preset.name);
      }
    });
  });

  group('caption lines and the end', () {
    test('a rail draws one caption line or two', () {
      for (final lines in [0, 3]) {
        expect(
          () => _rail(NfRailArt.poster, captionLines: lines),
          throwsAssertionError,
          reason: '$lines',
        );
      }
      for (final lines in [1, 2]) {
        expect(
          () => _rail(NfRailArt.poster, captionLines: lines),
          returnsNormally,
        );
      }
    });

    testWidgets(
      'every card the rail builds learns its lines from NfCaptionLines, a 16:9 card too (Ruling 3C-34)',
      (tester) async {
        for (final art in [NfRailArt.poster, NfRailArt.continueWatching]) {
          for (final lines in [1, 2]) {
            await pumpKit(
              tester,
              _rail(art, subtitle: 'Series · 2025', captionLines: lines),
              preset: FormFactorPreset.desktop,
            );
            final why = '${art.name}, $lines';
            expect(
              [
                for (final i in [0, 3])
                  NfCaptionLines.of(tester.element(_card(art, i))),
                find.text('Series · 2025').evaluate().isNotEmpty,
              ],
              [lines, lines, lines == 2],
              reason: why,
            );
          }
        }
      },
    );

    testWidgets(
      "on a desktop the cards' ⋯ follows keyboard focus along the row, whose stops and memory are as ever",
      (tester) async {
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfButton(
                label: 'Above',
                onPressed: () {},
                stopId: 'above',
                autofocus: true,
              ),
              NfRail(
                id: 'row',
                title: 'Trending',
                itemCount: 4,
                art: NfRailArt.poster,
                itemBuilder: (context, i) => NfPosterCard(
                  artwork: const ColoredBox(color: Color(0xFF223344)),
                  title: 'Card $i',
                  stopId: 'row.card.$i',
                  order: i,
                  moreLabel: 'More options',
                  onOptions: (_) {},
                  onTap: () {},
                ),
              ),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        List<Object?> look(int card) => [
          focusedStopId(),
          find
              .descendant(
                of: _card(NfRailArt.poster, card),
                matching: find.byType(NfIconButton),
              )
              .evaluate()
              .length,
          find.byType(NfIconButton).evaluate().length,
        ];
        await press(tester, 'D');
        expect(look(0), ['row.card.0', 1, 1]);
        await press(tester, 'R R');
        expect(look(2), ['row.card.2', 1, 1]);
        await press(tester, 'U');
        expect(look(2), ['above', 0, 0]);
        await press(tester, 'D');
        expect(look(2), ['row.card.2', 1, 1], reason: 'the row remembers');
      },
    );

    testWidgets(
      'the lines specimen fits each preset: no subtitle in the one-line rail, and the text button off a TV, the tile on a TV',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          for (final direction in TextDirection.values) {
            final why = '${preset.name} ${direction.name}';
            final shot = await pumpSpecimen(
              tester,
              const _RailLinesSpecimen(),
              preset: preset,
              direction: direction,
            );
            expect(tester.takeException(), isNull, reason: why);
            final size = tester.getSize(shot);
            expect(
              size.width <= preset.logicalSize.width &&
                  size.height <= preset.logicalSize.height,
              isTrue,
              reason: '$why: $size',
            );
            final tv = preset == FormFactorPreset.tv;
            expect(
              [
                find.text('Movie · 2026').evaluate().length,
                find.text('S1 E1 · Pilot').evaluate().length,
                find.widgetWithText(NfButton, 'Clear all').evaluate().length,
                find.byKey(const ValueKey('nf.endTile')).evaluate().length,
              ],
              [0, 1, tv ? 0 : 1, tv ? 1 : 0],
              reason: why,
            );
          }
        }
      },
    );
  });

  // Plan 3E, Task 3E-2a (Rulings 3E-9 and 3E-10; I2, I3; Ruling 3B-45): a
  // rail's title is one line, so its extent is known before its data
  // (heightOf); a caller's generation keeps the cards a rail has built; and a
  // count that grows lays the row out again in its frame.
  group('plan 3E', () {
    testWidgets(
      "a rail's title is one line, cut with an ellipsis, and heard whole",
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          for (final direction in TextDirection.values) {
            for (final end in [null, _end(), _textEnd()]) {
              // Three cards, so that a TV's end tile is in view.
              await pumpKit(
                tester,
                _rail(NfRailArt.poster, title: _longTitle, count: 3, end: end),
                preset: preset,
                direction: direction,
              );
              final why = '${preset.name} ${direction.name} ${end?.label}';
              expect(tester.takeException(), isNull, reason: why);
              final title = find.text(_longTitle);
              final context = tester.element(title);
              final text = tester.widget<Text>(title);
              // One line at the page's text scale, cut with an ellipsis.
              expect(
                [
                  text.maxLines,
                  text.overflow,
                  tester.renderObject<RenderParagraph>(title).didExceedMaxLines,
                  tester.getSize(title).height,
                ],
                [
                  1,
                  TextOverflow.ellipsis,
                  isTrue,
                  scaledLineHeight(
                    MediaQuery.textScalerOf(context),
                    context.nf.typography.titleM,
                  ),
                ],
                reason: why,
              );
              // Heard whole, a heading; and a TV's end tile is named by all of
              // it too (1C Ruling 77).
              expect(
                tester.getSemantics(title),
                isSemantics(
                  isHeader: true,
                  label: _heard(_longTitle, end, preset),
                ),
                reason: why,
              );
              if (end != null && preset.isTv) {
                expect(
                  find.bySemanticsLabel('${end.label}, $_longTitle'),
                  findsOneWidget,
                  reason: why,
                );
              }
            }
          }
        }
        handle.dispose();
      },
    );

    testWidgets(
      "heightOf equals the rail's laid-out height on every preset, at 1× and 2× text, for each art and caption count, with a page, a text button and no end, and a long title",
      (tester) async {
        for (final preset in FormFactorPreset.values) {
          for (final scale in [1.0, 2.0]) {
            for (final art in NfRailArt.values) {
              for (final lines in [1, 2]) {
                for (final kind in NfRailEndKind.values) {
                  await pumpKit(
                    tester,
                    Align(
                      alignment: AlignmentDirectional.topStart,
                      child: _rail(
                        art,
                        title: _longTitle,
                        // Two, the rail's default, as heightOf's.
                        captionLines: lines == 2 ? null : 1,
                        end: switch (kind) {
                          NfRailEndKind.none => null,
                          NfRailEndKind.page => _end(),
                          NfRailEndKind.action => _textEnd(),
                        },
                      ),
                    ),
                    preset: preset,
                    textScale: scale,
                  );
                  final why =
                      '${preset.name} ×$scale ${art.name} $lines '
                      '${kind.name}';
                  expect(tester.takeException(), isNull, reason: why);
                  final context = tester.element(find.byType(NfRail));
                  expect(
                    lines == 2
                        ? NfRail.heightOf(context, art: art, end: kind)
                        : NfRail.heightOf(
                            context,
                            art: art,
                            captionLines: 1,
                            end: kind,
                          ),
                    tester.getSize(find.byType(NfRail)).height,
                    reason: why,
                  );
                }
              }
            }
          }
        }
      },
    );

    // Ruling 3E-34 (Task 3E-2a's review, M1 and its note): the text engine
    // may set an empty line a dp taller than its style says, at 200 % on a
    // phone for a rail's title and at 120 % on a tablet for a card's, and a
    // line between whole scales a dp shorter. The rail's header and a card's
    // caption lines sit in boxes of the heights heightOf counts, so the rail
    // is exactly that high whatever its titles, and nothing overflows.
    testWidgets(
      "heightOf equals the rail's laid-out height exactly, with an empty title or a one-word one and cards titled \"\" or not, at 1×, 1.2×, 1.5× and 2× text on a phone, a tablet and a TV, and nothing overflows",
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tabletPortrait,
          FormFactorPreset.tv,
        ]) {
          for (final scale in [1.0, 1.2, 1.5, 2.0]) {
            for (final art in [NfRailArt.poster, NfRailArt.wide]) {
              for (final title in ['', 'Trending']) {
                for (final cardTitle in ['', null]) {
                  for (final kind in NfRailEndKind.values) {
                    await pumpKit(
                      tester,
                      Align(
                        alignment: AlignmentDirectional.topStart,
                        child: _rail(
                          art,
                          title: title,
                          // An empty card's subtitle is empty too: two lines.
                          cardTitle: cardTitle,
                          subtitle: cardTitle,
                          count: 3,
                          end: switch (kind) {
                            NfRailEndKind.none => null,
                            NfRailEndKind.page => _end(),
                            NfRailEndKind.action => _textEnd(),
                          },
                        ),
                      ),
                      preset: preset,
                      textScale: scale,
                    );
                    final why =
                        '${preset.name} ×$scale ${art.name} title "$title" '
                        'card "${cardTitle ?? 'Card'}" ${kind.name}';
                    expect(tester.takeException(), isNull, reason: why);
                    expect(
                      NfRail.heightOf(
                        tester.element(find.byType(NfRail)),
                        art: art,
                        end: kind,
                      ),
                      tester.getSize(find.byType(NfRail)).height,
                      reason: why,
                    );
                  }
                }
              }
            }
          }
        }
      },
    );

    testWidgets(
      'a rail whose count grows in place lays out its new extent in the same frame',
      (tester) async {
        // How far the row scrolls past its 390 dp view with [n] cards: the
        // start gutter, the places, and the end padding, the gutter less the
        // last card's gap. Every place is a card's, so the extent is exact
        // whichever cards are built. (A TV's end tile, not yet built, is
        // reckoned at a card's extent by the list until it is: the TV case
        // below checks where the tile goes instead.)
        double past(int n) {
          final tokens = tester.element(find.byType(NfRail)).nf;
          final sizes = tokens.sizes;
          final gutter = tokens.spacing.gutter;
          return gutter +
              n * (sizes.poster.width + sizes.railGapPoster) +
              gutter -
              sizes.railGapPoster -
              390;
        }

        for (final generation in [null, 1]) {
          for (final reduceMotion in [false, true]) {
            final count = ValueNotifier<int>(8);
            addTearDown(count.dispose);
            await pumpKit(
              tester,
              ValueListenableBuilder<int>(
                valueListenable: count,
                builder: (_, n, _) =>
                    _rail(NfRailArt.poster, count: n, generation: generation),
              ),
              reduceMotion: reduceMotion,
            );
            final why = 'generation $generation, Reduce Motion $reduceMotion';
            final position = _row(tester);
            expect(
              position.maxScrollExtent,
              moreOrLessEquals(past(8)),
              reason: why,
            );
            // Cards 0 to 4 are built, the view and one card past it; 5 to 7
            // are not, so no card the row builds tells it of the count.
            expect(_mounted(tester), [0, 1, 2, 3, 4], reason: why);
            for (final n in [15, 20, 12]) {
              count.value = n;
              // One frame: the extent follows the count in it.
              await tester.pump();
              expect(
                position.maxScrollExtent,
                moreOrLessEquals(past(n)),
                reason: '$why: $n',
              );
            }
          }
        }
      },
    );

    testWidgets(
      'a rail given a generation keeps the cards it built while it stays the same and its count only grows, and builds them again for a new one',
      (tester) async {
        final built = <int>[];
        late StateSetter rebuild;
        var generation = 1;
        var count = 8;
        await pumpKit(
          tester,
          StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return _rail(
                NfRailArt.poster,
                count: count,
                generation: generation,
                built: built,
              );
            },
          ),
        );
        // The cards the rail builds as it is built again with [to] and [n].
        Future<List<int>> again({int? to, int? n}) async {
          built.clear();
          rebuild(() {
            generation = to ?? generation;
            count = n ?? count;
          });
          await tester.pump();
          return [...built]..sort();
        }

        // The view and one card past it.
        expect(built, [0, 1, 2, 3, 4]);
        // The same generation and count: no card is built again.
        expect(await again(), isEmpty);
        // The count grows: still none, and none comes into view.
        expect(await again(n: 12), isEmpty);
        // A scroll of one card builds the card it brings in, and no other.
        built.clear();
        final sizes = tester.element(find.byType(NfRail)).nf.sizes;
        _row(tester).jumpTo(sizes.poster.width + sizes.railGapPoster);
        await tester.pump();
        expect(built, [5]);
        expect(_mounted(tester), [0, 1, 2, 3, 4, 5]);
        // A new generation builds every card the row holds again.
        expect(await again(to: 2), [0, 1, 2, 3, 4, 5]);
        // So does a count that shrinks, under the same generation.
        expect(await again(n: 10), [0, 1, 2, 3, 4, 5]);
        expect(await again(), isEmpty);
        expect(
          [for (var i = 0; i <= 5; i++) _built(i).evaluate().length],
          [1, 1, 1, 1, 1, 1],
        );
      },
    );

    testWidgets(
      'a rail given no generation builds its built cards again at each build',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tv,
        ]) {
          final built = <int>[];
          late StateSetter rebuild;
          var count = 8;
          await pumpKit(
            tester,
            StatefulBuilder(
              builder: (context, setState) {
                rebuild = setState;
                return _rail(
                  NfRailArt.poster,
                  count: count,
                  built: built,
                  end: _end(),
                );
              },
            ),
            preset: preset,
          );
          final first = [...built]..sort();
          expect(first, isNotEmpty, reason: preset.name);
          // The same count builds the same cards again; one that grows builds
          // them again too, with any the new count brings into the cache.
          for (final n in [8, 12]) {
            built.clear();
            rebuild(() => count = n);
            await tester.pump();
            expect(
              [...built]..sort(),
              n == 8 ? first : containsAll(first),
              reason: '${preset.name}: $n',
            );
          }
        }
      },
    );

    testWidgets(
      'on a TV a rail that keeps its cards keeps its end tile last in its row, saying and doing what its end says now',
      (tester) async {
        // A press aims at what takes the pointer, the tile's NfInteractive
        // over its box, and a tap that would miss fails the case rather than
        // printing a warning (Ruling 3E-34, the review's M3).
        final fatal = WidgetController.hitTestWarningShouldBeFatal;
        WidgetController.hitTestWarningShouldBeFatal = true;
        addTearDown(() => WidgetController.hitTestWarningShouldBeFatal = fatal);
        final built = <int>[];
        final pressed = <String>[];
        late StateSetter rebuild;
        var count = 4;
        var label = 'View all';
        // Which build of the caller's made the end: each press says it.
        var version = 0;
        await pumpKit(
          tester,
          StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              final heard = '$label #$version';
              return _rail(
                NfRailArt.poster,
                count: count,
                generation: 1,
                built: built,
                end: NfRailEnd(
                  label: label,
                  onPressed: () => pressed.add(heard),
                ),
              );
            },
          ),
          preset: FormFactorPreset.tv,
        );
        final tile = find.byKey(const ValueKey('nf.endTile'));
        final press = find.ancestor(
          of: tile,
          matching: find.byType(NfInteractive),
        );
        final sizes = tester.element(find.byType(NfRail)).nf.sizes;
        expect(built, [0, 1, 2, 3]);
        // A new end, as every build of its caller makes: the cards are kept,
        // and a press of the tile calls the end the rail has now.
        built.clear();
        rebuild(() => version++);
        await tester.pump();
        expect(built, isEmpty);
        await tester.tap(press);
        expect(pressed, ['View all #1']);
        // An end that says something else is drawn at once.
        rebuild(() {
          version++;
          label = 'See all';
        });
        await tester.pump();
        expect(
          find.descendant(of: tile, matching: find.text('See all')),
          findsOneWidget,
        );
        // A count that grows puts the tile after the new last card.
        rebuild(() {
          version++;
          count = 6;
        });
        await tester.pump();
        expect(
          tester.getTopLeft(tile).dx,
          tester.getTopLeft(_card(NfRailArt.poster, 5)).dx +
              sizes.poster.width +
              sizes.railGapPoster,
        );
        await tester.tap(press);
        expect(pressed, ['View all #1', 'See all #3']);
        expect(tester.takeException(), isNull);
      },
    );
  });

  // Plan 3G, Task 3G-10a (Ruling 3G-12), and plan 3I, SR1: a rail header's
  // source tag and note, as Search's sections draw them, "Nimbus · SkyStream
  // · 8 results". The kit holds no strings: the tag and the note are the
  // test's own.

  testWidgets(
    'a header with a tag draws its badge after the title, outlined and in capitals, and is heard as title, tag, note',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final opens in [null, _viewAll()]) {
          await pumpKit(
            tester,
            _tagged(opens: opens, maxLines: 1),
            preset: preset,
          );
          final why = '${preset.name} ${opens?.label}';
          expect(tester.takeException(), isNull, reason: why);
          final badge = find.byType(NfCardBadge);
          // The tag is drawn in capitals through nfCaps, on an outlined card
          // badge: the tag as written is drawn nowhere.
          expect(
            [
              find
                  .descendant(of: badge, matching: find.text(nfCaps(_tag)))
                  .evaluate()
                  .length,
              find.text(_tag).evaluate().length,
            ],
            [1, 0],
            reason: why,
          );
          expect(
            [
              tester.widget<NfCardBadge>(badge).label,
              tester.widget<NfCardBadge>(badge).tone,
            ],
            [_tag, NfCardBadgeTone.outlined],
            reason: why,
          );
          // The title from the gutter, as the title of a rail with no tag,
          // then the badge, 8 dp from it and 6 on a TV (the board's 12 px),
          // in the middle of the title's line, then the note, as far from it.
          final box = tester.getRect(badge);
          final title = tester.getRect(find.text('Nimbus'));
          final note = tester.getRect(find.text(_note));
          expect(
            [
              title.left,
              box.left - title.right,
              box.center.dy,
              note.left - box.right,
            ],
            [
              moreOrLessEquals(_gutterOf(tester)),
              moreOrLessEquals(_tagGapOf(preset)),
              moreOrLessEquals(title.center.dy),
              moreOrLessEquals(_tagGapOf(preset)),
            ],
            reason: why,
          );
          // One heading, heard as the title, the tag and the note, in that
          // order, and then as the way to the row's page where it is one.
          final heard = [
            'Nimbus, SkyStream, 8 results',
            if (opens != null && !preset.isTv) 'View all',
          ].join(', ');
          final heading = tester.getSemantics(find.text('Nimbus'));
          expect(
            heading,
            isSemantics(isHeader: true, label: heard),
            reason: why,
          );
          expect(heading.getSemanticsData().headingLevel, 2, reason: why);
          expect(_labels(tester), [heard], reason: why);
        }
      }
      // A tag alone is heard as the title and the tag; a note alone as the
      // title and the note, with no badge.
      await pumpKit(tester, _tagged(note: null));
      expect(_labels(tester), ['Nimbus, SkyStream']);
      await pumpKit(tester, _tagged(tag: null));
      expect(
        [_labels(tester), find.byType(NfCardBadge).evaluate().length],
        [
          ['Nimbus, 8 results'],
          0,
        ],
      );
      handle.dispose();
    },
  );

  testWidgets(
    'a note follows the title in text-3, and goes before a title of one line is cut',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        await pumpKit(tester, _tagged(tag: null), preset: preset);
        final why = preset.name;
        final gap = _tagGapOf(preset);
        final title = tester.getRect(find.text('Nimbus'));
        final note = tester.getRect(find.text(_note));
        // Right after the title, its gap from it, on the title's first
        // baseline (Ruling 3G-72).
        expect(
          [note.left - title.right, _baselineOf(tester, find.text(_note))],
          [
            moreOrLessEquals(gap),
            moreOrLessEquals(
              _baselineOf(tester, find.text('Nimbus')),
              epsilon: 0.01,
            ),
          ],
          reason: why,
        );
        // The label ramp in text-3, on one line, cut with an ellipsis.
        final label = tester
            .element(find.byType(NfSectionHeader))
            .nf
            .typography
            .label;
        final text = tester.widget<Text>(find.text(_note));
        expect(
          [
            text.style!.fontSize,
            text.style!.height,
            text.style!.fontWeight,
            text.maxLines,
            text.softWrap,
            text.overflow,
          ],
          [
            label.fontSize,
            label.height,
            label.fontWeight,
            1,
            false,
            TextOverflow.ellipsis,
          ],
          reason: why,
        );
        expectColor(text.style!.color!, 0xFF808080, reason: why);

        // A rail's long title is cut beside its badge, which is drawn whole
        // right after the cut, and its note is gone, with a page or without
        // (Ruling 3G-73, as the program lead changed it on 25 December, after
        // a name of 16 letters was cut there on a phone).
        for (final end in [null, _end()]) {
          await pumpKit(
            tester,
            Align(
              alignment: AlignmentDirectional.topStart,
              child: _rail(
                NfRailArt.poster,
                title: _longTitle,
                tag: _tag,
                note: _note,
                count: 3,
                end: end,
              ),
            ),
            preset: preset,
          );
          final at = '$why ${end?.label}';
          expect(tester.takeException(), isNull, reason: at);
          final cut = tester.renderObject<RenderParagraph>(
            find.text(_longTitle),
          );
          final badge = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.byType(NfCardBadge),
              matching: find.byType(RichText),
            ),
          );
          expect(
            [
              _drawn(tester),
              cut.didExceedMaxLines,
              badge.didExceedMaxLines,
              tester.getRect(find.byType(NfCardBadge)).left -
                  tester.getRect(find.text(_longTitle)).right,
            ],
            [
              (badge: true, note: false),
              isTrue,
              isFalse,
              moreOrLessEquals(gap),
            ],
            reason: at,
          );
        }

        // The note goes, whole, as soon as the title would be cut, and the
        // badge only where the title keeps no four of its ems beside it
        // (Rulings 3G-71 and 3G-73). In a box that holds the title, the badge,
        // the note and the gaps with half a dp to spare, all three show; half
        // a dp short of that, the note goes, and the title stays whole. In a
        // box that holds four ems of the title beside the badge, the title is
        // cut; half a dp short of that, the badge goes, and the title has its
        // room as well.
        await pumpKit(
          tester,
          _tagged(title: _middleTitle, maxLines: 1),
          preset: preset,
        );
        final badgeWidth = tester.getSize(find.byType(NfCardBadge)).width;
        final noteWidth = tester
            .renderObject<RenderParagraph>(find.text(_note))
            .getMaxIntrinsicWidth(double.infinity);
        final titleWidth = tester
            .renderObject<RenderParagraph>(find.text(_middleTitle))
            .getMaxIntrinsicWidth(double.infinity);
        final floor = 4 * _emOf(tester.element(find.byType(NfSectionHeader)));
        expect(titleWidth, greaterThan(floor + gap), reason: why);
        for (final (room, drawn, titled) in [
          (
            titleWidth + gap + badgeWidth + gap + noteWidth + 0.5,
            (badge: true, note: true),
            titleWidth,
          ),
          (
            titleWidth + gap + badgeWidth + gap + noteWidth - 0.5,
            (badge: true, note: false),
            titleWidth,
          ),
          (
            floor + gap + badgeWidth + 0.5,
            (badge: true, note: false),
            floor + 0.5,
          ),
          (
            floor + gap + badgeWidth - 0.5,
            (badge: false, note: false),
            math.min(titleWidth, floor + gap + badgeWidth - 0.5),
          ),
        ]) {
          await pumpKit(
            tester,
            Center(
              child: SizedBox(
                width: 2 * _gutterOf(tester) + room,
                child: _tagged(title: _middleTitle, maxLines: 1),
              ),
            ),
            preset: preset,
          );
          final at = '$why, $room dp';
          expect(tester.takeException(), isNull, reason: at);
          expect(_drawn(tester), drawn, reason: at);
          expect(
            [
              tester.getSize(find.text(_middleTitle)).width,
              if (drawn.badge) tester.getSize(find.byType(NfCardBadge)).width,
              if (drawn.note) tester.getSize(find.text(_note)).width,
            ],
            [
              // A cut one is as wide as its letters, so up to the next less.
              titled < titleWidth
                  ? inInclusiveRange(titled - 24, titled + .01)
                  : moreOrLessEquals(titled),
              if (drawn.badge) moreOrLessEquals(badgeWidth),
              if (drawn.note) moreOrLessEquals(noteWidth),
            ],
            reason: at,
          );
        }

        // A title that wraps keeps its longest word before the note goes, as
        // it keeps it beside an action, and wraps in the room the note
        // leaves.
        const words = 'Nimbus Lumen';
        await pumpKit(tester, _tagged(title: words), preset: preset);
        final longest = tester
            .renderObject<RenderParagraph>(find.text(words))
            .getMinIntrinsicWidth(double.infinity);
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width:
                  2 * _gutterOf(tester) +
                  badgeWidth +
                  2 * gap +
                  longest +
                  noteWidth / 2,
              child: _tagged(title: words),
            ),
          ),
          preset: preset,
        );
        expect(tester.takeException(), isNull, reason: why);
        expect(_drawn(tester), (badge: true, note: false), reason: why);
        expect(
          [
            tester.getSize(find.text(words)).width,
            tester.getSize(find.text(words)).height,
          ],
          [
            moreOrLessEquals(longest + gap + noteWidth / 2),
            moreOrLessEquals(
              2 * _lineOf(tester.element(find.byType(NfSectionHeader))),
            ),
          ],
          reason: why,
        );
      }
    },
  );

  testWidgets(
    'the header is as high with a tag and a note as without, at 1×, 1.5× and 2× text, on a phone and a TV',
    (tester) async {
      // A one-line title, as a rail's is (Ruling 3E-10): a title that wraps
      // has the less room beside a badge and a note, and may wrap again.
      // The short tag keeps both parts at 2× where there is room for them,
      // and the longer one loses them as Ruling 3G-71 has it.
      const plain = ValueKey<String>('plain');
      const tagged = ValueKey<String>('tagged');
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ]) {
        for (final scale in [1.0, 1.5, 2.0]) {
          for (final title in ['Nimbus', _longTitle]) {
            for (final tag in [_tag, _shortTag]) {
              for (final (opens, action) in [
                (null, null),
                (_viewAll(), null),
                (null, _clearAll()),
              ]) {
                await pumpKit(
                  tester,
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _tagged(
                        key: plain,
                        title: title,
                        tag: null,
                        note: null,
                        maxLines: 1,
                        opens: opens,
                        action: action,
                      ),
                      _tagged(
                        key: tagged,
                        title: title,
                        tag: tag,
                        maxLines: 1,
                        opens: opens,
                        action: action,
                      ),
                    ],
                  ),
                  preset: preset,
                  textScale: scale,
                );
                final why =
                    '${preset.name} ×$scale ${title.length} characters, '
                    '$tag, ${(opens ?? action)?.label}';
                expect(tester.takeException(), isNull, reason: why);
                final line = _lineOf(tester.element(find.byKey(tagged)));
                // As high as the header without them: the badge's box and
                // the note's line are no taller than the title's line, each
                // as high as it is, shown or gone.
                expect(
                  [
                    tester.getSize(find.byKey(tagged)).height,
                    tester
                            .renderObject<RenderBox>(find.byType(NfCardBadge))
                            .getMaxIntrinsicHeight(double.infinity) <=
                        line,
                    tester
                            .renderObject<RenderBox>(find.text(_note))
                            .getMaxIntrinsicHeight(double.infinity) <=
                        line,
                  ],
                  [tester.getSize(find.byKey(plain)).height, isTrue, isTrue],
                  reason: why,
                );
              }
            }
          }
        }
      }
    },
  );

  testWidgets(
    'NfRail hands its tag and note to its header, and heightOf is unchanged',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final (scale, title) in [
          for (final scale in [1.0, 1.5, 2.0])
            for (final title in [_longTitle, _middleTitle]) (scale, title),
        ]) {
          for (final kind in NfRailEndKind.values) {
            final end = switch (kind) {
              NfRailEndKind.none => null,
              NfRailEndKind.page => _end(),
              NfRailEndKind.action => _textEnd(),
            };
            final why = '${preset.name} ×$scale ${kind.name}: $title';
            // The rail's height with [tag] and [note], three cards in view,
            // so that a TV's end tile is too.
            Future<double> heightWith({String? tag, String? note}) async {
              await pumpKit(
                tester,
                Align(
                  alignment: AlignmentDirectional.topStart,
                  child: _rail(
                    NfRailArt.poster,
                    title: title,
                    tag: tag,
                    note: note,
                    count: 3,
                    end: end,
                  ),
                ),
                preset: preset,
                textScale: scale,
              );
              expect(tester.takeException(), isNull, reason: why);
              return tester.getSize(find.byType(NfRail)).height;
            }

            final without = await heightWith();
            final height = await heightWith(tag: _tag, note: _note);
            final header = tester.widget<NfSectionHeader>(
              find.byType(NfSectionHeader),
            );
            expect(
              [
                header.title,
                header.tag,
                header.note,
                header.maxLines,
                find.text(nfCaps(_tag)).evaluate().length,
                find.text(_note).evaluate().length,
              ],
              [title, _tag, _note, 1, 1, 1],
              reason: why,
            );
            expect(
              tester.getSemantics(find.text(title)),
              isSemantics(
                isHeader: true,
                label: _heard('$title, $_tag, $_note', end, preset),
              ),
              reason: why,
            );
            // A TV's end tile is named by the title and the tag (Ruling 3G-72).
            if (end != null && preset.isTv) {
              expect(
                find.bySemanticsLabel('${end.label}, $title, $_tag'),
                findsOneWidget,
                reason: why,
              );
            }
            expect(
              [
                height,
                NfRail.heightOf(
                  tester.element(find.byType(NfRail)),
                  art: NfRailArt.poster,
                  end: kind,
                ),
              ],
              [without, without],
              reason: why,
            );
            // The rail lays its header out in a box of that height, so what
            // the header draws must lie inside its box: the badge and the
            // note, where they show. At 1× the badge does, and the note where
            // the title is whole beside both: the middle one is on the wide
            // screens, and the long one nowhere.
            final drawn = _drawn(tester);
            if (scale == 1.0) {
              expect(drawn.badge, isTrue, reason: why);
              if (title == _longTitle) {
                expect(drawn.note, isFalse, reason: why);
              } else if (preset != FormFactorPreset.phonePortrait) {
                expect(drawn.note, isTrue, reason: why);
              }
            }
            final box = tester.getRect(find.byType(NfSectionHeader));
            for (final (shows, part) in [
              (drawn.badge, find.byType(NfCardBadge)),
              (drawn.note, find.text(_note)),
            ]) {
              if (!shows) continue;
              final rect = tester.getRect(part);
              expect(
                [
                  rect.left >= box.left - 1e-6,
                  rect.top >= box.top - 1e-6,
                  rect.right <= box.right + 1e-6,
                  rect.bottom <= box.bottom + 1e-6,
                ],
                [isTrue, isTrue, isTrue, isTrue],
                reason: '$why: $rect in $box',
              );
            }
          }
        }
      }
      handle.dispose();
    },
  );

  testWidgets(
    'right to left the title is at the right, then the badge and the note to its left',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final inRail in [false, true]) {
          await pumpKit(
            tester,
            inRail
                ? Align(
                    alignment: AlignmentDirectional.topStart,
                    child: _rail(
                      NfRailArt.poster,
                      title: 'Nimbus',
                      tag: _tag,
                      note: _note,
                      count: 3,
                      end: _end(),
                    ),
                  )
                : _tagged(opens: _viewAll(), maxLines: 1),
            preset: preset,
            direction: TextDirection.rtl,
          );
          final why = '${preset.name}${inRail ? ' rail' : ''}';
          expect(tester.takeException(), isNull, reason: why);
          final gap = _tagGapOf(preset);
          final gutter = _gutterOf(tester);
          final badge = tester.getRect(find.byType(NfCardBadge));
          final title = tester.getRect(find.text('Nimbus'));
          final note = tester.getRect(find.text(_note));
          // From the start, the right: the title from the gutter, then the
          // badge, then the note, each its gap after the one before.
          expect(
            [
              preset.logicalSize.width - title.right,
              title.left - badge.right,
              badge.left - note.right,
            ],
            [
              moreOrLessEquals(gutter),
              moreOrLessEquals(gap),
              moreOrLessEquals(gap),
            ],
            reason: why,
          );
          // Off a TV the arrow is behind them all, 2 dp to the note's left.
          if (!preset.isTv) {
            expect(
              note.left -
                  tester.getRect(find.byKey(const ValueKey('nf.arrow'))).right,
              moreOrLessEquals(2),
              reason: why,
            );
          }
          // Heard in the same order.
          expect(
            tester.getSemantics(find.text('Nimbus')),
            isSemantics(
              isHeader: true,
              label: _heard('Nimbus, SkyStream, 8 results', _end(), preset),
            ),
            reason: why,
          );
        }
      }
      handle.dispose();
    },
  );

  // Task 3G-10a's fix round (Rulings 3G-71 to 3G-74): the title's floor at
  // large text, the note on the title's baseline, a TV's tile named with the
  // tag, a wrapped title's first line, the row's intrinsic height, and no
  // empty tag or note.

  testWidgets(
    'at large text a tagged title keeps its floor: the note goes first, then the badge, each whole',
    (tester) async {
      final handle = tester.ensureSemantics();
      // A poster rail with a page, [width] dp wide on a phone, at [scale]:
      // which of its badge and note show. It checks that the rule picked
      // them from the parts' widths, that each part that shows is whole,
      // that the title has what they leave and at least its floor, and that
      // every part is heard.
      Future<({bool badge, bool note})> shown(
        String title,
        String tag,
        String note,
        double scale, {
        double width = 390,
      }) async {
        await pumpKit(
          tester,
          Align(
            alignment: AlignmentDirectional.topStart,
            child: SizedBox(
              width: width,
              child: _rail(
                NfRailArt.poster,
                title: title,
                tag: tag,
                note: note,
                count: 3,
                end: _end(),
              ),
            ),
          ),
          textScale: scale,
        );
        final why =
            '$width dp ×$scale $tag, ${title.length} characters, '
            '$note';
        expect(tester.takeException(), isNull, reason: why);
        // Each part's whole width, and the room the header gives the three.
        final room = tester
            .renderObject<RenderBox>(_titleRow())
            .constraints
            .maxWidth;
        final badgeWidth = tester
            .renderObject<RenderBox>(find.byType(NfCardBadge))
            .getMaxIntrinsicWidth(double.infinity);
        final titleWidth = tester
            .renderObject<RenderParagraph>(find.text(title))
            .getMaxIntrinsicWidth(double.infinity);
        final noteText = tester.renderObject<RenderParagraph>(find.text(note));
        final noteWidth = noteText.getMaxIntrinsicWidth(double.infinity);
        final header = tester.element(find.byType(NfSectionHeader));
        // In large text the title keeps its whole line (plan 7C, R5).
        final floor =
            header.nf.typography.isLarge(MediaQuery.textScalerOf(header))
            ? titleWidth
            : math.min(titleWidth, 4 * _emOf(header));
        const gap = 8.0;
        // The rule: the note goes where the title's line, the badge, the note
        // and the gaps don't all fit, and the badge then where the badge, its
        // gap and the floor still don't.
        final noteShows =
            badgeWidth + gap + titleWidth + gap + noteWidth <= room;
        final badgeShows = noteShows || badgeWidth + gap + floor <= room;
        final drawn = _drawn(tester);
        expect(drawn, (badge: badgeShows, note: noteShows), reason: why);
        final left =
            room -
            (drawn.badge ? badgeWidth + gap : 0) -
            (drawn.note ? gap + noteWidth : 0);
        // The widest letter that a cut line may lack.
        final letter = titleWidth <= left ? 1e-6 : 1.2 * _emOf(header);
        expect(
          [
            // The title at the row's start, whether a part goes or not, and
            // what shows after it, each its gap from the one before.
            tester.getTopLeft(find.text(title)).dx -
                tester.getTopLeft(_titleRow()).dx,
            [
              if (drawn.badge)
                tester.getTopLeft(find.byType(NfCardBadge)).dx -
                    tester.getTopRight(find.text(title)).dx,
              if (drawn.note)
                tester.getTopLeft(find.text(note)).dx -
                    tester.getTopRight(find.byType(NfCardBadge)).dx,
            ],
            // As it is drawn: in large text a line longer than its room is
            // smaller there than it was laid out.
            tester.getRect(find.text(title)).width,
            // One that is longer than the row has all of it, but for what the
            // next letter would have needed.
            tester.getRect(find.text(title)).width >=
                math.min(floor, room) - letter,
            if (drawn.badge) ...[
              tester.getSize(find.byType(NfCardBadge)).width,
              tester
                  .renderObject<RenderParagraph>(
                    find.descendant(
                      of: find.byType(NfCardBadge),
                      matching: find.byType(RichText),
                    ),
                  )
                  .didExceedMaxLines,
            ],
            if (drawn.note) ...[
              tester.getSize(find.text(note)).width,
              noteText.didExceedMaxLines,
            ],
          ],
          [
            moreOrLessEquals(0),
            [
              if (drawn.badge) moreOrLessEquals(gap),
              if (drawn.note) moreOrLessEquals(gap),
            ],
            titleWidth <= left
                ? moreOrLessEquals(titleWidth)
                : inInclusiveRange(left - letter, left + 1e-6),
            isTrue,
            if (drawn.badge) ...[moreOrLessEquals(badgeWidth), isFalse],
            if (drawn.note) ...[moreOrLessEquals(noteWidth), isFalse],
          ],
          reason: why,
        );
        // A part that goes is still heard.
        expect(
          tester.getSemantics(find.text(title)),
          isSemantics(isHeader: true, label: '$title, $tag, $note, View all'),
          reason: why,
        );
        return drawn;
      }

      const all = (badge: true, note: true);
      const badgeOnly = (badge: true, note: false);
      const titleOnly = (badge: false, note: false);
      // "Nimbus", 3.6 of its ems, from 1× to 2× on a 390-dp phone, as the
      // review measured it: it is never cut, and the note goes before it
      // would be, then the badge.
      const scales = [1.0, 1.25, 1.5, 1.75, 2.0];
      const nimbus = {
        _longTag: [all, all, badgeOnly, badgeOnly, titleOnly],
        _tag: [all, all, all, badgeOnly, badgeOnly],
        _shortTag: [all, all, all, all, badgeOnly],
      };
      final met = <String, List<({bool badge, bool note})>>{};
      for (final tag in nimbus.keys) {
        for (final scale in scales) {
          (met[tag] ??= []).add(await shown('Nimbus', tag, _note, scale));
          expect(
            tester
                .renderObject<RenderParagraph>(find.text('Nimbus'))
                .didExceedMaxLines,
            isFalse,
            reason: '$tag ×$scale',
          );
        }
      }
      expect(met, nimbus);
      // A long title at 1×: it is cut beside every tag, and has the room of
      // either note.
      for (final width in [390.0, 360.0]) {
        for (final tag in [_longTag, _tag, _shortTag]) {
          for (final note in [_note, _longNote]) {
            expect(
              await shown(_extendedTitle, tag, note, 1, width: width),
              badgeOnly,
              reason: '$width dp $tag $note',
            );
          }
        }
      }
      // A title as long as the one that was cut for its note on a phone: whole
      // beside the longest tag, and on a narrower phone beside the shortest.
      for (final (width, tag) in [(390.0, _longTag), (360.0, _shortTag)]) {
        final drawn = await shown(_middleTitle, tag, _note, 1, width: width);
        expect(
          [
            drawn.badge,
            tester
                .renderObject<RenderParagraph>(find.text(_middleTitle))
                .didExceedMaxLines,
          ],
          [isTrue, isFalse],
          reason: '$width dp',
        );
      }
      // The case that loses its badge: at 1.5× under the middle tag, the
      // long title is drawn alone, in all the room.
      expect(await shown(_extendedTitle, _tag, _note, 1.5), titleOnly);
      handle.dispose();
    },
  );

  testWidgets(
    "the note sits on the title's first baseline and the badge in the middle of its first line, at 1×, 1.5× and 2×, on a phone and a TV, either way",
    (tester) async {
      const plain = ValueKey<String>('plain');
      const tagged = ValueKey<String>('tagged');
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ]) {
        for (final scale in [1.0, 1.5, 2.0]) {
          for (final direction in TextDirection.values) {
            await pumpKit(
              tester,
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _tagged(key: plain, tag: null, note: null),
                  _tagged(key: tagged, tag: _shortTag),
                ],
              ),
              preset: preset,
              textScale: scale,
              direction: direction,
            );
            final why = '${preset.name} ×$scale ${direction.name}';
            expect(tester.takeException(), isNull, reason: why);
            // The short tag leaves room for all three.
            expect(_drawn(tester), (badge: true, note: true), reason: why);
            final titleText = find.descendant(
              of: find.byKey(tagged),
              matching: find.text('Nimbus'),
            );
            final title = tester.getRect(titleText);
            final note = tester.getRect(find.text(_note));
            final line = _lineOf(tester.element(find.byKey(tagged)));
            // The note's text is smaller than the title's, so its line lies
            // within the title's, and the header is as high as without it.
            expect(
              [
                _baselineOf(tester, find.text(_note)),
                tester.getRect(find.byType(NfCardBadge)).center.dy,
                note.top >= title.top - 1e-6,
                note.bottom <= title.top + line + 1e-6,
                tester.getSize(find.byKey(tagged)).height,
              ],
              [
                moreOrLessEquals(_baselineOf(tester, titleText), epsilon: 0.01),
                moreOrLessEquals(title.center.dy),
                isTrue,
                isTrue,
                tester.getSize(find.byKey(plain)).height,
              ],
              reason: why,
            );
          }
        }
      }
    },
  );

  testWidgets(
    "with a tag a TV's end tile is named by its label, the title and the tag",
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final tag in [null, _tag]) {
        await pumpKit(
          tester,
          Align(
            alignment: AlignmentDirectional.topStart,
            child: _rail(
              NfRailArt.poster,
              title: 'Nimbus',
              tag: tag,
              note: _note,
              count: 3,
              end: _end(),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        final why = 'tag: $tag';
        expect(tester.takeException(), isNull, reason: why);
        // Without a tag: "View all, Nimbus" (1C Ruling 77).
        final (name, other) = tag == null
            ? ('View all, Nimbus', 'View all, Nimbus, SkyStream')
            : ('View all, Nimbus, SkyStream', 'View all, Nimbus');
        expect(
          [
            find
                .descendant(
                  of: find.byType(Scrollable),
                  matching: find.bySemanticsLabel(name),
                )
                .evaluate()
                .length,
            find.bySemanticsLabel(other).evaluate().length,
          ],
          [1, 0],
          reason: why,
        );
      }
      // A TV row that keeps its cards names its end tile again when its tag
      // changes, as it draws it again when its label does.
      late StateSetter rebuild;
      var tag = _tag;
      await pumpKit(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return Align(
              alignment: AlignmentDirectional.topStart,
              child: _rail(
                NfRailArt.poster,
                title: 'Nimbus',
                tag: tag,
                note: _note,
                count: 3,
                end: _end(),
                generation: 1,
              ),
            );
          },
        ),
        preset: FormFactorPreset.tv,
      );
      expect(find.bySemanticsLabel('View all, Nimbus, SkyStream'), findsOne);
      rebuild(() => tag = _longTag);
      await tester.pump();
      expect(
        [
          find
              .bySemanticsLabel('View all, Nimbus, CloudStream')
              .evaluate()
              .length,
          find
              .bySemanticsLabel('View all, Nimbus, SkyStream')
              .evaluate()
              .length,
        ],
        [1, 0],
      );
      handle.dispose();
    },
  );

  testWidgets(
    'a title that wraps keeps the badge in the middle of its first line and the note on its first baseline',
    (tester) async {
      const words = 'Nimbus Lumen';
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        await pumpKit(tester, _tagged(title: words), preset: preset);
        final why = preset.name;
        final badgeWidth = tester.getSize(find.byType(NfCardBadge)).width;
        final noteWidth = tester.getSize(find.text(_note)).width;
        final longest = tester
            .renderObject<RenderParagraph>(find.text(words))
            .getMinIntrinsicWidth(double.infinity);
        // A narrow box: room for the badge, the note and the title's longest
        // word, and a dp more, so the title wraps onto two lines.
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width:
                  2 * _gutterOf(tester) +
                  badgeWidth +
                  2 * _tagGapOf(preset) +
                  longest +
                  1 +
                  noteWidth,
              child: _tagged(title: words),
            ),
          ),
          preset: preset,
        );
        expect(tester.takeException(), isNull, reason: why);
        expect(_drawn(tester), (badge: true, note: true), reason: why);
        final title = tester.getRect(find.text(words));
        final line = _lineOf(tester.element(find.byType(NfSectionHeader)));
        final row = tester.renderObject<RenderBox>(_titleRow());
        // On the first line, not in the middle of the title's two, and the
        // row as high as the title, as its intrinsic height says too.
        expect(
          [
            title.height,
            tester.getRect(find.byType(NfCardBadge)).center.dy,
            _baselineOf(tester, find.text(_note)),
            tester.getSize(find.byType(NfSectionHeader)).height,
            row.getMinIntrinsicHeight(row.constraints.maxWidth),
            row.getMaxIntrinsicHeight(row.constraints.maxWidth),
          ],
          [
            moreOrLessEquals(2 * line),
            moreOrLessEquals(title.top + line / 2),
            moreOrLessEquals(
              _baselineOf(tester, find.text(words)),
              epsilon: 0.01,
            ),
            moreOrLessEquals(title.height),
            moreOrLessEquals(title.height),
            moreOrLessEquals(title.height),
          ],
          reason: why,
        );
      }
    },
  );

  testWidgets(
    "a tagged row's intrinsic height follows its cut order: where the note goes, a title that wraps has the room it leaves",
    (tester) async {
      const words = 'Nimbus Lumen';
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        await pumpKit(
          tester,
          _tagged(title: words, note: _longNote),
          preset: preset,
        );
        final why = preset.name;
        final gap = _tagGapOf(preset);
        final badgeWidth = tester.getSize(find.byType(NfCardBadge)).width;
        final noteWidth = tester.getSize(find.text(_longNote)).width;
        final whole = tester.getSize(find.text(words)).width;
        final longest = tester
            .renderObject<RenderParagraph>(find.text(words))
            .getMinIntrinsicWidth(double.infinity);
        // Unbounded, the row is as wide as its three parts whole. In the
        // room it has here, all three show, and it is as high as the title's
        // one line, with the note on its baseline in it.
        final wide = tester.renderObject<RenderBox>(_titleRow());
        final line = _lineOf(tester.element(find.byType(NfSectionHeader)));
        expect(
          [
            wide.getMaxIntrinsicWidth(double.infinity),
            wide.getMinIntrinsicHeight(wide.constraints.maxWidth),
            wide.getMaxIntrinsicHeight(wide.constraints.maxWidth),
          ],
          [
            moreOrLessEquals(badgeWidth + gap + whole + gap + noteWidth),
            moreOrLessEquals(line),
            moreOrLessEquals(line),
          ],
          reason: why,
        );
        // The title's one line is narrower than its longest word, a gap and
        // the note: in a box between the two, the note goes, and the title
        // has its one line in the room the note leaves.
        final spare = longest + gap + noteWidth - whole;
        expect(spare, greaterThan(0), reason: why);
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width:
                  2 * _gutterOf(tester) + badgeWidth + gap + whole + spare / 2,
              child: _tagged(title: words, note: _longNote),
            ),
          ),
          preset: preset,
        );
        expect(tester.takeException(), isNull, reason: why);
        expect(_drawn(tester), (badge: true, note: false), reason: why);
        final row = tester.renderObject<RenderBox>(_titleRow());
        expect(
          [
            row.size.height,
            row.getMinIntrinsicHeight(row.constraints.maxWidth),
            row.getMaxIntrinsicHeight(row.constraints.maxWidth),
          ],
          [
            moreOrLessEquals(line),
            moreOrLessEquals(line),
            moreOrLessEquals(line),
          ],
          reason: why,
        );
      }
    },
  );

  test('an empty tag or note is refused: null says there is none', () {
    for (final (tag, note) in <(String?, String?)>[('', null), (null, '')]) {
      expect(
        () => NfSectionHeader(title: 'Nimbus', tag: tag, note: note),
        throwsAssertionError,
        reason: '$tag $note',
      );
    }
  });

  kitGolden(
    'nf_rail_tagged',
    () => const _RailTaggedSpecimen(),
    presets: const [FormFactorPreset.phonePortrait, FormFactorPreset.tv],
  ); // a tagged rail with a note over one whose long title is cut before its note

  // Task 3F-13c (Ruling 3F-79): the rail's inset, the page's room at each
  // side before its gutter, which the caller gives. The rail's box and its
  // row's view run its full width: at rest the first card and the title
  // start on the inset and the gutter, and the last card or a TV's end tile
  // ends on them; a card scrolled under the inset is drawn on to the view's
  // edge; a TV's focus line is 30 % of the whole view (AA:141); and the
  // arrows sit inside the inset. With none, the rail is laid out as before.
  // Seen on the owner's phone, 25 December: "View All" beside a single result
  // opened a page of that result. The program lead's word on SRCH-13.
  group('an end that goes where all the cards fit', () {
    const heading = ValueKey<String>('nf.viewAll');
    const tile = ValueKey<String>('nf.endTile');

    // Two posters on a phone take two gutters, their widths and the gap between
    // them.
    const two = 2 * 20.0 + 2 * 112 + 10;

    Future<void> pump(
      WidgetTester tester, {
      required int count,
      int maxItems = 20,
      bool whenFits = false,
      bool isPage = true,
      double? width,
      EdgeInsetsDirectional inset = EdgeInsetsDirectional.zero,
      FormFactorPreset preset = FormFactorPreset.phonePortrait,
    }) => pumpKit(
      tester,
      Align(
        alignment: AlignmentDirectional.topStart,
        child: SizedBox(
          width: width,
          child: NfRail(
            id: 'row',
            title: 'Trending',
            itemCount: count,
            maxItems: maxItems,
            art: NfRailArt.poster,
            inset: inset,
            gap: 16,
            end: NfRailEnd(
              label: 'View all',
              onPressed: () {},
              isPage: isPage,
              whenFits: whenFits,
            ),
            itemBuilder: (_, i) => NfPosterCard(
              artwork: const ColoredBox(color: Color(0xFF223344)),
              title: 'Card $i',
              stopId: 'row.card.$i',
              order: i,
              onTap: () {},
            ),
          ),
        ),
      ),
      preset: preset,
    );

    testWidgets(
      'off a TV the heading opens the page from the first card that the row has no room for, and nothing moves',
      (tester) async {
        await pump(tester, count: 6);
        final rail = tester.getSize(find.byType(NfRail));
        final title = tester.getTopLeft(find.text('Trending'));
        final first = tester.getRect(_card(NfRailArt.poster, 0));
        for (final (count, width, inset, stands) in [
          (1, 390.0, 0.0, false),
          (2, 390.0, 0.0, false),
          (3, 390.0, 0.0, true),
          (2, two, 0.0, false),
          (2, two - 0.5, 0.0, true),
          // The page's own room at the sides is none for the cards.
          (2, two + 23, 24.0, true),
          (2, two + 24, 24.0, false),
        ]) {
          await pump(
            tester,
            count: count,
            width: width,
            inset: EdgeInsetsDirectional.only(end: inset),
          );
          final why = '$count in $width dp, $inset of it the page\'s';
          expect(tester.takeException(), isNull, reason: why);
          expect(
            find.byKey(heading),
            stands ? findsOneWidget : findsNothing,
            reason: why,
          );
          expect(
            [
              tester.getSize(find.byType(NfRail)).height,
              tester.getTopLeft(find.text('Trending')),
              tester.getRect(_card(NfRailArt.poster, 0)),
            ],
            [rail.height, title, first],
            reason: why,
          );
        }
      },
    );

    testWidgets(
      'a row that shows as many cards as it may keeps its end, as there may be more; so does an end that stands anyway, and Clear all',
      (tester) async {
        await pump(tester, count: 2, maxItems: 2);
        expect(find.byKey(heading), findsOneWidget);
        await pump(tester, count: 1, whenFits: true);
        expect(find.byKey(heading), findsOneWidget);
        await pump(tester, count: 1, whenFits: true, isPage: false);
        expect(find.byType(NfButton), findsOneWidget);
        // An end stands anyway unless its caller says otherwise.
        expect(_end().whenFits, isTrue);
      },
    );

    testWidgets('on a TV the tile goes the same way, and Right on the last '
        'card stays there', (tester) async {
      await pump(tester, count: 3, preset: FormFactorPreset.tv);
      expect(find.byKey(tile), findsNothing);
      await press(tester, 'D R R');
      expect(focusedStopId(), 'row.card.2');
      await press(tester, 'R');
      expect(focusedStopId(), 'row.card.2');
      // Eight cards of 112 and their gaps are more than 960 dp hold.
      await pump(tester, count: 8, preset: FormFactorPreset.tv);
      await press(tester, 'D${'R' * 8}');
      expect(find.byKey(tile), findsOneWidget);
      expect(focusedStopId(), 'row.end');
    });

    testWidgets('cards that come bring the end, and the card with focus keeps '
        'it', (tester) async {
      for (final (preset, end) in [
        (FormFactorPreset.desktop, heading),
        (FormFactorPreset.tv, tile),
      ]) {
        final count = ValueNotifier<int>(2);
        addTearDown(count.dispose);
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfButton(
                label: 'Above',
                onPressed: () {},
                stopId: 'above',
                autofocus: true,
              ),
              ValueListenableBuilder<int>(
                valueListenable: count,
                builder: (_, n, _) => _rail(
                  NfRailArt.poster,
                  count: n,
                  end: NfRailEnd(
                    label: 'View all',
                    onPressed: () {},
                    whenFits: false,
                  ),
                ),
              ),
            ],
          ),
          preset: preset,
        );
        final why = preset.name;
        expect(find.byKey(end), findsNothing, reason: why);
        await press(tester, 'DR');
        final second = focusedStopId();
        expect(second, 'row.card.1', reason: why);
        final card = tester.element(_card(NfRailArt.poster, 1));
        count.value = 19;
        await tester.pump();
        expect(focusedStopId(), second, reason: why);
        expect(
          tester.element(_card(NfRailArt.poster, 1)),
          same(card),
          reason: why,
        );
        if (preset.isTv) await press(tester, 'R' * 18);
        expect(find.byKey(end), findsOneWidget, reason: why);
        // And one that goes again leaves focus on a card.
        count.value = 2;
        await tester.pump();
        await tester.pump();
        expect(find.byKey(end), findsNothing, reason: why);
        expect(focusedStopId(), 'row.card.1', reason: why);
      }
    });

    testWidgets(
      'a heading that becomes a stop after the cards comes before them in '
      'a group that goes by order, given its place',
      (tester) async {
        final count = ValueNotifier<int>(2);
        addTearDown(count.dispose);
        await pumpKit(
          tester,
          FocusGroup(
            id: 'page',
            kind: FocusGroupKind.list,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FocusGroup(
                  id: 'row.band',
                  kind: FocusGroupKind.list,
                  order: 0,
                  child: ValueListenableBuilder<int>(
                    valueListenable: count,
                    builder: (_, n, _) => NfRail(
                      id: 'row',
                      title: 'Trending',
                      itemCount: n,
                      art: NfRailArt.poster,
                      headingOrder: 0,
                      end: NfRailEnd(
                        label: 'View all',
                        onPressed: () {},
                        whenFits: false,
                      ),
                      itemBuilder: (_, i) => NfPosterCard(
                        artwork: const ColoredBox(color: Color(0xFF223344)),
                        title: 'Card $i',
                        stopId: 'row.card.$i',
                        order: i,
                        autofocus: i == 0,
                        onTap: () {},
                      ),
                    ),
                  ),
                ),
                FocusGroup(
                  id: 'under',
                  kind: FocusGroupKind.row,
                  order: 1,
                  child: NfButton(
                    label: 'Under',
                    onPressed: () {},
                    stopId: 'under.button',
                  ),
                ),
              ],
            ),
          ),
        );
        expect(focusedStopId(), 'row.card.0');
        count.value = 6;
        await tester.pump();
        expect(find.byKey(heading), findsOneWidget);
        expect(focusedStopId(), 'row.card.0');
        final way = <String?>[];
        for (final key in ['D', 'U', 'U', 'D']) {
          await press(tester, key);
          way.add(focusedStopId());
        }
        expect(way, [
          'under.button',
          'row.card.0',
          'row.viewAll',
          'row.card.0',
        ]);
      },
    );
  });

  group('the inset', () {
    // A TV rail's room at the start, the shell's 40 dp, and a made-up
    // cutout's 24 dp at the end.
    const inset = EdgeInsetsDirectional.only(start: 40, end: 24);

    testWidgets(
      'with an inset the first card and the title start on the inset and the gutter, and the row ends on them, in both directions',
      (tester) async {
        for (final (preset, gutter) in [
          (FormFactorPreset.phoneLandscape, 20.0),
          (FormFactorPreset.desktop, 48.0),
          (FormFactorPreset.tv, 48.0),
        ]) {
          for (final direction in TextDirection.values) {
            final why = '${preset.name} ${direction.name}';
            await pumpKit(
              tester,
              _insetRail(inset, count: 12, end: _end()),
              preset: preset,
              direction: direction,
            );
            final edges = _Edges(tester, direction);
            // The rail's box and its row's view run the full width.
            final box = tester.getRect(find.byType(NfRail));
            final view = tester.getRect(_rowScrollable());
            expect(
              [box.left, box.width, view.left, view.width],
              [0, edges.width, 0, edges.width],
              reason: why,
            );
            expect(
              [
                edges.start(_card(NfRailArt.poster, 0)),
                edges.start(find.text('Trending')),
              ],
              [40 + gutter, 40 + gutter],
              reason: why,
            );
            // At the row's end: the last card, or a TV's end tile, ends on
            // them too.
            _row(tester).jumpTo(_row(tester).maxScrollExtent);
            await tester.pumpAndSettle();
            expect(
              edges.end(
                preset.isTv
                    ? find.byKey(const ValueKey<String>('nf.endTile'))
                    : _card(NfRailArt.poster, 11),
              ),
              24 + gutter,
              reason: why,
            );
          }
        }
      },
    );

    testWidgets("a card scrolled under the inset is drawn to the view's edge", (
      tester,
    ) async {
      for (final direction in TextDirection.values) {
        final why = direction.name;
        await pumpKit(
          tester,
          _insetRail(inset),
          preset: FormFactorPreset.tv,
          direction: direction,
        );
        final edges = _Edges(tester, direction);
        // Card 0 leads at 40 + 48 dp at rest. 190 dp along it lies under the
        // inset at the start, its last 10 dp still in view: it is drawn.
        _row(tester).jumpTo(190);
        await tester.pump();
        final first = _built(0);
        expect(
          edges.start(first) + tester.getSize(first).width,
          10,
          reason: '$why: under the inset at the start',
        );
        expect(_painted(tester, first), isTrue, reason: why);
        // 40 dp along, card 7 leads 16 dp short of the far edge, under the
        // inset at the end: it is drawn too.
        _row(tester).jumpTo(40);
        await tester.pump();
        final far = _built(7);
        expect(
          edges.width - edges.start(far),
          16,
          reason: '$why: under the inset at the end',
        );
        expect(_painted(tester, far), isTrue, reason: why);
        // And nothing above the row clips it at the inset, which would hide
        // the cards the list draws there (Ruling 3F-81; Task 3F-13c's
        // review, M2): the no-clip case's check, with an inset.
        expect(
          find.ancestor(
            of: find.byType(ListView),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is ClipRect ||
                  w is ClipRRect ||
                  w is ClipPath ||
                  w is ClipOval,
            ),
          ),
          findsNothing,
          reason: why,
        );
      }
    });

    testWidgets('with no inset the rail is laid out as before', (tester) async {
      // Today's numbers, with no inset given and with a zero one: the first
      // card and the title on the gutter, the row's view the window's, and
      // the row's end, its last card or a TV's end tile, on the gutter at the
      // far side, 20 cards long.
      for (final given in [null, EdgeInsetsDirectional.zero]) {
        for (final (preset, gutter, max) in [
          (FormFactorPreset.phonePortrait, 20.0, 20 + 20 * 122 - 10 + 20 - 390),
          (FormFactorPreset.desktop, 48.0, 48 + 20 * 192 - 16 + 48 - 1440),
          (FormFactorPreset.tv, 48.0, 48 + 20 * 128 + 112 + 48 - 960),
        ]) {
          final why = '${preset.name}, ${given ?? 'none given'}';
          await pumpKit(tester, _insetRail(given, end: _end()), preset: preset);
          final edges = _Edges(tester, TextDirection.ltr);
          final view = tester.getRect(_rowScrollable());
          expect(
            [
              view.left,
              view.width,
              edges.start(_card(NfRailArt.poster, 0)),
              edges.start(find.text('Trending')),
            ],
            [0, edges.width, gutter, gutter],
            reason: why,
          );
          _row(tester).jumpTo(_row(tester).maxScrollExtent);
          await tester.pumpAndSettle();
          expect(
            edges.end(
              preset.isTv
                  ? find.byKey(const ValueKey<String>('nf.endTile'))
                  : _card(NfRailArt.poster, 19),
            ),
            gutter,
            reason: why,
          );
          // The row's length, as it settles once a TV's end tile is laid
          // out: until then the list reckons it from the places it has built.
          expect(
            [_row(tester).maxScrollExtent, _row(tester).pixels],
            [max, max],
            reason: why,
          );
        }
      }
      // The arrows 8 dp inside the row's edges, and a click a page of the
      // view less both gutters and one card with its gap (KC-ARROWS).
      await pumpKit(tester, _insetRail(null), preset: FormFactorPreset.desktop);
      _row(tester).jumpTo(192);
      await tester.pump();
      await hover(tester, _card(NfRailArt.poster, 3));
      final edges = _Edges(tester, TextDirection.ltr);
      expect(
        [
          edges.start(_arrowDisc('nf.arrowStart')),
          edges.end(_arrowDisc('nf.arrowEnd')),
        ],
        [8, 8],
      );
      await tester.tap(find.byKey(const ValueKey<String>('nf.arrowEnd')));
      await tester.pumpAndSettle();
      expect(_row(tester).pixels, 192 + 1440 - 2 * 48 - (176 + 16));
      // A TV's focus line 30 % of the way in (TVN-07).
      await pumpKit(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NfButton(
              label: 'Above',
              onPressed: () {},
              stopId: 'above',
              autofocus: true,
            ),
            _insetRail(null),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      await press(
        tester,
        'D R R R R R',
        between: const Duration(milliseconds: 400),
      );
      expect(
        [focusedStopId(), tester.getTopLeft(_card(NfRailArt.poster, 5)).dx],
        ['row.card.5', closeTo(0.30 * 960, .01)],
      );
    });

    testWidgets("on a TV the focus line is 30 % of the row's full view", (
      tester,
    ) async {
      // The shell's 40 dp at the start: the line is 30 % of the whole 960 dp
      // view, 288 dp, as on a page with no inset, and not 30 % of the 920 dp
      // past the inset, 316 dp in.
      for (final direction in TextDirection.values) {
        final why = direction.name;
        final on = direction == TextDirection.ltr ? 'R' : 'L';
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfButton(
                label: 'Above',
                onPressed: () {},
                stopId: 'above',
                autofocus: true,
              ),
              _insetRail(const EdgeInsetsDirectional.only(start: 40)),
            ],
          ),
          preset: FormFactorPreset.tv,
          direction: direction,
        );
        final edges = _Edges(tester, direction);
        const glide = Duration(milliseconds: 400);
        await press(tester, 'D${on * 5}', between: glide);
        expect(
          [focusedStopId(), edges.start(_card(NfRailArt.poster, 5))],
          ['row.card.5', closeTo(0.30 * 960, .01)],
          reason: why,
        );
        // The row still stops at its end, the last card on the gutter.
        await press(tester, on * 14, between: glide);
        expect(
          [focusedStopId(), edges.end(_card(NfRailArt.poster, 19))],
          ['row.card.19', closeTo(48, .01)],
          reason: why,
        );
      }
    });

    testWidgets('off a TV the arrows sit inside the inset', (tester) async {
      // Under Reduce Motion too, where a click jumps the row by the same
      // step it would glide by (Ruling 3F-81; Task 3F-13c's review, M4).
      for (final reduceMotion in [false, true]) {
        for (final direction in TextDirection.values) {
          final why =
              '${direction.name}${reduceMotion ? ', Reduce Motion' : ''}';
          await pumpKit(
            tester,
            _insetRail(inset),
            preset: FormFactorPreset.desktop,
            direction: direction,
            reduceMotion: reduceMotion,
          );
          _row(tester).jumpTo(192);
          await tester.pump();
          await hover(tester, _card(NfRailArt.poster, 3));
          final edges = _Edges(tester, direction);
          // Each disc 8 dp inside the inset at its side.
          expect(
            [
              edges.start(_arrowDisc('nf.arrowStart')),
              edges.end(_arrowDisc('nf.arrowEnd')),
            ],
            [40 + 8, 24 + 8],
            reason: why,
          );
          // A click pages the row by its view less both insets, both gutters
          // and one card with its gap.
          await tester.tap(find.byKey(const ValueKey<String>('nf.arrowEnd')));
          await tester.pumpAndSettle();
          expect(
            _row(tester).pixels,
            192 + 1440 - 40 - 24 - 2 * 48 - (176 + 16),
            reason: why,
          );
        }
      }
    });
  });
}

/// A rail, `row`, of [count] cards of [art], each card `row.card.<index>`,
/// titled [title]. Each card is titled `Card <index>`, or [cardTitle] when
/// given. [built] hears each index the rail builds, and [onTap] each card
/// tapped. [captionLines], when given, is passed on; null leaves the rail's
/// default. [generation], [tag] and [note] are the rail's.
NfRail _rail(
  NfRailArt art, {
  String title = 'Trending',
  String? cardTitle,
  int count = 8,
  int maxItems = 20,
  NfRailEnd? end,
  String? subtitle,
  String? hoverLine,
  int? captionLines,
  int? generation,
  String? tag,
  String? note,
  void Function(int index)? onTap,
  List<int>? built,
}) {
  Widget card(BuildContext context, int i) {
    built?.add(i);
    const artwork = ColoredBox(color: Color(0xFF223344));
    return art == NfRailArt.poster
        ? NfPosterCard(
            artwork: artwork,
            title: cardTitle ?? 'Card $i',
            subtitle: subtitle,
            hoverLine: hoverLine,
            stopId: 'row.card.$i',
            order: i,
            onTap: () => onTap?.call(i),
          )
        : NfWideCard(
            artwork: artwork,
            title: cardTitle ?? 'Card $i',
            subtitle: subtitle,
            hoverLine: hoverLine,
            stopId: 'row.card.$i',
            order: i,
            onTap: () => onTap?.call(i),
            size: art == NfRailArt.wide
                ? NfWideCardSize.landscape
                : NfWideCardSize.continueWatching,
          );
  }

  return captionLines == null
      ? NfRail(
          id: 'row',
          title: title,
          itemCount: count,
          maxItems: maxItems,
          art: art,
          end: end,
          generation: generation,
          itemBuilder: card,
          tag: tag,
          note: note,
        )
      : NfRail(
          id: 'row',
          title: title,
          itemCount: count,
          maxItems: maxItems,
          art: art,
          end: end,
          captionLines: captionLines,
          generation: generation,
          itemBuilder: card,
          tag: tag,
          note: note,
        );
}

/// A section name too long for one line of a rail on any preset.
const String _longTitle =
    'Because you watched a great many things lately, here are a great many '
    'more things that the people who watched them watched as well, and then '
    'a great many more things besides those';

/// The indices of the poster cards the rail has built, in view or in its
/// cache, in order.
List<int> _mounted(WidgetTester tester) => [
  for (final card in tester.widgetList<NfPosterCard>(
    find.byType(NfPosterCard, skipOffstage: false),
  ))
    card.order!,
]..sort();

/// Card [i] of a rail of [art].
Finder _card(NfRailArt art, int i) => find.widgetWithText(
  art == NfRailArt.poster ? NfPosterCard : NfWideCard,
  'Card $i',
);

/// A View all end that calls [onPressed].
NfRailEnd _end([VoidCallback? onPressed]) =>
    NfRailEnd(label: 'View all', onPressed: onPressed ?? () {});

/// A Clear all end, the header's text button, that calls [onPressed].
NfRailEnd _textEnd([VoidCallback? onPressed]) =>
    NfRailEnd(label: 'Clear all', onPressed: onPressed ?? () {}, isPage: false);

/// What a screen reader hears of the heading [says] of a rail with [end] on
/// [preset]: off a TV a heading that opens a page says so.
String _heard(String says, NfRailEnd? end, FormFactorPreset preset) =>
    end != null && end.isPage && !preset.isTv ? '$says, ${end.label}' : says;

/// The made-up source tag of the tagged headers (Ruling 3G-12), written as a
/// caller writes it, so that its capitals are the kit's.
const String _tag = 'SkyStream';

/// The made-up note of the tagged headers.
const String _note = '8 results';

/// A header titled [title] with [tag] and [note], "SkyStream", "Nimbus" and
/// "8 results" by default, and [opens], [action] and [maxLines] as given.
NfSectionHeader _tagged({
  Key? key,
  String title = 'Nimbus',
  String? tag = _tag,
  String? note = _note,
  NfAction? opens,
  NfAction? action,
  int? maxLines,
}) => NfSectionHeader(
  key: key,
  title: title,
  tag: tag,
  note: note,
  opens: opens,
  action: action,
  maxLines: maxLines,
);

/// The page that a header opens.
NfAction _viewAll() => NfAction(label: 'View all', onPressed: () {});

/// A header's Clear all action, its text button.
NfAction _clearAll() => NfAction(label: 'Clear all', onPressed: () {});

/// The gutter of the page the one header is on.
double _gutterOf(WidgetTester tester) =>
    tester.element(find.byType(NfSectionHeader)).nf.spacing.gutter;

/// The gap between a header's title and its badge, and before its note, on
/// [preset]: 8 dp, and 6 on a TV, the board's 12 px (plan 3I, SR1).
double _tagGapOf(FormFactorPreset preset) => preset.isTv ? 6 : 8;

/// A made-up tag as long as the longest system's name, "CloudStream", for
/// Ruling 3G-71's cases.
const String _longTag = 'CloudStream';

/// A made-up tag as short as the shortest system's name, "Nuvio".
const String _shortTag = 'Nuvio';

/// A made-up note longer than [_note].
const String _longNote = '20 results';

/// A made-up title wider than a phone's heading has room for beside a badge
/// and a note, and than four of its ems: the review's (Ruling 3G-73).
const String _extendedTitle = 'Streaming Community Extended';

/// A made-up title longer than four of its ems that a phone's heading holds
/// whole beside the longest tag, once its note is gone.
const String _middleTitle = 'Lantern Archive';

/// The row of the one tagged heading on the page: its title, its badge and
/// its note.
Finder _titleRow() => find.byWidgetPredicate(
  (widget) => widget.runtimeType.toString() == '_TitleRow',
);

/// Which of its badge and note the one heading on the page with both paints.
///
/// A part that goes is neither laid out nor painted (Ruling 3G-71), and a
/// part that went keeps what it had, so this asks the row which of its parts
/// it paints, not the part: its children are the title, the badge and the
/// note, in that order.
({bool badge, bool note}) _drawn(WidgetTester tester) {
  final row = tester.renderObject(_titleRow());
  final parts = <RenderObject>[];
  row.visitChildren(parts.add);
  expect(parts, hasLength(3), reason: 'a row with a badge and a note');
  final context = _PaintedParts();
  row.paint(context, Offset.zero);
  return (
    badge: context.painted.contains(parts[1]),
    note: context.painted.contains(parts.last),
  );
}

/// A painting context that keeps the children it is asked to paint, and
/// paints none of them.
class _PaintedParts extends TestRecordingPaintingContext {
  _PaintedParts() : super(TestRecordingCanvas());

  /// The children asked for, in order.
  final List<RenderObject> painted = [];

  @override
  void paintChild(RenderObject child, Offset offset) => painted.add(child);
}

/// How far down the screen the first baseline of the one text [finder] finds
/// lies.
///
/// A test may not ask a laid-out box for its baseline, which only its parent
/// may, so this asks for the baseline the text has in the constraints it was
/// laid out in: the same text in the same width.
double _baselineOf(WidgetTester tester, Finder finder) {
  final text = tester.renderObject<RenderBox>(finder);
  return tester.getTopLeft(finder).dy +
      text.getDryBaseline(text.constraints, TextBaseline.alphabetic)!;
}

/// The em of a header's title in [context]: the title style's font size at
/// the text scale (Ruling 3G-73).
double _emOf(BuildContext context) =>
    MediaQuery.textScalerOf(context)
        .scale(context.nf.typography.titleM.fontSize!);

/// The line of a header's title in [context] at the text scale, in whole dp
/// as the kit reads one (`scaledLineHeight`).
double _lineOf(BuildContext context) => scaledLineHeight(
  MediaQuery.textScalerOf(context),
  context.nf.typography.titleM,
);

/// The labels of the semantics nodes on the screen, in reading order.
List<String> _labels(WidgetTester tester) {
  final labels = <String>[];
  void visit(SemanticsNode node) {
    if (node.label.isNotEmpty) labels.add(node.label);
    for (final child in node.debugListChildrenInOrder(
      DebugSemanticsDumpOrder.traversalOrder,
    )) {
      visit(child);
    }
  }

  visit(
    tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!,
  );
  return labels;
}

/// The scroll of the one rail on the page.
ScrollPosition _row(WidgetTester tester) =>
    tester.state<ScrollableState>(_rowScrollable()).position;

/// The scrollable of the one rail on the page.
Finder _rowScrollable() =>
    find.descendant(of: find.byType(NfRail), matching: find.byType(Scrollable));

/// Poster card [i] of the rail, built in view or in the row's cache.
Finder _built(int i) =>
    find.widgetWithText(NfPosterCard, 'Card $i', skipOffstage: false);

/// The golden's specimen (1C Ruling 56): "Trending", a poster rail, over "New
/// on Nimbus", a 16:9 rail, each with a View all end.
///
/// - A phone and a desktop show the arrow behind each title. A TV shows both
///   rows ending in their tiles, with the first poster focused.
/// - On a desktop the poster row is scrolled one card in, and then a mouse comes
///   to rest in the gap after the card in its middle, so both arrows show and
///   no card is hovered.
class _RailSpecimen extends StatefulWidget {
  const _RailSpecimen();

  @override
  State<_RailSpecimen> createState() => _RailSpecimenState();
}

class _RailSpecimenState extends State<_RailSpecimen> {
  /// The device of the specimen's mouse, one of its own. The test binding
  /// forgets every mouse when the test ends.
  static const int _mouse = 7;

  static const List<String> _titles = [
    'Low Orbit',
    'Glass Harbor',
    'Kettle & Crow',
    'Iron Choir',
    'Tidewater',
    'Midnight Ferry',
    'Hollow Peak',
    'Neon Ronin',
  ];

  static const List<Color> _arts = [
    Color(0xFF335577),
    Color(0xFF5B3A29),
    Color(0xFF2E4A3B),
    Color(0xFF4A2E4F),
    Color(0xFF2B3F5C),
    Color(0xFF5C4B2B),
  ];

  /// The poster in the middle of the desktop's row once it has scrolled.
  final GlobalKey _middle = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollOneCardIn());
  }

  /// On a desktop, scrolls the poster row one card in, and rests the mouse once
  /// that is laid out.
  void _scrollOneCardIn() {
    final middle = _middle.currentContext;
    if (!mounted ||
        middle == null ||
        context.nf.device != DeviceClass.desktop) {
      return;
    }
    final sizes = context.nf.sizes;
    Scrollable.of(middle).position
        .jumpTo(sizes.poster.width + sizes.railGapPoster);
    WidgetsBinding.instance.addPostFrameCallback((_) => _restMouse());
  }

  /// Adds the mouse in the gap after the middle poster, level with its art's
  /// centre: over the row, and over no card.
  void _restMouse() {
    final card = _middle.currentContext?.findRenderObject();
    if (!mounted || card is! RenderBox || !card.attached) return;
    final sizes = context.nf.sizes;
    final gap = sizes.railGapPoster;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final at = card.localToGlobal(
      Offset(
        rtl ? -gap / 2 : card.size.width + gap / 2,
        sizes.poster.height / 2,
      ),
    );
    GestureBinding.instance.handlePointerEvent(
      PointerAddedEvent(
        kind: PointerDeviceKind.mouse,
        device: _mouse,
        position: at,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tv = context.nf.device == DeviceClass.tv;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        NfRail(
          id: 'trending',
          title: 'Trending',
          // A TV's four posters leave room for the tile in view.
          itemCount: tv ? 4 : 12,
          art: NfRailArt.poster,
          end: const NfRailEnd(label: 'View all', onPressed: _none),
          itemBuilder: (context, i) => NfPosterCard(
            key: i == 3 ? _middle : null,
            artwork: ColoredBox(color: _arts[i % _arts.length]),
            title: _titles[i % _titles.length],
            subtitle: i.isEven ? 'Movie · 2026' : 'Series · Stremio',
            stopId: 'trending.card.$i',
            order: i,
            autofocus: tv && i == 0,
            onTap: _none,
          ),
        ),
        SizedBox(height: context.nf.spacing.rowGap),
        NfRail(
          id: 'nimbus',
          title: 'New on Nimbus',
          itemCount: tv ? 3 : 6,
          art: NfRailArt.wide,
          end: const NfRailEnd(label: 'View all', onPressed: _none),
          itemBuilder: (context, i) => NfWideCard(
            artwork: ColoredBox(color: _arts[(i + 3) % _arts.length]),
            title: _titles[(i + 4) % _titles.length],
            subtitle: 'S1 E${i + 1}',
            progress: i == 1 ? .34 : null,
            stopId: 'nimbus.card.$i',
            order: i,
            onTap: _none,
          ),
        ),
      ],
    );
  }
}

/// The golden's specimen of caption lines and the text-button end (Ruling
/// 3C-18): "Because you watched", a one-line poster rail whose cards have
/// subtitles that it does not draw, over "History", a two-line Continue
/// watching rail whose end is Clear all: the header's small text button off a
/// TV, and the row's end tile on a TV.
class _RailLinesSpecimen extends StatelessWidget {
  const _RailLinesSpecimen();

  @override
  Widget build(BuildContext context) {
    const titles = _RailSpecimenState._titles;
    const arts = _RailSpecimenState._arts;
    final tv = context.nf.device == DeviceClass.tv;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        NfRail(
          id: 'because',
          title: 'Because you watched',
          captionLines: 1,
          itemCount: tv ? 6 : 10,
          art: NfRailArt.poster,
          itemBuilder: (context, i) => NfPosterCard(
            artwork: ColoredBox(color: arts[i % arts.length]),
            title: titles[i % titles.length],
            subtitle: 'Movie · 2026',
            stopId: 'because.card.$i',
            order: i,
            onTap: _none,
          ),
        ),
        SizedBox(height: context.nf.spacing.rowGap),
        NfRail(
          id: 'history',
          title: 'History',
          // A TV's three cards leave room for the tile in view.
          itemCount: tv ? 3 : 5,
          art: NfRailArt.continueWatching,
          end: const NfRailEnd(
            label: 'Clear all',
            onPressed: _none,
            isPage: false,
          ),
          itemBuilder: (context, i) => NfWideCard(
            artwork: ColoredBox(color: arts[(i + 2) % arts.length]),
            title: titles[(i + 3) % titles.length],
            subtitle: i == 0 ? 'S1 E1 · Pilot' : 'S1 E${i + 1}',
            progress: (i + 1) / 6,
            size: NfWideCardSize.continueWatching,
            stopId: 'history.card.$i',
            order: i,
            onTap: _none,
          ),
        ),
      ],
    );
  }
}

/// The golden's specimen of a rail header's source tag and note (Ruling
/// 3G-12): "Nimbus", a poster rail tagged SkyStream with the note "8
/// results", over a poster rail tagged Stremio whose long title is cut before
/// its note, "20 results". A phone shows the arrow behind each title, and a
/// TV each row's end tile under a header that is text.
class _RailTaggedSpecimen extends StatelessWidget {
  const _RailTaggedSpecimen();

  @override
  Widget build(BuildContext context) {
    const titles = _RailSpecimenState._titles;
    const arts = _RailSpecimenState._arts;
    final tv = context.nf.device == DeviceClass.tv;
    Widget poster(String rail, int i) => NfPosterCard(
      artwork: ColoredBox(color: arts[i % arts.length]),
      title: titles[i % titles.length],
      subtitle: i.isEven ? 'Movie · 2026' : 'Series · 2025',
      stopId: '$rail.card.$i',
      order: i,
      onTap: _none,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        NfRail(
          id: 'nimbus',
          title: 'Nimbus',
          tag: 'SkyStream',
          note: '8 results',
          // A TV's four posters leave room for the tile in view.
          itemCount: tv ? 4 : 8,
          art: NfRailArt.poster,
          end: const NfRailEnd(label: 'View all', onPressed: _none),
          itemBuilder: (context, i) => poster('nimbus', i),
        ),
        SizedBox(height: context.nf.spacing.rowGap),
        NfRail(
          id: 'archive',
          title:
              'The Lumen Archive of Classic Cinema, Serials, Documentaries, '
              'Rare Broadcasts and Restored Silent Films from Around the World',
          tag: 'Stremio',
          note: '20 results',
          itemCount: tv ? 3 : 20,
          art: NfRailArt.poster,
          end: const NfRailEnd(label: 'View all', onPressed: _none),
          itemBuilder: (context, i) => poster('archive', i + 2),
        ),
      ],
    );
  }
}

void _none() {}

/// A poster rail, `row`, of [count] cards titled `Card <index>`, as [_rail]
/// builds them, with [end]: given [inset], or, where it is null, built with
/// no inset at all, the rail's default (Task 3F-13c).
NfRail _insetRail(
  EdgeInsetsDirectional? inset, {
  int count = 20,
  NfRailEnd? end,
}) {
  Widget card(BuildContext context, int i) => NfPosterCard(
    artwork: const ColoredBox(color: Color(0xFF223344)),
    title: 'Card $i',
    stopId: 'row.card.$i',
    order: i,
    onTap: () {},
  );
  return inset == null
      ? NfRail(
          id: 'row',
          title: 'Trending',
          itemCount: count,
          art: NfRailArt.poster,
          end: end,
          itemBuilder: card,
        )
      : NfRail(
          id: 'row',
          title: 'Trending',
          itemCount: count,
          art: NfRailArt.poster,
          end: end,
          inset: inset,
          itemBuilder: card,
        );
}

/// The disc of the arrow keyed [arrow], `nf.arrowStart` or `nf.arrowEnd`.
Finder _arrowDisc(String arrow) => find.descendant(
  of: find.byKey(ValueKey<String>(arrow)),
  matching: find.byKey(const ValueKey<String>('nf.surface')),
);

/// Whether the row's list paints the place that holds the card [card] finds,
/// as a frame paints it: a list paints a place only while the place crosses
/// its view, and keeps the rest it has built, past its edges, unpainted.
bool _painted(WidgetTester tester, Finder card) {
  var place = tester.renderObject(card);
  while (place.parent is! RenderSliverMultiBoxAdaptor) {
    place = place.parent!;
  }
  final list = place.parent! as RenderSliverMultiBoxAdaptor;
  final context = _PaintedParts();
  list.paint(context, Offset.zero);
  return context.painted.contains(place);
}

/// Distances from the window's edges, as [direction] reads them: from its
/// start edge, the left in left-to-right, and from its end edge.
final class _Edges {
  _Edges(this.tester, this.direction)
    : width = tester.view.physicalSize.width / tester.view.devicePixelRatio;

  final WidgetTester tester;

  final TextDirection direction;

  /// The window's width, in dp.
  final double width;

  /// How far what [finder] finds starts from the start edge.
  double start(Finder finder) {
    final rect = tester.getRect(finder);
    return direction == TextDirection.ltr ? rect.left : width - rect.right;
  }

  /// How far what [finder] finds ends from the end edge.
  double end(Finder finder) {
    final rect = tester.getRect(finder);
    return direction == TextDirection.ltr ? width - rect.right : rect.left;
  }
}
