// The page's own pill beside the shell's (the owner, 27 December 2026): Home and Explore
// in the real shell, in every window with a pill at its top. The two never meet, the
// page's ends where the page's lines do, it stays as the page scrolls and what lies
// beside it is hit, Tab goes from the one to the other and on to the page, and on a phone
// held sideways they go and come together. And where the shell's stands on its line, so
// that Explore's source is whole.
//
// Every title, provider and id is made up.
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncData;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Tooltip;
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        NfIcons,
        NfPagePill,
        NfPillAway,
        NfTopPill,
        NfTopPillStyle;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, findStop, focusedStopId, press;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/home/home_choice.dart' show HomeChosen;
import 'package:skystream/common/home/home_feed.dart' show HomeFeedPhase;
import 'package:skystream/common/home/home_providers.dart'
    show HomeProvider, HomeProviders;
import 'package:skystream/common/metadata/explore_feed.dart'
    show exploreFeedProvider;
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/page_pill.dart';
import 'package:skystream/common/navigation/pill_line_end.dart';
import 'package:skystream/common/widgets/wordmark.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../features/explore/support/explore_fakes.dart';
import '../../features/home/support/home_screen_fakes.dart';
import '../../support/app_golden.dart';
import '../../support/pump_router_app.dart';

/// A provider with a name longer than any window leaves room for beside the shell's pill.
const _long = HomeProvider(
  id: 'skystream:dev.skystream.home.long',
  plugin: ExtensionId(ExtensionSystem.skystream, 'dev.skystream.home.long'),
  name: 'The made-up provider whose name goes on and on for all of a window',
  registration: '1',
  state: SearchableState.ready,
);

const _short = HomeProvider(
  id: 'skystream:dev.skystream.home.short',
  plugin: ExtensionId(ExtensionSystem.skystream, 'dev.skystream.home.short'),
  name: 'Nimbus',
  registration: '1',
  state: SearchableState.ready,
);

List<Override> _pages({
  HomeProvider provider = _short,
  FailureReason? failure,
  ExploreFilters filters = const ExploreFilters(),
}) => [
  for (final override in homeScreenOverrides(
    choice: HomeChosen(provider.id),
    view: AsyncData(HomeProviders([provider])),
    feed: rowsFeed(
      sections: 9,
      provider: provider,
      posters: false,
      phase: failure == null ? HomeFeedPhase.loaded : HomeFeedPhase.failed,
      failure: failure,
    ),
    continueWatching: const [],
  ))
    // The router harness gives its own.
    if (override.origin != appNavigatorProvider) override,
  exploreFeedProvider.overrideWith(
    () => FixedExploreFeed(
      exploreLive(
        tmdb: exploreModeFeed(
          ExploreMode.tmdb,
          filters: filters,
          hero: exploreTmdbHero(3),
          every: exploreTmdbRow(20),
        ),
      ),
    ),
  ),
];

const _desktop = FormFactorPreset.desktop;
const _sideways = FormFactorPreset.phoneLandscape;

final Finder _nav = find.descendant(
  of: find.byType(NfTopPill),
  matching: find.byKey(const ValueKey<String>('nf.pill')),
);
final Finder _page = find.descendant(
  of: find.byType(NfPagePill),
  matching: find.byKey(const ValueKey<String>('nf.pill')),
);

Future<RouterHarness> _pump(
  WidgetTester tester, {
  required FormFactorPreset preset,
  required Size size,
  required String location,
  double scale = 1,
  TextDirection direction = TextDirection.ltr,
  EdgeInsets padding = EdgeInsets.zero,
  List<Override>? overrides,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  final harness = await pumpRouterApp(
    tester,
    preset: preset,
    textDirection: direction,
    location: location,
    overrides: overrides ?? _pages(),
  );
  final ratio = tester.view.devicePixelRatio;
  final bars = FakeViewPadding(
    left: padding.left * ratio,
    top: padding.top * ratio,
    right: padding.right * ratio,
    bottom: padding.bottom * ratio,
  );
  tester.view
    ..physicalSize = size * ratio
    ..padding = bars
    ..viewPadding = bars;
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
  return harness;
}

/// The page's own scroll.
ScrollPosition _scroll(WidgetTester tester) =>
    Scrollable.of(tester.element(find.byType(PagePillBand))).position;

/// What is hit at [at], from the front.
bool _hitsPageUnder(WidgetTester tester, Offset at) {
  final band = tester.renderObject(find.byType(PagePillBand));
  return !tester.hitTestOnBinding(at).path.any((entry) {
    Object? node = entry.target;
    while (node is RenderObject) {
      if (identical(node, band)) return true;
      node = node.parent;
    }
    return false;
  });
}

void main() {
  setUpAll(loadAppTestFonts);

  tearDown(
    () => TestWidgetsFlutterBinding.instance.platformDispatcher
        .clearTextScaleFactorTestValue(),
  );

  testWidgets(
    "the page's pill never meets the shell's: from 760 to 3440 dp, on a tablet "
    'and on a phone held sideways, at 100 and 200 %, with a long name, both '
    "ways round; it ends where the page's lines do, and is as high as the other",
    (tester) async {
      addTearDown(tester.view.reset);
      for (final (preset, size, padding) in const [
        (_desktop, Size(760, 620), EdgeInsets.zero),
        (_desktop, Size(1000, 700), EdgeInsets.zero),
        (_desktop, Size(1200, 700), EdgeInsets.zero),
        (_desktop, Size(1280, 720), EdgeInsets.zero),
        (_desktop, Size(1728, 1000), EdgeInsets.zero),
        (_desktop, Size(3440, 1440), EdgeInsets.zero),
        (_desktop, Size(900, 460), EdgeInsets.zero),
        (
          FormFactorPreset.tabletPortrait,
          Size(744, 1133),
          EdgeInsets.only(top: 24),
        ),
        (
          FormFactorPreset.tabletLandscape,
          Size(1194, 834),
          EdgeInsets.only(top: 24),
        ),
        (
          FormFactorPreset.tabletLandscape,
          Size(1366, 1024),
          EdgeInsets.only(top: 24),
        ),
        (_sideways, Size(568, 320), EdgeInsets.zero),
        (_sideways, Size(640, 360), EdgeInsets.zero),
        (
          _sideways,
          Size(844, 390),
          EdgeInsets.only(left: 47, right: 47, bottom: 21),
        ),
        (_sideways, Size(915, 412), EdgeInsets.only(left: 30)),
      ]) {
        for (final (scale, direction) in const [
          (1.0, TextDirection.ltr),
          (1.0, TextDirection.rtl),
          (2.0, TextDirection.ltr),
          (2.0, TextDirection.rtl),
        ]) {
          for (final (location, provider) in const [
            ('/home', _short),
            ('/home', _long),
            ('/explore', _short),
          ]) {
            final why =
                '$location ${provider.name.length} letters, ${preset.name} '
                '${size.width}x${size.height} ×$scale ${direction.name}';
            await _pump(
              tester,
              preset: preset,
              size: size,
              location: location,
              scale: scale,
              direction: direction,
              padding: padding,
              overrides: _pages(
                provider: provider,
                filters: const ExploreFilters(year: 2020),
              ),
            );
            expect(tester.takeException(), isNull, reason: why);
            final nav = tester.getRect(_nav), page = tester.getRect(_page);
            final ltr = direction == TextDirection.ltr;
            final beside = page.top == nav.top;
            if (beside) {
              final air = ltr ? page.left - nav.right : nav.left - page.right;
              expect(
                air,
                greaterThanOrEqualTo((preset == _sideways ? 8 : 16) - .01),
                reason: '$why: the air between them',
              );
            } else {
              expect(page.top, greaterThanOrEqualTo(nav.bottom), reason: why);
            }
            // At 100 % it finds its place beside it but on the smallest phones.
            if (scale == 1 && size.width > 660) {
              expect(beside, isTrue, reason: why);
            }
            expect(page.height, nav.height, reason: why);
            final gutter = switch (preset) {
              _desktop => 48,
              _sideways => 20,
              _ => 32,
            };
            expect(
              ltr ? size.width - page.right : page.left,
              moreOrLessEquals(
                gutter + (ltr ? padding.right : padding.left),
                epsilon: .01,
              ),
              reason: '$why: it ends on the page\'s line',
            );
            expect(
              ltr ? page.left : size.width - page.right,
              greaterThanOrEqualTo(gutter - .01),
              reason: why,
            );
            expect(
              tester.widget<DecoratedBox>(_page).decoration,
              tester.widget<DecoratedBox>(_nav).decoration,
              reason: why,
            );
            // The name can be had whatever shows of it.
            if (provider == _long) {
              final whole = tester
                  .renderObjectList<RenderParagraph>(
                    find.descendant(of: _page, matching: find.byType(RichText)),
                  )
                  .any(
                    (text) =>
                        text.text.toPlainText() == _long.name &&
                        !text.didExceedMaxLines,
                  );
              expect(
                find.byWidgetPredicate(
                  (widget) => widget is Tooltip && widget.message == _long.name,
                ),
                whole ? findsNothing : findsOneWidget,
                reason: why,
              );
            }
          }
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );

  testWidgets(
    "on an upright tablet the shell's pill stands nearer to the app's name, "
    "so that Explore's source is whole beside it, both ways round, and is "
    'there on every tab',
    (tester) async {
      addTearDown(tester.view.reset);
      for (final size in const [
        Size(744, 1133),
        Size(820, 1180),
        Size(834, 1194),
      ]) {
        for (final direction in TextDirection.values) {
          // Arabic letters are wide squares here: they need more than the smallest
          // tablet has.
          if (size.width < 800 && direction == TextDirection.rtl) continue;
          final why = '${size.width} ${direction.name}';
          Future<void> open(String location) => _pump(
            tester,
            preset: FormFactorPreset.tabletPortrait,
            size: size,
            location: location,
            direction: direction,
            padding: const EdgeInsets.only(top: 24),
          );

          await open('/explore');
          final nav = tester.getRect(_nav), page = tester.getRect(_page);
          final l10n = AppLocalizations.of(tester.element(_page))!;
          final source = tester
              .renderObjectList<RenderParagraph>(
                find.descendant(of: _page, matching: find.byType(RichText)),
              )
              .singleWhere(
                (text) => text.text.toPlainText() == l10n.exploreSourceMovies,
                orElse: () => fail('$why: the source has no name'),
              );
          expect(source.didExceedMaxLines, isFalse, reason: why);
          // Its other names have the room too, so the pill needs none of them.
          for (final name in [l10n.anime, l10n.stremioAddons]) {
            expect(
              NfPagePill.namedWidthOf(
                tester.element(_page),
                actions: 2,
                name: name,
              ),
              lessThanOrEqualTo(
                PillLineEnd.of(tester.element(_page), actions: 2).most + .01,
              ),
              reason: '$why: $name',
            );
          }
          final ltr = direction == TextDirection.ltr;
          expect(page.top, nav.top, reason: why);
          expect(
            ltr ? page.left - nav.right : nav.left - page.right,
            greaterThanOrEqualTo(16 - .01),
            reason: why,
          );
          expect(
            ltr ? nav.center.dx : size.width - nav.center.dx,
            lessThan(size.width / 2),
            reason: why,
          );
          final name = find.byType(Wordmark);
          expect(tester.widget<Wordmark>(name).markOnly, isFalse, reason: why);
          final own = tester.getRect(name);
          expect(
            ltr ? nav.left - own.right : own.left - nav.right,
            greaterThanOrEqualTo(8 - .01),
            reason: why,
          );
          for (final other in ['/home', '/library', '/settings', '/search']) {
            await open(other);
            expect(tester.getRect(_nav), nav, reason: '$why $other');
          }
        }
      }
    },
  );

  testWidgets("the shell's pill goes along with a window that is dragged, and "
      'stands in the middle of a wide one', (tester) async {
    addTearDown(tester.view.reset);
    for (final preset in [_desktop, FormFactorPreset.tabletPortrait]) {
      (double, NfTopPillStyle)? before;
      for (var width = 610.0; width <= 1300; width += 10) {
        final size = Size(width, 900);
        if (before == null) {
          await _pump(tester, preset: preset, size: size, location: '/library');
        } else {
          tester.view.physicalSize = size * tester.view.devicePixelRatio;
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
        }
        final why = '${preset.name} $width';
        final style = tester.widget<NfTopPill>(find.byType(NfTopPill)).style;
        final middle = tester.getCenter(_nav).dx;
        if (before case (final last, final its) when its == style) {
          expect(middle - last, inInclusiveRange(-.01, 10.01), reason: why);
        }
        if (width >= 1280) {
          expect(
            middle,
            moreOrLessEquals(width / 2, epsilon: .01),
            reason: why,
          );
        }
        before = (middle, style);
      }
    }
  });

  testWidgets('it stays where it is as the page scrolls, over a state too, and '
      'what lies beside it is hit', (tester) async {
    addTearDown(tester.view.reset);
    for (final (preset, size) in const [
      (_desktop, Size(1280, 720)),
      (_desktop, Size(1728, 1000)),
      (FormFactorPreset.tabletLandscape, Size(1194, 834)),
    ]) {
      for (final location in ['/home', '/explore']) {
        final why = '$location ${size.width}';
        await _pump(tester, preset: preset, size: size, location: location);
        final at = tester.getRect(_page);
        final nav = tester.getRect(_nav);
        final scroll = _scroll(tester);
        expect(scroll.maxScrollExtent, greaterThan(900), reason: why);
        for (final offset in [0.0, 30.0, 400.0, 880.0, 0.0]) {
          scroll.jumpTo(offset);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.getRect(_page), at, reason: '$why at $offset');
          expect(tester.getRect(_nav), nav, reason: '$why at $offset');
          expect(
            tester
                .widget<NfPillAway>(
                  find.ancestor(of: _page, matching: find.byType(NfPillAway)),
                )
                .hidden,
            isFalse,
          );
          // Between the pills, right under it and at the window's edge.
          for (final beside in [
            Offset((at.left + nav.right) / 2, at.center.dy),
            Offset(at.right + 10, at.center.dy),
            Offset(at.center.dx, at.bottom + 3),
            Offset(at.center.dx, at.top - 3),
          ]) {
            expect(
              _hitsPageUnder(tester, beside),
              isTrue,
              reason: '$why at $offset: $beside',
            );
          }
          expect(
            _hitsPageUnder(tester, at.centerRight - const Offset(9, 0)),
            isFalse,
            reason: why,
          );
        }
      }
    }
  });

  testWidgets(
    "Tab goes from the shell's pill to the page's and on to the page, "
    'at the top and scrolled, and back the same way',
    (tester) async {
      addTearDown(tester.view.reset);
      for (final (preset, size) in const [
        (_desktop, Size(1280, 720)),
        (_desktop, Size(900, 460)),
      ]) {
        for (final (location, first, all) in const [
          (
            '/home',
            'home-refresh',
            ['home-refresh', 'home-search', 'home-pill'],
          ),
          (
            '/explore',
            'explore-search',
            ['explore-search', 'explore-filters', 'explore-source'],
          ),
        ]) {
          for (final offset in [0.0, 500.0]) {
            final why = '$location ${size.width} at $offset';
            await _pump(tester, preset: preset, size: size, location: location);
            final scroll = _scroll(tester);
            scroll.jumpTo(offset);
            await tester.pump();
            // A scroll up, of 24 dp or more, brings a sideways pill back.
            if (offset > 0) {
              scroll.jumpTo(offset - 30);
              await tester.pump(const Duration(milliseconds: 300));
            }
            final stood = scroll.pixels;
            Future<String?> tab({bool back = false}) async {
              if (back) await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
              await tester.sendKeyEvent(LogicalKeyboardKey.tab);
              if (back) await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
              await tester.pump();
              return focusedStopId();
            }

            for (final stop in all) {
              expect(await tab(), stop, reason: why);
            }
            expect(scroll.pixels, stood, reason: '$why: nothing scrolls');
            final next = await tab();
            expect(next, isNot(startsWith('nav.')), reason: why);
            expect(all, isNot(contains(next)), reason: why);
            expect(await tab(back: true), all.last, reason: why);
            for (final stop in all.reversed.skip(1)) {
              expect(await tab(back: true), stop, reason: why);
            }
            expect(focusedStopId(), first, reason: why);
            expect(
              await tab(back: true),
              'nav.${location.substring(1)}',
              reason: '$why: before it the shell\'s',
            );
            expect(await tab(), first, reason: '$why: and after that this one');
          }
        }
      }
    },
  );

  testWidgets(
    "Up goes from a card to its row's heading, out from under the page's "
    'pill, and on to the row above, and from the first of the page to the pill; '
    'Down from the pill comes to the status, then to the page',
    (tester) async {
      addTearDown(tester.view.reset);
      for (final (preset, size) in const [
        (_desktop, Size(1280, 720)),
        (_desktop, Size(900, 460)),
        (FormFactorPreset.tabletLandscape, Size(1194, 834)),
      ]) {
        for (final (location, pill, row) in const [
          ('/home', 'home-pill', 'home-row'),
          ('/explore', 'explore-search', 'explore-tmdb'),
        ]) {
          final why = '$location ${size.width}';
          await _pump(
            tester,
            preset: preset,
            size: size,
            location: location,
            overrides: _pages(failure: FailureReason.offline),
          );
          final scroll = _scroll(tester);
          final page = tester.element(find.byType(PagePillBand));
          void focus(String stop) => expect(
            FocusEngine.of(page).focusStop(FocusMemory.routeKeyOf(page), stop),
            isTrue,
            reason: '$why: $stop',
          );
          await tester.scrollUntilVisible(
            findStop('$row.3.0'),
            200,
            scrollable: find.byWidgetPredicate(
              (widget) => widget is Scrollable && widget.axis == Axis.vertical,
            ),
          );
          focus('$row.3.0');
          await tester.pumpAndSettle();
          // As a wheel leaves it: the card in view, its row's heading under the pill.
          final foot = tester.getRect(_page).bottom;
          scroll.jumpTo(
            scroll.pixels +
                tester.getTopLeft(findStop('$row.3.0')).dy -
                foot -
                12,
          );
          await tester.pump();
          // Its own heading comes first, out from under the pill.
          await press(tester, 'U');
          await tester.pumpAndSettle();
          expect(focusedStopId(), '$row.3.viewAll', reason: why);
          expect(
            tester.getRect(findStop('$row.3.viewAll')).top,
            greaterThanOrEqualTo(foot),
            reason: '$why: the heading in sight',
          );
          await press(tester, 'U');
          await tester.pumpAndSettle();
          expect(focusedStopId(), startsWith('$row.2.'), reason: why);

          // First the pill: a card that the list lets go of would take the page
          // with it.
          focus(pill);
          await tester.pump();
          scroll.jumpTo(0);
          await tester.pump();
          await press(tester, 'D');
          await tester.pumpAndSettle();
          // Under 480 dp high the status stands on the pill's own line, beside the
          // shell's, and not below the pill.
          if (location == '/home' && size.height >= 480) {
            expect(focusedStopId(), 'home-status-retry', reason: why);
            await press(tester, 'D');
            await tester.pumpAndSettle();
          }
          expect(
            focusedStopId(),
            startsWith('${location.substring(1)}-hero'),
            reason: why,
          );
          scroll.jumpTo(0);
          await tester.pump();
          await press(tester, 'U');
          await tester.pumpAndSettle();
          if (focusedStopId() == 'home-status-retry') await press(tester, 'U');
          expect(focusedStopId(), pill, reason: '$why: from the first');
          await press(tester, 'U');
          expect(
            focusedStopId(),
            'nav.${location.substring(1)}',
            reason: "$why: and from the page's pill",
          );
          await press(tester, 'D');
          expect(focusedStopId(), pill, reason: '$why: and back');
        }
      }
    },
  );

  testWidgets('on a phone held sideways both pills hide as the page goes down '
      'and come back as it goes up, and with them the status', (tester) async {
    addTearDown(tester.view.reset);
    for (final location in ['/home', '/explore']) {
      await _pump(
        tester,
        preset: _sideways,
        size: const Size(844, 390),
        location: location,
        overrides: _pages(failure: FailureReason.offline),
      );
      final away = find.descendant(
        of: find.byType(PagePillBand),
        matching: find.byType(NfPillAway),
      );
      expect(away, findsNWidgets(location == '/home' ? 2 : 1));
      final at = tester.getRect(_page), nav = tester.getRect(_nav);
      double shownOf(Finder pill) => tester
          .widget<FadeTransition>(
            find
                .ancestor(of: pill, matching: find.byType(FadeTransition))
                .first,
          )
          .opacity
          .value;
      Future<void> drag(double by) async {
        await tester.dragFrom(const Offset(422, 300), Offset(0, by));
        await tester.pump();
        // Halfway they are as far as each other.
        await tester.pump(const Duration(milliseconds: 120));
        expect(shownOf(_page), closeTo(shownOf(_nav), .001), reason: location);
        expect(
          tester.getRect(_page).top - at.top,
          closeTo(tester.getRect(_nav).top - nav.top, .01),
          reason: location,
        );
        await tester.pump(const Duration(seconds: 1));
      }

      await drag(-160);
      expect(shownOf(_page), 0, reason: location);
      for (final element in away.evaluate()) {
        expect((element.widget as NfPillAway).hidden, isTrue);
      }
      expect(_hitsPageUnder(tester, at.center), isTrue, reason: location);
      await drag(70);
      expect(shownOf(_page), 1, reason: location);
      expect(tester.getRect(_page), at, reason: location);
      expect(_scroll(tester).pixels, greaterThan(30), reason: location);
      expect(_hitsPageUnder(tester, at.center), isFalse, reason: location);
    }
  });

  testWidgets("Explore's source opens under the pill at its end, both ways "
      'round', (tester) async {
    addTearDown(tester.view.reset);
    for (final direction in TextDirection.values) {
      await _pump(
        tester,
        preset: _desktop,
        size: const Size(1280, 720),
        location: '/explore',
        direction: direction,
      );
      final pill = tester.getRect(_page);
      await tester.tap(
        find.descendant(of: _page, matching: find.byIcon(NfIcons.chevronDown)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final rows = find.byIcon(NfIcons.check);
      expect(rows, findsWidgets);
      final menu = tester.getRect(
        find.ancestor(of: rows.first, matching: find.byType(DecoratedBox)).last,
      );
      expect(menu.top, greaterThanOrEqualTo(pill.bottom));
      expect(
        direction == TextDirection.ltr
            ? (menu.right - pill.right).abs()
            : (menu.left - pill.left).abs(),
        lessThan(math.max(1, 12)),
        reason: '${direction.name}: $menu and $pill',
      );
    }
  });
}
