import 'dart:math' as math;
import 'dart:typed_data' show ByteData;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart'
    show RenderRepaintBoundary, TransformLayer, debugPrintLayouts;
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FocusStop, NfMotion, NfTheme, reduceMotionOf;
import 'package:nightfall/src/kit/controls/nf_badge_dot.dart';
import 'package:nightfall/src/kit/controls/nf_icon_button.dart';
import 'package:nightfall/src/kit/icons/nf_icons.dart';
import 'package:nightfall/src/kit/interaction/nf_focus_ring.dart'
    show NfFocusRing, NfRingPlacement;
import 'package:nightfall/src/kit/interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractive;
import 'package:nightfall/src/kit/nav/nf_bottom_pill.dart';
import 'package:nightfall/src/kit/nav/nf_nav_item.dart';
import 'package:nightfall/src/kit/nav/nf_nav_pill.dart'
    show NfNavGlyph, NfPillItems, NfPillSurface;
import 'package:nightfall/src/kit/nav/nf_nav_row.dart';
import 'package:nightfall/src/kit/nav/nf_top_pill.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

const items = [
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
const search = NfNavItem(id: 'search', icon: NfIcons.search, label: 'Search');

// ---- What the tests beyond the brief share ----------------------------------

const accent = Color(0xFFE6E6E6);
const text1 = Color(0xFFF5F5F5);
const text2 = Color(0xFFABABAB);
const surface2 = Color(0xFF141414);
const surface4 = Color(0xFF232323);
const hairline = Color(0x14FFFFFF);
const itemIds = ['home', 'explore', 'library', 'settings'];
const allIds = [...itemIds, 'search'];
const iconOf = {
  'home': NfIcons.home,
  'explore': NfIcons.explore,
  'library': NfIcons.library,
  'settings': NfIcons.settings,
  'search': NfIcons.search,
};

void noSelect(String id) {}

final pill = find.byKey(const ValueKey('nf.pill'));
final searchButton = find.byKey(const ValueKey('nf.search'));
final anyCapsule = find.byWidgetPredicate(
  (w) => '${w.key}'.contains('nf.capsule'),
);
Finder item(String id) => find.byKey(ValueKey('nf.item.$id'));
Finder capsule(String id) => find.byKey(ValueKey('nf.capsule.$id'));
// Search is an item of a top pill, and the disc beside the bottom pill.
Finder part(String id) => id == 'search' ? searchButton : item(id);

/// The KC-NAV rect of the item called [id], inside its slot. Its ink, its hover
/// layer, its ring and its capsule lie on it. [item] is the slot, the whole of
/// what takes the tap, the focus and the screen reader (1C Ruling 94).
Finder face(String id) => find.byKey(ValueKey('nf.face.$id'));

/// The hairline before a top pill's Search.
final separatorLine = find.byKey(const ValueKey('nf.separator'));

/// The disc of the bottom pill's Search button, inside its touch box.
final searchDisc = find.descendant(
  of: searchButton,
  matching: find.byKey(const ValueKey('nf.surface')),
);

/// Where a screen reader's node for [finder] lies, in dp: its rect through the
/// transforms of every node above it, the view's scale included, taken back to
/// dp.
Rect semanticsRect(WidgetTester tester, Finder finder) {
  final node = tester.getSemantics(finder);
  var rect = node.rect;
  for (SemanticsNode? above = node; above != null; above = above.parent) {
    final transform = above.transform;
    if (transform != null) rect = MatrixUtils.transformRect(transform, rect);
  }
  final scale = tester.view.devicePixelRatio;
  return Rect.fromLTRB(
    rect.left / scale,
    rect.top / scale,
    rect.right / scale,
    rect.bottom / scale,
  );
}

/// The colour of each pixel of what [boundary] draws, by its offset in dp from
/// the boundary's top left.
Future<Color Function(Offset)> pixelsOf(
  WidgetTester tester,
  GlobalKey boundary,
) async {
  final render =
      boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  late int width;
  late ByteData data;
  await tester.runAsync(() async {
    final image = await render.toImage();
    width = image.width;
    data = (await image.toByteData())!;
  });
  return (Offset at) {
    final index = (at.dy.floor() * width + at.dx.floor()) * 4;
    return Color.fromARGB(
      data.getUint8(index + 3),
      data.getUint8(index),
      data.getUint8(index + 1),
      data.getUint8(index + 2),
    );
  };
}

/// Where [finder] is drawn: both of its corners go through the transforms of
/// everything above it, a slide's included.
Rect paintedRect(WidgetTester tester, Finder finder) =>
    Rect.fromPoints(tester.getTopLeft(finder), tester.getBottomRight(finder));

/// What a screen reader reads, in the order it reads it.
List<String> reads(WidgetTester tester) => [
  for (final node in tester.semantics.simulatedAccessibilityTraversal())
    node.label,
];

/// Fails unless [actual] is [expected], each side within a thousandth of a dp.
void expectRect(Rect actual, Rect expected, {String? reason}) => expect(
  [actual.left, actual.top, actual.right, actual.bottom],
  [
    closeTo(expected.left, .001),
    closeTo(expected.top, .001),
    closeTo(expected.right, .001),
    closeTo(expected.bottom, .001),
  ],
  reason: reason,
);

Widget bottom({
  String current = 'home',
  List<NfNavItem> list = items,
  bool compact = false,
  ValueChanged<String> onSelect = noSelect,
}) => NfBottomPill(
  items: list,
  currentId: current,
  onSelect: onSelect,
  search: search,
  compact: compact,
);
Widget top({
  String current = 'home',
  List<NfNavItem> list = items,
  NfTopPillStyle style = NfTopPillStyle.icon,
  bool hidden = false,
  ValueChanged<String> onSelect = noSelect,
}) => NfTopPill(
  items: list,
  currentId: current,
  onSelect: onSelect,
  search: search,
  style: style,
  hidden: hidden,
);

typedef _Chrome = ({
  String name,
  FormFactorPreset preset,
  NfTopPillStyle style,
  Widget Function(String current, ValueChanged<String> onSelect) build,
});

/// The four pills, each on the preset that wears it.
final pills = <_Chrome>[
  (
    name: 'bottom',
    preset: FormFactorPreset.phonePortrait,
    style: NfTopPillStyle.icon,
    build: (current, onSelect) => bottom(current: current, onSelect: onSelect),
  ),
  (
    name: 'icon',
    preset: FormFactorPreset.tabletLandscape,
    style: NfTopPillStyle.icon,
    build: (current, onSelect) => top(current: current, onSelect: onSelect),
  ),
  (
    name: 'labelled',
    preset: FormFactorPreset.desktop,
    style: NfTopPillStyle.labelled,
    build: (current, onSelect) => top(
      current: current,
      onSelect: onSelect,
      style: NfTopPillStyle.labelled,
    ),
  ),
  (
    name: 'landscape',
    preset: FormFactorPreset.phoneLandscape,
    style: NfTopPillStyle.landscape,
    build: (current, onSelect) => top(
      current: current,
      onSelect: onSelect,
      style: NfTopPillStyle.landscape,
    ),
  ),
];
void main() {
  testWidgets(
    'the current item shows its selectedIcon; the badge is an 8 dp dot with its own accessible name',
    (tester) async {
      final handle = tester.ensureSemantics();
      await pumpKit(
        tester,
        NfBottomPill(
          items: [
            const NfNavItem(
              id: 'home',
              icon: NfIcons.home,
              selectedIcon: NfIcons.film,
              label: 'Home',
            ),
            ...items.skip(1),
          ],
          currentId: 'home',
          onSelect: (_) {},
          search: search,
        ),
      );
      expect(
        [
          find.byIcon(NfIcons.film).evaluate().length,
          find.byIcon(NfIcons.home).evaluate().length,
          tester.getSize(find.byKey(const ValueKey('nf.badge.settings'))),
        ],
        [1, 0, const Size(8, 8)],
      );
      expect(
        find.bySemanticsLabel('Settings, needs attention'),
        findsOneWidget,
      );
      handle.dispose();
    },
  );
  testWidgets('a pill in a minimised window, which has no size on Windows', (
    tester,
  ) async {
    await pumpKit(
      tester,
      const Center(
        child: SizedBox(
          height: 0,
          child: NfBottomPill(
            items: items,
            currentId: 'home',
            onSelect: noSelect,
            search: search,
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'bottom pill: 232 × 60 + 8 + Search 60, on the inset; current capsule; compact 164 × 44 + 44',
    (tester) async {
      tester.view.padding = const FakeViewPadding(bottom: 34 * 3);
      addTearDown(tester.view.resetPadding);
      final compact = ValueNotifier(false);
      String? picked;
      await pumpKit(
        tester,
        Align(
          alignment: AlignmentDirectional.bottomCenter,
          child: ValueListenableBuilder<bool>(
            valueListenable: compact,
            builder: (c, v, _) => NfBottomPill(
              items: items,
              currentId: 'home',
              onSelect: (id) => picked = id,
              search: search,
              compact: v,
            ),
          ),
        ),
      );
      final pill = find.byKey(const ValueKey('nf.pill'));
      expect(
        [
          tester.getSize(pill),
          tester.getSize(find.byKey(const ValueKey('nf.search'))),
          844 - tester.getBottomLeft(pill).dy,
        ],
        [const Size(232, 60), const Size(60, 60), 34],
      );
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('nf.search'))).dx -
            tester.getTopRight(pill).dx,
        8,
      );
      expect(
        [
          surfaceColor(
            tester,
            find.byKey(const ValueKey('nf.capsule.home')),
          )!.a,
          tester.widget<Icon>(find.byIcon(NfIcons.home)).color,
          tester.widget<Icon>(find.byIcon(NfIcons.explore)).color,
        ],
        [closeTo(.16, .005), const Color(0xFFE6E6E6), const Color(0xFFABABAB)],
      );
      await tester.tap(
        find.widgetWithIcon(NfInteractive, NfIcons.library),
      ); // tap the control, not its icon (1C Ruling 58)
      expect(picked, 'library');
      compact.value = true;
      await tester.pumpAndSettle();
      expect(tester.getSize(pill), const Size(164, 44));
    },
  );
  testWidgets(
    'top pills: icon 52 with tooltips; labelled 56 with labels; a keyboard enters once and walks with arrows (IX-05, IX-22)',
    (tester) async {
      await pumpKit(
        tester,
        NfTopPill(
          items: items,
          currentId: 'home',
          onSelect: (_) {},
          search: search,
        ),
        preset: FormFactorPreset.tabletLandscape,
      );
      expect(tester.getSize(find.byKey(const ValueKey('nf.pill'))).height, 52);
      await hover(tester, find.byIcon(NfIcons.library));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Library'), findsOneWidget);
      await pumpKit(
        tester,
        NfTopPill(
          items: items,
          currentId: 'explore',
          onSelect: (_) {},
          search: search,
          style: NfTopPillStyle.labelled,
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(
        [
          tester.getSize(find.byKey(const ValueKey('nf.pill'))).height,
          find.text('Explore').evaluate().length,
        ],
        [56, 1],
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      expect(focusedStopId(), 'nav.explore');
      await press(tester, 'R');
      expect(
        [
          focusedStopId(),
          tester
              .widget<NfFocusRing>(
                find.descendant(
                  of: find.widgetWithText(NfInteractive, 'Library'),
                  matching: find.byType(NfFocusRing),
                ),
              )
              .placement,
        ],
        ['nav.library', NfRingPlacement.inset],
      );
    },
  );
  testWidgets(
    'semantics: buttons with the current one selected and the badge name; RTL mirrors the order',
    (tester) async {
      final handle = tester.ensureSemantics();
      await pumpKit(
        tester,
        NfBottomPill(
          items: items,
          currentId: 'home',
          onSelect: (_) {},
          search: search,
        ),
        direction: TextDirection.rtl,
      );
      expect(
        tester.getSemantics(find.byIcon(NfIcons.home)),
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
      expect(
        tester.getCenter(find.byIcon(NfIcons.home)).dx,
        greaterThan(tester.getCenter(find.byIcon(NfIcons.settings)).dx),
      );
      handle.dispose();
    },
  );
  testWidgets(
    'Reduce Motion: the shrink and the capsule jump; the landscape pill hides by fading',
    (tester) async {
      await pumpKit(
        tester,
        NfTopPill(
          items: items,
          currentId: 'home',
          onSelect: (_) {},
          search: search,
          style: NfTopPillStyle.landscape,
          hidden: true,
        ),
        preset: FormFactorPreset.phoneLandscape,
        reduceMotion: true,
      );
      expect(
        find.descendant(
          of: find.byType(NfTopPill),
          matching: find.byType(SlideTransition),
        ),
        findsNothing,
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FadeTransition>(
              find
                  .descendant(
                    of: find.byType(NfTopPill),
                    matching: find.byType(FadeTransition),
                  )
                  .first,
            )
            .opacity
            .value,
        0,
      );
    },
  );
  // ---- Beyond the brief -----------------------------------------------------

  group('items', () {
    testWidgets(
      'the current item is in the accent on its capsule and the others are text-2; Search beside the pill is text-1, and the accent on a filled disc while it is current',
      (tester) async {
        Color? glyph(IconData icon) =>
            tester.widget<Icon>(find.byIcon(icon)).color;
        await pumpKit(tester, Center(child: bottom(current: 'explore')));
        expect(
          [
            NfIcons.home,
            NfIcons.explore,
            NfIcons.library,
            NfIcons.settings,
            NfIcons.search,
          ].map(glyph),
          [text2, accent, text2, text2, text1],
        );
        expect(surfaceColor(tester, searchButton), surface2);
        await pumpKit(tester, Center(child: bottom(current: 'search')));
        expect([glyph(NfIcons.home), glyph(NfIcons.search)], [text2, accent]);
        expectColor(
          surfaceColor(tester, searchButton)!,
          0xFF363636,
        ); // the accent at 16 % over #141414
        expect(anyCapsule, findsNothing); // the pill marks none of its items
        await pumpKit(
          tester,
          top(current: 'explore'),
          preset: FormFactorPreset.tabletLandscape,
        );
        expect(
          [glyph(NfIcons.explore), glyph(NfIcons.search)],
          [accent, text2],
        ); // inside a top pill Search is an item like the others
        await pumpKit(
          tester,
          top(current: 'search'),
          preset: FormFactorPreset.tabletLandscape,
        );
        expect(
          [glyph(NfIcons.explore), glyph(NfIcons.search)],
          [text2, accent],
        );
      },
    );
    testWidgets(
      'a selected icon replaces the icon on the current item alone, in every pill, Search included',
      (tester) async {
        const mine = [
          NfNavItem(
            id: 'home',
            icon: NfIcons.home,
            selectedIcon: NfIcons.film,
            label: 'Home',
          ),
          NfNavItem(
            id: 'explore',
            icon: NfIcons.explore,
            selectedIcon: NfIcons.bookmarked,
            label: 'Explore',
          ),
        ];
        const mySearch = NfNavItem(
          id: 'search',
          icon: NfIcons.search,
          selectedIcon: NfIcons.check,
          label: 'Search',
        );
        int drawn(IconData icon) => find.byIcon(icon).evaluate().length;
        for (final chrome in pills) {
          final reason = chrome.name;
          Future<void> pumpAt(String current) => pumpKit(
            tester,
            Center(
              child: chrome.name == 'bottom'
                  ? NfBottomPill(
                      items: mine,
                      currentId: current,
                      onSelect: noSelect,
                      search: mySearch,
                    )
                  : NfTopPill(
                      items: mine,
                      currentId: current,
                      onSelect: noSelect,
                      search: mySearch,
                      style: chrome.style,
                    ),
            ),
            preset: chrome.preset,
          );
          await pumpAt('home');
          expect(
            [
              drawn(NfIcons.film),
              drawn(NfIcons.home),
              drawn(NfIcons.explore),
              drawn(NfIcons.bookmarked),
              drawn(NfIcons.search),
              drawn(NfIcons.check),
            ],
            [1, 0, 1, 0, 1, 0],
            reason: reason,
          );
          await pumpAt('explore');
          expect(
            [
              drawn(NfIcons.film),
              drawn(NfIcons.home),
              drawn(NfIcons.explore),
              drawn(NfIcons.bookmarked),
            ],
            [0, 1, 0, 1],
            reason: reason,
          );
          await pumpAt('search');
          expect(
            [drawn(NfIcons.search), drawn(NfIcons.check)],
            [0, 1],
            reason: reason,
          );
        }
      },
    );
    testWidgets(
      'an item is named by its label, or by its badge while the dot shows; a labelled pill reads its label once',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final chrome in pills) {
          await pumpKit(
            tester,
            Center(child: chrome.build('home', noSelect)),
            preset: chrome.preset,
          );
          expect(
            [for (final id in allIds) tester.getSemantics(part(id)).label],
            [
              'Home',
              'Explore',
              'Library',
              'Settings, needs attention',
              'Search',
            ],
            reason: chrome.name,
          );
        }
        handle.dispose();
      },
    );
    testWidgets(
      'a screen reader reads the items in their order from the start, Search last, in either direction',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final direction in TextDirection.values) {
          for (final chrome in pills) {
            // An app is right-to-left by its locale. The harness's own
            // Directionality alone would leave the root of the semantics tree
            // left-to-right, and a screen reader would read from the left.
            await pumpNf(
              tester,
              Center(child: chrome.build('home', noSelect)),
              preset: chrome.preset,
              textDirection: direction,
              locale: direction == TextDirection.rtl
                  ? const Locale('ar')
                  : null,
              theme: NfTheme.build(device: chrome.preset.device),
            );
            expect(reads(tester), [
              'Home',
              'Explore',
              'Library',
              'Settings, needs attention',
              'Search',
            ], reason: '${chrome.name} ${direction.name}');
          }
        }
        handle.dispose();
      },
    );
    testWidgets(
      'every item says whether it is selected, Search too, and offers a tap',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final chrome in pills) {
          for (final current in ['explore', 'search']) {
            await pumpKit(
              tester,
              Center(child: chrome.build(current, noSelect)),
              preset: chrome.preset,
            );
            for (final id in allIds) {
              expect(
                tester.getSemantics(part(id)),
                isSemantics(
                  isButton: true,
                  hasSelectedState: true,
                  isSelected: id == current,
                  hasTapAction: true,
                ),
                reason: '${chrome.name} $id with $current current',
              );
            }
          }
        }
        handle.dispose();
      },
    );
    testWidgets(
      'choosing an item calls back with its id, the current one and Search included',
      (tester) async {
        for (final chrome in pills) {
          final picked = <String>[];
          await pumpKit(
            tester,
            Center(child: chrome.build('home', picked.add)),
            preset: chrome.preset,
          );
          for (final id in allIds) {
            await tester.tap(
              find.widgetWithIcon(NfInteractive, iconOf[id]!),
            ); // the control, not its icon (1C Ruling 58)
          }
          expect(picked, allIds, reason: chrome.name);
        }
      },
    );
    testWidgets(
      'a current id that is none of the items marks none: no capsule, every glyph at rest, and Tab goes to the first item',
      (tester) async {
        for (final chrome in pills) {
          await pumpKit(
            tester,
            Center(child: chrome.build('nowhere', noSelect)),
            preset: chrome.preset,
          );
          expect(anyCapsule, findsNothing, reason: chrome.name);
          expect(
            tester.widget<Icon>(find.byIcon(NfIcons.home)).color,
            text2,
            reason: chrome.name,
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          expect(focusedStopId(), 'nav.home', reason: chrome.name);
        }
      },
    );
  });

  group('badge', () {
    testWidgets(
      'the dot hangs 2 dp above and 3 dp past the end of its glyph, cut out in the pill\'s colour, mirrored in right-to-left; an item with no badge has none',
      (tester) async {
        for (final direction in TextDirection.values) {
          await pumpKit(tester, Center(child: bottom()), direction: direction);
          final dot = find.byKey(const ValueKey('nf.badge.settings'));
          final glyph = find.byIcon(NfIcons.settings);
          final ltr = direction == TextDirection.ltr;
          expect(
            [
              tester.getSize(dot),
              ltr
                  ? tester.getTopRight(dot) - tester.getTopRight(glyph)
                  : tester.getTopLeft(dot) - tester.getTopLeft(glyph),
            ],
            [const Size(8, 8), Offset(ltr ? 3 : -3, -2)],
            reason: direction.name,
          );
          final decoration =
              tester
                      .widget<DecoratedBox>(
                        find.descendant(
                          of: dot,
                          matching: find.byType(DecoratedBox),
                        ),
                      )
                      .decoration
                  as BoxDecoration;
          expect(
            [decoration.color, decoration.shape, decoration.boxShadow],
            [
              accent,
              BoxShape.circle,
              const [BoxShadow(color: surface2, spreadRadius: 2)],
            ],
          );
          expect(
            find.byType(NfBadgeDot),
            findsOneWidget,
          ); // only Settings has a badge
        }
      },
    );
    testWidgets('on a TV the dot is 6 dp, and its cut-out is still 2', (
      tester,
    ) async {
      await pumpKit(
        tester,
        Center(child: bottom()),
        preset: FormFactorPreset.tv,
      );
      final dot = find.byKey(const ValueKey('nf.badge.settings'));
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: dot,
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .decoration
              as BoxDecoration;
      expect(
        [tester.getSize(dot), decoration.boxShadow],
        [
          const Size(6, 6),
          const [BoxShadow(color: surface2, spreadRadius: 2)],
        ],
      );
    });

    testWidgets(
      'the icon button and the navigation draw one dot (1C Ruling 67), each cut out in the colour of its own surface',
      (tester) async {
        ({BoxDecoration decoration, Size size}) dotOf(Finder host) {
          final dot = find.descendant(
            of: host,
            matching: find.byType(NfBadgeDot),
          );
          return (
            decoration:
                tester
                        .widget<DecoratedBox>(
                          find.descendant(
                            of: dot,
                            matching: find.byType(DecoratedBox),
                          ),
                        )
                        .decoration
                    as BoxDecoration,
            size: tester.getSize(dot),
          );
        }

        await pumpKit(tester, Center(child: bottom()));
        final nav = dotOf(find.byType(NfBottomPill));
        await pumpKit(
          tester,
          Center(
            child: NfIconButton(
              icon: NfIcons.settings,
              tooltip: 'Settings, needs attention',
              onPressed: () {},
              style: NfIconButtonStyle.tonal,
              dot: true,
            ),
          ),
        );
        final button = dotOf(find.byType(NfIconButton));
        // The disc, its size and the width of its cut-out are one.
        expect(
          [
            button.size,
            button.decoration.color,
            button.decoration.shape,
            button.decoration.boxShadow!.single.spreadRadius,
          ],
          [
            nav.size,
            nav.decoration.color,
            nav.decoration.shape,
            nav.decoration.boxShadow!.single.spreadRadius,
          ],
        );
        // The cut-out is the colour of what the dot sits on.
        expect(
          [
            nav.decoration.boxShadow!.single.color,
            button.decoration.boxShadow!.single.color,
          ],
          [surface2, surface4],
        );
      },
    );
    testWidgets(
      'the dot is cut out in the colour under it: the pill\'s on an item at rest, the capsule\'s over the pill on the current one',
      (tester) async {
        for (final chrome in pills) {
          await pumpKit(
            tester,
            Center(child: chrome.build('settings', noSelect)),
            preset: chrome.preset,
          );
          final dot = tester.widget<NfBadgeDot>(find.byType(NfBadgeDot));
          final shadow =
              (tester
                          .widget<DecoratedBox>(
                            find.descendant(
                              of: find.byType(NfBadgeDot),
                              matching: find.byType(DecoratedBox),
                            ),
                          )
                          .decoration
                      as BoxDecoration)
                  .boxShadow!
                  .single
                  .color;
          // The accent at 16 % over #141414.
          expectColor(dot.cutOut!, 0xFF363636);
          expectColor(shadow, 0xFF363636);
          await pumpKit(
            tester,
            Center(child: chrome.build('home', noSelect)),
            preset: chrome.preset,
          );
          expect(
            tester.widget<NfBadgeDot>(find.byType(NfBadgeDot)).cutOut,
            surface2,
            reason: chrome.name,
          );
        }
      },
    );
    testWidgets(
      'on a white TV face the dot takes the face\'s content colour, black, and anywhere else it is the accent (1C Ruling 100)',
      (tester) async {
        Future<void> pumpButton({
          required bool autofocus,
          required FormFactorPreset preset,
        }) => pumpKit(
          tester,
          Center(
            child: NfIconButton(
              icon: NfIcons.settings,
              tooltip: 'Settings, needs attention',
              onPressed: () {},
              dot: true,
              autofocus: autofocus,
            ),
          ),
          preset: preset,
        );
        Color dotColor() =>
            (tester
                        .widget<DecoratedBox>(
                          find.descendant(
                            of: find.byType(NfBadgeDot),
                            matching: find.byType(DecoratedBox),
                          ),
                        )
                        .decoration
                    as BoxDecoration)
                .color!;
        await pumpButton(autofocus: true, preset: FormFactorPreset.tv);
        await tester.pumpAndSettle();
        expect(
          [surfaceColor(tester, find.byType(NfIconButton)), dotColor()],
          [text1, const Color(0xFF000000)],
        );
        // At rest on a TV the disc is dark, and the dot is the accent.
        await pumpButton(autofocus: false, preset: FormFactorPreset.tv);
        await tester.pumpAndSettle();
        expect(
          [surfaceColor(tester, find.byType(NfIconButton)), dotColor()],
          [surface4, accent],
        );
        // A phone's focus is a ring on a disc that stays dark.
        await pumpButton(
          autofocus: true,
          preset: FormFactorPreset.phonePortrait,
        );
        await tester.pumpAndSettle();
        expect(dotColor(), accent);
      },
    );
    testWidgets(
      'the glyph of a nav item passes the dot\'s colour on, and the accent is the default',
      (tester) async {
        Future<Color> dotOf({Color? dotColor}) async {
          await pumpKit(
            tester,
            Center(
              child: NfNavGlyph(
                item: items[3],
                current: false,
                size: 24,
                color: text2,
                cutOut: surface2,
                dotColor: dotColor,
              ),
            ),
          );
          return (tester
                      .widget<DecoratedBox>(
                        find.descendant(
                          of: find.byType(NfBadgeDot),
                          matching: find.byType(DecoratedBox),
                        ),
                      )
                      .decoration
                  as BoxDecoration)
              .color!;
        }

        expect(
          [await dotOf(), await dotOf(dotColor: const Color(0xFF000000))],
          [accent, const Color(0xFF000000)],
        );
      },
    );
  });

  group('geometry', () {
    testWidgets(
      'the capsule is exactly the current item\'s rect, inside its slot, in every pill, for every item and in both directions',
      (tester) async {
        for (final direction in TextDirection.values) {
          for (final chrome in pills) {
            for (final id in allIds) {
              await pumpKit(
                tester,
                Center(child: chrome.build(id, noSelect)),
                preset: chrome.preset,
                direction: direction,
              );
              final reason = '${chrome.name} $id ${direction.name}';
              if (chrome.name == 'bottom' && id == 'search') {
                expect(
                  anyCapsule,
                  findsNothing,
                  reason: reason,
                ); // Search is not in the pill
                continue;
              }
              expectRect(
                tester.getRect(capsule(id)),
                tester.getRect(face(id)),
                reason: reason,
              );
            }
          }
        }
      },
    );
    testWidgets(
      'bottom pill: four slots tile it, 61, 55, 55 and 61 wide and 60 high, with the items in them 55 × 48 inside the hairline and 5 dp of padding and a 24 dp glyph; compact 43, 39, 39 and 43 by 44, the items 39 × 36 and 20 dp',
      (tester) async {
        await pumpKit(tester, Center(child: bottom()));
        final box = tester.getRect(pill);
        expect(
          [for (final id in itemIds) tester.getSize(item(id))],
          [
            const Size(61, 60),
            const Size(55, 60),
            const Size(55, 60),
            const Size(61, 60),
          ],
        );
        expect(
          [
            tester.getTopLeft(item('home')),
            tester.getTopRight(item('settings')),
          ],
          [box.topLeft, box.topRight],
        );
        expect([
          for (final id in itemIds) tester.getSize(face(id)),
        ], List.filled(4, const Size(55, 48)));
        expect(
          [
            tester.getTopLeft(face('home')) - box.topLeft,
            tester.getTopLeft(face('explore')).dx -
                tester.getTopRight(face('home')).dx,
            box.right - tester.getTopRight(face('settings')).dx,
          ],
          [const Offset(6, 6), 0, 6],
        );
        expect([
          for (final icon in iconOf.values)
            tester.widget<Icon>(find.byIcon(icon)).size,
        ], List.filled(5, 24));
        expect(
          [tester.getSize(searchButton), tester.getCenter(searchButton).dy],
          [const Size(60, 60), box.center.dy],
        );
        await pumpKit(tester, Center(child: bottom(compact: true)));
        final small = tester.getRect(pill);
        expect(
          [for (final id in itemIds) tester.getSize(item(id))],
          [
            const Size(43, 44),
            const Size(39, 44),
            const Size(39, 44),
            const Size(43, 44),
          ],
        );
        expect([
          for (final id in itemIds) tester.getSize(face(id)),
        ], List.filled(4, const Size(39, 36)));
        expect(
          [
            tester.getTopLeft(face('home')) - small.topLeft,
            small.size,
            tester.getCenter(searchDisc).dy,
          ],
          [const Offset(4, 4), const Size(164, 44), small.center.dy],
        );
        expect([
          for (final icon in iconOf.values)
            tester.widget<Icon>(find.byIcon(icon)).size,
        ], List.filled(5, 20));
      },
    );
    testWidgets(
      'icon top pill: 52 high; five slots tile it, the items in them 40 across with a 22 dp glyph, and a 1 × 24 hairline where the slots of Settings and Search meet; the items lie 8 dp apart for a finger, so that each slot is 48 wide or more, and 2 for a mouse',
      (tester) async {
        for (final (preset, style, gap, widths) in const [
          (
            FormFactorPreset.tabletLandscape,
            NfTopPillStyle.icon,
            8.0,
            [50.0, 48.0, 48.0, 50.5, 52.5],
          ),
          (
            FormFactorPreset.phoneLandscape,
            NfTopPillStyle.landscape,
            8.0,
            [50.0, 48.0, 48.0, 50.5, 52.5],
          ),
          (
            FormFactorPreset.desktop,
            NfTopPillStyle.icon,
            2.0,
            [47.0, 42.0, 42.0, 47.5, 52.5],
          ),
        ]) {
          await pumpKit(
            tester,
            Center(child: top(style: style)),
            preset: preset,
          );
          final box = tester.getRect(pill);
          final reason = '${preset.name}, ${style.name}';
          expect(
            [for (final id in allIds) tester.getSize(part(id))],
            [for (final width in widths) Size(width, 52)],
            reason: reason,
          );
          if (gap == 8) {
            await expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
              reason: reason,
            );
          }
          expect(
            [for (final id in allIds) tester.getSize(face(id))],
            List.filled(5, const Size(40, 40)),
            reason: reason,
          );
          expect(
            [box.height, box.width],
            [52, gap == 8 ? 249 : 231],
            reason: reason,
          );
          expect(
            [
              tester.getTopLeft(face('home')) - box.topLeft,
              tester.getTopLeft(face('explore')).dx -
                  tester.getTopRight(face('home')).dx,
              box.right - tester.getTopRight(face('search')).dx,
            ],
            [const Offset(6, 6), gap, 6],
            reason: reason,
          );
          // The hairline lies on the line where two slots meet, 6 dp from each item.
          expect(
            [
              tester.getSize(separatorLine),
              tester.getCenter(separatorLine).dx -
                  tester.getTopRight(part('settings')).dx,
              tester.getTopLeft(separatorLine).dx -
                  tester.getTopRight(face('settings')).dx,
              tester.getTopLeft(face('search')).dx -
                  tester.getTopRight(separatorLine).dx,
              tester.getCenter(separatorLine).dy,
            ],
            [const Size(1, 24), 0, 6, 6, box.center.dy],
            reason: reason,
          );
          expect(
            [
              for (final icon in iconOf.values)
                tester.widget<Icon>(find.byIcon(icon)).size,
            ],
            List.filled(5, 22),
            reason: reason,
          );
        }
      },
    );
    testWidgets(
      'labelled top pill: 56 high, items 44 high with a 20 dp glyph, 8 dp, then the label in 14/600, 14 dp in at the start and 18 at the end',
      (tester) async {
        await pumpKit(
          tester,
          Center(child: top(style: NfTopPillStyle.labelled)),
          preset: FormFactorPreset.desktop,
        );
        final home = tester.getRect(face('home'));
        final glyph = tester.getRect(find.byIcon(NfIcons.home));
        final label = tester.getRect(find.text('Home'));
        expect(tester.getSize(pill).height, 56);
        // Its slot is the item with the pill's 6 dp and half of the 2 dp gap.
        expect(tester.getSize(item('home')), Size(home.width + 6 + 1, 56));
        expect(
          [
            home.height,
            glyph.left - home.left,
            glyph.width,
            label.left - glyph.right,
            home.right - label.right,
          ],
          [44, 14, 20, 8, 18],
        );
        final style = tester.widget<Text>(find.text('Home')).style!;
        expect(
          [style.fontSize, style.fontWeight, style.color],
          [14, FontWeight.w600, accent],
        );
        expect(tester.widget<Text>(find.text('Explore')).style!.color, text2);
      },
    );
    testWidgets(
      'every pill is #141414 with a 1 dp hairline in a stadium, and never casts a shadow',
      (tester) async {
        for (final chrome in pills) {
          await pumpKit(
            tester,
            Center(child: chrome.build('home', noSelect)),
            preset: chrome.preset,
          );
          final border = surfaceBorder(tester, pill)! as Border;
          final decoration =
              tester.widget<DecoratedBox>(pill).decoration as BoxDecoration;
          expect(
            [
              surfaceColor(tester, pill),
              border.isUniform,
              border.top.color,
              border.top.width,
              decoration.borderRadius,
              decoration.boxShadow,
            ],
            [
              surface2,
              true,
              hairline,
              1.0,
              BorderRadius.circular(tester.getSize(pill).height / 2),
              isNull,
            ],
            reason: chrome.name,
          );
          expect(
            find.descendant(
              of: find.byType(Center),
              matching: find.byWidgetPredicate(
                (w) => w is PhysicalModel || w is PhysicalShape,
              ),
            ),
            findsNothing,
            reason: chrome.name,
          );
          // The capsule is a stadium too: its corners are half the item's height.
          final capsuleDecoration =
              tester.widget<DecoratedBox>(capsule('home')).decoration
                  as BoxDecoration;
          expectColor(
            capsuleDecoration.color!,
            0x29E6E6E6,
          ); // the accent at 16 %
          expect(
            capsuleDecoration.borderRadius,
            BorderRadius.circular(tester.getSize(face('home')).height / 2),
            reason: chrome.name,
          );
        }
      },
    );
    testWidgets(
      'in right-to-left Search lies at the end, 8 dp from the pill, and with no inset the pair stands 8 dp above the bottom',
      (tester) async {
        await pumpKit(
          tester,
          Align(alignment: AlignmentDirectional.bottomCenter, child: bottom()),
          direction: TextDirection.rtl,
        );
        final box = tester.getRect(pill);
        final searchBox = tester.getRect(searchButton);
        expect(
          [
            box.left - searchBox.right,
            844 - box.bottom,
            box.right - searchBox.left,
          ],
          [8, 8, 8 + 60 + 232],
        );
      },
    );
    // What the system keeps at the bottom of the window, and where the pill's
    // bottom edge stands above that of the window.
    for (final (platform, what, safe, stands) in [
      (TargetPlatform.android, 'no bar', 0.0, 8.0),
      (TargetPlatform.android, 'the gesture line', 24.0, 24.0),
      (TargetPlatform.android, 'three buttons', 48.0, 48.0),
      (TargetPlatform.iOS, 'a home indicator', 34.0, 21.0),
      (TargetPlatform.iOS, 'a Home button', 0.0, 21.0),
      (TargetPlatform.macOS, 'no bar', 0.0, 8.0),
    ]) {
      testWidgets(
        '${platform.name}, $what: the pair stands $stands dp above the window\'s edge, at rest and shrunk, and Search keeps its whole touch box',
        (tester) async {
          tester.view.padding = FakeViewPadding(bottom: safe * 3);
          addTearDown(tester.view.resetPadding);
          for (final compact in [false, true]) {
            await pumpKit(
              tester,
              Align(
                alignment: AlignmentDirectional.bottomCenter,
                child: bottom(compact: compact),
              ),
            );
            final reason = compact ? 'shrunk' : 'at rest';
            expect(
              844 - tester.getRect(pill).bottom,
              closeTo(stands, .001),
              reason: reason,
            );
            final touch = tester.getRect(searchButton);
            expect(
              touch.size,
              compact ? const Size(48, 48) : const Size(60, 60),
              reason: reason,
            );
            expect(touch.bottom, lessThan(844), reason: reason);
          }
        },
        variant: TargetPlatformVariant.only(platform),
      );
    }
    testWidgets(
      'the items share the pill\'s width, whatever their number, the slots fill it, and the capsule follows the item',
      (tester) async {
        for (final count in [1, 2, 3, 5]) {
          final list = [
            for (var i = 0; i < count; i++)
              NfNavItem(id: 'i$i', icon: NfIcons.info, label: 'Item $i'),
          ];
          await pumpKit(
            tester,
            Center(
              child: bottom(list: list, current: 'i${count - 1}'),
            ),
          );
          final reason = '$count items';
          expect(
            [
              tester.getSize(pill),
              for (final entry in list) tester.getSize(face(entry.id)).width,
            ],
            [
              const Size(232, 60),
              for (var i = 0; i < count; i++) closeTo(220 / count, .001),
            ],
            reason: reason,
          );
          expect(
            [for (final entry in list) tester.getSize(item(entry.id)).width]
                .reduce((a, b) => a + b),
            closeTo(232, .001),
            reason: reason,
          ); // the slots fill the pill
          expectRect(
            tester.getRect(capsule('i${count - 1}')),
            tester.getRect(face('i${count - 1}')),
            reason: reason,
          );
        }
      },
    );
    testWidgets(
      'given room, a pill is as big as its items and no more: the bottom pair with its lift, and the top pill alone',
      (tester) async {
        await pumpKit(tester, Center(child: bottom()));
        expect(
          tester.getSize(find.byType(NfBottomPill)),
          const Size(232 + 8 + 60, 60 + 8),
        );
        for (final chrome in pills.skip(1)) {
          await pumpKit(
            tester,
            Center(child: chrome.build('home', noSelect)),
            preset: chrome.preset,
          );
          expect(
            tester.getSize(find.byType(NfTopPill)),
            tester.getSize(pill),
            reason: chrome.name,
          );
        }
      },
    );
    testWidgets(
      'the bottom pair centres itself in the room it is given, as the top pill does, and lies at the bottom of it',
      (tester) async {
        for (final direction in TextDirection.values) {
          for (final room in [
            // A tight width, and a height as the pair wants it.
            Stack(
              children: [
                Positioned(left: 0, right: 0, bottom: 0, child: bottom()),
              ],
            ),
            // A tight width and a tight height, which the pair does not fill.
            Stack(children: [Positioned.fill(child: bottom())]),
          ]) {
            await pumpKit(tester, room, direction: direction);
            final pair = tester
                .getRect(pill)
                .expandToInclude(tester.getRect(searchButton));
            expect(
              [pair.center.dx, pair.width, 844 - pair.bottom],
              [closeTo(195, .001), closeTo(300, .001), closeTo(8, .001)],
              reason: direction.name,
            );
          }
        }
      },
    );
    testWidgets(
      'a pill too narrow for its items reports the overflow as a Row does, and the pills that fit report none',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 200,
              child: top(style: NfTopPillStyle.labelled),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        expect(
          '${tester.takeException()}',
          allOf(
            contains('RenderNfNavRow overflowed by'),
            contains('pixels on the right'),
          ),
        );
        for (final chrome in pills) {
          await pumpKit(
            tester,
            Center(child: chrome.build('home', noSelect)),
            preset: chrome.preset,
          );
          expect(tester.takeException(), isNull, reason: chrome.name);
        }
      },
    );
  });

  group('slots', () {
    // How far each item lies in from its slot's start and end edge, by its place
    // in the pill: the pill's 6 dp at the ends, half of the gap between two
    // items, 8 dp for a finger and 2 for a mouse, and half of what lies before
    // Search, the separator's 9 dp with 2 at each side.
    List<(double, double)> insets(String pillName) => switch (pillName) {
      'bottom' => const [(6, 0), (0, 0), (0, 0), (0, 6)],
      'labelled' => const [(6, 1), (1, 1), (1, 1), (1, 6.5), (6.5, 6)],
      _ => const [(6, 4), (4, 4), (4, 4), (4, 6.5), (6.5, 6)],
    };

    testWidgets(
      'the slots tile the pill: each its full height, edge to edge from the first to the last, with the gaps, the padding, the hairline and the separator split between neighbours (1C Ruling 94)',
      (tester) async {
        for (final direction in TextDirection.values) {
          final rtl = direction == TextDirection.rtl;
          for (final chrome in pills) {
            await pumpKit(
              tester,
              Center(child: chrome.build('home', noSelect)),
              preset: chrome.preset,
              direction: direction,
            );
            final box = tester.getRect(pill);
            final ids = chrome.name == 'bottom' ? itemIds : allIds;
            final slots = [for (final id in ids) tester.getRect(part(id))];
            for (var i = 0; i < ids.length; i++) {
              final reason = '${chrome.name} ${direction.name} ${ids[i]}';
              final slot = slots[i];
              final inner = tester.getRect(face(ids[i]));
              final (before, after) = insets(chrome.name)[i];
              expect(
                [slot.top, slot.bottom],
                [box.top, box.bottom],
                reason: reason,
              );
              expect(
                [inner.top - slot.top, slot.bottom - inner.bottom],
                [6, 6],
                reason: reason,
              );
              // What lies before the item is at its start: on the right in right-to-left.
              expect(
                [
                  rtl ? slot.right - inner.right : inner.left - slot.left,
                  rtl ? inner.left - slot.left : slot.right - inner.right,
                ],
                [closeTo(before, .001), closeTo(after, .001)],
                reason: reason,
              );
              if (i > 0) {
                expect(
                  rtl ? slots[i - 1].left : slots[i - 1].right,
                  closeTo(rtl ? slot.right : slot.left, .001),
                  reason: reason,
                );
              }
            }
            expect(
              [
                rtl ? slots.first.right : slots.first.left,
                rtl ? slots.last.left : slots.last.right,
              ],
              [
                closeTo(rtl ? box.right : box.left, .001),
                closeTo(rtl ? box.left : box.right, .001),
              ],
              reason: '${chrome.name} ${direction.name}',
            );
          }
        }
      },
    );
    testWidgets(
      'a tap anywhere inside a pill selects the nearest item: on its padding, its hairline, a gap and the separator, in both directions (1C Ruling 94)',
      (tester) async {
        for (final direction in TextDirection.values) {
          for (final chrome in pills) {
            final picked = <String>[];
            await pumpKit(
              tester,
              Center(child: chrome.build('home', picked.add)),
              preset: chrome.preset,
              direction: direction,
            );
            final ids = chrome.name == 'bottom' ? itemIds : allIds;
            final box = tester.getRect(pill);
            final faces = {for (final id in ids) id: tester.getRect(face(id))};
            String nearest(Offset at) {
              double distance(Rect r) => Offset(
                math.max(0, math.max(r.left - at.dx, at.dx - r.right)),
                math.max(0, math.max(r.top - at.dy, at.dy - r.bottom)),
              ).distance;
              return ids.reduce(
                (a, b) => distance(faces[a]!) <= distance(faces[b]!) ? a : b,
              );
            }

            final byLeft = [...ids]
              ..sort((a, b) => faces[a]!.left.compareTo(faces[b]!.left));
            final points = <Offset>[
              // The ends of the pill, on its hairline and just inside it.
              Offset(box.left + .5, box.center.dy),
              Offset(box.left + 3, box.center.dy),
              Offset(box.right - .5, box.center.dy),
              Offset(box.right - 3, box.center.dy),
              // Above and below each item: the hairline and the padding.
              for (final id in ids) ...[
                Offset(faces[id]!.center.dx, box.top + .5),
                Offset(faces[id]!.center.dx, box.top + 3),
                Offset(faces[id]!.center.dx, box.bottom - .5),
                Offset(faces[id]!.center.dx, box.bottom - 3),
              ],
              // Between two items, nearer the one and nearer the other: a gap,
              // and the separator. Two that touch have no strip between them.
              for (var i = 0; i + 1 < byLeft.length; i++)
                if (faces[byLeft[i + 1]]!.left > faces[byLeft[i]]!.right)
                  for (final along in [.25, .75])
                    for (final y in [
                      box.center.dy,
                      box.top + 3,
                      box.bottom - 3,
                    ])
                      Offset(
                        faces[byLeft[i]]!.right +
                            (faces[byLeft[i + 1]]!.left -
                                    faces[byLeft[i]]!.right) *
                                along,
                        y,
                      ),
            ];
            for (final at in points) {
              picked.clear();
              await tester.tapAt(at);
              expect(picked, [
                nearest(at),
              ], reason: '${chrome.name} ${direction.name} at $at');
            }
          }
        }
      },
    );
    testWidgets(
      'an item\'s semantics node and focus rect are its slot, while its hover layer and its ring lie on its item rect (1C Ruling 94)',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final chrome in pills) {
          final shot = GlobalKey();
          await pumpKit(
            tester,
            Center(
              child: RepaintBoundary(
                key: shot,
                child: chrome.build('home', noSelect),
              ),
            ),
            preset: chrome.preset,
          );
          final reason = chrome.name;
          final origin = tester.getTopLeft(find.byKey(shot));
          final slot = tester.getRect(item('explore'));
          final inner = tester.getRect(face('explore'));
          expect(
            semanticsRect(tester, item('explore')),
            slot,
            reason: '$reason semantics',
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await press(tester, 'R');
          expect(focusedStopId(), 'nav.explore', reason: reason);
          expect(
            FocusManager.instance.primaryFocus!.rect,
            slot,
            reason: '$reason focus',
          );
          await tester.pump(
            const Duration(milliseconds: 300),
          ); // the ring has grown in
          expect(ringVisible(tester, item('explore')), isTrue, reason: reason);
          final ring = await pixelsOf(tester, shot);
          // The ring lies along the item's edge, inside it: bright there, and
          // the pill's own colour in the slot's padding above the item.
          expect(
            ring(inner.centerLeft + const Offset(1, 0) - origin)
                .computeLuminance(),
            greaterThan(.3),
            reason: '$reason ring',
          );
          expectColor(
            ring(Offset(inner.center.dx, slot.top + 3) - origin),
            0xFF141414,
          );
          // The pointer over another item: its layer is on the item's rect, and
          // not in its slot's padding above it.
          final slotUnder = tester.getRect(item('library'));
          final under = tester.getRect(face('library'));
          await hover(tester, face('library'));
          await tester.pump(const Duration(milliseconds: 300));
          final layer = await pixelsOf(tester, shot);
          expect(
            layer(Offset(under.center.dx, under.top + 3) - origin)
                .computeLuminance(),
            greaterThan(.012),
            reason: '$reason hover layer',
          );
          expectColor(
            layer(Offset(under.center.dx, slotUnder.top + 3) - origin),
            0xFF141414,
          );
        }
        handle.dispose();
      },
    );
    testWidgets(
      'the hairline before Search is drawn whole, though half of it lies over the slot before it, in either direction',
      (tester) async {
        for (final direction in TextDirection.values) {
          final shot = GlobalKey();
          await pumpKit(
            tester,
            Center(
              child: RepaintBoundary(key: shot, child: top()),
            ),
            preset: FormFactorPreset.tabletLandscape,
            direction: direction,
          );
          final pixel = await pixelsOf(tester, shot);
          final line = tester
              .getRect(separatorLine)
              .shift(-tester.getTopLeft(find.byKey(shot)));
          final y = line.center.dy;
          final reason = direction.name;
          // The hairline's own colour over the pill's: its whole width, and the
          // pill's colour on each side of it.
          expectColor(
            pixel(Offset(line.left + .5, y)),
            0xFF262626,
          ); // #FFFFFF at 8 % over #141414
          expectColor(pixel(Offset(line.left - .5, y)), 0xFF141414);
          expectColor(pixel(Offset(line.right + .5, y)), 0xFF141414);
          expect(line.width, 1, reason: reason);
        }
      },
    );
  });

  group('capsule', () {
    testWidgets(
      'it slides to the new item over 240 ms on the standard curve, and lays nothing out and builds nothing on the way',
      (tester) async {
        final current = ValueNotifier('home');
        addTearDown(current.dispose);
        await pumpKit(
          tester,
          Center(
            child: ValueListenableBuilder<String>(
              valueListenable: current,
              builder: (context, id, _) => bottom(current: id),
            ),
          ),
        );
        final from = paintedRect(tester, capsule('home'));
        final to = tester.getRect(face('library'));
        final rebuilt = <Widget>[];
        final laidOut = <String>[];
        final originalPrint = debugPrint;
        debugOnRebuildDirtyWidget = (element, builtOnce) =>
            rebuilt.add(element.widget);
        debugPrint = (message, {wrapWidth}) => laidOut.add(message ?? '');
        debugPrintLayouts = true;
        try {
          current.value = 'library';
          await tester.pump(); // the frame the change builds: the capsule is where it was
          expectRect(paintedRect(tester, capsule('library')), from);
          // What the hooks see is what a change does: it builds, and it lays the
          // row out once. Over the frames of the slide they see nothing.
          expect(
            [
              rebuilt.whereType<NfPillItems>(),
              laidOut.where((line) => line.contains('RenderNfNavRow')),
            ],
            [isNotEmpty, isNotEmpty],
          );
          rebuilt.clear();
          laidOut.clear();
          await tester.pump(
            const Duration(milliseconds: 60),
          ); // a quarter of the 240 ms
          final quarter = paintedRect(tester, capsule('library'));
          expect(
            (quarter.left - from.left) / (to.left - from.left),
            closeTo(const NfMotion().standardCurve.transform(.25), .001),
          );
          expect(
            [quarter.width, quarter.height],
            [closeTo(from.width, .001), closeTo(from.height, .001)],
          );
          await tester.pump(const Duration(milliseconds: 180));
          expectRect(paintedRect(tester, capsule('library')), to);
          expect(
            [rebuilt, laidOut.where((line) => line.contains('RenderNfNavRow'))],
            [isEmpty, isEmpty],
          ); // paint only
        } finally {
          debugOnRebuildDirtyWidget = null;
          debugPrint = originalPrint;
          debugPrintLayouts = false;
        }
        await tester.pumpAndSettle();
        // A frame that a timer asks for in this time stays scheduled; a read
        // straight after pumpAndSettle could see none (1C Ruling 158).
        await tester.binding.delayed(const Duration(seconds: 2));
        expect(tester.binding.hasScheduledFrame, isFalse);
      },
    );
    testWidgets(
      'a slide that is changed in its middle goes on from where the capsule is drawn',
      (tester) async {
        final current = ValueNotifier('home');
        addTearDown(current.dispose);
        await pumpKit(
          tester,
          Center(
            child: ValueListenableBuilder<String>(
              valueListenable: current,
              builder: (context, id, _) => bottom(current: id),
            ),
          ),
        );
        current.value = 'library';
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        final middle = paintedRect(tester, capsule('library'));
        expect(
          middle.left,
          allOf(
            greaterThan(tester.getRect(face('home')).left),
            lessThan(tester.getRect(face('library')).left),
          ),
        );
        current.value = 'settings';
        await tester.pump(); // the first frame of the new slide is drawn where the last was
        expectRect(paintedRect(tester, capsule('settings')), middle);
        await tester.pumpAndSettle();
        expectRect(
          paintedRect(tester, capsule('settings')),
          tester.getRect(face('settings')),
        );
      },
    );
    testWidgets(
      'in right-to-left the capsule slides toward the start, which is the left',
      (tester) async {
        final current = ValueNotifier('home');
        addTearDown(current.dispose);
        await pumpKit(
          tester,
          Center(
            child: ValueListenableBuilder<String>(
              valueListenable: current,
              builder: (context, id, _) => bottom(current: id),
            ),
          ),
          direction: TextDirection.rtl,
        );
        final from = paintedRect(tester, capsule('home'));
        current.value = 'library';
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        final middle = paintedRect(tester, capsule('library'));
        expect(
          middle.left,
          allOf(
            lessThan(from.left),
            greaterThan(tester.getRect(face('library')).left),
          ),
        );
      },
    );
    testWidgets(
      'in a labelled pill the capsule takes the width of the item it comes to on the way, as it takes its place',
      (tester) async {
        final current = ValueNotifier('home');
        addTearDown(current.dispose);
        await pumpKit(
          tester,
          Center(
            child: ValueListenableBuilder<String>(
              valueListenable: current,
              builder: (context, id, _) =>
                  top(current: id, style: NfTopPillStyle.labelled),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        final homeWidth = tester.getSize(face('home')).width;
        final settingsWidth = tester.getSize(face('settings')).width;
        expect(
          settingsWidth - homeWidth,
          greaterThan(5),
        ); // the labels make the items differ
        current.value = 'settings';
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        final width = paintedRect(tester, capsule('settings')).width;
        expect(width, allOf(greaterThan(homeWidth), lessThan(settingsWidth)));
        await tester.pumpAndSettle();
        expectRect(
          paintedRect(tester, capsule('settings')),
          tester.getRect(face('settings')),
        );
      },
    );
    testWidgets(
      'Reduce Motion: the capsule is at the new item in the frame the change builds, and nothing slides',
      (tester) async {
        for (final chrome in pills) {
          final current = ValueNotifier('home');
          addTearDown(current.dispose);
          await pumpKit(
            tester,
            Center(
              child: ValueListenableBuilder<String>(
                valueListenable: current,
                builder: (context, id, _) => chrome.build(id, noSelect),
              ),
            ),
            preset: chrome.preset,
            reduceMotion: true,
          );
          current.value = 'library';
          await tester.pump();
          expectRect(
            paintedRect(tester, capsule('library')),
            tester.getRect(face('library')),
            reason: chrome.name,
          );
          expect(
            tester.binding.hasScheduledFrame,
            isFalse,
            reason: chrome.name,
          );
          expect(
            find.descendant(
              of: find.byType(Center),
              matching: find.byType(SlideTransition),
            ),
            findsNothing,
            reason: chrome.name,
          );
        }
      },
    );
    testWidgets(
      'between the pill and Search beside it the capsule comes and goes where it is, with no slide',
      (tester) async {
        final current = ValueNotifier('home');
        addTearDown(current.dispose);
        await pumpKit(
          tester,
          Center(
            child: ValueListenableBuilder<String>(
              valueListenable: current,
              builder: (context, id, _) => bottom(current: id),
            ),
          ),
        );
        current.value = 'search';
        await tester.pump();
        expect(
          [anyCapsule.evaluate().length, tester.binding.hasScheduledFrame],
          [0, false],
        );
        expectColor(surfaceColor(tester, searchButton)!, 0xFF363636);
        current.value = 'library';
        await tester.pump();
        expectRect(
          paintedRect(tester, capsule('library')),
          tester.getRect(face('library')),
        ); // there at once
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(surfaceColor(tester, searchButton), surface2);
      },
    );
    testWidgets(
      'a pill at rest asks for no frame, in every pill and on a TV too, and none after a keyboard moves through it',
      (tester) async {
        for (final chrome in pills) {
          for (final preset in {chrome.preset, FormFactorPreset.tv}) {
            final reason = '${chrome.name} ${preset.name}';
            await pumpKit(
              tester,
              Center(child: chrome.build('home', noSelect)),
              preset: preset,
            );
            await tester.pumpAndSettle();
            // A frame that a timer asks for in this time stays scheduled; a
            // read straight after pumpAndSettle could see none (1C Ruling
            // 158).
            await tester.binding.delayed(const Duration(seconds: 2));
            expect(tester.binding.hasScheduledFrame, isFalse, reason: reason);
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await press(tester, 'R R');
            await tester.pumpAndSettle();
            await tester.binding.delayed(const Duration(seconds: 2));
            expect(
              [tester.binding.hasScheduledFrame, tester.takeException()],
              [false, null],
              reason: reason,
            );
          }
        }
      },
    );
    testWidgets(
      'Reduce Motion on a TV: a focus move to Search, the one control a pill has that grows there, grows it at once, and no pill slides',
      (tester) async {
        for (final chrome in pills) {
          await pumpKit(
            tester,
            Center(child: chrome.build('home', noSelect)),
            preset: FormFactorPreset.tv,
            reduceMotion: true,
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await press(tester, 'R R R R');
          expect(focusedStopId(), 'nav.search', reason: chrome.name);
          expect(find.byType(SlideTransition), findsNothing);
          // The disc beside the bottom pill is a control, which grows x1.1 on a
          // TV; the rows of a pill never grow. Under Reduce Motion it is at once.
          expect(
            visualScale(tester, part('search')),
            chrome.name == 'bottom' ? 1.1 : 1.0,
            reason: chrome.name,
          );
          for (final scale in tester.widgetList<ScaleTransition>(
            find.byType(ScaleTransition),
          )) {
            expect(scale.scale.isAnimating, isFalse, reason: chrome.name);
          }
          for (final scale in tester.widgetList<AnimatedScale>(
            find.bySubtype<AnimatedScale>(),
          )) {
            expect(scale.duration, Duration.zero, reason: chrome.name);
          }
        }
      },
    );
    testWidgets(
      'a pointer moving over the items rebuilds the items it touches and nothing above them (perf R7)',
      (tester) async {
        final rebuilt = <Widget>[];
        debugOnRebuildDirtyWidget = (element, builtOnce) =>
            rebuilt.add(element.widget);
        addTearDown(() => debugOnRebuildDirtyWidget = null);
        await pumpKit(
          tester,
          Center(child: top(style: NfTopPillStyle.labelled)),
          preset: FormFactorPreset.desktop,
        );
        rebuilt.clear();
        await hover(tester, item('explore'));
        await hover(tester, item('library'));
        await hover(tester, find.text('Settings'));
        final controls = rebuilt
            .whereType<NfInteractive>()
            .map((control) => control.stopId)
            .toSet();
        expect(controls, isNotEmpty); // the hook does see a rebuild
        expect(
          controls.difference({'nav.explore', 'nav.library', 'nav.settings'}),
          isEmpty,
        );
        expect(
          rebuilt.where(
            (w) =>
                w is NfTopPill ||
                w is NfPillSurface ||
                w is NfPillItems ||
                w is NfNavRow,
          ),
          isEmpty,
        );
      },
    );
    testWidgets(
      'every pill repaints in a layer of its own: a hover and the frames of a slide leave the page behind it alone',
      (tester) async {
        for (final chrome in pills) {
          final paints = [0];
          final current = ValueNotifier('home');
          addTearDown(current.dispose);
          await pumpKit(
            tester,
            Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(painter: _PaintCount(paints)),
                ),
                Center(
                  child: ValueListenableBuilder<String>(
                    valueListenable: current,
                    builder: (context, id, _) => chrome.build(id, noSelect),
                  ),
                ),
              ],
            ),
            preset: FormFactorPreset.desktop,
          );
          var before = paints[0];
          await hover(tester, item('explore'));
          await tester.pump(
            const Duration(milliseconds: 100),
          ); // short of the 500 ms a tooltip waits
          expect(paints[0], before, reason: '${chrome.name}: hover');
          current.value = 'settings';
          // The change lays the row out once, for the capsule is laid out at its
          // new item, and that may paint the page with it. The slide that follows
          // is a transform: it paints the pill's layer alone.
          await tester.pump();
          before = paints[0];
          await tester.pump(const Duration(milliseconds: 60));
          await tester.pump(const Duration(milliseconds: 60));
          await tester.pumpAndSettle();
          expect(paints[0], before, reason: '${chrome.name}: slide');
        }
      },
    );
  });

  group('compact', () {
    testWidgets('it shrinks and restores over 240 ms on the standard curve', (
      tester,
    ) async {
      final compact = ValueNotifier(false);
      addTearDown(compact.dispose);
      await pumpKit(
        tester,
        Center(
          child: ValueListenableBuilder<bool>(
            valueListenable: compact,
            builder: (context, small, _) => bottom(compact: small),
          ),
        ),
      );
      compact.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final eased = const NfMotion().standardCurve.transform(.25);
      expect([
        (232 - tester.getSize(pill).width) / (232 - 164),
        (60 - tester.getSize(pill).height) / (60 - 44),
        (60 - tester.getSize(searchDisc).width) / (60 - 44),
        (24 - tester.widget<Icon>(find.byIcon(NfIcons.home)).size!) / (24 - 20),
      ], everyElement(closeTo(eased, .001)));
      expectRect(
        tester.getRect(capsule('home')),
        tester.getRect(face('home')),
      ); // the capsule keeps to its item as it shrinks
      await tester.pumpAndSettle();
      expect(tester.getSize(pill), const Size(164, 44));
      compact.value = false;
      await tester.pumpAndSettle();
      expect(
        [
          tester.getSize(pill),
          tester.getSize(searchButton),
          tester.getSize(face('home')),
        ],
        [const Size(232, 60), const Size(60, 60), const Size(55, 48)],
      );
    });
    testWidgets(
      'Reduce Motion: the shrink is there in the frame it is asked for',
      (tester) async {
        final compact = ValueNotifier(false);
        addTearDown(compact.dispose);
        await pumpKit(
          tester,
          Center(
            child: ValueListenableBuilder<bool>(
              valueListenable: compact,
              builder: (context, small, _) => bottom(compact: small),
            ),
          ),
          reduceMotion: true,
        );
        compact.value = true;
        await tester.pump();
        expect(
          [
            tester.getSize(pill),
            tester.getSize(searchButton),
            tester.binding.hasScheduledFrame,
          ],
          [const Size(164, 44), const Size(48, 48), false],
        );
      },
    );
    testWidgets(
      'compact, the Search disc is 44 dp in a 48 dp touch box on a phone, and the pill\'s bottom edge stays where it was (1C Ruling 95)',
      (tester) async {
        tester.view.padding = const FakeViewPadding(bottom: 34 * 3);
        addTearDown(tester.view.resetPadding);
        final compact = ValueNotifier(false);
        addTearDown(compact.dispose);
        final picked = <String>[];
        await pumpKit(
          tester,
          Align(
            alignment: AlignmentDirectional.bottomCenter,
            child: ValueListenableBuilder<bool>(
              valueListenable: compact,
              builder: (context, small, _) =>
                  bottom(compact: small, onSelect: picked.add),
            ),
          ),
        );
        final edge = tester.getBottomLeft(pill).dy;
        expect(edge, 844 - 34);
        compact.value = true;
        await tester.pump();
        // Through the shrink the edge does not move: the box beside the pill is
        // taller than it for a while, and the row's padding gives way to it.
        for (final ms in [30, 30, 60, 60, 120]) {
          await tester.pump(Duration(milliseconds: ms));
          expect(
            tester.getBottomLeft(pill).dy,
            closeTo(edge, .001),
            reason: 'after $ms ms more',
          );
        }
        await tester.pumpAndSettle();
        expect(
          [
            tester.getSize(searchButton),
            tester.getSize(searchDisc),
            tester.getCenter(searchDisc),
            tester.getBottomLeft(pill).dy,
            tester.getBottomLeft(searchButton).dy,
          ],
          [
            const Size(48, 48),
            const Size(44, 44),
            tester.getCenter(searchButton),
            edge,
            edge + 2,
          ],
        );
        // A tap in the box, half a dp outside the disc, is a tap on Search.
        await tester.tapAt(
          tester.getCenter(searchButton) + const Offset(22.5, 0),
        );
        expect(picked, ['search']);
        compact.value = false;
        await tester.pumpAndSettle();
        expect(
          [tester.getBottomLeft(pill).dy, tester.getSize(searchButton)],
          [edge, const Size(60, 60)],
        );
      },
    );
    testWidgets(
      'compact, the gap that shows between the pill and the Search disc stays KC-NAV\'s 8 dp: the 48 dp box reaches into it (1C Ruling 104)',
      (tester) async {
        for (final (preset, compact) in [
          (FormFactorPreset.phonePortrait, true),
          (FormFactorPreset.phonePortrait, false),
          (FormFactorPreset.desktop, true),
        ]) {
          await pumpKit(
            tester,
            Center(child: bottom(compact: compact)),
            preset: preset,
          );
          final reason = '${preset.name} compact: $compact';
          expect(
            tester.getTopLeft(searchDisc).dx - tester.getTopRight(pill).dx,
            8,
            reason: reason,
          );
        }
      },
    );
    testWidgets(
      'a desktop and a TV give the compact Search disc no touch box: the control is the whole target there',
      (tester) async {
        for (final preset in [FormFactorPreset.desktop, FormFactorPreset.tv]) {
          await pumpKit(
            tester,
            Center(child: bottom(compact: true)),
            preset: preset,
          );
          expect(
            [tester.getSize(searchButton), tester.getSize(searchDisc)],
            [const Size(44, 44), const Size(44, 44)],
            reason: preset.name,
          );
        }
      },
    );
    testWidgets(
      'compact, the focus ring of the Search disc lies round the disc and not round its 48 dp box (1C Ruling 95)',
      (tester) async {
        final shot = GlobalKey();
        await pumpKit(
          tester,
          Center(
            child: RepaintBoundary(
              key: shot,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: bottom(compact: true),
              ),
            ),
          ),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await press(tester, 'R R R R');
        expect(focusedStopId(), 'nav.search');
        await tester.pump(const Duration(milliseconds: 300));
        final pixel = await pixelsOf(tester, shot);
        final middle =
            tester.getCenter(searchDisc) - tester.getTopLeft(find.byKey(shot));
        // The disc is 44 dp across: the ring's black band lies 0 to 2 dp beyond
        // its edge, and the white one 2 to 5 dp. Below the disc is room.
        final black = pixel(middle + const Offset(0, 22.5));
        expect([black.a, black.computeLuminance() < .02], [1.0, true]);
        expect(
          pixel(middle + const Offset(0, 25.5)).computeLuminance(),
          greaterThan(.8),
        );
      },
    );
  });

  group('hidden', () {
    testWidgets(
      'a hidden pill slides up and fades over 240 ms, takes no tap, no focus and no screen reader, and comes back the same way',
      (tester) async {
        final handle = tester.ensureSemantics();
        final hidden = ValueNotifier(false);
        addTearDown(hidden.dispose);
        final picked = <String>[];
        await pumpKit(
          tester,
          ValueListenableBuilder<bool>(
            valueListenable: hidden,
            builder: (context, away, _) => top(
              style: NfTopPillStyle.landscape,
              hidden: away,
              onSelect: picked.add,
            ),
          ),
          preset: FormFactorPreset.phoneLandscape,
        );
        FadeTransition fade() => tester.widget<FadeTransition>(
          find
              .descendant(
                of: find.byType(NfTopPill),
                matching: find.byType(FadeTransition),
              )
              .first,
        );
        final shown = tester.getTopLeft(pill);
        expect(
          [fade().opacity.value, reads(tester).contains('Explore')],
          [1, true],
        );
        hidden.value = true;
        await tester.pump(); // gone for a hand, a keyboard and a screen reader the moment it is asked, while it is still drawn
        await tester.tap(part('explore'), warnIfMissed: false);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        expect(
          [picked, focusedStopId(), reads(tester).contains('Explore')],
          [isEmpty, isNull, false],
        );
        await tester.pump(const Duration(milliseconds: 180)); // three quarters of the way out: the animation runs back from 1, and is at .25
        final eased = const NfMotion().standardCurve.transform(.25);
        expect(
          [
            fade().opacity.value,
            (shown.dy - tester.getTopLeft(pill).dy) / (1.75 * 52),
          ],
          [closeTo(eased, .001), closeTo(1 - eased, .001)],
        );
        await tester.pumpAndSettle();
        expect(
          [fade().opacity.value, tester.getTopLeft(pill)],
          [0, shown.translate(0, -1.75 * 52)],
        );
        hidden.value = false;
        await tester.pumpAndSettle();
        expect([fade().opacity.value, tester.getTopLeft(pill)], [1, shown]);
        await tester.tap(part('explore'));
        expect(picked, ['explore']);
        handle.dispose();
      },
    );
    testWidgets(
      'Reduce Motion: a hidden pill only fades, over its 240 ms, and stays where it is',
      (tester) async {
        final hidden = ValueNotifier(false);
        addTearDown(hidden.dispose);
        await pumpKit(
          tester,
          ValueListenableBuilder<bool>(
            valueListenable: hidden,
            builder: (context, away, _) =>
                top(style: NfTopPillStyle.landscape, hidden: away),
          ),
          preset: FormFactorPreset.phoneLandscape,
          reduceMotion: true,
        );
        FadeTransition fade() => tester.widget<FadeTransition>(
          find
              .descendant(
                of: find.byType(NfTopPill),
                matching: find.byType(FadeTransition),
              )
              .first,
        );
        final slides = find.descendant(
          of: find.byType(NfTopPill),
          matching: find.byType(SlideTransition),
        );
        final shown = tester.getTopLeft(pill);
        hidden.value = true;
        await tester.pump();
        // Remove animations is on, and the fade still takes its 240 ms: three
        // quarters of the way out, the animation runs back from 1 and is at .25.
        await tester.pump(const Duration(milliseconds: 180));
        final eased = const NfMotion().standardCurve.transform(.25);
        expect(
          [fade().opacity.value, tester.getTopLeft(pill), slides],
          [closeTo(eased, .001), shown, findsNothing],
        );
        await tester.pumpAndSettle();
        expect(
          [fade().opacity.value, tester.getTopLeft(pill), slides],
          [0, shown, findsNothing],
        );
        hidden.value = false;
        await tester.pumpAndSettle();
        expect(
          [fade().opacity.value, tester.getTopLeft(pill), slides],
          [1, shown, findsNothing],
        );
      },
    );
    testWidgets(
      'turning Reduce Motion on or off keeps the top pill\'s tree: focus stays on its item, and the item\'s state is kept',
      (tester) async {
        await pumpKit(
          tester,
          Center(child: top(style: NfTopPillStyle.landscape)),
          preset: FormFactorPreset.phoneLandscape,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        expect(focusedStopId(), 'nav.home');
        final control = find.widgetWithIcon(NfInteractive, NfIcons.home);
        final state = tester.state(control);
        for (final on in [true, false]) {
          setReduceMotion(tester, on);
          await tester.pump();
          final reason = 'Reduce Motion $on';
          expect(reduceMotionOf(tester.element(control)), on, reason: reason);
          expect(focusedStopId(), 'nav.home', reason: reason);
          expect(
            identical(tester.state(control), state),
            isTrue,
            reason: reason,
          );
          if (on) {
            expect(
              find.descendant(
                of: find.byType(NfTopPill),
                matching: find.byType(SlideTransition),
              ),
              findsNothing,
              reason: reason,
            );
          }
        }
      },
    );
  });

  group('tooltips', () {
    testWidgets(
      'a pill with no labels names its items by tooltip, Search too: a long press on a phone, and the tooltip is not read as a second name',
      (tester) async {
        final handle = tester.ensureSemantics();
        await pumpKit(tester, Center(child: bottom()));
        await tester.longPress(item('library'));
        await tester.pump();
        expect(
          [
            find.text('Library').evaluate().length,
            find.bySemanticsLabel('Library').evaluate().length,
          ],
          [1, 1],
        );
        await tester.pump(const Duration(seconds: 3)); // it goes by itself
        await tester.pumpAndSettle();
        await tester.longPress(searchButton);
        await tester.pump();
        expect(find.text('Search'), findsOneWidget);
        handle.dispose();
      },
    );
    testWidgets('a labelled pill has no tooltips: its labels name its items', (
      tester,
    ) async {
      await pumpKit(
        tester,
        Center(child: top(style: NfTopPillStyle.labelled)),
        preset: FormFactorPreset.desktop,
      );
      await hover(tester, item('library'));
      await tester.pump(const Duration(milliseconds: 600));
      expect(
        find.text('Library'),
        findsOneWidget,
      ); // its own label, and no second beside it
    });
  });

  group('focus', () {
    testWidgets(
      'Tab enters the pill on the current item once, the next Tab leaves it, and Shift+Tab comes back to the same one',
      (tester) async {
        for (final chrome in pills) {
          await pumpKit(
            tester,
            Column(
              children: [
                Center(child: chrome.build('library', noSelect)),
                Center(
                  child: NfInteractive(
                    kind: NfInteractionKind.control,
                    stopId: 'after',
                    onTap: () {},
                    builder: (context, state) =>
                        const SizedBox(width: 80, height: 40),
                  ),
                ),
              ],
            ),
            preset: chrome.preset,
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          expect(focusedStopId(), 'nav.library', reason: chrome.name);
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          expect(focusedStopId(), 'after', reason: chrome.name);
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          expect(focusedStopId(), 'nav.library', reason: chrome.name);
        }
      },
    );
    testWidgets(
      'the arrows walk the items and then Search, stay at the ends, and in right-to-left the left arrow goes on',
      (tester) async {
        for (final chrome in pills) {
          for (final direction in TextDirection.values) {
            final forward = direction == TextDirection.ltr ? 'R' : 'L';
            final back = direction == TextDirection.ltr ? 'L' : 'R';
            await pumpKit(
              tester,
              Center(child: chrome.build('home', noSelect)),
              preset: chrome.preset,
              direction: direction,
            );
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            final walked = <String?>[focusedStopId()];
            for (var i = 0; i < 5; i++) {
              await press(tester, forward);
              walked.add(focusedStopId());
            }
            expect(walked, [
              'nav.home',
              'nav.explore',
              'nav.library',
              'nav.settings',
              'nav.search',
              'nav.search',
            ], reason: '${chrome.name} ${direction.name}');
            await press(tester, back);
            expect(
              focusedStopId(),
              'nav.settings',
              reason: '${chrome.name} ${direction.name}',
            );
          }
        }
      },
    );
    testWidgets(
      "an item that joins in the middle takes its place in the arrows' order",
      (tester) async {
        final list = ValueNotifier<List<NfNavItem>>([items[0], items[2]]);
        addTearDown(list.dispose);
        await pumpKit(
          tester,
          Center(
            child: ValueListenableBuilder<List<NfNavItem>>(
              valueListenable: list,
              builder: (context, current, _) => bottom(list: current),
            ),
          ),
        );
        list.value = [items[0], items[1], items[2]];
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        final walked = <String?>[focusedStopId()];
        for (var i = 0; i < 2; i++) {
          await press(tester, 'R');
          walked.add(focusedStopId());
        }
        expect(walked, ['nav.home', 'nav.explore', 'nav.library']);
      },
    );
    testWidgets(
      'Search is the stop nav.search, and Tab lands on it while it is the current one',
      (tester) async {
        for (final chrome in pills) {
          await pumpKit(
            tester,
            Center(child: chrome.build('search', noSelect)),
            preset: chrome.preset,
          );
          expect(
            [
              for (final control in tester.widgetList<NfInteractive>(
                find.byType(NfInteractive),
              ))
                control.stopId,
            ],
            [for (final id in allIds) 'nav.$id'],
            reason: chrome.name,
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          expect(focusedStopId(), 'nav.search', reason: chrome.name);
        }
      },
    );
    testWidgets(
      'an item\'s focus node is the one its caller gave it, and the pill does not dispose it',
      (tester) async {
        final node = FocusNode();
        addTearDown(node.dispose);
        final mine = [
          items[0],
          NfNavItem(
            id: 'explore',
            icon: NfIcons.explore,
            label: 'Explore',
            focusNode: node,
          ),
          ...items.skip(2),
        ];
        await pumpKit(tester, Center(child: bottom(list: mine)));
        node.requestFocus();
        await tester.pump();
        expect(
          [focusedStopId(), FocusStop.idOf(node)],
          ['nav.explore', 'nav.explore'],
        );
        await pumpKit(tester, const SizedBox());
        expect(
          ChangeNotifier.debugAssertNotDisposed(node),
          isTrue,
        ); // the pill let it go and did not dispose it
      },
    );
    testWidgets(
      'keyboard focus rings the items inside their edge, and the separate Search disc outside its own',
      (tester) async {
        NfRingPlacement ring(Finder host) => tester
            .widget<NfFocusRing>(
              find.descendant(of: host, matching: find.byType(NfFocusRing)),
            )
            .placement;
        await pumpKit(tester, Center(child: bottom()));
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(
          [
            focusedStopId(),
            ringVisible(tester, item('home')),
            ring(item('home')),
          ],
          ['nav.home', true, NfRingPlacement.inset],
        );
        await press(tester, 'R R R R');
        expect(
          [
            focusedStopId(),
            ringVisible(tester, searchButton),
            ring(searchButton),
            ringVisible(tester, item('home')),
          ],
          ['nav.search', true, NfRingPlacement.outside, false],
        );
        await pumpKit(
          tester,
          Center(child: top()),
          preset: FormFactorPreset.tabletLandscape,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await press(tester, 'R R R R');
        expect(
          [
            focusedStopId(),
            ringVisible(tester, searchButton),
            ring(searchButton),
          ],
          ['nav.search', true, NfRingPlacement.inset],
        );
      },
    );
  });

  group('text size', () {
    testWidgets(
      'at 200 % a labelled pill grows with its labels and overflows nothing, and the icon pills do not change',
      (tester) async {
        await pumpKit(
          tester,
          Center(child: top(style: NfTopPillStyle.labelled)),
          preset: FormFactorPreset.desktop,
        );
        final normal = tester.getSize(pill);
        await pumpKit(
          tester,
          Center(child: top(style: NfTopPillStyle.labelled)),
          preset: FormFactorPreset.desktop,
          textScale: 2,
        );
        expect(
          [
            tester.takeException(),
            tester.getSize(pill).height,
            tester.getSize(face('home')).height,
            tester.getSize(pill).width > normal.width,
          ],
          [null, 56, 44, true],
        );
        for (final chrome in pills.where((p) => p.name != 'labelled')) {
          await pumpKit(
            tester,
            Center(child: chrome.build('home', noSelect)),
            preset: chrome.preset,
          );
          final size = tester.getSize(pill);
          await pumpKit(
            tester,
            Center(child: chrome.build('home', noSelect)),
            preset: chrome.preset,
            textScale: 2,
          );
          expect(
            [tester.takeException(), tester.getSize(pill)],
            [null, size],
            reason: chrome.name,
          );
        }
      },
    );
  });

  group('NfNavItem', () {
    test('its glyph is the selected icon only while it is the current item, and its name is the badge\'s while the dot shows', () {
      const plain = NfNavItem(id: 'a', icon: NfIcons.home, label: 'A');
      const marked = NfNavItem(
        id: 'b',
        icon: NfIcons.home,
        selectedIcon: NfIcons.film,
        label: 'B',
        badge: NfNavBadge(semanticLabel: 'B, needs attention'),
      );
      expect(
        [
          plain.glyph(current: true),
          plain.glyph(current: false),
          marked.glyph(current: true),
          marked.glyph(current: false),
          plain.semanticLabel,
          marked.semanticLabel,
        ],
        [
          NfIcons.home,
          NfIcons.home,
          NfIcons.film,
          NfIcons.home,
          'A',
          'B, needs attention',
        ],
      );
    });
  });

  group('NfNavRow', () {
    const capsuleKey = ValueKey('capsule');
    const sizes = [Size(30, 40), Size(50, 24), Size(20, 40)];
    Widget row({
      TextDirection direction = TextDirection.ltr,
      int? selected,
      Animation<double> slide = kAlwaysCompleteAnimation,
      Widget? capsule,
    }) => NfNavRow(
      textDirection: direction,
      gap: 3,
      selected: selected,
      slide: slide,
      capsule:
          capsule ??
          const DecoratedBox(
            key: capsuleKey,
            decoration: BoxDecoration(color: Color(0xFF445566)),
          ),
      nodes: [
        for (var i = 0; i < sizes.length; i++)
          SizedBox(
            key: ValueKey('n$i'),
            width: sizes[i].width,
            height: sizes[i].height,
          ),
      ],
    );
    Finder node(int i) => find.byKey(ValueKey('n$i'));

    testWidgets(
      'it lays its nodes out from the start, a gap apart and centred across, as a Row does, and mirrors them in right-to-left',
      (tester) async {
        for (final direction in TextDirection.values) {
          await pumpKit(
            tester,
            Center(child: row(selected: 1, direction: direction)),
            direction: direction,
          );
          final box = tester.getRect(find.byType(NfNavRow));
          final offsets = [
            for (var i = 0; i < 3; i++)
              tester.getTopLeft(node(i)) - box.topLeft,
          ];
          expect(
            [box.size, offsets],
            [
              const Size(106, 40),
              direction == TextDirection.ltr
                  ? const [Offset(0, 0), Offset(33, 8), Offset(86, 0)]
                  : const [Offset(76, 0), Offset(23, 8), Offset(0, 0)],
            ],
            reason: direction.name,
          );
          expectRect(
            tester.getRect(find.byKey(capsuleKey)),
            tester.getRect(node(1)),
            reason: direction.name,
          );
        }
      },
    );
    testWidgets(
      'a node that says how far its item lies in from its edges gets the capsule at the item, inside it, measured from the start in either direction; a new inset moves it at once (1C Ruling 94)',
      (tester) async {
        Widget slotted(
          EdgeInsetsDirectional inset, {
          required TextDirection direction,
        }) => NfNavRow(
          textDirection: direction,
          gap: 0,
          selected: 1,
          slide: kAlwaysCompleteAnimation,
          capsule: const DecoratedBox(
            key: capsuleKey,
            decoration: BoxDecoration(color: Color(0xFF445566)),
          ),
          nodes: [
            const SizedBox(key: ValueKey('n0'), width: 30, height: 40),
            NfNavSlot(
              inset: inset,
              child: const SizedBox(key: ValueKey('n1'), width: 50, height: 40),
            ),
            const SizedBox(key: ValueKey('n2'), width: 20, height: 40),
          ],
        );
        for (final direction in TextDirection.values) {
          final ltr = direction == TextDirection.ltr;
          final current = ValueNotifier(
            const EdgeInsetsDirectional.fromSTEB(5, 3, 2, 4),
          );
          addTearDown(current.dispose);
          await pumpKit(
            tester,
            Center(
              child: ValueListenableBuilder<EdgeInsetsDirectional>(
                valueListenable: current,
                builder: (context, inset, _) =>
                    slotted(inset, direction: direction),
              ),
            ),
            direction: direction,
          );
          for (final inset in const [
            EdgeInsetsDirectional.fromSTEB(5, 3, 2, 4),
            EdgeInsetsDirectional.fromSTEB(1, 0, 6, 8),
          ]) {
            current.value =
                inset; // the row is built as it was, with a new inset
            await tester.pump();
            final slot = tester.getRect(node(1));
            expectRect(
              tester.getRect(find.byKey(capsuleKey)),
              Rect.fromLTRB(
                slot.left + (ltr ? inset.start : inset.end),
                slot.top + inset.top,
                slot.right - (ltr ? inset.end : inset.start),
                slot.bottom - inset.bottom,
              ),
              reason: '${direction.name} $inset',
            );
          }
        }
      },
    );
    testWidgets(
      'a row given less room than its nodes ask for reports the overflow as a Row does, draws nothing past its edge, and one that fits reports nothing',
      (tester) async {
        final handle = tester.ensureSemantics();
        final shot = GlobalKey();
        Widget crowded(double width) => Align(
          alignment: Alignment.topLeft,
          child: RepaintBoundary(
            key: shot,
            child: SizedBox(
              width: 110,
              height: 40,
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: width,
                  child: NfNavRow(
                    textDirection: TextDirection.ltr,
                    gap: 3,
                    selected: null,
                    slide: kAlwaysCompleteAnimation,
                    capsule: const SizedBox.shrink(),
                    nodes: [
                      for (var i = 0; i < sizes.length; i++)
                        Semantics(
                          label: 'n$i',
                          container: true,
                          child: SizedBox(
                            width: sizes[i].width,
                            height: sizes[i].height,
                            child: const ColoredBox(color: Color(0xFF3366CC)),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await pumpKit(tester, crowded(106));
        expect(tester.takeException(), isNull);
        await pumpKit(tester, crowded(60));
        expect(
          '${tester.takeException()}',
          contains('RenderNfNavRow overflowed by 46'),
        );
        final pixel = await pixelsOf(tester, shot);
        const blue = Color(0xFF3366CC);
        // Inside the row's 60 dp the first nodes are drawn, and past them the
        // second one, which reaches 83 dp, is cut.
        expect(
          [pixel(const Offset(45, 12)), pixel(const Offset(75, 12))],
          [blue, isNot(blue)],
        );
        // What is cut is cut for a screen reader too: the second node reaches
        // as far as the row does, and the third is not there to be read.
        expect(
          [
            tester.getSemantics(find.bySemanticsLabel('n1')).rect.width,
            tester.getSemantics(find.bySemanticsLabel('n2')).isInvisible,
          ],
          [27, true],
        );
        handle.dispose();
      },
    );
    testWidgets(
      'a capsule that needs a layer of its own keeps the one it has through the frames of a slide, and the row lets it go when it goes',
      (tester) async {
        final slide = AnimationController(vsync: tester, value: 1);
        addTearDown(slide.dispose);
        final selected = ValueNotifier<int?>(0);
        addTearDown(selected.dispose);
        await pumpKit(
          tester,
          Center(
            child: ValueListenableBuilder<int?>(
              valueListenable: selected,
              builder: (context, index, _) => row(
                selected: index,
                slide: slide,
                capsule: const RepaintBoundary(
                  child: DecoratedBox(
                    key: capsuleKey,
                    decoration: BoxDecoration(color: Color(0xFF445566)),
                  ),
                ),
              ),
            ),
          ),
        );
        final others = tester.layers.whereType<TransformLayer>().toSet();
        selected.value = 1;
        slide.value = 0;
        await tester.pump();
        slide.value = .3;
        await tester.pump();
        // The capsule is carried by a transform layer of the row's.
        final mine = tester.layers
            .whereType<TransformLayer>()
            .toSet()
            .difference(others);
        expect(mine, hasLength(1));
        slide.value = .6;
        await tester.pump();
        expect(
          tester.layers.whereType<TransformLayer>().toSet().difference(others),
          mine,
        ); // the one it had, and not a new one for each frame
        await pumpKit(tester, const SizedBox());
        expect(
          mine.single.debugDisposed,
          isTrue,
        ); // the row lets it go when it goes
      },
    );
    testWidgets(
      'a capsule with nothing to mark, or past the last node, has no size',
      (tester) async {
        for (final selected in [null, 3]) {
          await pumpKit(tester, Center(child: row(selected: selected)));
          expect(
            tester.getSize(find.byKey(capsuleKey)),
            Size.zero,
            reason: '$selected',
          );
        }
      },
    );
    testWidgets(
      'the capsule takes no tap and says nothing to a screen reader',
      (tester) async {
        final handle = tester.ensureSemantics();
        var taps = 0;
        await pumpKit(
          tester,
          Center(
            child: row(
              selected: 1,
              capsule: Semantics(
                label: 'capsule',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => taps++,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        );
        await tester.tapAt(
          tester.getCenter(node(1)),
        ); // the nodes are bare boxes, so a hit would land on the capsule
        expect(
          [taps, find.bySemanticsLabel('capsule').evaluate().length],
          [0, 0],
        );
        handle.dispose();
      },
    );
    testWidgets(
      'its intrinsic sizes and its dry layout agree with its layout',
      (tester) async {
        await pumpKit(tester, Center(child: row(selected: 1)));
        final box = tester.renderObject<RenderNfNavRow>(find.byType(NfNavRow));
        expect(
          [
            box.getMinIntrinsicWidth(40),
            box.getMaxIntrinsicWidth(40),
            box.getMinIntrinsicHeight(106),
            box.getMaxIntrinsicHeight(106),
            box.getDryLayout(box.constraints),
            box.getDryLayout(const BoxConstraints(maxWidth: 50)),
          ],
          [106, 106, 40, 40, box.size, const Size(50, 40)],
        );
      },
    );
    testWidgets('the row of every real pill lays out dry as it lays out wet', (
      tester,
    ) async {
      for (final chrome in pills) {
        await pumpKit(
          tester,
          Center(child: chrome.build('home', noSelect)),
          preset: chrome.preset,
        );
        final box = tester.renderObject<RenderNfNavRow>(find.byType(NfNavRow));
        expect(
          box.getDryLayout(box.constraints),
          box.size,
          reason: chrome.name,
        );
      }
    });
    testWidgets(
      'a change of selection is carried by painting alone: the capsule is laid out at the new node and drawn on its way from the old one, taking its place and its size',
      (tester) async {
        final slide = AnimationController(vsync: tester, value: 1);
        addTearDown(slide.dispose);
        final selected = ValueNotifier<int?>(null);
        addTearDown(selected.dispose);
        await pumpKit(
          tester,
          Center(
            child: ValueListenableBuilder<int?>(
              valueListenable: selected,
              builder: (context, index, _) =>
                  row(selected: index, slide: slide),
            ),
          ),
        );
        selected.value = 0; // from nowhere: there at once
        await tester.pump();
        final first = tester.getRect(node(0));
        expectRect(paintedRect(tester, find.byKey(capsuleKey)), first);
        final second = tester.getRect(node(1));
        selected.value = 1;
        slide.value = 0;
        await tester.pump();
        expectRect(paintedRect(tester, find.byKey(capsuleKey)), first);
        slide.value = .5;
        await tester.pump();
        expectRect(
          paintedRect(tester, find.byKey(capsuleKey)),
          Rect.fromLTRB(
            (first.left + second.left) / 2,
            (first.top + second.top) / 2,
            (first.right + second.right) / 2,
            (first.bottom + second.bottom) / 2,
          ),
        );
        expect(
          tester.getSize(find.byKey(capsuleKey)),
          second.size,
        ); // laid out at the new node, the whole way
        slide.value = 1;
        await tester.pump();
        expectRect(paintedRect(tester, find.byKey(capsuleKey)), second);
      },
    );
    testWidgets(
      'it repaints with its slide, follows a new slide when it is given one, and lets go of the old',
      (tester) async {
        final one = AnimationController(vsync: tester, value: 1);
        final two = AnimationController(vsync: tester, value: 1);
        addTearDown(one.dispose);
        addTearDown(two.dispose);
        final slide = ValueNotifier<Animation<double>>(one);
        addTearDown(slide.dispose);
        await pumpKit(
          tester,
          Center(
            child: ValueListenableBuilder<Animation<double>>(
              valueListenable: slide,
              builder: (context, current, _) =>
                  row(selected: 0, slide: current),
            ),
          ),
        );
        await tester.pump();
        one.value = .5;
        expect(
          tester.binding.hasScheduledFrame,
          isTrue,
        ); // a tick asks for a repaint
        await tester.pump();
        slide.value = two;
        await tester.pump();
        await tester.pump();
        one.value = .2;
        expect(
          tester.binding.hasScheduledFrame,
          isFalse,
        ); // the old one no longer does
        two.value = .5;
        expect(tester.binding.hasScheduledFrame, isTrue);
      },
    );
  });

  // Plan 3E, Ruling 3E-43(a): the top pill's width before it is laid out, for
  // a page that keeps clear of it (Home's header in phone landscape).
  group('widthOf', () {
    // Destinations of a pill of [count], Search apart: plain words, the
    // labelled pill's labels, which a larger text scale widens.
    List<NfNavItem> destinations(int count) => [
      for (final (id, icon, label) in const [
        ('home', NfIcons.home, 'Home'),
        ('explore', NfIcons.explore, 'Explore'),
        ('library', NfIcons.library, 'Library'),
        ('settings', NfIcons.settings, 'Settings'),
        ('downloads', NfIcons.download, 'Downloads'),
      ].take(count))
        NfNavItem(id: id, icon: icon, label: label),
    ];

    testWidgets(
      'widthOf is the width the pill lays out to for its items: three and five, at 1× and 2× text, in each style and both directions',
      (tester) async {
        for (final (style, preset) in const [
          (NfTopPillStyle.icon, FormFactorPreset.tabletLandscape),
          (NfTopPillStyle.labelled, FormFactorPreset.desktop),
          (NfTopPillStyle.landscape, FormFactorPreset.phoneLandscape),
        ]) {
          for (final count in [3, 5]) {
            for (final textScale in [1.0, 2.0]) {
              for (final direction in TextDirection.values) {
                final list = destinations(count);
                await pumpKit(
                  tester,
                  Center(
                    child: top(list: list, style: style),
                  ),
                  preset: preset,
                  direction: direction,
                  textScale: textScale,
                );
                final reason =
                    '${style.name} $count items ×$textScale ${direction.name}';
                final width = NfTopPill.widthOf(
                  tester.element(find.byType(NfTopPill)),
                  items: list,
                  search: search,
                  style: style,
                );
                expect(tester.takeException(), isNull, reason: reason);
                expect(width, tester.getSize(pill).width, reason: reason);
                expect(
                  width,
                  tester.getSize(find.byType(NfTopPill)).width,
                  reason: reason,
                );
              }
            }
          }
        }
        // The labelled pill grows with its labels, so the scale reaches the
        // width; the icon pills' items are squares, which it doesn't. The
        // shell's five items, its four destinations and Search, are 231 dp
        // in an icon pill, as KC-NAV draws it.
        double at(NfTopPillStyle style, {int count = 5}) => NfTopPill.widthOf(
          tester.element(find.byType(NfTopPill)),
          items: destinations(count),
          search: search,
          style: style,
        );

        await pumpKit(
          tester,
          Center(child: top(list: destinations(5))),
          preset: FormFactorPreset.desktop,
        );
        final labelled = at(NfTopPillStyle.labelled);
        final icon = at(NfTopPillStyle.icon);
        expect(at(NfTopPillStyle.landscape, count: 4), 231);
        await pumpKit(
          tester,
          Center(child: top(list: destinations(5))),
          preset: FormFactorPreset.desktop,
          textScale: 2,
        );
        expect(at(NfTopPillStyle.labelled), greaterThan(labelled));
        expect(at(NfTopPillStyle.icon), icon);
        expect(at(NfTopPillStyle.landscape, count: 4), 231);
      },
    );

    testWidgets(
      'with bold text on, widthOf follows the labelled pill as its labels grow bold',
      (tester) async {
        final list = destinations(4);
        await pumpKit(
          tester,
          Center(
            child: top(list: list, style: NfTopPillStyle.labelled),
          ),
          preset: FormFactorPreset.desktop,
        );
        final plain = tester.getSize(pill).width;
        final now = tester.platformDispatcher.accessibilityFeatures;
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(
              boldText: true,
              disableAnimations: now.disableAnimations,
              reduceMotion: now.reduceMotion,
            );
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        await tester.pump();
        final bold = tester.getSize(pill).width;
        expect(bold, greaterThan(plain));
        expect(
          NfTopPill.widthOf(
            tester.element(find.byType(NfTopPill)),
            items: list,
            search: search,
            style: NfTopPillStyle.labelled,
          ),
          bold,
        );
      },
    );
  });

  kitGolden('nf_pills', () => const _PillsSpecimen()); // bottom pill rest, compact, Search current, dot; icon, labelled and landscape top pills
}

/// Counts how often a page behind a pill is painted.
class _PaintCount extends CustomPainter {
  _PaintCount(this.count);

  final List<int> count;

  @override
  void paint(Canvas canvas, Size size) => count[0]++;

  @override
  bool shouldRepaint(_PaintCount oldDelegate) => false;
}

/// What the golden draws: the bottom pill at rest, compact, with Search current
/// and with a dot on the current item; then the icon, the labelled and the
/// landscape top pills. Scaled down to fit a narrow window.
class _PillsSpecimen extends StatelessWidget {
  const _PillsSpecimen();

  static const _plain = [
    NfNavItem(id: 'home', icon: NfIcons.home, label: 'Home'),
    NfNavItem(id: 'explore', icon: NfIcons.explore, label: 'Explore'),
    NfNavItem(id: 'library', icon: NfIcons.library, label: 'Library'),
    NfNavItem(id: 'settings', icon: NfIcons.settings, label: 'Settings'),
  ];

  @override
  Widget build(BuildContext context) => const FittedBox(
    fit: BoxFit.scaleDown,
    child: Padding(
      padding: EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 20,
        children: [
          NfBottomPill(
            items: _plain,
            currentId: 'home',
            onSelect: noSelect,
            search: search,
          ),
          NfBottomPill(
            items: _plain,
            currentId: 'explore',
            onSelect: noSelect,
            search: search,
            compact: true,
          ),
          NfBottomPill(
            items: _plain,
            currentId: 'search',
            onSelect: noSelect,
            search: search,
          ),
          NfBottomPill(
            items: items,
            currentId: 'settings',
            onSelect: noSelect,
            search: search,
          ),
          NfTopPill(
            items: items,
            currentId: 'library',
            onSelect: noSelect,
            search: search,
          ),
          NfTopPill(
            items: items,
            currentId: 'explore',
            onSelect: noSelect,
            search: search,
            style: NfTopPillStyle.labelled,
          ),
          NfTopPill(
            items: _plain,
            currentId: 'search',
            onSelect: noSelect,
            search: search,
            style: NfTopPillStyle.landscape,
          ),
        ],
      ),
    ),
  );
}
