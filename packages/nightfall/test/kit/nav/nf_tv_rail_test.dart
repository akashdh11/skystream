import 'package:flutter/foundation.dart' show shortHash;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart'
    show RenderObject, debugOnProfilePaint, debugPrintLayouts;
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        FocusStop,
        NfElevation,
        NfMotion;
import 'package:nightfall/src/kit/controls/nf_badge_dot.dart';
import 'package:nightfall/src/kit/icons/nf_icons.dart';
import 'package:nightfall/src/kit/interaction/nf_focus_ring.dart'
    show NfFocusRing, NfRingPlacement;
import 'package:nightfall/src/kit/interaction/nf_interactive.dart'
    show NfInteractive;
import 'package:nightfall/src/kit/nav/nf_nav_item.dart';
import 'package:nightfall/src/kit/nav/nf_tv_rail.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

const items = [
  NfNavItem(id: 'search', icon: NfIcons.search, label: 'Search'),
  NfNavItem(id: 'home', icon: NfIcons.home, label: 'Home'),
  NfNavItem(id: 'explore', icon: NfIcons.explore, label: 'Explore'),
  NfNavItem(id: 'library', icon: NfIcons.library, label: 'Library'),
  NfNavItem(
    id: 'settings',
    icon: NfIcons.settings,
    label: 'Settings',
    badge: NfNavBadge(semanticLabel: 'Settings, needs attention'),
  ),
];
Finder disc(String id) => find.byKey(ValueKey('nf.rail.$id'));

// ---- What the tests beyond the brief share ----------------------------------

const ids = ['search', 'home', 'explore', 'library', 'settings'];
const labelOf = {
  'search': 'Search',
  'home': 'Home',
  'explore': 'Explore',
  'library': 'Library',
  'settings': 'Settings',
};
const iconOf = {
  'search': NfIcons.search,
  'home': NfIcons.home,
  'explore': NfIcons.explore,
  'library': NfIcons.library,
  'settings': NfIcons.settings,
};

const surface2 = Color(0xFF141414);
const surface4 = Color(0xFF232323);
const text1 = Color(0xFFF5F5F5);
const text2 = Color(0xFFABABAB);
const accent = Color(0xFFE6E6E6);
const black = Color(0xFF000000);
const hairline = Color(0x14FFFFFF);

final railBody = find.byKey(const ValueKey('nf.railBody'));
final hint = find.byKey(const ValueKey('nf.railHint'));
Finder control(String id) => find.byKey(ValueKey('nf.item.$id'));
Finder dot(String id) => find.byKey(ValueKey('nf.badge.$id'));

/// What the dot of [id] is drawn in: its own colour, else the accent.
Color dotColor(WidgetTester tester, String id) =>
    tester.widget<NfBadgeDot>(dot(id)).color ?? accent;

void noSelect(String id) {}

Widget rail({
  String current = 'home',
  List<NfNavItem> list = items,
  ValueChanged<String> onSelect = noSelect,
}) => NfTvRail(items: list, currentId: current, onSelect: onSelect);

Future<void> pumpRail(
  WidgetTester tester, {
  String current = 'home',
  List<NfNavItem> list = items,
  ValueChanged<String> onSelect = noSelect,
  TextDirection direction = TextDirection.ltr,
  bool reduceMotion = false,
  double textScale = 1.0,
}) => pumpKit(
  tester,
  rail(current: current, list: list, onSelect: onSelect),
  preset: FormFactorPreset.tv,
  direction: direction,
  reduceMotion: reduceMotion,
  textScale: textScale,
);

/// Puts focus on the item called [id], as 1E's rail entry does in the app.
///
/// It goes through the focus engine, the public way to put focus on a stop:
/// `Focus.of(...)` from a part inside an item's content names the key observer
/// that `NfInteractive` puts round the content, a node that cannot take focus,
/// and `requestFocus()` on it does nothing (1C Rulings 58 and 99).
void focusItem(WidgetTester tester, String id) {
  final context = tester.element(disc(id));
  expect(
    FocusEngine.of(context)
        .focusStop(FocusMemory.routeKeyOf(context), 'rail.$id'),
    isTrue,
  );
}

/// Runs [body] with semantics on; they are off again when it ends or throws.
/// flutter_test checks that no handle is left before its tear-downs run, so the
/// handle cannot be disposed by `addTearDown`.
Future<void> withSemantics(
  WidgetTester tester,
  Future<void> Function() body,
) async {
  final handle = tester.ensureSemantics();
  try {
    await body();
  } finally {
    handle.dispose();
  }
}

/// Where [finder] is drawn: both of its corners go through the transforms of
/// everything above it, a scale included.
Rect paintedRect(WidgetTester tester, Finder finder) =>
    Rect.fromPoints(tester.getTopLeft(finder), tester.getBottomRight(finder));

/// What a screen reader reads, in the order it reads it.
List<String> reads(WidgetTester tester) => [
  for (final node in tester.semantics.simulatedAccessibilityTraversal())
    node.label,
];

/// The fade the hint is in.
FadeTransition hintFade(WidgetTester tester) => tester.widget<FadeTransition>(
  find.ancestor(of: hint, matching: find.byType(FadeTransition)).first,
);

BoxDecoration decorationOf(WidgetTester tester, Finder finder) =>
    tester.widget<DecoratedBox>(finder).decoration as BoxDecoration;

Color glyphColor(WidgetTester tester, String id) =>
    tester.widget<Icon>(find.byIcon(iconOf[id]!)).color!;

/// Where [element] is for the performance tests: the stop of the item that
/// holds it, 'rail' for the rail's own parts and 'outside' for the rest of the
/// tree.
String whereIs(Element rail, Element element) {
  String? stop;
  var inside = identical(element, rail);
  void note(Element e) {
    final w = e.widget;
    if (stop == null && w is NfInteractive) stop = w.stopId;
  }

  note(element);
  element.visitAncestorElements((ancestor) {
    note(ancestor);
    if (identical(ancestor, rail)) {
      inside = true;
      return false;
    }
    return true;
  });
  if (!inside) return 'outside';
  return stop ?? 'rail';
}

void main() {
  // ---- The brief's four tests ------------------------------------------------
  testWidgets(
    'geometry: 36 wide at start 20, centred, items 28, glyph 14, gap 7; current = accentSoft + accent glyph',
    (tester) async {
      await pumpKit(
        tester,
        NfTvRail(items: items, currentId: 'home', onSelect: (_) {}),
        preset: FormFactorPreset.tv,
      );
      final rail = tester.getRect(find.byKey(const ValueKey('nf.railBody')));
      expect(
        [
          rail.width,
          rail.left,
          rail.center.dy,
          surfaceColor(tester, find.byKey(const ValueKey('nf.railBody'))),
        ],
        [36, 20, 270, const Color(0xFF141414)],
      );
      expect(
        [
          tester.getSize(disc('home')),
          tester.getSize(find.byIcon(NfIcons.home)).width,
          tester.getTopLeft(disc('home')).dy -
              tester.getBottomLeft(disc('search')).dy,
        ],
        [const Size(28, 28), 14, 7],
      );
      expect(
        [
          surfaceColor(tester, disc('home'))!.a,
          tester.widget<Icon>(find.byIcon(NfIcons.home)).color,
        ],
        [closeTo(.16, .005), const Color(0xFFE6E6E6)],
      );
    },
  );
  testWidgets(
    'focus: white disc, black glyph, the TV ring, no scale, and the label hint 52 dp from the item, popover shadow (TVN-03)',
    (tester) async {
      String? picked;
      await pumpKit(
        tester,
        NfTvRail(
          items: items,
          currentId: 'home',
          onSelect: (id) => picked = id,
        ),
        preset: FormFactorPreset.tv,
      );
      focusItem(
        tester,
        'explore',
      ); // 1E's rail entry puts focus here in the app
      await tester.pumpAndSettle();
      expect(
        [
          surfaceColor(tester, disc('explore')),
          ringVisible(tester, disc('explore')),
          visualScale(tester, disc('explore')),
        ],
        [const Color(0xFFF5F5F5), true, 1.0],
      );
      final hint = find.byKey(const ValueKey('nf.railHint'));
      expect(
        [
          tester.getSize(hint).height,
          tester.getTopLeft(hint).dx - tester.getTopLeft(disc('explore')).dx,
          surfaceColor(tester, hint),
        ],
        [24, 52, const Color(0xFF232323)],
      );
      expect(
        tester.widget<DecoratedBox>(hint).decoration,
        isA<BoxDecoration>().having(
          (d) => d.boxShadow,
          'shadow',
          NfElevation.forDevice(DeviceClass.tv).popover,
        ),
      );
      await press(tester, 'D D D D D D');
      expect(focusedStopId(), 'rail.settings'); // no wrap
      await press(tester, 'O');
      expect(picked, 'settings');
      expect(
        find.byKey(const ValueKey('nf.railHint')),
        findsOneWidget,
      ); // focused item only
    },
  );
  testWidgets(
    'RTL: the rail sits on the right and the hint opens to its left',
    (tester) async {
      await pumpKit(
        tester,
        NfTvRail(items: items, currentId: 'home', onSelect: (_) {}),
        preset: FormFactorPreset.tv,
        direction: TextDirection.rtl,
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('nf.railBody'))).right,
        960 - 20,
      );
      focusItem(tester, 'home');
      await tester.pumpAndSettle();
      expect(
        tester.getTopRight(disc('home')).dx -
            tester.getTopRight(find.byKey(const ValueKey('nf.railHint'))).dx,
        52,
      );
    },
  );
  testWidgets(
    'semantics: selected current item and the badge name; the hint fades 150 ms, also under Reduce Motion',
    (tester) async {
      final handle = tester.ensureSemantics();
      await pumpKit(
        tester,
        NfTvRail(items: items, currentId: 'home', onSelect: (_) {}),
        preset: FormFactorPreset.tv,
        reduceMotion: true,
      );
      expect(
        tester.getSemantics(disc('home')),
        isSemantics(
          isButton: true,
          isSelected: true,
          hasSelectedState: true,
          label: 'Home',
          hasTapAction: true,
        ),
      );
      expect(
        find.bySemanticsLabel('Settings, needs attention'),
        findsOneWidget,
      );
      focusItem(tester, 'explore');
      // The first pump applies the focus; the second builds the hint and starts
      // its fade. The brief pumps once, so the 75 ms pump is the frame that
      // builds the hint, which stands at 0 in the frame it is built in.
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 75));
      expect(
        tester
            .widget<FadeTransition>(
              find
                  .ancestor(
                    of: find.byKey(const ValueKey('nf.railHint')),
                    matching: find.byType(FadeTransition),
                  )
                  .first,
            )
            .opacity
            .value,
        inExclusiveRange(0, 1),
      ); // mid-fade, Reduce Motion or not
      handle.dispose();
    },
  );
  kitGolden(
    'nf_tv_rail',
    () => const _TvRailSpecimen(),
    presets: const [FormFactorPreset.tv],
  ); // current, focused + hint, current + focused, dot

  // ---- Beyond the brief ------------------------------------------------------

  group('geometry', () {
    testWidgets('the rail fills its parent and its body hugs the start edge', (
      tester,
    ) async {
      await pumpRail(tester);
      expect(tester.getSize(find.byType(NfTvRail)), const Size(960, 540));
      expect(tester.getTopLeft(railBody).dx, 20);
      expect(tester.getTopLeft(railBody).dy, (540 - 180) / 2);
    });

    testWidgets(
      'the body is a 36 × 180 stadium of surface-2 with a 0.75 dp hairline and no shadow',
      (tester) async {
        await pumpRail(tester);
        final body = decorationOf(tester, railBody);
        expect(tester.getSize(railBody), const Size(36, 180));
        expect(
          [body.color, body.border, body.borderRadius, body.boxShadow],
          [
            surface2,
            Border.all(color: hairline, width: .75),
            BorderRadius.circular(18),
            isNull,
          ],
        );
      },
    );

    testWidgets(
      'the items stand 6 dp in from the body\'s ends, 4 dp in from its sides, 7 dp apart, in the order given',
      (tester) async {
        await pumpRail(tester);
        final body = tester.getRect(railBody);
        for (var i = 0; i < ids.length; i++) {
          final id = ids[i];
          expect(
            tester.getRect(disc(id)),
            Rect.fromLTWH(body.left + 4, body.top + 6 + i * 35, 28, 28),
            reason: id,
          );
        }
        expect(tester.getBottomLeft(disc('settings')).dy, body.bottom - 6);
      },
    );

    testWidgets(
      'the body is as high as its items ask, with any number of them, and stays in the middle',
      (tester) async {
        for (final count in [1, 3, 5, 7]) {
          final list = [
            for (var i = 0; i < count; i++)
              NfNavItem(id: 'item$i', icon: NfIcons.home, label: 'Item $i'),
          ];
          await pumpRail(tester, list: list, current: 'item0');
          final body = tester.getRect(railBody);
          expect(
            [body.width, body.height, body.center.dy],
            [36, 12 + 28 * count + 7 * (count - 1), 270],
            reason: '$count items',
          );
        }
      },
    );

    testWidgets(
      'right to left, the body sits at the right edge and every part is the mirror of its left-to-right place',
      (tester) async {
        await pumpRail(tester);
        final ltr = {
          'body': tester.getRect(railBody),
          for (final id in ids) id: tester.getRect(disc(id)),
          'dot': tester.getRect(dot('settings')),
        };
        await pumpRail(tester, direction: TextDirection.rtl);
        final rtl = {
          'body': tester.getRect(railBody),
          for (final id in ids) id: tester.getRect(disc(id)),
          'dot': tester.getRect(dot('settings')),
        };
        for (final part in ltr.keys) {
          final a = ltr[part]!, b = rtl[part]!;
          expect(
            [b.left, b.top, b.width, b.height],
            [960 - a.right, a.top, a.width, a.height],
            reason: part,
          );
        }
      },
    );

    testWidgets(
      'the empty space round the body passes pointers to the page below, and the body itself does not',
      (tester) async {
        var taps = 0;
        await pumpKit(
          tester,
          Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => taps++,
                ),
              ),
              rail(),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.tapAt(const Offset(600, 270));
        await tester.tapAt(const Offset(10, 270)); // left of the body
        expect(taps, 2);
        final body = tester.getRect(railBody);
        await tester.tapAt(Offset(body.left + 2, body.center.dy));
        expect(taps, 2); // the body is solid: it takes the tap, and no item
      },
    );
  });

  group('look', () {
    testWidgets(
      'at rest the current item is the accent on a 16 % tint and the others are text-2 on nothing',
      (tester) async {
        await pumpRail(tester, current: 'library');
        for (final id in ids) {
          final current = id == 'library';
          expect(glyphColor(tester, id), current ? accent : text2, reason: id);
          final fill = surfaceColor(tester, disc(id));
          if (current) {
            expectColor(fill!, 0x29E6E6E6);
          } else {
            expect(fill, isNull, reason: id);
          }
          expect(ringVisible(tester, disc(id)), isFalse, reason: id);
        }
        expect(hint, findsNothing);
      },
    );

    testWidgets(
      'the current item draws its selected glyph, the others their own',
      (tester) async {
        final list = [
          for (final item in items)
            NfNavItem(
              id: item.id,
              icon: item.icon,
              selectedIcon: NfIcons.bookmarked,
              label: item.label,
            ),
        ];
        await pumpRail(tester, list: list, current: 'explore');
        expect(find.byIcon(NfIcons.bookmarked), findsOneWidget);
        expect(
          find.descendant(
            of: disc('explore'),
            matching: find.byIcon(NfIcons.bookmarked),
          ),
          findsOneWidget,
        );
        expect(find.byIcon(NfIcons.explore), findsNothing);
        for (final id in ids.where((id) => id != 'explore')) {
          expect(find.byIcon(iconOf[id]!), findsOneWidget, reason: id);
        }
      },
    );

    testWidgets('no item is current when currentId is none of them', (
      tester,
    ) async {
      await pumpRail(tester, current: 'details');
      for (final id in ids) {
        expect(surfaceColor(tester, disc(id)), isNull, reason: id);
        expect(glyphColor(tester, id), text2, reason: id);
      }
    });

    testWidgets(
      'focus turns the disc white with a black glyph and rings it; nothing grows or moves',
      (tester) async {
        await pumpRail(tester);
        final before = {
          for (final id in ids) id: paintedRect(tester, disc(id)),
          'body': paintedRect(tester, railBody),
        };
        focusItem(tester, 'explore');
        await tester.pumpAndSettle();
        expect(surfaceColor(tester, disc('explore')), text1);
        expect(glyphColor(tester, 'explore'), black);
        final ring = tester.widget<NfFocusRing>(
          find.descendant(
            of: disc('explore'),
            matching: find.byType(NfFocusRing),
          ),
        );
        expect(
          [ring.visible, ring.placement, ring.shape],
          [true, NfRingPlacement.artwork, const CircleBorder()],
        );
        // Nothing else is white or ringed, and every part is where it was.
        for (final id in ids.where((id) => id != 'explore')) {
          expect(ringVisible(tester, disc(id)), isFalse, reason: id);
          expect(glyphColor(tester, id), id == 'home' ? accent : text2);
        }
        for (final id in ids) {
          expect(paintedRect(tester, disc(id)), before[id], reason: id);
        }
        expect(paintedRect(tester, railBody), before['body']);
        // The ring is mounted for every item at rest, and by the rail alone: a
        // TV's NfInteractive draws none of its own (1C Rulings 6 and 51).
        expect(find.byType(NfFocusRing), findsNWidgets(ids.length));
      },
    );

    testWidgets(
      'a focused current item is white and not tinted, and its tint is back when focus leaves',
      (tester) async {
        await pumpRail(tester);
        focusItem(tester, 'home');
        await tester.pumpAndSettle();
        expect(surfaceColor(tester, disc('home')), text1);
        expect(glyphColor(tester, 'home'), black);
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expectColor(surfaceColor(tester, disc('home'))!, 0x29E6E6E6);
        expect(glyphColor(tester, 'home'), accent);
        expect(surfaceColor(tester, disc('explore')), text1);
      },
    );

    testWidgets('OK held presses the disc to #DDDDDD at full size', (
      tester,
    ) async {
      await pumpRail(tester);
      focusItem(tester, 'library');
      await tester.pumpAndSettle();
      final before = paintedRect(tester, disc('library'));
      await tester.sendKeyDownEvent(
        LogicalKeyboardKey.select,
        platform: 'android',
        physicalKey: PhysicalKeyboardKey.enter,
      );
      await tester.pumpAndSettle();
      expect(surfaceColor(tester, disc('library')), const Color(0xFFDDDDDD));
      expect(glyphColor(tester, 'library'), black);
      expect(visualScale(tester, disc('library')), 1.0);
      expect(paintedRect(tester, disc('library')), before);
      await tester.sendKeyUpEvent(
        LogicalKeyboardKey.select,
        platform: 'android',
        physicalKey: PhysicalKeyboardKey.enter,
      );
      await tester.pumpAndSettle();
      expect(surfaceColor(tester, disc('library')), text1);
    });

    testWidgets(
      'an air mouse over an item gives it the focused look and its ring but no hint; leaving takes the look away',
      (tester) async {
        await pumpRail(tester);
        await hover(tester, disc('library'));
        expect(surfaceColor(tester, disc('library')), const Color(0xFFE1E1E1));
        expect(glyphColor(tester, 'library'), black);
        expect(ringVisible(tester, disc('library')), isTrue);
        expect(hint, findsNothing); // the hint is for remote or keyboard focus
        await hover(tester, find.byType(NfTvRail)); // away from the body
        expect(surfaceColor(tester, disc('library')), isNull);
        expect(glyphColor(tester, 'library'), text2);
        expect(ringVisible(tester, disc('library')), isFalse);
      },
    );

    testWidgets(
      'an air mouse over one item while the remote is on another: both show the look, and the remote\'s item alone has its hint',
      (tester) async {
        await pumpRail(tester);
        focusItem(tester, 'library');
        await tester.pumpAndSettle();
        await hover(tester, disc('explore'));
        expect(
          [
            surfaceColor(tester, disc('library')),
            surfaceColor(tester, disc('explore')),
          ],
          [text1, const Color(0xFFE1E1E1)],
        );
        expect(hint, findsOneWidget);
        expect(
          tester.getRect(hint).center.dy,
          tester.getRect(disc('library')).center.dy,
        );
      },
    );

    testWidgets(
      'a pointer over an item shows no label: the hint is for remote or keyboard focus',
      (tester) async {
        await pumpRail(tester);
        await hover(tester, disc('search'));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Search'), findsNothing);
      },
    );
  });

  group('hint', () {
    testWidgets(
      'a stadium of 24 dp: 10 dp of padding each side, no border, its label in the ramp\'s label style, text-1',
      (tester) async {
        await pumpRail(tester);
        focusItem(tester, 'library');
        await tester.pumpAndSettle();
        final decoration = decorationOf(tester, hint);
        final text = tester.widget<Text>(
          find.descendant(of: hint, matching: find.byType(Text)),
        );
        final paragraph = tester.getSize(
          find.descendant(of: hint, matching: find.byType(Text)),
        );
        expect(
          [
            decoration.border,
            decoration.borderRadius,
            decoration.color,
            decoration.boxShadow,
            text.data,
            text.maxLines,
            text.style!.fontSize,
            text.style!.fontWeight,
            text.style!.color,
            tester.getSize(hint).width - paragraph.width,
          ],
          [
            isNull,
            BorderRadius.circular(12),
            surface4,
            NfElevation.forDevice(DeviceClass.tv).popover,
            'Library',
            1,
            11,
            FontWeight.w600,
            text1,
            20,
          ],
        );
        // The theme's body style under it adds no decoration (1C Ruling 62).
        final painted = tester.widget<RichText>(
          find.descendant(of: hint, matching: find.byType(RichText)),
        );
        expect(painted.text.style?.decoration, isNot(TextDecoration.underline));
      },
    );

    testWidgets(
      'it is centred on its item, 52 dp from the item\'s start, and it names the item by its label whatever its badge says',
      (tester) async {
        await pumpRail(tester);
        for (final id in ids) {
          focusItem(tester, id);
          await tester.pumpAndSettle();
          final item = tester.getRect(disc(id));
          final box = tester.getRect(hint);
          expect(box.center.dy, item.center.dy, reason: id);
          expect(box.left - item.left, 52, reason: id);
          expect(
            tester
                .widget<Text>(
                  find.descendant(of: hint, matching: find.byType(Text)),
                )
                .data,
            labelOf[id],
            reason: id,
          );
        }
      },
    );

    testWidgets(
      'only the focused item has one: a move takes the old hint away at once and the new one fades in from nothing',
      (tester) async {
        await pumpRail(tester);
        focusItem(tester, 'home');
        await tester.pumpAndSettle();
        expect(hint, findsOneWidget);
        expect(hintFade(tester).opacity.value, 1);
        await press(tester, 'D');
        // `press` pumps a frame for the key, which builds the new hint at 0,
        // and another 50 ms later, so it is part-way in; the old hint is gone.
        expect(hint, findsOneWidget);
        expect(
          tester.getRect(hint).center.dy,
          tester.getRect(disc('explore')).center.dy,
        );
        expect(hintFade(tester).opacity.value, lessThan(1));
        await tester.pumpAndSettle();
        expect(hintFade(tester).opacity.value, 1);
        // Focus leaving the rail takes the hint away.
        await pumpKit(
          tester,
          Stack(
            children: [
              rail(),
              const Align(
                alignment: Alignment.centerRight,
                child: TestStop('outside'),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        focusItem(tester, 'search');
        await tester.pumpAndSettle();
        expect(hint, findsOneWidget);
        final context = tester.element(disc('search'));
        expect(
          FocusEngine.of(context)
              .focusStop(FocusMemory.routeKeyOf(context), 'outside'),
          isTrue,
        );
        await tester.pump();
        await tester.pump();
        expect(hint, findsNothing);
      },
    );

    for (final reduceMotion in [false, true]) {
      testWidgets(
        'it fades in over 150 ms on the standard curve, Reduce Motion ${reduceMotion ? 'on' : 'off'}',
        (tester) async {
          await pumpRail(tester, reduceMotion: reduceMotion);
          focusItem(tester, 'explore');
          await tester.pump(); // the focus
          await tester.pump(); // the hint is built, and starts
          const motion = NfMotion();
          expect(hintFade(tester).opacity.value, 0);
          var elapsed = 0;
          for (final step in [30, 30, 30, 30, 30]) {
            await tester.pump(Duration(milliseconds: step));
            elapsed += step;
            expect(
              hintFade(tester).opacity.value,
              closeTo(motion.standardCurve.transform(elapsed / 150), .001),
              reason: '$elapsed ms',
            );
          }
          expect(hintFade(tester).opacity.value, 1);
        },
      );
    }

    testWidgets(
      'it never takes focus, a press or a place in the reading order',
      (tester) async {
        await withSemantics(tester, () async {
          String? picked;
          await pumpRail(tester, onSelect: (id) => picked = id);
          focusItem(tester, 'explore');
          await tester.pumpAndSettle();
          // No focus node in it.
          expect(
            find.descendant(of: hint, matching: find.byType(Focus)),
            findsNothing,
          );
          expect(focusedStopId(), 'rail.explore');
          // A press on it reaches nothing: it lies outside the item's box.
          await tester.tapAt(tester.getCenter(hint));
          await tester.pump();
          expect(picked, isNull);
          expect(focusedStopId(), 'rail.explore');
          // A screen reader reads the five items and not the hint a sixth time.
          expect(reads(tester), [
            'Search',
            'Home',
            'Explore',
            'Library',
            'Settings, needs attention',
          ]);
        });
      },
    );

    testWidgets(
      'a held arrow builds and drops a hint at each step and leaves nothing running',
      (tester) async {
        await pumpRail(tester);
        focusItem(tester, 'search');
        await tester.pumpAndSettle();
        await hold(
          tester,
          'D',
          repeats: 6,
          interval: const Duration(milliseconds: 20),
        );
        expect(focusedStopId(), 'rail.settings');
        expect(hint, findsOneWidget);
        // The last fade is over after one bounded pump, and nothing is left.
        await tester.pump(const Duration(milliseconds: 200));
        expect(hintFade(tester).opacity.value, 1);
        expect(
          [
            tester.binding.hasScheduledFrame,
            tester.binding.transientCallbackCount,
          ],
          [false, 0],
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'a rail that goes while its hint is fading takes the fade with it',
      (tester) async {
        await pumpRail(tester);
        focusItem(tester, 'explore');
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 30));
        expect(hintFade(tester).opacity.value, inExclusiveRange(0, 1));
        await pumpKit(tester, const SizedBox());
        expect(tester.takeException(), isNull); // no ticker left active
        expect(
          [
            hint.evaluate().length,
            tester.binding.hasScheduledFrame,
            tester.binding.transientCallbackCount,
          ],
          [0, false, 0],
        );
      },
    );

    testWidgets(
      'off a TV a focused item has no hint: there is no TV look for it to go with',
      (tester) async {
        await pumpKit(tester, rail(), preset: FormFactorPreset.desktop);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(focusedStopId(), 'rail.search'); // drawn keyboard focus
        // The premise: the item shows keyboard focus, by its ring.
        expect(ringVisible(tester, control('search')), isTrue);
        expect(hint, findsNothing);
      },
    );

    testWidgets('the hint grows with its label', (tester) async {
      Future<Size> hintFor(String label) async {
        await pumpRail(
          tester,
          list: [
            for (final item in items)
              if (item.id == 'explore')
                NfNavItem(id: 'explore', icon: NfIcons.explore, label: label)
              else
                item,
          ],
        );
        focusItem(tester, 'explore');
        await tester.pumpAndSettle();
        return tester.getSize(hint);
      }

      final short = await hintFor('Explore');
      final long = await hintFor('Explore everything there is to find');
      expect(long.height, 24);
      expect(long.width, greaterThan(short.width + 100));
    });

    testWidgets('the system font size does not change it on a TV', (
      tester,
    ) async {
      final sizes = <Size>[];
      for (final scale in [1.0, 2.0]) {
        await pumpRail(tester, textScale: scale);
        focusItem(tester, 'library');
        await tester.pumpAndSettle();
        sizes.add(tester.getSize(hint));
        sizes.add(
          tester.getSize(
            find.descendant(of: hint, matching: find.byType(Text)),
          ),
        );
      }
      expect(sizes.sublist(0, 2), sizes.sublist(2));
      expect(sizes.first.height, 24);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'right to left it opens toward the middle of the screen for every item',
      (tester) async {
        await pumpRail(tester, direction: TextDirection.rtl);
        for (final id in ids) {
          focusItem(tester, id);
          await tester.pumpAndSettle();
          final item = tester.getRect(disc(id));
          final box = tester.getRect(hint);
          expect(item.right - box.right, 52, reason: id);
          expect(box.right, lessThan(tester.getRect(railBody).left));
        }
      },
    );
  });

  group('focus', () {
    testWidgets(
      'the items are the stops rail.<id> of one rail group, and the arrows walk them top to bottom without wrapping',
      (tester) async {
        await pumpRail(tester);
        final group = tester.widget<FocusGroup>(find.byType(FocusGroup));
        expect(
          [group.id, group.kind, group.entry],
          ['shell.rail', FocusGroupKind.rail, FocusEntry.remembered],
        );
        for (final id in ids) {
          final control = tester.widget<NfInteractive>(
            find.byKey(ValueKey('nf.item.$id')),
          );
          // No layerColor: a TV's NfInteractive draws no layer (1C Ruling 102).
          expect(
            [control.stopId, control.order, control.layerColor],
            ['rail.$id', ids.indexOf(id), isNull],
          );
        }
        focusItem(tester, 'search');
        await tester.pumpAndSettle();
        await press(tester, 'U');
        expect(focusedStopId(), 'rail.search'); // no wrap at the top
        final walked = <String?>[focusedStopId()];
        for (var i = 0; i < 4; i++) {
          await press(tester, 'D');
          walked.add(focusedStopId());
        }
        expect(walked, [for (final id in ids) 'rail.$id']);
        await press(tester, 'D');
        expect(focusedStopId(), 'rail.settings'); // none at the bottom
        for (var i = ids.length - 2; i >= 0; i--) {
          await press(tester, 'U');
          expect(focusedStopId(), 'rail.${ids[i]}');
        }
        // The sides lead nowhere from inside a rail alone: the shell owns them.
        await press(tester, 'L R L R');
        expect(focusedStopId(), 'rail.search');
      },
    );

    testWidgets(
      'the focus group is the body\'s box, not the room the rail is laid out in',
      (tester) async {
        await pumpRail(tester);
        expect(
          tester.getRect(find.byType(FocusGroup)),
          tester.getRect(railBody),
        );
      },
    );

    testWidgets('the arrows walk the items the same way right to left', (
      tester,
    ) async {
      await pumpRail(tester, direction: TextDirection.rtl);
      focusItem(tester, 'home');
      await tester.pumpAndSettle();
      await press(tester, 'D D D');
      expect(focusedStopId(), 'rail.settings');
      await press(tester, 'U U U U U');
      expect(focusedStopId(), 'rail.search');
      await press(tester, 'L R');
      expect(focusedStopId(), 'rail.search');
    });

    testWidgets(
      'focus that enters the rail goes where it was last, and the first item when it was never there',
      (tester) async {
        await pumpKit(
          tester,
          Stack(
            children: [
              rail(),
              const Align(
                alignment: Alignment.centerRight,
                child: TestStop('outside'),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        final context = tester.element(disc('search'));
        final engine = FocusEngine.of(context);
        final routeKey = FocusMemory.routeKeyOf(context);
        expect(engine.requestEntry('shell.rail'), isTrue);
        await tester.pump();
        expect(focusedStopId(), 'rail.search');
        focusItem(tester, 'library');
        await tester.pumpAndSettle();
        expect(engine.focusStop(routeKey, 'outside'), isTrue);
        await tester.pump();
        expect(focusedStopId(), 'outside');
        expect(engine.requestEntry('shell.rail'), isTrue);
        await tester.pump();
        expect(focusedStopId(), 'rail.library');
      },
    );

    testWidgets(
      'an item\'s focus node is the one its caller gave it, and the rail does not dispose it',
      (tester) async {
        final node = FocusNode();
        addTearDown(node.dispose);
        final mine = [
          items[0],
          items[1],
          NfNavItem(
            id: 'explore',
            icon: NfIcons.explore,
            label: 'Explore',
            focusNode: node,
          ),
          ...items.skip(3),
        ];
        await pumpRail(tester, list: mine);
        node.requestFocus();
        await tester.pump();
        expect(
          [focusedStopId(), FocusStop.idOf(node)],
          ['rail.explore', 'rail.explore'],
        );
        await tester.pump();
        expect(surfaceColor(tester, disc('explore')), text1);
        expect(hint, findsOneWidget);
        await pumpKit(tester, const SizedBox());
        // Still alive: the rail never disposes a node its caller owns. (A call
        // to requestFocus on a disposed node does not throw, so that is no test.)
        expect(ChangeNotifier.debugAssertNotDisposed(node), isTrue);
      },
    );

    testWidgets(
      'OK chooses an item, the current one too; so does a click on its disc, and a click beside it chooses nothing',
      (tester) async {
        final picked = <String>[];
        await pumpRail(tester, onSelect: picked.add);
        focusItem(tester, 'home');
        await tester.pumpAndSettle();
        await press(tester, 'O');
        await press(tester, 'D O');
        expect(picked, ['home', 'explore']);
        await tester.tapAt(tester.getCenter(disc('settings')));
        await tester.pump();
        expect(picked, ['home', 'explore', 'settings']);
        // The 4 dp between a disc and the body's edge, and the 7 dp between
        // two discs, are no item's.
        final home = tester.getRect(disc('home'));
        await tester.tapAt(home.centerLeft - const Offset(2, 0));
        await tester.tapAt(home.bottomCenter + const Offset(0, 3));
        await tester.pump();
        expect(picked, ['home', 'explore', 'settings']);
      },
    );

    testWidgets('a long press opens no options: the rail has none to open', (
      tester,
    ) async {
      await withSemantics(tester, () async {
        await pumpRail(tester);
        expect(tester.widget<NfInteractive>(control('home')).onOptions, isNull);
        final data = tester.getSemantics(disc('home')).getSemanticsData();
        expect(data.hasAction(SemanticsAction.longPress), isFalse);
      });
    });
  });

  group('semantics', () {
    testWidgets(
      'each item is one button named by its label, or by its badge; only the current one is selected',
      (tester) async {
        await withSemantics(tester, () async {
          await pumpRail(tester, current: 'library');
          for (final id in ids) {
            expect(
              tester.getSemantics(disc(id)),
              isSemantics(
                isButton: true,
                isSelected: id == 'library',
                hasSelectedState: true,
                isEnabled: true,
                hasEnabledState: true,
                label: id == 'settings'
                    ? 'Settings, needs attention'
                    : labelOf[id],
                hasTapAction: true,
              ),
              reason: id,
            );
          }
          expect(reads(tester), [
            'Search',
            'Home',
            'Explore',
            'Library',
            'Settings, needs attention',
          ]);
        });
      },
    );

    testWidgets(
      'the dot is for the eye: it adds no node, and the item\'s name carries it',
      (tester) async {
        await withSemantics(tester, () async {
          await pumpRail(tester);
          expect(
            tester.semantics.simulatedAccessibilityTraversal(),
            hasLength(5),
          ); // the five items, and no node for the dot
          expect(find.bySemanticsLabel('Settings'), findsNothing);
          // Without a badge the item is named by its label.
          await pumpRail(
            tester,
            list: [
              for (final item in items)
                NfNavItem(id: item.id, icon: item.icon, label: item.label),
            ],
          );
          expect(reads(tester).last, 'Settings');
        });
      },
    );

    testWidgets('focus changes nothing a screen reader hears', (tester) async {
      await withSemantics(tester, () async {
        await pumpRail(tester);
        final before = reads(tester);
        focusItem(tester, 'library');
        await tester.pumpAndSettle();
        expect(reads(tester), before);
        expect(
          tester.getSemantics(disc('library')),
          isSemantics(isButton: true, label: 'Library', isSelected: false),
        );
      });
    });
  });

  group('badge', () {
    testWidgets(
      'the dot is 6 dp across, 2 dp above the glyph and 3 dp past its end',
      (tester) async {
        await pumpRail(tester);
        final glyph = tester.getRect(find.byIcon(NfIcons.settings));
        expect(
          tester.getRect(dot('settings')),
          Rect.fromLTWH(glyph.right + 3 - 6, glyph.top - 2, 6, 6),
        );
        expect(tester.widget<NfBadgeDot>(dot('settings')).cutOut, surface2);
        // Only the items with a badge have one, and a dot changes no geometry.
        expect(find.byType(NfBadgeDot), findsOneWidget);
        expect(tester.getSize(disc('settings')), const Size(28, 28));
      },
    );

    testWidgets(
      'the dot is cut out of what it sits on, and is the accent on the rail and on the tint but black on a white face',
      (tester) async {
        final badged = [
          for (final item in items)
            NfNavItem(
              id: item.id,
              icon: item.icon,
              label: item.label,
              badge: const NfNavBadge(semanticLabel: 'needs attention'),
            ),
        ];
        await pumpRail(tester, list: badged, current: 'home');
        Color cutOut(String id) => tester.widget<NfBadgeDot>(dot(id)).cutOut!;
        final tint = Color.alphaBlend(accent.withValues(alpha: .16), surface2);
        expect(cutOut('library'), surface2);
        expect(dotColor(tester, 'library'), accent); // at rest
        expect(cutOut('home'), tint);
        expect(dotColor(tester, 'home'), accent); // on the tint
        focusItem(tester, 'library');
        await tester.pumpAndSettle();
        expect(cutOut('library'), text1);
        expect(dotColor(tester, 'library'), black); // on the white
        expect(cutOut('home'), tint);
        expect(dotColor(tester, 'home'), accent);
        focusItem(tester, 'home');
        await tester.pumpAndSettle();
        expect(cutOut('home'), text1);
        expect(dotColor(tester, 'home'), black);
        expect(cutOut('library'), surface2);
        expect(dotColor(tester, 'library'), accent); // back on the rail
        await tester.sendKeyDownEvent(
          LogicalKeyboardKey.select,
          platform: 'android',
          physicalKey: PhysicalKeyboardKey.enter,
        );
        await tester.pumpAndSettle();
        expect(cutOut('home'), const Color(0xFFDDDDDD)); // the pressed white
        expect(dotColor(tester, 'home'), black);
        await tester.sendKeyUpEvent(
          LogicalKeyboardKey.select,
          platform: 'android',
          physicalKey: PhysicalKeyboardKey.enter,
        );
        // An air mouse gives its item the hovered white, and the dot is black
        // on that too.
        await hover(tester, disc('explore'));
        expect(cutOut('explore'), const Color(0xFFE1E1E1));
        expect(dotColor(tester, 'explore'), black);
      },
    );

    testWidgets(
      'a dot that comes while its item is focused joins it without moving anything or starting the hint again',
      (tester) async {
        final attention = ValueNotifier(false);
        addTearDown(attention.dispose);
        await pumpKit(
          tester,
          ValueListenableBuilder<bool>(
            valueListenable: attention,
            builder: (context, needs, _) => rail(
              list: [
                for (final item in items)
                  NfNavItem(
                    id: item.id,
                    icon: item.icon,
                    label: item.label,
                    badge: needs && item.id == 'settings' ? item.badge : null,
                  ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        focusItem(tester, 'settings');
        await tester.pumpAndSettle();
        final before = {
          for (final id in ids) id: tester.getRect(disc(id)),
          'body': tester.getRect(railBody),
          'hint': tester.getRect(hint),
        };
        expect(find.byType(NfBadgeDot), findsNothing);
        attention.value = true;
        await tester.pump();
        expect(find.byType(NfBadgeDot), findsOneWidget);
        expect(tester.widget<NfBadgeDot>(dot('settings')).cutOut, text1);
        expect(dotColor(tester, 'settings'), black); // black on the white face
        for (final id in ids) {
          expect(tester.getRect(disc(id)), before[id], reason: id);
        }
        expect(tester.getRect(railBody), before['body']);
        expect(tester.getRect(hint), before['hint']);
        expect(focusedStopId(), 'rail.settings');
        expect(
          hintFade(tester).opacity.value,
          1,
        ); // the same hint, not a new one
        attention.value = false;
        await tester.pump();
        expect(find.byType(NfBadgeDot), findsNothing);
      },
    );
  });

  group('current item', () {
    testWidgets(
      'it follows currentId at once, and the change schedules no frame',
      (tester) async {
        final current = ValueNotifier('home');
        addTearDown(current.dispose);
        await pumpKit(
          tester,
          ValueListenableBuilder<String>(
            valueListenable: current,
            builder: (context, id, _) => rail(current: id),
          ),
          preset: FormFactorPreset.tv,
        );
        expect(surfaceColor(tester, disc('home')), isNotNull);
        current.value = 'library';
        await tester.pump();
        expect(surfaceColor(tester, disc('home')), isNull);
        expectColor(surfaceColor(tester, disc('library'))!, 0x29E6E6E6);
        expect(glyphColor(tester, 'library'), accent);
        expect(glyphColor(tester, 'home'), text2);
        expect(tester.binding.hasScheduledFrame, isFalse);
      },
    );

    testWidgets('selecting does not change the current item: the shell does', (
      tester,
    ) async {
      await pumpRail(tester);
      focusItem(tester, 'library');
      await tester.pumpAndSettle();
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectColor(surfaceColor(tester, disc('home'))!, 0x29E6E6E6);
      expect(surfaceColor(tester, disc('library')), text1);
    });
  });

  group('performance', () {
    testWidgets(
      'at rest nothing is scheduled, and nothing is after a focus move either',
      (tester) async {
        // After a bounded pump, not a pumpAndSettle: that one cannot end with a
        // frame scheduled, so it would make the check below a tautology.
        for (final reduceMotion in [false, true]) {
          await pumpRail(tester, reduceMotion: reduceMotion);
          await tester.pump(const Duration(milliseconds: 500));
          expect(
            [
              tester.binding.hasScheduledFrame,
              tester.binding.transientCallbackCount,
            ],
            [false, 0],
            reason: 'rest, Reduce Motion $reduceMotion',
          );
          focusItem(tester, 'explore');
          await tester.pump(); // the focus
          await tester.pump(); // the hint is built, and its fade starts
          await press(tester, 'D D');
          await tester.pump(const Duration(milliseconds: 500));
          expect(
            [
              tester.binding.hasScheduledFrame,
              tester.binding.transientCallbackCount,
            ],
            [false, 0],
            reason: 'after focus, Reduce Motion $reduceMotion',
          );
        }
      },
    );

    testWidgets(
      'a focus move rebuilds the two items it touches, the hint with them, and nothing else of the rail',
      (tester) async {
        await pumpRail(tester);
        focusItem(tester, 'home');
        await tester.pumpAndSettle();
        final rail = tester.element(find.byType(NfTvRail));
        // Where each rebuilt element is, read as it is rebuilt: the hint that
        // goes is unmounted by the time the move is over.
        final touched = <String>{};
        debugOnRebuildDirtyWidget = (element, builtOnce) =>
            touched.add(whereIs(rail, element));
        try {
          await press(tester, 'D');
          await tester.pumpAndSettle();
        } finally {
          debugOnRebuildDirtyWidget = null;
        }
        touched.remove('outside');
        expect(touched, {'rail.home', 'rail.explore'});
        expect(hint, findsOneWidget);
      },
    );

    testWidgets(
      'a focus move lays out the two items it touches and nothing above them: an item has a fixed size',
      (tester) async {
        await pumpRail(tester);
        focusItem(tester, 'home');
        await tester.pumpAndSettle();
        final laidOut = <String>[];
        final original = debugPrint;
        debugPrint = (message, {wrapWidth}) {
          // Only the lines that say a render object was laid out.
          if (message != null && message.startsWith('Laying out')) {
            laidOut.add(message);
          }
        };
        debugPrintLayouts = true;
        try {
          await press(tester, 'D');
          await tester.pumpAndSettle();
        } finally {
          debugPrintLayouts = false;
          debugPrint = original;
        }
        // The render objects of the two items, as the move leaves them.
        final inside = <String>{};
        for (final id in ['home', 'explore']) {
          void visit(Element element) {
            if (element is RenderObjectElement) {
              inside.add(shortHash(element.renderObject));
            }
            element.visitChildren(visit);
          }

          visit(tester.element(disc(id)));
        }
        expect(laidOut, isNotEmpty); // the hint is laid out as it arrives
        expect(
          laidOut.where(
            (line) => !inside.any((hash) => line.contains('#$hash')),
          ),
          isEmpty,
        );
      },
    );

    testWidgets('a pointer over an item rebuilds that item alone', (
      tester,
    ) async {
      await pumpRail(tester);
      final rail = tester.element(find.byType(NfTvRail));
      final touched = <String>{};
      debugOnRebuildDirtyWidget = (element, builtOnce) =>
          touched.add(whereIs(rail, element));
      try {
        await hover(tester, disc('explore'));
        await hover(tester, disc('library'));
        await tester.pumpAndSettle();
      } finally {
        debugOnRebuildDirtyWidget = null;
      }
      touched.remove('outside');
      expect(touched, {'rail.explore', 'rail.library'});
    });

    testWidgets(
      'the hint\'s fade rebuilds nothing and paints the hint alone, and the page behind is left alone',
      (tester) async {
        // Under Reduce Motion the ring appears at once and the scale is none,
        // so the fade is the only thing moving.
        final paints = [0];
        await pumpKit(
          tester,
          Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: _PaintCount(paints))),
              rail(),
            ],
          ),
          preset: FormFactorPreset.tv,
          reduceMotion: true,
        );
        focusItem(tester, 'explore');
        await tester.pump(); // the focus
        await tester.pump(); // the hint is built, and starts
        // The hint lies in a layer of its own, inside its item: the boundary
        // round the hint that is below the disc's box. (Not the nearest one
        // above the hint, which is the rail's own when the hint has none.)
        final boundary = tester.renderObject(
          find.descendant(
            of: disc('explore'),
            matching: find.ancestor(
              of: hint,
              matching: find.byType(RepaintBoundary),
            ),
          ),
        );
        final painted = <RenderObject>[];
        final rebuilt = <Element>[];
        final before = paints[0];
        debugOnProfilePaint = painted.add;
        debugOnRebuildDirtyWidget = (element, builtOnce) =>
            rebuilt.add(element);
        try {
          for (var i = 0; i < 3; i++) {
            await tester.pump(const Duration(milliseconds: 40));
          }
        } finally {
          debugOnProfilePaint = null;
          debugOnRebuildDirtyWidget = null;
        }
        expect(hintFade(tester).opacity.value, inExclusiveRange(0, 1));
        expect(rebuilt, isEmpty);
        expect(painted, isNotEmpty);
        bool underHint(RenderObject object) {
          for (RenderObject? n = object; n != null; n = n.parent) {
            if (identical(n, boundary)) return true;
          }
          return false;
        }

        expect(painted.where((o) => !underHint(o)), isEmpty);
        expect(painted, isNot(contains(tester.renderObject(railBody))));
        expect(paints[0], before);
        await tester.pump(const Duration(milliseconds: 200)); // the fade ends
        expect(tester.binding.hasScheduledFrame, isFalse);
      },
    );

    testWidgets(
      'the rail is a repaint boundary of its own, so a focus move leaves the page behind alone',
      (tester) async {
        final paints = [0];
        await pumpKit(
          tester,
          Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: _PaintCount(paints))),
              rail(),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        final before = paints[0];
        focusItem(tester, 'home');
        await tester.pumpAndSettle();
        await press(tester, 'D D D');
        await tester.pumpAndSettle();
        expect(paints[0], before);
      },
    );
  });
}

/// Counts how often a page behind the rail is painted.
class _PaintCount extends CustomPainter {
  _PaintCount(this.count);

  final List<int> count;

  @override
  void paint(Canvas canvas, Size size) => count[0]++;

  @override
  bool shouldRepaint(_PaintCount oldDelegate) => false;
}

/// What the golden draws: the rail with Home current, Explore focused with its
/// hint, and a dot on Home (current), Explore (focused) and Settings (at
/// rest). The dot is the accent on the rail and on the tint, and black on the
/// focused white disc (1C Ruling 100). A window holds one focus, so the current
/// item that is also focused is pinned by a widget test and not drawn here: a
/// focused disc is white with or without the tint under it.
class _TvRailSpecimen extends StatefulWidget {
  const _TvRailSpecimen();

  @override
  State<_TvRailSpecimen> createState() => _TvRailSpecimenState();
}

class _TvRailSpecimenState extends State<_TvRailSpecimen> {
  final FocusNode _explore = FocusNode(debugLabel: 'specimen explore');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _explore.requestFocus();
    });
  }

  @override
  void dispose() {
    _explore.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const badge = NfNavBadge(semanticLabel: 'needs attention');
    final list = [
      items[0],
      const NfNavItem(
        id: 'home',
        icon: NfIcons.home,
        label: 'Home',
        badge: badge,
      ),
      NfNavItem(
        id: 'explore',
        icon: NfIcons.explore,
        label: 'Explore',
        badge: badge,
        focusNode: _explore,
      ),
      items[3],
      items[4],
    ];
    return SizedBox(
      width: 260,
      height: 220,
      child: NfTvRail(items: list, currentId: 'home', onSelect: noSelect),
    );
  }
}
