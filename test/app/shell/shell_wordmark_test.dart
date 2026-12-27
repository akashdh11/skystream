// Where the shell's wordmark stands beside a top pill, over the real pages
// (plan 3I, Task 3I-2): on the line of the pages' content, its middle on the
// pill's, whole, as its mark alone or not at all by the room the pill leaves,
// clear of everything a page puts there. When it shows is app_shell_chrome_test's,
// and that it reads on any picture is headers_over_art_test's.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncData;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfContext, NfTopPill;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/app/shell/app_shell.dart';
import 'package:skystream/app/shell/shell_wordmark.dart';
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/home/home_choice.dart' show HomeChosen;
import 'package:skystream/common/home/home_feed.dart' show HomeFeedPhase;
import 'package:skystream/common/home/home_providers.dart' show HomeProviders;
import 'package:skystream/common/metadata/explore_feed.dart'
    show exploreFeedProvider;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/widgets/wordmark.dart';

import '../../common/home/support/home_fakes.dart';
import '../../features/explore/support/explore_fakes.dart';
import '../../features/home/support/home_screen_fakes.dart';
import '../../support/app_golden.dart';
import '../../support/pump_router_app.dart';
import '../../support/shell_wordmark.dart';

const _sideways = FormFactorPreset.phoneLandscape;
const _tablet = FormFactorPreset.tabletLandscape;
const _desktop = FormFactorPreset.desktop;

/// Home over its rows and Explore over its films, each with a hero, Home's
/// status there when [status].
List<Override> _pages({bool status = false}) => [
  for (final override in homeScreenOverrides(
    choice: HomeChosen(alphaBase.id),
    view: const AsyncData(HomeProviders([alphaBase])),
    feed: rowsFeed(
      posters: false,
      phase: status ? HomeFeedPhase.failed : HomeFeedPhase.loaded,
      failure: status ? FailureReason.offline : null,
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
          hero: exploreTmdbHero(3),
          rows: {0: exploreTmdbRow(6)},
        ),
      ),
    ),
  ),
];

/// Pumps the app at Home in a window of [size] under a system bar of [bar] dp.
Future<RouterHarness> _pump(
  WidgetTester tester,
  FormFactorPreset preset,
  Size size, {
  double bar = 0,
  TextDirection direction = TextDirection.ltr,
  bool status = false,
}) async {
  final app = await pumpRouterApp(
    tester,
    preset: preset,
    textDirection: direction,
    overrides: _pages(status: status),
  );
  final top = FakeViewPadding(top: bar * preset.devicePixelRatio);
  tester.view
    ..physicalSize = size * preset.devicePixelRatio
    ..padding = top
    ..viewPadding = top;
  addTearDown(tester.view.reset);
  await tester.pumpAndSettle();
  return app;
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets(
    "on every tab it stands on the content's line and the pill's middle, whole, as its mark alone or not at all by the room, and clear of all there is",
    (tester) async {
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final forms = <String>{};
      for (final (preset, size, scale, direction) in const [
        (_desktop, Size(1440, 900), 1.0, TextDirection.ltr),
        (_desktop, Size(1200, 800), 1.0, TextDirection.rtl),
        (_desktop, Size(1200, 800), 2.0, TextDirection.ltr),
        (_tablet, Size(1024, 768), 1.0, TextDirection.ltr),
        (_tablet, Size(834, 1194), 2.0, TextDirection.rtl),
        (_tablet, Size(600, 960), 1.0, TextDirection.ltr),
        (_tablet, Size(600, 960), 2.0, TextDirection.rtl),
        (_sideways, Size(844, 390), 1.0, TextDirection.rtl),
        (_sideways, Size(844, 390), 2.0, TextDirection.ltr),
        (_sideways, Size(640, 360), 2.0, TextDirection.ltr),
        (_sideways, Size(500, 400), 1.0, TextDirection.ltr),
        (_sideways, Size(320, 400), 1.0, TextDirection.rtl),
      ]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        final app = await _pump(
          tester,
          preset,
          size,
          bar: 24,
          direction: direction,
        );
        for (final tab in AppDestination.values) {
          app.container.read(appNavigatorProvider).goTab(tab);
          await tester.pumpAndSettle();
          final why =
              '${tab.name}, ${size.width}x${size.height} at $scale, '
              '${direction.name}';
          expect(tester.takeException(), isNull, reason: why);

          final pill = tester.getRect(find.byType(NfTopPill));
          final context = tester.element(find.byType(ShellWordmark));
          final start = context.nf.spacing.gutter;
          final room = (size.width - pill.width) / 2 - 8 - start;
          final form = switch (room) {
            _ when room >= Wordmark.widthOf(context) => 'whole',
            >= Wordmark.markWidth => 'mark',
            _ => 'none',
          };
          forms.add(form);
          final mark = shellWordmarkOf(tester);
          if (form == 'none') {
            expect(mark, isNull, reason: why);
            continue;
          }
          expect(mark, isNotNull, reason: why);
          final (:box, :opacity, :markOnly) = mark!;
          // A split screen's Home has one of its own, under the pill.
          final homes = tab == AppDestination.home && size.width < 560;
          expect(opacity, homes ? 0 : 1, reason: why);
          expect(
            find.byType(Wordmark),
            findsNWidgets(homes ? 2 : 1),
            reason: why,
          );
          if (homes) continue;
          expect(markOnly, form == 'mark', reason: why);
          expect(
            direction == TextDirection.ltr ? box.left : size.width - box.right,
            start,
            reason: why,
          );
          expect(box.center.dy, moreOrLessEquals(pill.center.dy), reason: why);
          expect(box.overlaps(pill.inflate(7.9)), isFalse, reason: why);
          // Every control and every word, but what holds the wordmark whole, as
          // the hero's art.
          for (final element in [
            ...find.byKey(const ValueKey<String>('nf.surface')).evaluate(),
            ...find.byType(RichText).evaluate(),
          ]) {
            if (element.findAncestorWidgetOfExactType<Wordmark>() != null) {
              continue;
            }
            final at = tester.getRect(
              find.byElementPredicate((e) => e == element),
            );
            if (at.expandToInclude(box) == at) continue;
            expect(
              box.overlaps(at),
              isFalse,
              reason: '$why: ${element.widget}',
            );
          }
        }
      }
      expect(forms, {'whole', 'mark', 'none'});
    },
  );

  testWidgets('it begins as its mark, and then whole, in the first window with '
      'the room for it beside the pill, at 100 and 200 % text, both ways', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final begun = <String>{};
    for (final (preset, height, least, most) in const [
      // Each with one kind of pill: from 1200 dp its items have their labels.
      (_sideways, 400.0, 320.0, 900.0),
      (_tablet, 960.0, 600.0, 1199.0),
      (_desktop, 800.0, 1200.0, 1600.0),
    ]) {
      for (final scale in [1.0, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        for (final direction in TextDirection.values) {
          final app = await _pump(
            tester,
            preset,
            Size(most, height),
            direction: direction,
          );
          app.container
              .read(appNavigatorProvider)
              .goTab(AppDestination.library);
          await tester.pumpAndSettle();
          final pill = tester.getSize(find.byType(NfTopPill)).width;
          final context = tester.element(find.byType(ShellWordmark));
          final beside = 2 * (context.nf.spacing.gutter + 8) + pill;
          for (final (form, wide) in [
            ('mark', Wordmark.markWidth),
            ('whole', Wordmark.widthOf(context)),
          ]) {
            final first = (beside + 2 * wide).ceilToDouble();
            if (first - 2 < least || first > most) continue;
            for (final (width, here) in [(first, true), (first - 2, false)]) {
              tester.view.physicalSize =
                  Size(width, height) * preset.devicePixelRatio;
              await tester.pumpAndSettle();
              final mark = shellWordmarkOf(tester);
              final shown = switch (mark?.markOnly) {
                null => 'none',
                true => 'mark',
                false => 'whole',
              };
              expect(
                shown,
                here
                    ? form
                    : form == 'whole'
                    ? 'mark'
                    : 'none',
                reason: '$form, ${width}x$height at $scale, ${direction.name}',
              );
            }
            begun.add('$form at $scale');
          }
        }
      }
    }
    expect(begun, {
      for (final form in ['mark', 'whole'])
        for (final scale in [1.0, 2.0]) '$form at $scale',
    });
  });

  testWidgets('an upright phone and a TV have none of the shell', (
    tester,
  ) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktopNarrow,
      FormFactorPreset.tv,
    ]) {
      await pumpRouterApp(tester, preset: preset);
      expect(find.byType(AppShell), findsOneWidget);
      expect(find.byType(ShellWordmark), findsNothing, reason: preset.name);
    }
  });

  testWidgets("a sideways phone's status on Home has the place, and only on "
      'Home', (tester) async {
    final app = await _pump(
      tester,
      _sideways,
      const Size(844, 390),
      status: true,
    );
    double shown() => shellWordmarkOf(tester)!.opacity;
    expect(find.text('Retry'), findsOneWidget);
    expect(shown(), 0);
    app.container.read(appNavigatorProvider).goTab(AppDestination.library);
    await tester.pumpAndSettle();
    expect(shown(), 1);
    app.container.read(appNavigatorProvider).goTab(AppDestination.home);
    await tester.pump();
    expect(shown(), 0);
    await tester.pumpAndSettle();
    expect(shown(), 0);

    // Turned upright on a tablet's width, the status has a line of its own.
    tester.view.physicalSize =
        const Size(844, 1000) * _sideways.devicePixelRatio;
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    expect(shown(), 1);
  });
}
