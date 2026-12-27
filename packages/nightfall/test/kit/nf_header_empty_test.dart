import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart'
    show DebugSemanticsDumpOrder, SemanticsNode;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        FocusStop,
        InitialFocus,
        NfContext;
import 'package:nightfall/src/focus/focus_engine.dart' show focusRegistryOf;
import 'package:nightfall/src/kit/cards/nf_section_header.dart';
import 'package:nightfall/src/kit/controls/nf_button.dart';
import 'package:nightfall/src/kit/controls/nf_chip.dart';
import 'package:nightfall/src/kit/feedback/nf_empty_state.dart';
import 'package:nightfall/src/kit/icons/nf_icons.dart';
import 'package:nightfall/src/kit/interaction/nf_focus_ring.dart'
    show NfFocusRing, NfRingPlacement;
import 'package:nightfall/src/kit/interaction/nf_interactive.dart';
import 'package:sky_test/sky_test.dart';

import '../support/kit_harness.dart';
import '../support/probes.dart';

NfEmptyState empty({
  String a = 'Select Provider',
  String b = 'Go to Extensions',
  String? c,
}) => NfEmptyState(
  icon: NfIcons.puzzle,
  title: 'Select a provider to start watching',
  body: 'Pick a provider to fill Home, or install one from Extensions.',
  primary: NfAction(label: a, onPressed: () {}),
  secondary: NfAction(label: b, onPressed: () {}),
  tertiary: c == null ? null : NfAction(label: c, onPressed: () {}),
);

/// A Library-like screen on a TV (the wave's re-review, P9): its own
/// InitialFocus names its Downloads tab, and its content is an empty state,
/// with a button or without, while [empty] is true, and a download after.
Widget _library({
  required ValueListenable<bool> empty,
  required bool withAction,
}) => InitialFocus(
  stopId: 'library.tab.downloads',
  child: Column(
    children: [
      FocusGroup(
        id: 'library.tabs',
        kind: FocusGroupKind.tabs,
        selectedStopId: 'library.tab.downloads',
        child: Row(
          children: [
            NfChip(
              label: 'Bookmarks',
              stopId: 'library.tab.bookmarks',
              onSelected: (_) {},
            ),
            NfChip(
              label: 'Downloads',
              selected: true,
              stopId: 'library.tab.downloads',
              onSelected: (_) {},
            ),
          ],
        ),
      ),
      Expanded(
        child: ValueListenableBuilder<bool>(
          valueListenable: empty,
          builder: (context, isEmpty, _) => isEmpty
              ? Center(
                  child: NfEmptyState(
                    icon: NfIcons.download,
                    title: 'No downloads yet',
                    primary: withAction
                        ? NfAction(
                            label: 'Browse',
                            onPressed: () {},
                            stopId: 'empty.browse',
                          )
                        : null,
                  ),
                )
              : Center(
                  child: NfButton(
                    label: 'A download',
                    stopId: 'downloads.0',
                    onPressed: () {},
                  ),
                ),
        ),
      ),
    ],
  ),
);

/// An empty state that claims no focus (plan 3E, Ruling 3E-38), as Home's
/// states are: its primary, Choose provider, is the stop `empty.choose`.
Widget _unclaimed() => NfEmptyState(
  icon: NfIcons.puzzle,
  title: 'Alpha isn\'t available',
  primary: NfAction(
    label: 'Choose provider',
    onPressed: () {},
    stopId: 'empty.choose',
  ),
  claimFocus: false,
);

/// An extensions-like screen on a TV (the final re-review, P9c): its own
/// InitialFocus names its first row, `ext.0`, and while [loaded] is false its
/// list is empty and an empty state stands in its place, so the row named is
/// not there. Loaded, the list has two rows.
Widget _extensions({required ValueListenable<bool> loaded}) => InitialFocus(
  stopId: 'ext.0',
  child: Column(
    children: [
      NfButton(label: 'Add repository', stopId: 'ext.add', onPressed: () {}),
      Expanded(
        child: ValueListenableBuilder<bool>(
          valueListenable: loaded,
          builder: (context, isLoaded, _) => isLoaded
              ? Column(
                  children: [
                    NfButton(label: 'Row 0', stopId: 'ext.0', onPressed: () {}),
                    NfButton(label: 'Row 1', stopId: 'ext.1', onPressed: () {}),
                  ],
                )
              : Center(
                  child: NfEmptyState(
                    icon: NfIcons.puzzle,
                    title: 'No extensions yet',
                    primary: NfAction(
                      label: 'Browse',
                      onPressed: () {},
                      stopId: 'empty.browse',
                    ),
                  ),
                ),
        ),
      ),
    ],
  ),
);

void main() {
  testWidgets(
    'header: title-m 600, no underline; off a TV it opens its page, with an arrow behind it; plain text on a TV',
    (tester) async {
      await pumpKit(tester, _header(), preset: FormFactorPreset.desktop);
      final s = tester.widget<Text>(find.text('Trending')).style!;
      expect(
        [s.fontSize, s.fontWeight, s.decoration],
        [20, FontWeight.w600, null],
      );
      expect([_arrow, _viewAll], everyElement(findsOneWidget));
      await pumpKit(tester, _header(), preset: FormFactorPreset.tv);
      expect(tester.widget<Text>(find.text('Trending')).style!.fontSize, 15);
      expect([_arrow, _viewAll], everyElement(findsNothing));
    },
  );
  testWidgets(
    'empty state: disc, sizes per device, body width cap, filled L + tonal L',
    (tester) async {
      for (final (preset, disc, maxBody) in [
        (FormFactorPreset.phonePortrait, 64.0, 300.0),
        (FormFactorPreset.desktop, 80.0, 440.0),
        (FormFactorPreset.tv, 60.0, 400.0),
      ]) {
        await pumpKit(tester, empty(), preset: preset);
        expect(
          [
            tester.getSize(find.byKey(const ValueKey('nf.disc'))).width,
            surfaceColor(tester, find.byKey(const ValueKey('nf.disc'))),
          ],
          [disc, const Color(0xFF1A1A1A)],
          reason: preset.name,
        );
        expect(
          tester.getSize(find.textContaining('Pick a provider')).width,
          lessThanOrEqualTo(maxBody),
        );
      }
      expect(
        [
          for (final w in tester.widgetList<NfButton>(find.byType(NfButton)))
            (w.style, w.size),
        ],
        [
          (NfButtonStyle.filled, NfButtonSize.l),
          (NfButtonStyle.tonal, NfButtonSize.l),
        ],
      );
    },
  );
  testWidgets(
    'TV: focus starts on the primary; buttons sit 12 dp apart (IX-13, IX-16, IX-17)',
    (tester) async {
      await pumpKit(tester, empty(), preset: FormFactorPreset.tv);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus!.context!
            .findAncestorWidgetOfExactType<NfButton>()!
            .label,
        'Select Provider',
      );
      expect(
        tester
                .getTopLeft(find.widgetWithText(NfButton, 'Go to Extensions'))
                .dx -
            tester
                .getTopRight(find.widgetWithText(NfButton, 'Select Provider'))
                .dx,
        12,
      ); // emptyGapButtons, button edge to button edge
    },
  );
  testWidgets(
    'phone: long labels stack at 280 wide, or as wide as large text needs; nothing overflows; the title is a heading',
    (tester) async {
      final handle = tester.ensureSemantics();
      await pumpKit(
        tester,
        empty(a: 'Select a provider now', b: 'Open the extensions page'),
      );
      expect(_buttonWidths(tester), [280, 280]);
      await pumpKit(
        tester,
        empty(a: 'Select a provider now', b: 'Open the extensions page'),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      // The second label is wider than the page at twice its size: it has a
      // second line, and is not cut.
      expect(_buttonWidths(tester), [390, 390]);
      final long = find.text('Open the extensions page');
      expect(
        tester
            .renderObject<RenderParagraph>(
              find.descendant(of: long, matching: find.byType(RichText)),
            )
            .didExceedMaxLines,
        isFalse,
      );
      // One line is 48 high, with room to spare; the second adds its 36.
      expect(tester.getSize(_button('Open the extensions page')).height, 84);
      final title = tester.getSemantics(
        find.text('Select a provider to start watching'),
      );
      expect(
        title,
        isSemantics(
          isHeader: true,
          label: 'Select a provider to start watching',
        ),
      );
      // Android and iOS know a heading by its level alone: this one's is under
      // the page's title.
      expect(title.getSemanticsData().headingLevel, 2);
      handle.dispose();
    },
  );
  testWidgets(
    'at 200 % on a small phone the longest label that the app has says '
    'it all (plan 7C, Task 3)',
    (tester) async {
      // Latvian's "Select provider", in what a phone of 320 dp leaves it.
      const long = 'Izvēlēties pakalpojumu sniedzēju';
      await pumpKit(
        tester,
        Center(
          child: SizedBox(
            width: 288,
            child: empty(a: long, b: 'Doties'),
          ),
        ),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      final words = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.text(long), matching: find.byType(RichText)),
      );
      expect(words.didExceedMaxLines, isFalse);
      expect(words.textSize.height, lessThanOrEqualTo(words.size.height));
      expect(words.textSize.width, lessThanOrEqualTo(words.size.width));
    },
  );
  testWidgets('in large text every button that the page has room for says its '
      'whole label: side by side where they fit, in a stack as wide as the '
      'longest where they do not (plan 7C, Task 3)', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      for (final scale in [1.0, 1.5, 2.0]) {
        await pumpKit(
          tester,
          // A phone on its side is too low for it all: the page scrolls.
          SingleChildScrollView(
            child: Center(
              child: empty(a: 'Add repository', b: 'Go to Extensions'),
            ),
          ),
          preset: preset,
          textScale: scale,
        );
        final why = '${preset.name} at $scale';
        expect(tester.takeException(), isNull, reason: why);
        for (final label in ['Add repository', 'Go to Extensions']) {
          final words = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.text(label),
              matching: find.byType(RichText),
            ),
          );
          expect(words.didExceedMaxLines, isFalse, reason: '$why: $label');
          expect(
            words.size.width,
            greaterThanOrEqualTo(
              words.getMaxIntrinsicWidth(double.infinity) - .5,
            ),
            reason: '$why: $label',
          );
        }
        // Stacked, both are as wide as the longer one, and in the middle.
        final [first, second] = [
          for (final label in ['Add repository', 'Go to Extensions'])
            tester.getRect(find.widgetWithText(NfButton, label)),
        ];
        if (first.top != second.top) {
          expect([first.left, first.right], [second.left, second.right]);
          expect(first.width, greaterThanOrEqualTo(280), reason: why);
        }
      }
    }
  });
  // Android and iOS say a live node's own words, and a heading is a node of its
  // own: a mark round the empty state had none (plan 7C, the second review).
  testWidgets('live: the mark is on the node with the title and the body, and '
      'nothing moves for it', (tester) async {
    final handle = tester.ensureSemantics();
    NfEmptyState state({required bool live, String? body}) => NfEmptyState(
      icon: NfIcons.search,
      title: 'Nothing found',
      body: body,
      live: live,
      primary: NfAction(label: 'Retry', onPressed: () {}),
    );
    final places = <Rect>[];
    for (final live in [false, true]) {
      await pumpKit(tester, state(live: live, body: 'Look again later.'));
      places.add(tester.getRect(find.text('Nothing found')));
      places.add(tester.getRect(find.text('Look again later.')));
      final node = tester.getSemantics(find.text('Nothing found'));
      expect(
        node,
        isSemantics(
          isHeader: true,
          isLiveRegion: live,
          label: live ? 'Nothing found\nLook again later.' : 'Nothing found',
        ),
      );
      expect(node.getSemanticsData().headingLevel, 2);
      expect(find.bySemanticsLabel('Retry'), findsOneWidget);
    }
    expect(places.sublist(2), places.sublist(0, 2));

    await pumpKit(tester, state(live: true));
    expect(
      tester.getSemantics(find.text('Nothing found')),
      isSemantics(isLiveRegion: true, label: 'Nothing found'),
    );
    handle.dispose();
  });
  // 1C's c20: the tokens' styles inherit, so where no Material sits above, as
  // in an overlay, they took the fallback style's decoration.
  testWidgets(
    'the title and the body take no decoration from the style around them',
    (tester) async {
      await pumpKit(
        tester,
        DefaultTextStyle(
          style: const TextStyle(decoration: TextDecoration.underline),
          child: empty(),
        ),
      );
      TextDecoration? decorationOf(String text) => tester
          .widget<RichText>(
            find.descendant(
              of: find.text(text),
              matching: find.byType(RichText),
            ),
          )
          .text
          .style
          ?.decoration;
      expect(
        [
          decorationOf('Select a provider to start watching'),
          decorationOf(
            'Pick a provider to fill Home, or install one from Extensions.',
          ),
        ],
        [TextDecoration.none, TextDecoration.none],
      );
    },
  );
  kitGolden(
    'nf_header_empty',
    () => const _HeaderEmptySpecimen(),
  ); // header with chip / text action; empty full, text only, error tone
  kitGolden(
    'nf_empty_three',
    () => Center(
      child: empty(a: 'One place', b: 'Another', c: 'Mend it'),
    ),
  ); // three buttons: a row where they fit, a stack where they don't

  // Beyond the brief: what its tests leave open, and the rulings and carries
  // of the dispatch.

  test(
    'an action is a const label and callback, with an optional icon and stop',
    () {
      const action = NfAction(label: 'Retry', onPressed: _noop);
      expect(
        [action.label, action.onPressed, action.icon, action.stopId],
        ['Retry', _noop, null, null],
      );
      const full = NfAction(
        label: 'Retry',
        onPressed: _noop,
        icon: NfIcons.refresh,
        stopId: 'retry',
      );
      expect([full.icon, full.stopId], [NfIcons.refresh, 'retry']);
    },
  );

  group('section header', () {
    testWidgets(
      'the title is titleM, 600, in text-1, 17 / 20 / 20 / 15 dp; a screen reader hears a heading',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final (preset, size) in [
          (FormFactorPreset.phonePortrait, 17.0),
          (FormFactorPreset.tabletPortrait, 20.0),
          (FormFactorPreset.desktop, 20.0),
          (FormFactorPreset.tv, 15.0),
        ]) {
          await pumpKit(
            tester,
            const NfSectionHeader(title: 'Trending'),
            preset: preset,
          );
          final s = tester.widget<Text>(find.text('Trending')).style!;
          expect(
            [s.fontSize, s.fontWeight, s.color, s.decoration],
            [size, FontWeight.w600, const Color(0xFFF5F5F5), null],
            reason: preset.name,
          );
          final node = tester.getSemantics(find.text('Trending'));
          expect(
            node,
            isSemantics(isHeader: true, label: 'Trending'),
            reason: preset.name,
          );
          expect(node.getSemanticsData().headingLevel, 2, reason: preset.name);
        }
        handle.dispose();
      },
    );

    testWidgets(
      'an opening heading is its title and right behind it an arrow in text-2, 20 dp on a phone and 24 on a tablet and a desktop: the words start on the gutter, no other button says it, and right-to-left is its mirror',
      (tester) async {
        for (final (preset, width, gutter, size) in [
          (FormFactorPreset.phonePortrait, 390.0, 20.0, 20.4),
          (FormFactorPreset.tabletPortrait, 834.0, 32.0, 24.0),
          (FormFactorPreset.desktop, 1440.0, 48.0, 24.0),
        ]) {
          for (final direction in TextDirection.values) {
            await pumpKit(
              tester,
              _header(),
              preset: preset,
              direction: direction,
            );
            final reason = '${preset.name} ${direction.name}';
            final title = tester.getRect(find.text('Trending'));
            final arrow = tester.getRect(_arrow);
            final ltr = direction == TextDirection.ltr;
            expect(
              [
                ltr ? title.left : width - title.right,
                ltr ? arrow.left - title.right : title.left - arrow.right,
                arrow.width,
                arrow.center.dy - title.center.dy,
              ],
              [gutter, closeTo(2, .01), closeTo(size, .01), closeTo(0, .01)],
              reason: reason,
            );
            final icon = tester.widget<Icon>(_arrow);
            expect(
              [icon.icon, icon.color, icon.icon!.matchTextDirection],
              [NfIcons.chevronForward, const Color(0xFFABABAB), true],
              reason: reason,
            );
            expect(find.text('View all'), findsNothing, reason: reason);
            expect(find.byType(NfButton), findsNothing, reason: reason);
          }
        }
      },
    );

    testWidgets(
      'the arrow stands right behind a title that is cut too: the title is as wide as its letters, not as the room',
      (tester) async {
        final spare = <double>[];
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
        ]) {
          for (final direction in TextDirection.values) {
            await pumpKit(
              tester,
              Center(
                child: SizedBox(width: 333, child: _header(title: _long)),
              ),
              preset: preset,
              direction: direction,
            );
            final reason = '${preset.name} ${direction.name}';
            final title = tester.getRect(find.text(_long));
            final arrow = tester.getRect(_arrow);
            // The room up to the arrow, of which a cut line leaves what the next
            // letter would have needed.
            final gutter = tester.element(_arrow).nf.spacing.gutter;
            final room = 333 - 2 * gutter - 2 - arrow.width;
            expect(
              title.width,
              inInclusiveRange(room - 24, room + .01),
              reason: reason,
            );
            spare.add(room - title.width);
            expect(
              direction == TextDirection.ltr
                  ? arrow.left - title.right
                  : title.left - arrow.right,
              closeTo(2, .01),
              reason: reason,
            );
          }
        }
        // The letters fill the room to the dp only by chance.
        expect(spare, anyElement(greaterThan(2)));
      },
    );

    testWidgets(
      'a line break in a title is a space in a heading of one line, for the eye and for a screen reader, and pushes no arrow away',
      (tester) async {
        Future<double> heard(String title) async {
          await pumpKit(
            tester,
            _header(title: title),
            preset: FormFactorPreset.desktop,
          );
          return tester.getSize(_viewAll).width;
        }

        final semantics = tester.ensureSemantics();
        final whole = await heard('New films and series');
        for (final broken in [
          'New\nfilms and series',
          'New films \r\n and series',
          'New\u2028films\n\nand series',
        ]) {
          expect(await heard(broken), whole, reason: broken);
          expect(find.text('New films and series'), findsOne);
          expect(_labels(tester), contains('New films and series, View all'));
        }
        semantics.dispose();
      },
    );

    testWidgets(
      'a pointer over an opening heading turns its arrow text-1 and changes nothing else: no layer, no growth',
      (tester) async {
        await pumpKit(
          tester,
          Column(
            children: [
              _header(),
              const SizedBox(key: ValueKey('away'), width: 100, height: 100),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        List<Color?> colours() => [
          tester.widget<Icon>(_arrow).color,
          tester.widget<Text>(find.text('Trending')).style!.color,
        ];
        const rest = [Color(0xFFABABAB), Color(0xFFF5F5F5)];
        expect(colours(), rest);
        final size = tester.getSize(_viewAll);
        await hover(tester, find.text('Trending'));
        expect(colours(), const [Color(0xFFF5F5F5), Color(0xFFF5F5F5)]);
        expect(
          [tester.getSize(_viewAll), visualScale(tester, _viewAll)],
          [size, 1.0],
        );
        expect(
          tester
              .widget<InkWell>(
                find.descendant(of: _viewAll, matching: find.byType(InkWell)),
              )
              .overlayColor!
              .resolve({WidgetState.hovered}),
          Colors.transparent,
        );
        await hover(tester, find.byKey(const ValueKey('away')));
        expect(colours(), rest);
      },
    );

    testWidgets(
      'a tap anywhere on an opening heading opens its page, on its words, its tag, its note and its arrow; so does Enter; a tap beside it does nothing',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
        ]) {
          var opened = 0;
          await pumpKit(
            tester,
            NfSectionHeader(
              title: 'Nimbus',
              tag: 'SkyStream',
              note: '8 results',
              maxLines: 1,
              opens: NfAction(
                label: 'View all',
                onPressed: () => opened++,
                stopId: 'row.viewAll',
              ),
            ),
            preset: preset,
          );
          final box = tester.getRect(_viewAll);
          for (final (i, at) in [
            tester.getCenter(find.text('Nimbus')),
            tester.getCenter(find.text('8 results')),
            tester.getCenter(find.text('SKYSTREAM')),
            tester.getCenter(_arrow),
            box.topLeft + const Offset(1, 1),
            box.bottomRight - const Offset(1, 1),
          ].indexed) {
            await tester.tapAt(at);
            expect(opened, i + 1, reason: '${preset.name} at $at');
          }
          await tester.tapAt(box.centerRight + const Offset(4, 0));
          expect(opened, 6, reason: '${preset.name}, beside it');
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          expectFocus('row.viewAll');
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();
          expect(opened, 7, reason: '${preset.name}, by Enter');
        }
      },
    );

    testWidgets(
      'the action\'s stop id is the stop of the heading and of the text button; with none there is no stop',
      (tester) async {
        for (final opens in [true, false]) {
          await pumpKit(
            tester,
            _header(stopId: 'row.action', opens: opens),
            preset: FormFactorPreset.desktop,
          );
          expect(
            find.byType(FocusStop),
            findsOneWidget,
            reason: 'opens: $opens',
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          expectFocus('row.action');
          await pumpKit(
            tester,
            _header(opens: opens),
            preset: FormFactorPreset.desktop,
          );
          expect(find.byType(FocusStop), findsNothing, reason: 'opens: $opens');
        }
      },
    );

    testWidgets(
      'keyboard focus rings an opening heading from outside: a pill 28 or 32 dp high that reaches 12 dp past the words, which a press fills with its ink',
      (tester) async {
        for (final (preset, height) in [
          (FormFactorPreset.phonePortrait, 28.0),
          (FormFactorPreset.tabletPortrait, 32.0),
          (FormFactorPreset.desktop, 32.0),
        ]) {
          for (final direction in TextDirection.values) {
            await pumpKit(
              tester,
              _header(stopId: 'row.action'),
              preset: preset,
              direction: direction,
            );
            final reason = '${preset.name} ${direction.name}';
            expect(ringVisible(tester, _viewAll), isFalse, reason: reason);
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pump();
            expect(ringVisible(tester, _viewAll), isTrue, reason: reason);
            final ring = find.descendant(
              of: _viewAll,
              matching: find.byType(NfFocusRing),
            );
            expect(
              tester.widget<NfFocusRing>(ring).placement,
              NfRingPlacement.outside,
              reason: reason,
            );
            final pill = tester.getRect(ring);
            final title = tester.getRect(find.text('Trending'));
            final arrow = tester.getRect(_arrow);
            final words = title.expandToInclude(arrow);
            final ltr = direction == TextDirection.ltr;
            expect(
              [
                pill.height,
                ltr ? words.left - pill.left : pill.right - words.right,
                ltr ? pill.right - words.right : words.left - pill.left,
              ],
              [height, closeTo(12, .01), closeTo(6, .01)],
              reason: reason,
            );
            expect(
              _outline(tester),
              rectMoreOrLessEquals(
                pill.shift(-tester.getTopLeft(_viewAll)),
                epsilon: .01,
              ),
              reason: reason,
            );
          }
        }
      },
    );

    testWidgets(
      'a text action is a small text button with the action\'s icon, and its label ends on the gutter',
      (tester) async {
        for (final (preset, width, gutter) in [
          (FormFactorPreset.phonePortrait, 390.0, 20.0),
          (FormFactorPreset.tabletPortrait, 834.0, 32.0),
          (FormFactorPreset.desktop, 1440.0, 48.0),
        ]) {
          await pumpKit(
            tester,
            NfSectionHeader(
              title: 'Continue watching',
              action: NfAction(
                label: 'Clear all',
                onPressed: () {},
                icon: NfIcons.trash,
                stopId: 'cw.clear',
              ),
            ),
            preset: preset,
          );
          final button = tester.widget<NfButton>(find.byType(NfButton));
          expect(
            [
              button.label,
              button.style,
              button.size,
              button.icon,
              button.stopId,
              button.danger,
            ],
            [
              'Clear all',
              NfButtonStyle.text,
              NfButtonSize.s,
              NfIcons.trash,
              'cw.clear',
              false,
            ],
            reason: preset.name,
          );
          expect(_viewAll, findsNothing, reason: preset.name);
          // The button's own 12 dp of padding reaches into the gutter.
          expect(
            [
              tester.getRect(find.text('Clear all')).right,
              tester.getRect(find.byType(NfButton)).right,
            ],
            [width - gutter, width - gutter + 12],
            reason: preset.name,
          );
        }
      },
    );

    testWidgets(
      'on a TV the header is plain text, whatever the action: no arrow, no button, no stop',
      (tester) async {
        for (final opens in [true, false]) {
          await pumpKit(
            tester,
            _header(stopId: 'row.action', opens: opens),
            preset: FormFactorPreset.tv,
          );
          await tester.pumpAndSettle();
          expect(
            [
              find.byType(NfInteractive).evaluate().length,
              find.byType(NfButton).evaluate().length,
              find.byType(FocusStop).evaluate().length,
              _arrow.evaluate().length,
              find.text('View all').evaluate().length,
              find.text('Clear all').evaluate().length,
              find.text('Trending').evaluate().length,
            ],
            [0, 0, 0, 0, 0, 0, 1],
            reason: 'opens: $opens',
          );
          expect(focusedStopId(), isNull);
        }
      },
    );

    testWidgets(
      'the header sits on the gutter, 20 / 32 / 48 / 48 dp, and mirrors in right-to-left',
      (tester) async {
        for (final (preset, width, gutter) in [
          (FormFactorPreset.phonePortrait, 390.0, 20.0),
          (FormFactorPreset.tabletPortrait, 834.0, 32.0),
          (FormFactorPreset.desktop, 1440.0, 48.0),
          (FormFactorPreset.tv, 960.0, 48.0),
        ]) {
          for (final direction in TextDirection.values) {
            await pumpKit(
              tester,
              _header(),
              preset: preset,
              direction: direction,
            );
            final reason = '${preset.name} ${direction.name}';
            final title = tester.getRect(find.text('Trending'));
            final ltr = direction == TextDirection.ltr;
            expect(
              ltr ? title.left : width - title.right,
              gutter,
              reason: reason,
            );
          }
        }
      },
    );

    testWidgets(
      'a header fills its row, start-aligned, with or without a page or an action: in a default Column the title starts on the gutter (1C Ruling 78)',
      (tester) async {
        for (final (preset, width, gutter) in [
          (FormFactorPreset.phonePortrait, 390.0, 20.0),
          (FormFactorPreset.tabletPortrait, 834.0, 32.0),
          (FormFactorPreset.desktop, 1440.0, 48.0),
          (FormFactorPreset.tv, 960.0, 48.0),
        ]) {
          for (final direction in TextDirection.values) {
            for (final header in [
              const NfSectionHeader(title: 'Trending'),
              _header(),
              _header(opens: false),
            ]) {
              await pumpKit(
                tester,
                // A default Column centres what it holds, so a header that
                // shrink-wraps would sit in the middle of it.
                Column(children: [header]),
                preset: preset,
                direction: direction,
              );
              final reason =
                  '${preset.name} ${direction.name} opens: ${header.opens != null}, '
                  'action: ${header.action != null}';
              final box = tester.getRect(find.byType(NfSectionHeader));
              final title = tester.getRect(find.text('Trending'));
              final ltr = direction == TextDirection.ltr;
              expect([box.left, box.width], [0, width], reason: reason);
              expect(
                ltr ? title.left : width - title.right,
                gutter,
                reason: reason,
              );
            }
          }
        }
      },
    );

    testWidgets(
      'a screen reader hears an opening heading as one heading that is a button, by its title, tag and note and "View all", also where the row has no room for them',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final (preset, title, tag, note) in [
          (FormFactorPreset.desktop, 'Trending', null, null),
          (FormFactorPreset.phonePortrait, 'Trending', null, null),
          (FormFactorPreset.phonePortrait, 'Nimbus', 'SkyStream', '8 results'),
          (FormFactorPreset.phonePortrait, _long, 'SkyStream', '8 results'),
        ]) {
          await pumpKit(
            tester,
            NfSectionHeader(
              title: title,
              tag: tag,
              note: note,
              maxLines: 1,
              opens: const NfAction(
                label: 'View all',
                onPressed: _noop,
                stopId: 'row.viewAll',
              ),
            ),
            preset: preset,
          );
          final name = [title, ?tag, ?note, 'View all'].join(', ');
          final node = tester.getSemantics(_viewAll);
          expect(
            node,
            isSemantics(
              label: name,
              isButton: true,
              isHeader: true,
              hasTapAction: true,
              isFocusable: true,
              hasEnabledState: true,
              isEnabled: true,
              hasSelectedState: false,
            ),
            reason: name,
          );
          expect(node.getSemanticsData().headingLevel, 2, reason: name);
          expect(_labels(tester), [name]);
        }
        // The text button is named by its own label, and its heading is none.
        await pumpKit(
          tester,
          _header(title: 'Continue watching', opens: false),
          preset: FormFactorPreset.desktop,
        );
        expect(_labels(tester), ['Continue watching', 'Clear all']);
        expect(
          tester.getSemantics(find.text('Continue watching')),
          isSemantics(isHeader: true, isButton: false),
        );
        handle.dispose();
      },
    );

    testWidgets(
      'a long action label gives way and never the title: at 200 % a 28-character label leaves the title its longest word, more than 40 % of the room, and is drawn smaller (1C Rulings 78 and 81; plan 7C, R5)',
      (tester) async {
        const label = 'View everything in this list';
        {
          await pumpKit(
            tester,
            NfSectionHeader(
              title: 'Trending now',
              action: NfAction(label: label, onPressed: () {}),
            ),
            textScale: 2.0,
          );
          expect(tester.takeException(), isNull);
          final title = tester.getRect(find.text('Trending now'));
          final action = tester.getRect(find.byType(NfButton));
          // The room that the two share: the row, less the 12 dp between them.
          const room = 362.0 - 12;
          // The title keeps its longest word, "Trending", which is more than
          // 40 % of the room and less than 60 % (1C Ruling 81).
          final word = tester
              .renderObject<RenderParagraph>(find.text('Trending now'))
              .getMinIntrinsicWidth(double.infinity);
          expect(word, inExclusiveRange(room * .4, room * .6));
          expect(
            [title.width, action.width, action.left - title.right],
            [closeTo(word, .01), closeTo(room - word, .01), closeTo(12, .01)],
          );
          // The label is whole and smaller, and the title is whole: it wraps by
          // its words and is never cut.
          expect(tester.getRect(find.text(label)).width, lessThan(room - word));
          expect(
            tester
                .renderObject<RenderParagraph>(find.text(label))
                .didExceedMaxLines,
            isFalse,
          );
          expect(
            tester
                .renderObject<RenderParagraph>(find.text('Trending now'))
                .didExceedMaxLines,
            isFalse,
          );
          expect(
            tester.getSize(find.text('Trending now')).height,
            2 * 48,
            reason: 'two lines of 48: "Trending" is not broken in the middle',
          );
        }
      },
    );

    testWidgets(
      'a long title keeps 40 % of the room, or its longest word, and never more than 60 %: it wraps before a label is cut (1C Ruling 81)',
      (tester) async {
        // The phone's room, the row less the gutters and the gap, and the 12 dp
        // that the button reaches into one of them: 350.
        const room = 390.0 - 2 * 20 - 12 + 12;
        const label = 'View everything in this long list here';
        for (final (title, keep) in [
          // Short words: the title keeps 40 % and wraps.
          ('Because you watched a great many things lately', room * .4),
          // A word longer than 60 % of the room: the title keeps 60 %.
          ('Superextraordinarilyunbelievablylongword now', room * .6),
        ]) {
          await pumpKit(
            tester,
            NfSectionHeader(
              title: title,
              action: NfAction(label: label, onPressed: () {}),
            ),
          );
          expect(tester.takeException(), isNull);
          expect(
            tester.getSize(find.text(title)).width,
            closeTo(keep, .01),
            reason: title,
          );
          expect(
            tester.getSize(find.byType(NfButton)).width,
            closeTo(room - keep, .01),
            reason: title,
          );
        }
      },
    );

    // Plan 3E (Ruling 3E-10, I3; through OV3 §6, a change to 1C Ruling 81 for
    // rails alone): a header given maxLines cuts its title with an ellipsis
    // past its last line, and its longest word sets no floor on its room,
    // since an ellipsis may cut a word. A screen reader hears it whole. A
    // header given none wraps as before.

    testWidgets(
      'a header with maxLines 1 cuts a long title with an ellipsis on one line, within 40 to 60 % of the row, and is heard whole',
      (tester) async {
        final handle = tester.ensureSemantics();
        const label = 'View everything in this long list here';
        for (final direction in TextDirection.values) {
          {
            // The room the two share: the row, less the 12 dp between them, its
            // label ending on the gutter and its reach in it.
            const room = 362.0 - 12;
            for (final title in [
              // Short words, which 1C Ruling 81 wraps at 40 % of the room.
              'Because you watched a great many things lately',
              // A word longer than 60 % of the room, which 1C Ruling 81 keeps
              // 60 % for: on one line it sets no floor.
              'Superextraordinarilyunbelievablylongword now',
            ]) {
              for (final scale in [1.0, 2.0]) {
                await pumpKit(
                  tester,
                  NfSectionHeader(
                    title: title,
                    action: NfAction(label: label, onPressed: () {}),
                    maxLines: 1,
                  ),
                  direction: direction,
                  textScale: scale,
                );
                final why = '${direction.name}, "$title" at $scale';
                expect(tester.takeException(), isNull, reason: why);
                final text = tester.widget<Text>(find.text(title));
                final box = tester.getRect(find.text(title));
                final action = tester.getRect(find.byType(NfButton));
                // One line, 24 dp at 100 % and drawn as at 140 % at 200 %, the
                // least it is drawn at, cut with an ellipsis. The title keeps
                // 40 % of the room against a label that would take all of it,
                // and the label has the rest.
                expect(
                  [
                    text.maxLines,
                    text.overflow,
                    tester
                        .renderObject<RenderParagraph>(find.text(title))
                        .didExceedMaxLines,
                    box.height,
                    box.width,
                    action.width,
                  ],
                  [
                    1,
                    TextOverflow.ellipsis,
                    isTrue,
                    closeTo(24 * math.min(scale, 1.4), .01),
                    closeTo(room * .4, .01),
                    closeTo(room * .6, .01),
                  ],
                  reason: why,
                );
                // The title starts on the gutter, mirrored in right-to-left.
                expect(
                  direction == TextDirection.rtl ? box.right : box.left,
                  closeTo(direction == TextDirection.rtl ? 390 - 20 : 20, .01),
                  reason: why,
                );
                // Heard whole: a heading named by all of it.
                expect(
                  tester.getSemantics(find.text(title)),
                  isSemantics(isHeader: true, label: title),
                  reason: why,
                );
              }
            }
          }
        }
        // With no action the title has the row, and is cut at its end.
        const long =
            'Because you watched a great many things lately, and then some '
            'more of them';
        await pumpKit(tester, const NfSectionHeader(title: long, maxLines: 1));
        expect(
          [
            tester.takeException(),
            tester
                .renderObject<RenderParagraph>(find.text(long))
                .didExceedMaxLines,
            tester.getSize(find.text(long)),
          ],
          [null, isTrue, const Size(390 - 2 * 20, 24)],
        );
        expect(
          tester.getSemantics(find.text(long)),
          isSemantics(isHeader: true, label: long),
        );
        handle.dispose();
      },
    );

    testWidgets(
      'a title too long for its row is cut before its arrow, which stays whole, and keeps the arrow its room before it comes',
      (tester) async {
        for (final direction in TextDirection.values) {
          for (final preset in [
            FormFactorPreset.phonePortrait,
            FormFactorPreset.desktop,
          ]) {
            for (final (title, tag, scale, width) in [
              ('Trending', null, 1.0, 390.0),
              ('Nimbus', 'SkyStream', 1.0, 390.0),
              ('Nimbus', 'SkyStream', 1.3, 320.0),
              (_long, null, 1.0, 390.0),
              (_long, 'SkyStream', 1.0, 390.0),
              (_long, null, 2.0, 390.0),
              ('Trending TV Shows', null, 2.0, 360.0),
            ]) {
              final why =
                  '${preset.name} ${direction.name}, "$title" x$scale in $width';
              final places = <(Rect, double)>[];
              for (final comes in [true, false]) {
                await pumpKit(
                  tester,
                  Align(
                    alignment: AlignmentDirectional.topStart,
                    child: SizedBox(
                      width: width,
                      height: 60,
                      child: NfSectionHeader(
                        title: title,
                        tag: tag,
                        maxLines: 1,
                        keepsArrow: comes,
                        opens: comes
                            ? null
                            : const NfAction(
                                label: 'View all',
                                onPressed: _noop,
                              ),
                      ),
                    ),
                  ),
                  preset: preset,
                  direction: direction,
                  textScale: scale,
                );
                expect(tester.takeException(), isNull, reason: why);
                final text = tester.getRect(find.text(title));
                places.add((
                  text,
                  tester
                          .renderObject<RenderParagraph>(find.text(title))
                          .didExceedMaxLines
                      ? 1
                      : 0,
                ));
                if (comes) {
                  expect(_arrow, findsNothing, reason: why);
                  continue;
                }
                final row = tester.getRect(find.byType(NfSectionHeader));
                final gutter = tester.element(_arrow).nf.spacing.gutter;
                final arrow = tester.getRect(_arrow);
                expect(arrow.overlaps(text), isFalse, reason: why);
                expect(
                  direction == TextDirection.ltr
                      ? row.right - arrow.right
                      : arrow.left - row.left,
                  greaterThanOrEqualTo(gutter - .01),
                  reason: why,
                );
              }
              expect(
                places.last.$1,
                rectMoreOrLessEquals(places.first.$1, epsilon: .01),
                reason: why,
              );
              expect(places.last.$2, places.first.$2, reason: why);
            }
          }
        }
      },
    );

    testWidgets(
      'in large text the note and then the badge go before a title of one line is cut',
      (tester) async {
        for (final (scale, shown) in [(1.0, 3), (2.0, 1)]) {
          await pumpKit(
            tester,
            const NfSectionHeader(
              title: 'Nimbus Official',
              tag: 'SkyStream',
              note: '8 results',
              maxLines: 1,
            ),
            textScale: scale,
          );
          expect(
            tester
                .renderObject<RenderParagraph>(find.text('Nimbus Official'))
                .didExceedMaxLines,
            isFalse,
            reason: '$scale',
          );
          expect(
            find.byType(NfSectionHeader),
            paintsExactlyCountTimes(#drawParagraph, shown),
            reason: '$scale',
          );
        }
      },
    );

    testWidgets(
      'in large text a title of one line that its row has no room for is drawn smaller, no smaller than at 140 %, and only a longer one is cut; the row stays as high, and in ordinary text nothing is drawn smaller',
      (tester) async {
        /// How large [words] are drawn, 1 at the size of their style, and
        /// whether they are cut.
        (double, bool) drawn(String words) {
          final text = tester.renderObject<RenderParagraph>(find.text(words));
          final width = tester.getRect(find.text(words)).width;
          return (width / text.size.width, text.didExceedMaxLines);
        }

        for (final direction in TextDirection.values) {
          for (final (words, action, opens, width, scale, cut) in [
            ('Trending TV Shows', 'View All', true, 390.0, 2.0, false),
            ('Trending TV Shows', 'View All', true, 360.0, 2.0, false),
            ('Trending TV Shows', 'View All', true, 320.0, 2.0, false),
            ('Trending TV Shows', 'View All', true, 360.0, 1.5, false),
            ('Continue watching', 'Clear all', false, 402.0, 1.94, false),
            ('Continue watching', 'Clear all', false, 390.0, 2.0, false),
            ('Continue watching', 'Clear all', false, 360.0, 1.5, false),
            ('Recently added on Nimbus', null, true, 360.0, 2.0, false),
            (_long, 'View All', true, 390.0, 2.0, true),
            (_long, null, true, 390.0, 2.0, true),
            // Ordinary text.
            (_long, 'View All', true, 390.0, 1.3, true),
            (_long, null, true, 390.0, 1.0, true),
          ]) {
            final why =
                '${words.split(' ').take(3).join(' ')}, $action, '
                '${width.round()} x$scale, ${direction.name}';
            Future<double> rowOf(String title) async {
              await pumpKit(
                tester,
                Align(
                  alignment: AlignmentDirectional.topStart,
                  child: SizedBox(
                    width: width,
                    child: NfSectionHeader(
                      title: title,
                      maxLines: 1,
                      opens: action == null || !opens
                          ? null
                          : NfAction(label: action, onPressed: _noop),
                      action: action == null || opens
                          ? null
                          : NfAction(label: action, onPressed: _noop),
                    ),
                  ),
                ),
                direction: direction,
                textScale: scale,
              );
              expect(tester.takeException(), isNull, reason: why);
              return tester.getSize(find.byType(NfSectionHeader)).height;
            }

            final high = await rowOf('Live');
            expect(await rowOf(words), high, reason: why);
            final (size, isCut) = drawn(words);
            expect(isCut, cut, reason: why);
            expect(
              size,
              scale < 1.4
                  ? closeTo(1, 1e-6)
                  : inInclusiveRange(1.4 / scale - 1e-6, 1 + 1e-6),
              reason: why,
            );
            if (cut && scale > 1.4) {
              expect(size, closeTo(1.4 / scale, 1e-6), reason: why);
            }
            // It stays in the row, in the middle of its height, and clear of
            // what stands behind it.
            final row = tester.getRect(find.byType(NfSectionHeader));
            final title = tester.getRect(find.text(words));
            final gutter = tester
                .element(find.byType(NfSectionHeader))
                .nf
                .spacing
                .gutter;
            expect(
              direction == TextDirection.ltr
                  ? title.left - row.left
                  : row.right - title.right,
              closeTo(gutter, .01),
              reason: why,
            );
            expect(title.center.dy, closeTo(row.center.dy, .5), reason: why);
            if (action != null) {
              final end = opens
                  ? tester.getRect(_arrow)
                  : tester.getRect(find.byType(NfButton));
              expect(end.overlaps(title), isFalse, reason: why);
              if (!opens) {
                final label = tester.renderObject<RenderParagraph>(
                  find.text(action),
                );
                expect(label.didExceedMaxLines, isFalse, reason: why);
              }
            }
          }
        }
      },
    );

    testWidgets(
      'a header with no maxLines wraps its title as before (1C Ruling 81)',
      (tester) async {
        // The phone's room, the row less the gutters and the gap, and the 12 dp
        // that the button reaches into one of them: 350.
        const room = 390.0 - 2 * 20 - 12 + 12;
        const label = 'View everything in this long list here';
        for (final (title, keep) in [
          ('Because you watched a great many things lately', room * .4),
          ('Superextraordinarilyunbelievablylongword now', room * .6),
        ]) {
          await pumpKit(
            tester,
            NfSectionHeader(
              title: title,
              action: NfAction(label: label, onPressed: () {}),
            ),
          );
          final size = tester.getSize(find.text(title));
          // Its longest word or 40 % of the room, never more than 60 %, on as
          // many lines as it needs, and never cut.
          expect(
            [
              tester.takeException(),
              tester.widget<Text>(find.text(title)).maxLines,
              tester
                  .renderObject<RenderParagraph>(find.text(title))
                  .didExceedMaxLines,
              size.width,
              size.height,
            ],
            [null, null, isFalse, closeTo(keep, .01), greaterThanOrEqualTo(48)],
            reason: title,
          );
        }
        // With no action a title too long for the row wraps across it.
        const long =
            'Because you watched a great many things lately, and then some '
            'more of them';
        await pumpKit(tester, const NfSectionHeader(title: long));
        final size = tester.getSize(find.text(long));
        expect(
          [
            tester.takeException(),
            tester
                .renderObject<RenderParagraph>(find.text(long))
                .didExceedMaxLines,
            size.width,
            size.height,
          ],
          [null, isFalse, 390 - 2 * 20, greaterThanOrEqualTo(48)],
        );
      },
    );

    testWidgets(
      'in a row too narrow for the rule the button keeps what it draws whatever its label, and an opening heading its arrow, and nothing overflows',
      (tester) async {
        for (final opens in [true, false]) {
          await pumpKit(
            tester,
            Center(
              child: SizedBox(
                width: 100,
                child: _header(title: 'Trending movies', opens: opens),
              ),
            ),
          );
          expect(tester.takeException(), isNull, reason: 'opens: $opens');
          expect(
            tester.getSize(opens ? _arrow : find.byType(NfButton)).width,
            opens ? closeTo(20.4, .01) : greaterThanOrEqualTo(24),
          );
        }
      },
    );

    testWidgets(
      'a short title keeps its one line however long the label, and the action takes the rest, up to what the title leaves (1C Ruling 78)',
      (tester) async {
        const label = 'View everything in this list, and every list after it';
        await pumpKit(
          tester,
          NfSectionHeader(
            title: 'Trending',
            action: NfAction(label: label, onPressed: () {}),
          ),
        );
        expect(tester.takeException(), isNull);
        final title = tester.getRect(find.text('Trending'));
        final button = tester.getRect(find.byType(NfButton));
        // The row less the gap is 350; the title's one line is 71.9.
        expect(
          [title.height, title.width, button.width, button.right],
          [24, closeTo(71.9, .1), closeTo(350 - 71.9, .1), 390 - 20 + 12],
        );
        // The button is more than 60 % of the room, which a title that needs
        // less than 40 % leaves it (1C Ruling 81).
        expect(button.width, greaterThan(350 * .6));
        expect(
          tester
              .renderObject<RenderParagraph>(find.text(label))
              .didExceedMaxLines,
          isTrue,
        );
      },
    );

    testWidgets(
      'labels that fit are never cut: the app\'s own "Clear all" in seven languages, at 100 and 130 % text, beside a long title',
      (tester) async {
        for (final scale in [1.0, 1.3]) {
          // Latin, Cyrillic and Greek: the app's English, German, Azerbaijani,
          // Hungarian, Macedonian, Turkish and Greek strings.
          for (final label in [
            'Clear All',
            'Alles löschen',
            'Hamısını təmizlə',
            'Összes törlése',
            'Исчисти сѐ',
            'Tümünü Temizle',
            'Εκκαθάριση όλων',
          ]) {
            for (final title in ['Trending', 'Continue watching']) {
              await pumpKit(
                tester,
                NfSectionHeader(
                  title: title,
                  action: NfAction(label: label, onPressed: () {}),
                ),
                textScale: scale,
              );
              expect(tester.takeException(), isNull);
              expect(
                tester
                    .renderObject<RenderParagraph>(find.text(label))
                    .didExceedMaxLines,
                isFalse,
                reason: '"$label" beside "$title" at $scale',
              );
              expect(
                tester
                    .renderObject<RenderParagraph>(find.text(title))
                    .didExceedMaxLines,
                isFalse,
              );
            }
          }
        }
      },
    );

    testWidgets(
      'in a width with no bound a header is as wide as its parts, with or without a page or an action',
      (tester) async {
        for (final (header, part, end) in <(NfSectionHeader, Finder, double)>[
          (const NfSectionHeader(title: 'Trending'), find.text('Trending'), 48),
          (_header(), _arrow, 48),
          // The text button's own padding reaches into the gutter.
          (_header(opens: false), find.byType(NfButton), 36),
        ]) {
          await pumpKit(
            tester,
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Align(alignment: Alignment.topLeft, child: header),
            ),
            preset: FormFactorPreset.desktop,
          );
          final reason =
              'opens: ${header.opens != null}, action: ${header.action != null}';
          expect(tester.takeException(), isNull, reason: reason);
          final box = tester.getRect(find.byType(NfSectionHeader));
          final title = tester.getRect(find.text('Trending'));
          expect(
            [title.left, box.right - tester.getRect(part).right],
            [48, closeTo(end, .01)],
            reason: reason,
          );
          if (header.action != null) {
            expect(
              tester.getRect(part).left - title.right,
              closeTo(12, .01),
              reason: reason,
            );
          }
        }
      },
    );

    testWidgets(
      'a header that has a title alone is as high as the title and as wide as its row, in a host that gives it room (1C Ruling 78)',
      (tester) async {
        for (final (preset, width, line) in [
          (FormFactorPreset.phonePortrait, 390.0, 24.0),
          (FormFactorPreset.tabletPortrait, 834.0, 28.0),
          (FormFactorPreset.desktop, 1440.0, 28.0),
          (FormFactorPreset.tv, 960.0, 20.0),
        ]) {
          await pumpKit(
            tester,
            const Center(child: NfSectionHeader(title: 'Trending')),
            preset: preset,
          );
          expect(
            tester.getSize(find.byType(NfSectionHeader)),
            Size(width, line),
            reason: preset.name,
          );
        }
      },
    );

    testWidgets(
      'a parent that asks for the header\'s sizes is told the width of its parts: the greatest with the title on one line, the least with it broken at its words',
      (tester) async {
        // The parts, laid out on their own.
        await pumpKit(tester, const NfSectionHeader(title: 'Trending now'));
        final line = tester.getSize(find.text('Trending now')).width;
        await pumpKit(tester, const NfSectionHeader(title: 'Trending'));
        final word = tester.getSize(find.text('Trending')).width;
        await pumpKit(tester, _header(title: 'Trending now', opens: false));
        final button = tester.getSize(find.byType(NfButton)).width;
        final header = tester.renderObject<RenderBox>(
          find.byType(NfSectionHeader),
        );
        // The gutters, 20 dp and 8, the title, 12 dp and the button.
        expect(
          [
            header.getMaxIntrinsicWidth(double.infinity),
            header.getMinIntrinsicWidth(double.infinity),
          ],
          [
            closeTo(20 + line + 12 + button + 8, .01),
            closeTo(20 + word + 12 + button + 8, .01),
          ],
        );
        // A parent that sizes it to that width gets its parts as they are.
        await pumpKit(
          tester,
          Center(
            child: IntrinsicWidth(
              child: _header(title: 'Trending now', opens: false),
            ),
          ),
        );
        expect(
          [
            tester.getSize(find.byType(NfSectionHeader)).width,
            tester.getSize(find.text('Trending now')).width,
            tester.getSize(find.byType(NfButton)).width,
          ],
          [
            closeTo(20 + line + 12 + button + 8, .01),
            closeTo(line, .01),
            closeTo(button, .01),
          ],
        );
      },
    );

    testWidgets(
      'the action is where the row ends and a tap on it calls it, a tap on the title does not, in both directions',
      (tester) async {
        for (final direction in TextDirection.values) {
          {
            var taps = 0;
            await pumpKit(
              tester,
              _header(onPressed: () => taps++, opens: false),
              direction: direction,
            );
            final reason = direction.name;
            await tester.tap(find.text('Trending'), warnIfMissed: false);
            expect(taps, 0, reason: reason);
            await tester.tap(find.byType(NfButton));
            expect(taps, 1, reason: reason);
            final action = tester.getRect(find.byType(NfButton));
            expect(
              direction == TextDirection.ltr ? action.right : action.left,
              direction == TextDirection.ltr ? 390 - 20 + 12 : 20 - 12,
              reason: reason,
            );
          }
        }
      },
    );

    testWidgets('a header whose direction changes lays out again, mirrored', (
      tester,
    ) async {
      final direction = ValueNotifier<TextDirection>(TextDirection.ltr);
      await pumpKit(
        tester,
        ValueListenableBuilder<TextDirection>(
          valueListenable: direction,
          builder: (context, dir, _) =>
              Directionality(textDirection: dir, child: _header(opens: false)),
        ),
      );
      expect(
        [
          tester.getRect(find.text('Trending')).left,
          tester.getRect(find.byType(NfButton)).right,
        ],
        [20, 390 - 20 + 12],
      );
      direction.value = TextDirection.rtl;
      await tester.pump();
      expect(
        [
          tester.getRect(find.text('Trending')).right,
          tester.getRect(find.byType(NfButton)).left,
        ],
        [390 - 20, 20 - 12],
      );
    });

    testWidgets(
      'the row paints both its parts: the title, then the arrow or the button',
      (tester) async {
        for (final opens in [true, false]) {
          await pumpKit(
            tester,
            _header(opens: opens),
            preset: FormFactorPreset.desktop,
          );
          expect(
            find.byType(NfSectionHeader),
            paints
              ..paragraph()
              ..paragraph(),
            reason: 'opens: $opens',
          );
        }
      },
    );

    testWidgets(
      'the header row answers dry layout and intrinsic heights as it lays out, at every width, text size and direction',
      (tester) async {
        final problems = <String>[];
        for (final (title, label, opens, lines) in [
          ('Trending', 'View all', true, 1),
          // In large text it is drawn smaller.
          ('Trending TV Shows', 'View all', true, 1),
          // A title of 200 dp or so: more than 40 % of a phone's room, so it
          // keeps 40 % and is wrapped by the action, and not by one that is as
          // wide as its label (1C Ruling 81).
          ('Recently added movies and shows', 'Clear all', false, null),
          (
            'Because you watched a great many things lately',
            'Clear everything in this list',
            false,
            null,
          ),
          ('Trending now', 'Clear everything in this list', false, null),
        ]) {
          for (final scale in [1.0, 2.0]) {
            for (final direction in TextDirection.values) {
              for (final width in [150.0, 250.0, 390.0, 600.0]) {
                // In a scroll view, so that the height has no bound to clamp
                // the sizes that are compared.
                await pumpKit(
                  tester,
                  SingleChildScrollView(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: width),
                        child: NfSectionHeader(
                          title: title,
                          maxLines: lines,
                          opens: opens
                              ? NfAction(label: label, onPressed: () {})
                              : null,
                          action: opens
                              ? null
                              : NfAction(label: label, onPressed: () {}),
                        ),
                      ),
                    ),
                  ),
                  textScale: scale,
                  direction: direction,
                );
                final tag =
                    '"$title" and "$label" x$scale ${direction.name} in $width';
                final exception = tester.takeException();
                if (exception != null) {
                  problems.add(
                    '$tag threw ${exception.toString().split('\n').first}',
                  );
                  continue;
                }
                final header = tester.renderObject<RenderBox>(
                  find.byType(NfSectionHeader),
                );
                if (header.getDryLayout(header.constraints) != header.size) {
                  problems.add(
                    '$tag: dry layout ${header.getDryLayout(header.constraints)} is not ${header.size}',
                  );
                }
                final minHeight = header.getMinIntrinsicHeight(
                  header.size.width,
                );
                final maxHeight = header.getMaxIntrinsicHeight(
                  header.size.width,
                );
                if ((minHeight - header.size.height).abs() > .01 ||
                    (maxHeight - header.size.height).abs() > .01) {
                  problems.add(
                    '$tag: intrinsic height $minHeight / $maxHeight is not ${header.size.height}',
                  );
                }
                if (header.getMinIntrinsicWidth(double.infinity) >
                    header.getMaxIntrinsicWidth(double.infinity) + .01) {
                  problems.add(
                    '$tag: the least width is more than the greatest',
                  );
                }
                final title0 = tester.getRect(find.text(title));
                final action = tester.getRect(
                  opens ? _arrow : find.byType(NfButton),
                );
                final box = tester.getRect(find.byType(NfSectionHeader));
                if (title0.overlaps(action)) {
                  problems.add('$tag: the title and the action overlap');
                }
                if (title0.left < box.left - .01 ||
                    title0.right > box.right + .01 ||
                    action.left < box.left - .01 ||
                    action.right > box.right + .01) {
                  problems.add(
                    '$tag: a part is outside the header $box: $title0 $action',
                  );
                }
              }
            }
          }
        }
        expect(problems, isEmpty);
      },
    );

    testWidgets(
      'a header lays out in every host that asks for sizes: intrinsic parents, scroll views and a stretched Column',
      (tester) async {
        final problems = <String>[];
        for (final header in [
          const NfSectionHeader(title: 'Trending'),
          _header(),
          _header(opens: false),
        ]) {
          for (final preset in [
            FormFactorPreset.phonePortrait,
            FormFactorPreset.desktop,
            FormFactorPreset.tv,
          ]) {
            for (final host in <String, Widget Function(Widget)>{
              'IntrinsicWidth': (c) => Center(child: IntrinsicWidth(child: c)),
              'IntrinsicHeight': (c) =>
                  Center(child: IntrinsicHeight(child: c)),
              'SliverFillRemaining': (c) => CustomScrollView(
                slivers: [SliverFillRemaining(hasScrollBody: false, child: c)],
              ),
              'ListView': (c) => ListView(children: [c]),
              'SingleChildScrollView': (c) => SingleChildScrollView(child: c),
              'Column stretch': (c) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [c],
              ),
              'Wrap': (c) => Wrap(children: [c]),
            }.entries) {
              await pumpKit(tester, host.value(header), preset: preset);
              final exception = tester.takeException();
              if (exception != null) {
                problems.add(
                  '${host.key} ${preset.name} opens: ${header.opens != null} action: ${header.action != null}: ${exception.toString().split('\n').first}',
                );
              }
            }
          }
        }
        expect(problems, isEmpty);
      },
    );

    test('a heading opens a page or has an action, and is one line high where '
        'it opens one', () {
      const action = NfAction(label: 'View all', onPressed: _noop);
      expect(
        () => NfSectionHeader(
          title: 'Nimbus',
          maxLines: 1,
          opens: action,
          action: action,
        ),
        throwsAssertionError,
      );
      expect(
        () => NfSectionHeader(title: 'Nimbus', opens: action),
        throwsAssertionError,
      );
    });

    testWidgets(
      'off a TV an opening heading is a target of 48 dp each way, also where its title is short and at 200 % text, and passes the platform guidelines',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tabletPortrait,
          FormFactorPreset.desktop,
        ]) {
          for (final (title, scale) in [
            ('Trending', 1.0),
            ('TV', 1.0),
            ('i', 1.0),
            ('Trending', 2.0),
          ]) {
            await pumpKit(
              tester,
              _header(title: title),
              preset: preset,
              textScale: scale,
            );
            final reason = '${preset.name}, $title x$scale';
            final target = tester.getSemantics(_viewAll).rect;
            expect(
              [target.height, target.width],
              [
                scale == 1 ? 48 : greaterThanOrEqualTo(48),
                greaterThanOrEqualTo(48),
              ],
              reason: reason,
            );
            await expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
              reason: reason,
            );
            await expectLater(
              tester,
              meetsGuideline(iOSTapTargetGuideline),
              reason: reason,
            );
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
              reason: reason,
            );
          }
        }
        handle.dispose();
      },
    );
  });

  group('empty state', () {
    testWidgets(
      'the title is titleM 600 in text-1 and the body is body 400 in text-2, both centred: 17 / 15, 20 / 16, 20 / 16 and 15 / 12 dp',
      (tester) async {
        for (final (preset, title, body) in [
          (FormFactorPreset.phonePortrait, 17.0, 15.0),
          (FormFactorPreset.tabletPortrait, 20.0, 16.0),
          (FormFactorPreset.desktop, 20.0, 16.0),
          (FormFactorPreset.tv, 15.0, 12.0),
        ]) {
          await pumpKit(tester, empty(), preset: preset);
          final t = tester.widget<Text>(_title);
          final b = tester.widget<Text>(_body);
          expect(
            [
              for (final w in [t, b])
                [
                  w.style!.fontSize,
                  w.style!.fontWeight,
                  w.style!.color,
                  w.style!.decoration,
                  w.textAlign,
                ],
            ],
            [
              [
                title,
                FontWeight.w600,
                const Color(0xFFF5F5F5),
                TextDecoration.none,
                TextAlign.center,
              ],
              [
                body,
                FontWeight.w400,
                const Color(0xFFABABAB),
                TextDecoration.none,
                TextAlign.center,
              ],
            ],
            reason: preset.name,
          );
          // Centred in the page.
          final middle = preset.logicalSize.width / 2;
          expect(
            [tester.getCenter(_title).dx, tester.getCenter(_disc).dx],
            [middle, middle],
            reason: preset.name,
          );
        }
      },
    );

    testWidgets(
      'the icon is centred in the disc at 28 / 32 / 36 / 26 dp in text-1; an error turns it #FF8A8A and leaves the disc as it is',
      (tester) async {
        for (final (preset, disc, glyph) in [
          (FormFactorPreset.phonePortrait, 64.0, 28.0),
          (FormFactorPreset.tabletPortrait, 72.0, 32.0),
          (FormFactorPreset.desktop, 80.0, 36.0),
          (FormFactorPreset.tv, 60.0, 26.0),
        ]) {
          for (final error in [false, true]) {
            await pumpKit(
              tester,
              NfEmptyState(
                icon: NfIcons.cloudOff,
                title: 'Offline',
                error: error,
              ),
              preset: preset,
            );
            final box =
                tester.widget<DecoratedBox>(_disc).decoration as BoxDecoration;
            final icon = tester.widget<Icon>(
              find.descendant(of: _disc, matching: find.byType(Icon)),
            );
            expect(
              [
                tester.getSize(_disc),
                surfaceColor(tester, _disc),
                box.shape,
                icon.icon,
                icon.size,
                icon.color,
                tester.getCenter(find.byType(Icon)) == tester.getCenter(_disc),
              ],
              [
                Size(disc, disc),
                const Color(0xFF1A1A1A),
                BoxShape.circle,
                NfIcons.cloudOff,
                glyph,
                error ? const Color(0xFFFF8A8A) : const Color(0xFFF5F5F5),
                true,
              ],
              reason: '${preset.name} error: $error',
            );
          }
        }
      },
    );

    testWidgets(
      'the gaps: disc to title 16 / 20 / 20 / 16, title to body 8 / 8 / 8 / 6, body to buttons 24 / 28 / 28 / 20',
      (tester) async {
        for (final (preset, disc, title, buttons) in [
          (FormFactorPreset.phonePortrait, 16.0, 8.0, 24.0),
          (FormFactorPreset.tabletPortrait, 20.0, 8.0, 28.0),
          (FormFactorPreset.desktop, 20.0, 8.0, 28.0),
          (FormFactorPreset.tv, 16.0, 6.0, 20.0),
        ]) {
          await pumpKit(tester, empty(), preset: preset);
          expect(
            [
              tester.getTopLeft(_title).dy - tester.getBottomLeft(_disc).dy,
              tester.getTopLeft(_body).dy - tester.getBottomLeft(_title).dy,
              tester.getTopLeft(find.byType(NfButton).first).dy -
                  tester.getBottomLeft(_body).dy,
            ],
            [disc, title, buttons],
            reason: preset.name,
          );
        }
      },
    );

    testWidgets(
      'the title and the body wrap at the cap, 300 / 420 / 440 / 400 dp, in the middle',
      (tester) async {
        const title =
            'A title that is far too long to fit on a single line of any cap at all, whatever the device';
        const body =
            'A body that runs on and on, well past the widest line any device allows it, so that it must wrap in the middle of the block and never touch the edges of the page.';
        for (final (preset, cap) in [
          (FormFactorPreset.phonePortrait, 300.0),
          (FormFactorPreset.tabletPortrait, 420.0),
          (FormFactorPreset.desktop, 440.0),
          (FormFactorPreset.tv, 400.0),
        ]) {
          await pumpKit(
            tester,
            const NfEmptyState(icon: NfIcons.puzzle, title: title, body: body),
            preset: preset,
          );
          for (final text in [title, body]) {
            final box = tester.getRect(find.text(text));
            expect(
              box.width,
              closeTo(cap, .01),
              reason: '${preset.name} $text',
            );
            expect(box.center.dx, preset.logicalSize.width / 2);
          }
        }
      },
    );

    testWidgets(
      'in large text the cap grows with the letters, up to the gutters of the window (plan 7C, R5)',
      (tester) async {
        const body =
            'A body that runs on and on, well past the widest line any device allows it, so that it must wrap in the middle of the block.';
        for (final (preset, scale, cap) in [
          (FormFactorPreset.phonePortrait, 2.0, 350.0),
          (FormFactorPreset.phonePortrait, 0.8, 300.0),
          (FormFactorPreset.desktop, 1.5, 660.0),
          (FormFactorPreset.tv, 2.0, 400.0),
        ]) {
          await pumpKit(
            tester,
            const NfEmptyState(
              icon: NfIcons.puzzle,
              title: 'Nothing here',
              body: body,
            ),
            preset: preset,
            textScale: scale,
          );
          expect(
            tester
                .renderObject<RenderParagraph>(find.text(body))
                .constraints
                .maxWidth,
            closeTo(cap, .01),
            reason: '${preset.name} x$scale',
          );
        }
      },
    );

    testWidgets(
      'what is not given leaves no gap: the disc and title alone, and each part adds its own gap',
      (tester) async {
        for (final (preset, disc, title, buttons) in [
          (FormFactorPreset.phonePortrait, 16.0, 8.0, 24.0),
          (FormFactorPreset.tv, 16.0, 6.0, 20.0),
        ]) {
          for (final (body, primary, secondary) in [
            (false, false, false),
            (true, false, false),
            (false, true, false),
            (false, false, true),
            (true, true, true),
          ]) {
            await pumpKit(
              tester,
              Center(
                child: NfEmptyState(
                  icon: NfIcons.puzzle,
                  title: 'Offline',
                  body: body ? 'Try again' : null,
                  primary: primary
                      ? NfAction(label: 'Retry', onPressed: () {})
                      : null,
                  secondary: secondary
                      ? NfAction(label: 'Cancel', onPressed: () {})
                      : null,
                ),
              ),
              preset: preset,
            );
            // The block is the parts there are, with the gap behind each.
            var expected =
                tester.getSize(_disc).height +
                disc +
                tester.getSize(find.text('Offline')).height;
            if (body) {
              expected += title + tester.getSize(find.text('Try again')).height;
            }
            if (primary || secondary) {
              expected +=
                  buttons + tester.getSize(find.byType(NfButton).first).height;
            }
            expect(
              tester.getSize(find.byType(NfEmptyState)).height,
              closeTo(expected, .001),
              reason: '${preset.name} $body $primary $secondary',
            );
            expect(
              find.byType(NfButton).evaluate().length,
              (primary ? 1 : 0) + (secondary ? 1 : 0),
            );
          }
        }
      },
    );

    testWidgets(
      'each action\'s label, icon, stop and callback reach its button: the primary filled, the secondary tonal, both L',
      (tester) async {
        final pressed = <String>[];
        await pumpKit(
          tester,
          NfEmptyState(
            icon: NfIcons.cloudOff,
            title: 'Offline',
            primary: NfAction(
              label: 'Retry',
              onPressed: () => pressed.add('primary'),
              icon: NfIcons.refresh,
              stopId: 'empty.primary',
            ),
            secondary: NfAction(
              label: 'Downloads',
              onPressed: () => pressed.add('secondary'),
              icon: NfIcons.download,
              stopId: 'empty.secondary',
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        expect(
          [
            for (final b in tester.widgetList<NfButton>(find.byType(NfButton)))
              (
                b.label,
                b.style,
                b.size,
                b.icon,
                b.stopId,
                b.danger,
                b.busy,
                b.autofocus,
              ),
          ],
          [
            (
              'Retry',
              NfButtonStyle.filled,
              NfButtonSize.l,
              NfIcons.refresh,
              'empty.primary',
              false,
              false,
              false,
            ),
            (
              'Downloads',
              NfButtonStyle.tonal,
              NfButtonSize.l,
              NfIcons.download,
              'empty.secondary',
              false,
              false,
              false,
            ),
          ],
        );
        await tester.tap(find.byType(NfButton).last);
        await tester.tap(find.byType(NfButton).first);
        expect(pressed, ['secondary', 'primary']);
        expect(find.byType(FocusStop), findsNWidgets(2));
      },
    );

    testWidgets(
      'an action alone: the primary is the filled button and the secondary the tonal one; InitialFocus names the only button, and on a TV focus starts there (1C Ruling 151)',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          final tv = preset == FormFactorPreset.tv;
          final action = NfAction(
            label: 'Retry',
            onPressed: () {},
            stopId: 'only',
          );
          Future<List<Object?>> alone({
            NfAction? primary,
            NfAction? secondary,
          }) async {
            await pumpKit(
              tester,
              NfEmptyState(
                icon: NfIcons.puzzle,
                title: 'Offline',
                primary: primary,
                secondary: secondary,
              ),
              preset: preset,
            );
            await tester.pumpAndSettle();
            final first = find.byType(InitialFocus);
            return [
              for (final b in tester.widgetList<NfButton>(
                find.byType(NfButton),
              ))
                (b.style, b.size, b.autofocus),
              first.evaluate().isEmpty
                  ? null
                  : tester.widget<InitialFocus>(first).stopId,
              focusedStopId(),
            ];
          }

          final reason = preset.name;
          // No button autofocuses. The empty state's InitialFocus names the
          // only one, for a page that a key opened as well, and puts the focus
          // there by itself on a TV alone.
          expect(await alone(primary: action), [
            (NfButtonStyle.filled, NfButtonSize.l, false),
            'only',
            tv ? 'only' : null,
          ], reason: reason);
          expect(await alone(secondary: action), [
            (NfButtonStyle.tonal, NfButtonSize.l, false),
            'only',
            tv ? 'only' : null,
          ], reason: reason);
          expect(await alone(), [null, null], reason: reason);
        }
      },
    );

    testWidgets(
      'TV: the keys follow the layout, and the first button has the focus as it opens: Right and Left where they share a line, Down and Up where they are stacked',
      (tester) async {
        for (final direction in TextDirection.values) {
          for (final (width, isStacked) in [
            (null, false),
            // A pane beside a list, say. A TV takes no text size of its own.
            (260.0, true),
          ]) {
            final why = '$width, ${direction.name}';
            await pumpKit(
              tester,
              Center(
                child: SizedBox(
                  width: width,
                  child: NfEmptyState(
                    icon: NfIcons.puzzle,
                    title: 'Select a provider',
                    primary: NfAction(
                      label: 'Select Provider',
                      onPressed: () {},
                      stopId: 'empty.primary',
                    ),
                    secondary: NfAction(
                      label: 'Go to Extensions',
                      onPressed: () {},
                      stopId: 'empty.secondary',
                    ),
                  ),
                ),
              ),
              preset: FormFactorPreset.tv,
              direction: direction,
            );
            await tester.pumpAndSettle();
            final tops = [
              for (final label in ['Select Provider', 'Go to Extensions'])
                tester.getRect(_button(label)).top,
            ];
            expect(tops[1] > tops[0], isStacked, reason: why);
            expectFocus('empty.primary');
            final ltr = direction == TextDirection.ltr;
            final (there, back) = isStacked
                ? ('D', 'U')
                : ltr
                ? ('R', 'L')
                : ('L', 'R');
            await press(tester, there);
            expect(focusedStopId(), 'empty.secondary', reason: why);
            await press(tester, back);
            expect(focusedStopId(), 'empty.primary', reason: why);
            await tester.pumpWidget(const SizedBox());
          }
        }
      },
    );

    testWidgets(
      'TV: the D-pad walks from the primary to the secondary by their stop ids, and OK presses the one that has focus',
      (tester) async {
        final pressed = <String>[];
        await pumpKit(
          tester,
          NfEmptyState(
            icon: NfIcons.puzzle,
            title: 'Select a provider',
            primary: NfAction(
              label: 'Select Provider',
              onPressed: () => pressed.add('primary'),
              stopId: 'empty.primary',
            ),
            secondary: NfAction(
              label: 'Go to Extensions',
              onPressed: () => pressed.add('secondary'),
              stopId: 'empty.secondary',
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        expectFocus('empty.primary');
        // The primary's stop is the empty state's first focus, and no button
        // autofocuses (1C Ruling 151).
        expect(
          [
            tester.widget<InitialFocus>(find.byType(InitialFocus)).stopId,
            for (final b in tester.widgetList<NfButton>(find.byType(NfButton)))
              b.autofocus,
          ],
          ['empty.primary', false, false],
        );
        // Focus is white, and the focused button grows (IX-09).
        expect(
          [
            surfaceColor(tester, _button('Select Provider')),
            visualScale(tester, _button('Select Provider')),
            surfaceColor(tester, _button('Go to Extensions')),
          ],
          [const Color(0xFFF5F5F5), 1.1, const Color(0xFF232323)],
        );
        await press(tester, 'R');
        expectFocus('empty.secondary');
        await press(tester, 'O');
        await press(tester, 'L');
        expectFocus('empty.primary');
        await press(tester, 'O');
        expect(pressed, ['secondary', 'primary']);
      },
    );

    testWidgets('off a TV nothing takes focus by itself', (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tabletPortrait,
        FormFactorPreset.desktop,
      ]) {
        await pumpKit(
          tester,
          NfEmptyState(
            icon: NfIcons.puzzle,
            title: 'Select a provider',
            primary: NfAction(label: 'Select', onPressed: () {}, stopId: 'a'),
            secondary: NfAction(label: 'Go', onPressed: () {}, stopId: 'b'),
          ),
          preset: preset,
        );
        await tester.pumpAndSettle();
        expect(focusedStopId(), isNull, reason: preset.name);
        expect(
          FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<NfButton>(),
          isNull,
          reason: preset.name,
        );
      }
    });

    // 1C Ruling 151: on a TV the empty state starts focus through
    // InitialFocus, so a key that went down while the content loaded keeps
    // the focus where the key put it (the final review's P7).
    for (final nested in [true, false]) {
      testWidgets(
        'TV: a key on the rail while the content loads keeps its focus when an empty state mounts, ${nested ? 'on a route of its own' : 'on the rail\'s route'} (P7)',
        (tester) async {
          final loaded = ValueNotifier<bool>(false);
          addTearDown(loaded.dispose);
          final Widget content = ValueListenableBuilder<bool>(
            valueListenable: loaded,
            builder: (_, done, _) => !done
                ? const SizedBox.expand()
                : Center(
                    child: NfEmptyState(
                      icon: NfIcons.puzzle,
                      title: 'Select a provider to start watching',
                      primary: NfAction(
                        label: 'Select Provider',
                        onPressed: () {},
                        stopId: 'empty.primary',
                      ),
                    ),
                  ),
          );
          await pumpKit(
            tester,
            Row(
              children: [
                SizedBox(
                  width: 60,
                  child: FocusGroup(
                    id: 'rail',
                    kind: FocusGroupKind.rail,
                    child: Column(
                      children: [
                        NfButton(
                          label: 'H',
                          stopId: 'rail.home',
                          autofocus: true,
                          onPressed: () {},
                        ),
                        NfButton(
                          label: 'S',
                          stopId: 'rail.settings',
                          onPressed: () {},
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: nested
                      ? Navigator(
                          onGenerateRoute: (_) =>
                              MaterialPageRoute<void>(builder: (_) => content),
                        )
                      : content,
                ),
              ],
            ),
            preset: FormFactorPreset.tv,
          );
          await tester.pumpAndSettle();
          // Focus on the rail, as the shell's rail has it.
          final rail = tester.element(find.text('H'));
          FocusEngine.of(rail)
              .focusStop(FocusMemory.routeKeyOf(rail), 'rail.home');
          await tester.pumpAndSettle();
          expect(focusedStopId(), 'rail.home');
          // The person moves on the rail while the content loads.
          await press(tester, 'D');
          await tester.pumpAndSettle();
          expect(focusedStopId(), 'rail.settings');
          // The content loads, and is empty.
          loaded.value = true;
          await tester.pumpAndSettle();
          expect(find.byType(NfEmptyState), findsOneWidget);
          expect(focusedStopId(), 'rail.settings');
          // The primary is a stop all the same, and no button autofocuses.
          expect(
            [
              find
                  .byWidgetPredicate(
                    (w) => w is FocusStop && w.id == 'empty.primary',
                  )
                  .evaluate()
                  .length,
              tester.widget<NfButton>(find.byType(NfButton).last).autofocus,
            ],
            [1, false],
          );
        },
      );
    }

    // 1C Ruling 160: the empty state's first focus yields to the route's own
    // InitialFocus when that names another stop, as Library's tab bar does,
    // and the route keeps its initial stop through the empty state (the
    // wave's re-review, P9 and P9b).
    for (final withAction in [true, false]) {
      testWidgets(
        'TV: a screen whose own InitialFocus names its tab keeps it while its content is an empty state, ${withAction ? 'with' : 'without'} an action (P9)',
        (tester) async {
          final empty = ValueNotifier(true);
          addTearDown(empty.dispose);
          await pumpKit(
            tester,
            _library(empty: empty, withAction: withAction),
            preset: FormFactorPreset.tv,
          );
          await tester.pumpAndSettle();
          expect(find.byType(NfEmptyState), findsOneWidget);
          expect(focusedStopId(), 'library.tab.downloads');
        },
      );
    }

    testWidgets(
      'TV: the route\'s initial stop is the screen\'s while the empty state is up, and after content replaces it (P9b)',
      (tester) async {
        final empty = ValueNotifier(true);
        addTearDown(empty.dispose);
        await pumpKit(
          tester,
          _library(empty: empty, withAction: true),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        final page = tester.element(find.text('Bookmarks'));
        String? initial() =>
            focusRegistryOf(page)?.initialStopOf(ModalRoute.of(page));
        expect(initial(), 'library.tab.downloads');
        empty.value = false;
        await tester.pumpAndSettle();
        expect(find.byType(NfEmptyState), findsNothing);
        expect(initial(), 'library.tab.downloads');
        // Focus stayed on the tab throughout: the empty state never took it.
        expect(focusedStopId(), 'library.tab.downloads');
      },
    );

    // 1C Ruling 164: the empty state yields only to a stop that is there. A
    // screen that names its first row, over a list that came back empty,
    // would otherwise open with nothing focused (the final re-review, P9c).
    testWidgets(
      'TV: a screen whose own InitialFocus names a row that is not there starts on the empty state\'s button (P9c)',
      (tester) async {
        final loaded = ValueNotifier(false);
        addTearDown(loaded.dispose);
        await pumpKit(
          tester,
          _extensions(loaded: loaded),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        expect(find.byType(NfEmptyState), findsOneWidget);
        expect(focusedStopId(), 'empty.browse');
        // The route's initial stop is still the screen's: a request to enter
        // the route would land on its row once the row is there.
        final page = tester.element(find.text('Add repository'));
        expect(
          focusRegistryOf(page)?.initialStopOf(ModalRoute.of(page)),
          'ext.0',
        );
      },
    );

    for (final keyFirst in [false, true]) {
      testWidgets(
        'TV: once the named row mounts after the empty state, it takes focus ${keyFirst ? 'only if no key went down: a key keeps focus where it put it' : 'when no key went down'} (1C Ruling 164)',
        (tester) async {
          final loaded = ValueNotifier(false);
          addTearDown(loaded.dispose);
          await pumpKit(
            tester,
            _extensions(loaded: loaded),
            preset: FormFactorPreset.tv,
          );
          await tester.pumpAndSettle();
          expect(focusedStopId(), 'empty.browse');
          if (keyFirst) {
            await press(tester, 'U');
            await tester.pumpAndSettle();
            expect(focusedStopId(), 'ext.add');
          }
          // The list comes back with rows after all.
          loaded.value = true;
          await tester.pumpAndSettle();
          expect(find.byType(NfEmptyState), findsNothing);
          expect(focusedStopId(), keyFirst ? 'ext.add' : 'ext.0');
        },
      );
    }

    testWidgets(
      'TV: the empty state yields too when the screen\'s InitialFocus mounts after it, beside it',
      (tester) async {
        await pumpKit(
          tester,
          Column(
            children: [
              Expanded(
                child: Center(
                  child: NfEmptyState(
                    icon: NfIcons.download,
                    title: 'No downloads yet',
                    primary: NfAction(
                      label: 'Browse',
                      onPressed: () {},
                      stopId: 'empty.browse',
                    ),
                  ),
                ),
              ),
              InitialFocus(
                stopId: 'tabs.downloads',
                child: NfButton(
                  label: 'Downloads',
                  stopId: 'tabs.downloads',
                  onPressed: () {},
                ),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'tabs.downloads');
      },
    );

    testWidgets(
      'TV: a screen\'s InitialFocus that names the empty state\'s own button leaves it first focus',
      (tester) async {
        await pumpKit(
          tester,
          InitialFocus(
            stopId: 'empty.browse',
            child: Center(
              child: NfEmptyState(
                icon: NfIcons.download,
                title: 'No downloads yet',
                primary: NfAction(
                  label: 'Browse',
                  onPressed: () {},
                  stopId: 'empty.browse',
                ),
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'empty.browse');
      },
    );

    // Plan 3E, Ruling 3E-38 (I1): a screen whose own InitialFocus names the
    // primary has the empty state claim no focus, so it never brings back a
    // stop focused while the content loaded over the screen's choice.
    testWidgets(
      'TV: an empty state that claims no focus takes none: its primary is a stop, and takes no first focus',
      (tester) async {
        await pumpKit(
          tester,
          Center(child: _unclaimed()),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        expect(
          find.byWidgetPredicate(
            (w) => w is FocusStop && w.id == 'empty.choose',
          ),
          findsOneWidget,
        );
        expect(focusedStopId(), isNull);
      },
    );

    testWidgets(
      'TV: under a screen\'s InitialFocus that names the primary once the content lands, an empty state that claims no focus leaves the primary the focus it is given, the stop focused while the content loaded not brought back',
      (tester) async {
        // A screen whose InitialFocus names its art while it loads, art that
        // is not there yet, and its primary once the content lands, as Home's
        // does; meanwhile focus is on the screen's one stop, its pill, as a
        // shell's entry puts it.
        final loaded = ValueNotifier(false);
        addTearDown(loaded.dispose);
        await pumpKit(
          tester,
          ValueListenableBuilder<bool>(
            valueListenable: loaded,
            builder: (_, done, _) => InitialFocus(
              stopId: done ? 'empty.choose' : 'page.art',
              child: Column(
                children: [
                  NfButton(
                    label: 'Alpha',
                    stopId: 'page.pill',
                    onPressed: () {},
                  ),
                  Expanded(
                    child: done
                        ? Center(child: _unclaimed())
                        : const SizedBox.expand(),
                  ),
                ],
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        final page = tester.element(find.text('Alpha'));
        FocusEngine.of(page)
            .focusStop(FocusMemory.routeKeyOf(page), 'page.pill');
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'page.pill');
        loaded.value = true;
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'empty.choose');
        await tester.pump(const Duration(seconds: 2));
        expect(focusedStopId(), 'empty.choose');
      },
    );

    testWidgets(
      'TV: a primary with no stop of its own takes the empty state\'s, which takes first focus',
      (tester) async {
        await pumpKit(tester, empty(), preset: FormFactorPreset.tv);
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'nf.empty.first');
        expect(
          tester.widget<InitialFocus>(find.byType(InitialFocus)).stopId,
          'nf.empty.first',
        );
        // Off a TV the first button is named too, for a page that a key opened,
        // and nothing is focused.
        await pumpKit(tester, empty(), preset: FormFactorPreset.desktop);
        await tester.pumpAndSettle();
        expect(
          [find.byType(InitialFocus).evaluate().length, focusedStopId()],
          [1, null],
        );
      },
    );

    testWidgets(
      'phone: two short labels lie side by side, 12 dp apart, the primary first, in the middle of the page',
      (tester) async {
        await pumpKit(tester, empty(a: 'Retry', b: 'Cancel'));
        final primary = tester.getRect(_button('Retry'));
        final secondary = tester.getRect(_button('Cancel'));
        expect(
          [
            primary.top,
            primary.bottom,
            secondary.left - primary.right,
            primary.width < 280,
            (primary.left + secondary.right) / 2,
          ],
          [secondary.top, secondary.bottom, 12, true, closeTo(195, .01)],
        );
      },
    );

    testWidgets(
      'phone: labels longer than 26 characters together stack, 280 dp wide and 12 dp apart (FB-EMPTY-STATE)',
      (tester) async {
        // 26 characters are the most that lie side by side.
        for (final (a, b, stacked) in [
          ('Select Provider', 'Go to Exten', false),
          ('Select Provider', 'Go to Extens', true),
          ('Select Provider', 'Go to Extensions', true),
        ]) {
          await pumpKit(tester, empty(a: a, b: b));
          final primary = tester.getRect(_button(a));
          final secondary = tester.getRect(_button(b));
          final reason = '"$a" + "$b" = ${a.length + b.length}';
          if (stacked) {
            expect(
              [
                primary.width,
                secondary.width,
                primary.left,
                secondary.left,
                secondary.top - primary.bottom,
              ],
              [280, 280, 55, 55, 12],
              reason: reason,
            );
          } else {
            expect(
              [primary.top, secondary.left - primary.right],
              [secondary.top, 12],
              reason: reason,
            );
          }
        }
      },
    );

    testWidgets(
      'phone: two labels that do not fit side by side stack, short as they are, at 200 % text',
      (tester) async {
        await pumpKit(tester, empty(a: 'Go to Settings', b: 'Close'));
        expect(
          tester.getTopLeft(_button('Go to Settings')).dy,
          tester.getTopLeft(_button('Close')).dy,
        );
        await pumpKit(
          tester,
          empty(a: 'Go to Settings', b: 'Close'),
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);
        final primary = tester.getRect(_button('Go to Settings'));
        final secondary = tester.getRect(_button('Close'));
        expect(
          [primary.width, secondary.width, secondary.top - primary.bottom],
          [280, 280, 12],
        );
      },
    );

    testWidgets(
      'phone: the stack starts exactly where the buttons stop fitting side by side',
      (tester) async {
        for (final labels in [
          ['Retry', 'Cancel'],
          ['Retry', 'Cancel', 'More'],
        ]) {
          // The buttons as they are on their own, loose.
          await pumpKit(
            tester,
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final label in labels)
                    NfButton(
                      label: label,
                      onPressed: () {},
                      size: NfButtonSize.l,
                    ),
                ],
              ),
            ),
          );
          final fit = labels.fold(
            12.0 * (labels.length - 1),
            (width, label) => width + tester.getSize(_button(label)).width,
          );
          Future<List<Rect>> inRoom(double room) async {
            await pumpKit(
              tester,
              Center(
                child: SizedBox(
                  width: room,
                  child: empty(
                    a: labels[0],
                    b: labels[1],
                    c: labels.elementAtOrNull(2),
                  ),
                ),
              ),
            );
            expect(tester.takeException(), isNull, reason: '$labels, $room');
            return [for (final label in labels) tester.getRect(_button(label))];
          }

          for (final room in [fit, fit + 40]) {
            final buttons = await inRoom(room);
            for (var at = 1; at < buttons.length; at++) {
              expect(
                [buttons[at].top, buttons[at].left - buttons[at - 1].right],
                [buttons.first.top, closeTo(12, .01)],
                reason: '$labels, $room',
              );
            }
            // A room with more than it needs has them in its middle.
            expect(
              (buttons.first.left + buttons.last.right) / 2,
              closeTo(195, .01),
              reason: '$labels, $room',
            );
          }
          // Half a dp short of fitting: stacked, each as wide as the room, or
          // 280.
          final buttons = await inRoom(fit - .5);
          for (final (at, button) in buttons.indexed) {
            expect(
              button.width,
              closeTo(math.min(fit - .5, 280), .001),
              reason: '$labels',
            );
            if (at > 0) {
              expect(button.top - buttons[at - 1].bottom, 12);
            }
          }
        }
      },
    );

    testWidgets(
      'three buttons lie in a row where they fit, in the direction of the text, and else in a stack, on every device',
      (tester) async {
        const labels = ['One place', 'Another place', 'Mend what is missing'];
        final state = empty(a: labels[0], b: labels[1], c: labels[2]);
        List<Rect> buttons() => [
          for (final label in labels) tester.getRect(_button(label)),
        ];
        void stacked(String why, {Object width = 280}) {
          final [one, two, three] = buttons();
          expect(
            [
              one.width,
              two.width,
              three.width,
              two.top - one.bottom,
              three.top - two.bottom,
              one.left,
              two.left,
            ],
            [width, width, width, 12, 12, three.left, three.left],
            reason: why,
          );
        }

        await pumpKit(tester, state);
        stacked('a phone');
        for (final preset in [
          // The phone's rule of 26 characters is for two labels.
          FormFactorPreset.phoneLandscape,
          FormFactorPreset.tabletPortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          for (final direction in TextDirection.values) {
            await pumpKit(
              tester,
              Directionality(
                textDirection: direction,
                child: Center(child: state),
              ),
              preset: preset,
            );
            final found = buttons();
            final [one, two, three] = direction == TextDirection.ltr
                ? found
                : found.reversed.toList();
            expect(
              [
                two.left - one.right,
                three.left - two.right,
                one.top,
                two.top,
                (one.left + three.right) / 2,
              ],
              [
                closeTo(12, .01),
                closeTo(12, .01),
                three.top,
                three.top,
                closeTo(
                  tester.view.physicalSize.width /
                      tester.view.devicePixelRatio /
                      2,
                  .51,
                ),
              ],
              reason: '$preset, $direction',
            );
          }
        }
        await pumpKit(
          tester,
          state,
          preset: FormFactorPreset.desktopNarrow,
          textScale: 2,
        );
        expect(tester.takeException(), isNull);
        stacked('a narrow window at twice the text', width: greaterThan(280));
      },
    );

    testWidgets(
      'of three buttons the first alone is filled, and on a TV it alone has the empty state\'s own stop and takes first focus',
      (tester) async {
        await pumpKit(
          tester,
          empty(a: 'One', b: 'Two', c: 'Three'),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        expect(
          [
            for (final button in tester.widgetList<NfButton>(
              find.byType(NfButton),
            ))
              (button.label, button.style, button.stopId),
          ],
          [
            ('One', NfButtonStyle.filled, 'nf.empty.first'),
            ('Two', NfButtonStyle.tonal, null),
            ('Three', NfButtonStyle.tonal, null),
          ],
        );
        expect(focusedStopId(), 'nf.empty.first');
      },
    );

    testWidgets('phone: a stack is never wider than the room there is', (
      tester,
    ) async {
      for (final room in [240.0, 280.0, 340.0, 390.0]) {
        await pumpKit(
          tester,
          Center(
            child: SizedBox(width: room, child: empty()),
          ),
        );
        expect(tester.takeException(), isNull, reason: '$room');
        expect(
          [
            tester.getSize(_button('Select Provider')).width,
            tester.getSize(_button('Go to Extensions')).width,
          ],
          [math.min(room, 280), math.min(room, 280)],
          reason: '$room',
        );
      }
    });

    testWidgets(
      'phone: both buttons are drawn and take a tap, side by side and stacked',
      (tester) async {
        for (final (a, b) in [
          ('Retry', 'Cancel'),
          ('Select Provider', 'Go to Extensions'),
        ]) {
          final pressed = <String>[];
          await pumpKit(
            tester,
            NfEmptyState(
              icon: NfIcons.puzzle,
              title: 'Offline',
              primary: NfAction(label: a, onPressed: () => pressed.add(a)),
              secondary: NfAction(label: b, onPressed: () => pressed.add(b)),
            ),
          );
          // The filled button, then the tonal one.
          expect(
            find.byType(NfEmptyState),
            paints
              ..rrect(color: const Color(0xFFF5F5F5))
              ..rrect(color: const Color(0xFF232323)),
            reason: a,
          );
          await tester.tap(find.byType(NfButton).last);
          await tester.tap(find.byType(NfButton).first);
          expect(pressed, [b, a], reason: a);
        }
      },
    );

    testWidgets(
      'a pair whose labels or direction change lays out again: a row to a stack and back, and mirrored',
      (tester) async {
        final labels = ValueNotifier<(String, String)>(('Retry', 'Cancel'));
        final direction = ValueNotifier<TextDirection>(TextDirection.ltr);
        await pumpKit(
          tester,
          ValueListenableBuilder<TextDirection>(
            valueListenable: direction,
            builder: (context, dir, _) => Directionality(
              textDirection: dir,
              child: ValueListenableBuilder<(String, String)>(
                valueListenable: labels,
                builder: (context, pair, _) => empty(a: pair.$1, b: pair.$2),
              ),
            ),
          ),
        );
        Rect rect(String label) => tester.getRect(_button(label));
        expect(rect('Retry').top, rect('Cancel').top);
        expect(rect('Retry').left < rect('Cancel').left, isTrue);
        // The same pair, mirrored.
        direction.value = TextDirection.rtl;
        await tester.pump();
        expect(rect('Retry').top, rect('Cancel').top);
        expect(rect('Retry').left > rect('Cancel').left, isTrue);
        // Long labels stack it.
        labels.value = ('Select Provider', 'Go to Extensions');
        await tester.pump();
        expect(
          [rect('Select Provider').width, rect('Go to Extensions').width],
          [280, 280],
        );
        // And short ones bring it back to a row.
        labels.value = ('Retry', 'Cancel');
        await tester.pump();
        expect(rect('Retry').top, rect('Cancel').top);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'a tablet, a desktop and a TV have a row of two, 12 dp apart, and stack them only where a label would be cut',
      (tester) async {
        for (final preset in [
          FormFactorPreset.tabletPortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          await pumpKit(tester, empty(), preset: preset);
          final primary = tester.getRect(_button('Select Provider'));
          final secondary = tester.getRect(_button('Go to Extensions'));
          expect(
            [primary.top, secondary.left - primary.right],
            [secondary.top, 12],
            reason: preset.name,
          );
        }
        // At 200 % text on a tablet, in a narrow column: they don't fit.
        await pumpKit(
          tester,
          Center(child: SizedBox(width: 300, child: empty())),
          preset: FormFactorPreset.tabletPortrait,
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);
        final state = tester.getRect(find.byType(NfEmptyState));
        final primary = tester.getRect(_button('Select Provider'));
        final secondary = tester.getRect(_button('Go to Extensions'));
        // Each has the column's whole width, the primary above.
        expect(
          [
            secondary.top - primary.bottom,
            primary.left,
            secondary.left,
            primary.right,
            secondary.right,
          ],
          [12, state.left, state.left, state.right, state.right],
        );
      },
    );

    testWidgets(
      'right-to-left: the primary lies at the start, right of the secondary, and above it when they stack',
      (tester) async {
        for (final (preset, a, b) in [
          (FormFactorPreset.phonePortrait, 'Retry', 'Cancel'),
          (FormFactorPreset.desktop, 'Select Provider', 'Go to Extensions'),
          (FormFactorPreset.tv, 'Select Provider', 'Go to Extensions'),
        ]) {
          await pumpKit(
            tester,
            empty(a: a, b: b),
            preset: preset,
            direction: TextDirection.rtl,
          );
          final primary = tester.getRect(_button(a));
          final secondary = tester.getRect(_button(b));
          expect(
            [
              primary.top,
              primary.left - secondary.right,
              (secondary.left + primary.right) / 2,
            ],
            [secondary.top, 12, closeTo(preset.logicalSize.width / 2, .01)],
            reason: preset.name,
          );
        }
        await pumpKit(tester, empty(), direction: TextDirection.rtl);
        final primary = tester.getRect(_button('Select Provider'));
        final secondary = tester.getRect(_button('Go to Extensions'));
        expect(
          [
            primary.width,
            secondary.width,
            primary.left,
            secondary.left,
            secondary.top - primary.bottom,
          ],
          [280, 280, 55, 55, 12],
        );
      },
    );

    testWidgets(
      'the buttons answer intrinsic and dry-layout queries, side by side and stacked',
      (tester) async {
        for (final labels in [
          ['Retry', 'Cancel'],
          ['Select Provider', 'Go to Extensions'],
          ['Retry', 'Cancel', 'More'],
          ['Select Provider', 'Go to Extensions', 'Another way'],
        ]) {
          final a = labels.join(', ');
          // The buttons by themselves.
          await pumpKit(
            tester,
            Center(
              child: Wrap(
                children: [
                  for (final label in labels)
                    NfButton(
                      label: label,
                      onPressed: () {},
                      size: NfButtonSize.l,
                      labelLines: 2,
                    ),
                ],
              ),
            ),
          );
          final widths = [
            for (final label in labels) tester.getSize(_button(label)).width,
          ];
          // A label may break, so a button can be as narrow as its longest word.
          final narrowest = [
            for (final label in labels)
              tester
                  .renderObject<RenderBox>(_button(label))
                  .getMinIntrinsicWidth(double.infinity),
          ].reduce(math.max);
          final [primary, secondary, ...more] = [
            for (final label in labels)
              NfAction(label: label, onPressed: () {}),
          ];
          final state = NfEmptyState(
            icon: NfIcons.puzzle,
            title: 'T',
            primary: primary,
            secondary: secondary,
            tertiary: more.firstOrNull,
          );
          // Inside intrinsic wrappers nothing throws.
          await pumpKit(
            tester,
            Center(
              child: IntrinsicHeight(child: IntrinsicWidth(child: state)),
            ),
          );
          expect(tester.takeException(), isNull, reason: a);
          // The block's own answers are those of what it lays out. Three that
          // this phone has no room for say how wide they would lie in a row.
          final row = widths.fold(12.0 * (labels.length - 1), (a, b) => a + b);
          await pumpKit(
            tester,
            Align(alignment: Alignment.topCenter, child: state),
          );
          final loose = tester.renderObject<RenderBox>(
            find.byType(NfEmptyState),
          );
          expect(
            [
              loose.getMaxIntrinsicWidth(double.infinity),
              loose.getMinIntrinsicWidth(double.infinity),
            ],
            [
              closeTo(labels.length == 2 ? loose.size.width : row, .001),
              closeTo(narrowest, .001),
            ],
            reason: a,
          );
          for (final width in [390.0, 150.0]) {
            await pumpKit(
              tester,
              Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: width),
                  child: state,
                ),
              ),
            );
            final box = tester.renderObject<RenderBox>(
              find.byType(NfEmptyState),
            );
            expect(
              [
                box.getDryLayout(box.constraints),
                box.getMinIntrinsicHeight(width),
                box.getMaxIntrinsicHeight(width),
              ],
              [box.size, box.size.height, box.size.height],
              reason: '$a in $width',
            );
          }
        }
      },
    );

    testWidgets('a TV ignores the text size: 200 % changes nothing', (
      tester,
    ) async {
      Future<List<Size>> sizes(double scale) async {
        await pumpKit(
          tester,
          Center(child: empty()),
          preset: FormFactorPreset.tv,
          textScale: scale,
        );
        return [
          tester.getSize(find.byType(NfEmptyState)),
          tester.getSize(_button('Select Provider')),
        ];
      }

      expect(await sizes(2.0), await sizes(1.0));
    });

    testWidgets(
      'a screen reader hears the title as a heading, the body, and each button once; the disc and its icon say nothing',
      (tester) async {
        final handle = tester.ensureSemantics();
        await pumpKit(tester, empty(), preset: FormFactorPreset.desktop);
        expect(_labels(tester), [
          'Select a provider to start watching',
          'Pick a provider to fill Home, or install one from Extensions.',
          'Select Provider',
          'Go to Extensions',
        ]);
        expect(
          [
            tester.getSemantics(_title),
            tester.getSemantics(_button('Select Provider')),
            tester.getSemantics(_button('Go to Extensions')),
          ],
          [
            isSemantics(isHeader: true, isButton: false),
            isSemantics(isHeader: false, isButton: true, hasTapAction: true),
            isSemantics(isHeader: false, isButton: true, hasTapAction: true),
          ],
        );
        handle.dispose();
      },
    );

    testWidgets(
      'at rest nothing schedules a frame, with Reduce Motion or without, on a TV and off it',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tv,
        ]) {
          for (final reduceMotion in [false, true]) {
            await pumpKit(
              tester,
              Column(
                children: [
                  _header(stopId: 'row.action'),
                  Expanded(child: empty()),
                ],
              ),
              preset: preset,
              reduceMotion: reduceMotion,
            );
            await tester.pumpAndSettle();
            // A frame that a timer asks for in this time stays scheduled; a
            // read straight after pumpAndSettle could see none (1C Ruling 158).
            await tester.binding.delayed(const Duration(seconds: 2));
            expect(
              tester.binding.hasScheduledFrame,
              isFalse,
              reason: '${preset.name} reduceMotion: $reduceMotion',
            );
          }
        }
      },
    );

    testWidgets(
      'the golden specimen is drawn on every preset, in both directions, inside the page and with no overflow',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          for (final direction in TextDirection.values) {
            final reason = '${preset.name} ${direction.name}';
            await pumpSpecimen(
              tester,
              const _HeaderEmptySpecimen(),
              preset: preset,
              direction: direction,
            );
            expect(tester.takeException(), isNull, reason: reason);
            final size = tester.getSize(find.byType(_HeaderEmptySpecimen));
            expect(
              size.width,
              lessThanOrEqualTo(preset.logicalSize.width),
              reason: reason,
            );
            expect(
              size.height,
              lessThanOrEqualTo(preset.logicalSize.height),
              reason: reason,
            );
          }
        }
      },
    );
  });
}

void _noop() {}

/// A title that no header has room for on one line.
const String _long =
    'Recently added movies and shows that you may have missed this autumn, '
    'from every provider that is installed on this device today';

/// The heading that opens a page: the control, by its key.
final Finder _viewAll = find.byKey(const ValueKey('nf.viewAll'));

/// The outline that the ink of an opening heading follows, in the coordinates of
/// its box.
Rect _outline(WidgetTester tester) {
  final box = tester.getSize(_viewAll);
  return tester
      .widget<NfInteractive>(_viewAll)
      .shape
      .getOuterPath(Rect.fromLTWH(0, 0, box.width, box.height))
      .getBounds();
}

/// The arrow behind an opening heading.
final Finder _arrow = find.byKey(const ValueKey('nf.arrow'));

/// The disc behind an empty state's icon.
final Finder _disc = find.byKey(const ValueKey('nf.disc'));

/// The title and the body of the brief's [empty] state.
final Finder _title = find.text('Select a provider to start watching');
final Finder _body = find.textContaining('Pick a provider');

/// The `NfButton` that says [label].
Finder _button(String label) => find.widgetWithText(NfButton, label);

/// A header that opens its page, or has the text button when [opens] is false.
NfSectionHeader _header({
  String title = 'Trending',
  VoidCallback? onPressed,
  String? stopId,
  bool opens = true,
}) {
  final does = NfAction(
    label: opens ? 'View all' : 'Clear all',
    onPressed: onPressed ?? () {},
    stopId: stopId,
  );
  return opens
      ? NfSectionHeader(title: title, maxLines: 1, opens: does)
      : NfSectionHeader(title: title, action: does);
}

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

/// The golden's specimen: two section headers (one that opens its page, and one
/// with a text action), then the three empty states of the board where the window is wide
/// enough to put them side by side: full, text only and error tone.
///
/// The full state carries the board's labels, which are too long to lie side by
/// side on a phone, so the phone's golden shows the stack. A TV shows its
/// headers as plain text, and focus on the full state's primary.
class _HeaderEmptySpecimen extends StatelessWidget {
  const _HeaderEmptySpecimen();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          _header(),
          _header(title: 'Continue watching', opens: false),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.start,
            spacing: 48,
            runSpacing: 16,
            children: [
              empty(),
              const NfEmptyState(
                icon: NfIcons.film,
                title: 'No catalogs',
                body: 'None of your add-ons have catalogs.',
              ),
              NfEmptyState(
                icon: NfIcons.cloudOff,
                title: 'Site Not Reachable',
                body: 'Check your internet connection and try again.',
                error: true,
                primary: NfAction(
                  label: 'Retry',
                  onPressed: () {},
                  icon: NfIcons.refresh,
                ),
                secondary: NfAction(
                  label: 'Go to Downloads',
                  onPressed: () {},
                  icon: NfIcons.download,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// How wide each button on the page is, in order.
List<double> _buttonWidths(WidgetTester tester) => [
  for (final button in find.byType(NfButton).evaluate())
    tester.getSize(find.byWidget(button.widget)).width,
];
