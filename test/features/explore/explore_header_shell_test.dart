// Explore's header on a tablet and a desktop inside the app's shell (the owner,
// 26 and 27 December 2026): Search, Filters and the source in a pill of the page's
// own at the end of the line of the shell's pill, as Home has Refresh and its
// provider there. Over the real router
// (pumpRouterApp), so the shell's pill and its wordmark are the ones a person
// sees, in the windows from the narrowest tablet's to a wide desktop's, left to
// right and right to left, at 100 and 200 % text.
//
// Where each control stands in its line, the chips' rules and the focus are
// explore_header_test's; what both pages' pills do as the page scrolls, and how far
// they keep from the shell's, test/app/shell/page_pills_test.dart's.
//
// Every title, genre and id is made up.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncData;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfInputChip, NfPagePill, NfPopoverSurface, NfTopPill;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, findStop;
import 'package:skystream/common/home/home_choice.dart' show HomeChosen;
import 'package:skystream/common/home/home_providers.dart' show HomeProviders;
import 'package:skystream/common/metadata/explore_feed.dart'
    show exploreFeedProvider;
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/explore/presentation/explore_header.dart';
import 'package:skystream/features/home/presentation/home_header.dart';

import '../../common/home/support/home_fakes.dart' show alphaBase;
import '../../support/app_golden.dart';
import '../../support/pump_router_app.dart';
import '../../support/shell_wordmark.dart';
import '../home/support/home_screen_fakes.dart';
import 'support/explore_fakes.dart';
import 'support/explore_header_stack.dart';

/// A genre, a year and a rating.
const _filters = ExploreFilters(
  genre: ExploreGenre('28', 'Made-up Action'),
  year: 2020,
  rating: 7,
);

/// The windows: a tablet's and a desktop's.
const _tablets = (
  FormFactorPreset.tabletPortrait,
  [Size(600, 960), Size(744, 1133), Size(834, 1194), Size(1194, 834)],
);
const _desktops = (
  FormFactorPreset.desktop,
  [
    Size(1024, 768),
    Size(1200, 800),
    Size(1280, 720),
    Size(1440, 900),
    Size(1920, 1080),
    Size(2560, 1440),
  ],
);

/// Pumps the app at Home, `Alpha` chosen and its rows shown, over an Explore that
/// shows films under [filters].
Future<RouterHarness> _pump(
  WidgetTester tester, {
  required FormFactorPreset preset,
  TextDirection direction = TextDirection.ltr,
  ExploreFilters filters = const ExploreFilters(),
  String location = '/home',
}) async {
  final app = await pumpRouterApp(
    tester,
    preset: preset,
    textDirection: direction,
    location: location,
    overrides: [
      for (final override in homeScreenOverrides(
        choice: HomeChosen(alphaBase.id),
        view: const AsyncData(HomeProviders([alphaBase])),
        feed: rowsFeed(posters: false),
        continueWatching: const [],
      ))
        if (override.origin != appNavigatorProvider) override,
      exploreFeedProvider.overrideWith(
        () => FixedExploreFeed(
          exploreLive(
            language: 'fr-FR',
            tmdb: exploreModeFeed(
              ExploreMode.tmdb,
              filters: filters,
              hero: exploreTmdbHero(3),
              rows: {0: exploreTmdbRow(6)},
            ),
          ),
        ),
      ),
    ],
  );
  await tester.pumpAndSettle();
  return app;
}

/// Lays the app out in a window of [size] at [scale].
Future<void> _resize(
  WidgetTester tester,
  FormFactorPreset preset,
  Size size,
  double scale,
) async {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  tester.view.physicalSize = size * preset.devicePixelRatio;
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets("from Home to Explore the pill at the end of the shell's line "
      'stays where it is, and nothing of the header lies under the shell, over '
      "another control or over the hero's words", (tester) async {
    final lower = <String>{};
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final (preset, sizes) in const [_tablets, _desktops]) {
      for (final direction in TextDirection.values) {
        final ltr = direction == TextDirection.ltr;
        final app = await _pump(
          tester,
          preset: preset,
          direction: direction,
          filters: _filters,
        );
        for (final size in sizes) {
          for (final scale in [1.0, 2.0]) {
            final why =
                '${preset.device.name} ${size.width.round()}, '
                '${(scale * 100).round()} %, ${direction.name}';
            app.router.go('/home');
            await _resize(tester, preset, size, scale);
            expect(find.byType(HomeHeader), findsOneWidget, reason: why);
            final home = tester.getRect(find.byType(NfPagePill));

            app.router.go('/explore');
            await tester.pumpAndSettle();
            expect(find.byType(ExplorePillBand), findsOneWidget, reason: why);
            final source = tester.getRect(find.byType(NfPagePill));
            expect(
              ltr ? source.right : source.left,
              moreOrLessEquals(ltr ? home.right : home.left),
              reason: why,
            );
            if (source.top > home.top + .01) lower.add(why);
            expect(source.top, greaterThan(home.top - .01), reason: why);
            expect(source.height, home.height, reason: why);
            expect(tester.takeException(), isNull, reason: why);

            final parts = {
              'Search': tester.getRect(findStop('explore-search')),
              'Filters': tester.getRect(findStop('explore-filters')),
              'the source': tester.getRect(findStop('explore-source')),
              // The chips' line runs on past the window.
              'the first chip': tester.getRect(find.byType(NfInputChip).first),
              if (find.byKey(const ValueKey<String>('nf.hero.title'))
                  case final title when title.evaluate().isNotEmpty)
                "the hero's title": tester.getRect(title),
              "the shell's pill": tester.getRect(find.byType(NfTopPill)),
              if (shellWordmarkOf(tester) case final mark?)
                "the shell's wordmark": mark.box,
            };
            final window = Offset.zero & size;
            final names = parts.keys.toList();
            for (final (i, name) in names.indexed) {
              final box = parts[name]!;
              expect(
                window.expandToInclude(box.deflate(.01)),
                window,
                reason: '$why: $name at $box lies in the window',
              );
              for (final other in names.skip(i + 1)) {
                expect(
                  box.deflate(.1).overlaps(parts[other]!),
                  isFalse,
                  reason: '$why: $name at $box, $other at ${parts[other]}',
                );
              }
            }
          }
        }
      }
    }
    // Only where Explore's two signs leave the source none beside the shell's pill,
    // and Home's one does, does Explore's pill stand on the line under it.
    expect(lower, {
      for (final way in ['ltr', 'rtl'])
        for (final scale in ['100', '200']) 'tablet 600, $scale %, $way',
      'desktop 1200, 200 %, ltr',
    });
  });

  testWidgets("on a tablet and a desktop a chip with no filter moves nothing, "
      "and a filter's line moves the hero's words alone, clear of it", (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    for (final (preset, size) in const [
      (FormFactorPreset.tabletPortrait, Size(744, 1133)),
      (FormFactorPreset.tabletLandscape, Size(1024, 768)),
      (FormFactorPreset.desktop, Size(1440, 900)),
    ]) {
      final why = '${preset.device.name} ${size.width.round()}';
      // French alone is a chip on a phone, and no line here.
      await _pump(tester, preset: preset, location: '/explore');
      await _resize(tester, preset, size, 1);
      expect(find.byType(NfInputChip), findsNothing, reason: why);
      Rect card() => tester.getRect(findStop('explore-tmdb.0.0'));
      Rect header() => tester.getRect(find.byType(NfPagePill));
      final (atHeader, atCard) = (header(), card());

      await _pump(
        tester,
        preset: preset,
        location: '/explore',
        filters: _filters,
      );
      await _resize(tester, preset, size, 1);
      expect(find.byType(NfInputChip), findsNWidgets(4), reason: why);
      expect(header(), atHeader, reason: why);
      expect(card(), atCard, reason: why);
      final clear = tester.getRect(exploreControlAt('explore-chips.clear'));
      expect(
        tester.getRect(find.byKey(const ValueKey<String>('nf.hero.title'))).top,
        greaterThanOrEqualTo(clear.bottom),
        reason: why,
      );
    }
  });

  testWidgets('the source opens its picker under it, inside the window, at '
      'either end', (tester) async {
    addTearDown(tester.view.reset);
    for (final direction in TextDirection.values) {
      for (final (preset, size) in const [
        (FormFactorPreset.tabletPortrait, Size(744, 1133)),
        (FormFactorPreset.tabletPortrait, Size(834, 1194)),
        (FormFactorPreset.desktop, Size(1440, 900)),
      ]) {
        final why = '${size.width.round()}, ${direction.name}';
        await _pump(
          tester,
          preset: preset,
          direction: direction,
          location: '/explore',
        );
        await _resize(tester, preset, size, 1);
        final source = tester.getRect(findStop('explore-source'));
        await tester.tap(exploreControlAt('explore-source'));
        await tester.pumpAndSettle();
        final popover = tester.getRect(find.byType(NfPopoverSurface));
        expect(popover.top, greaterThanOrEqualTo(source.bottom), reason: why);
        expect(popover.overlaps(source.shift(const Offset(0, 60))), isTrue);
        expect(
          (Offset.zero & size).expandToInclude(popover),
          Offset.zero & size,
          reason: why,
        );
      }
    }
  });
}
