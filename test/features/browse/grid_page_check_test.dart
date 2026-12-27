// Plan 3S (Task 3S-16): a grid that waits for a site's bot check offers Verify
// beside Retry, on its first page and on a later one, and goes on by itself
// once the check clears.
//
// - What shows, on a phone and at 320 dp and 200 % text.
// - By a remote, in both directions, with the check's own page over the grid as
//   the app shows it: a route of the app's navigator, which goes before the
//   clear is told.
//
// What the controller asks and when is grid_page_controller_test.dart's. The
// grid's source, the checks and the check's page are faked, and every address
// is made up.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show NfArtworkScope, NfButton, NfPosterCard, PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart' show DeviceFacts, ProviderSectionGrid;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        TestStop,
        expectFocus,
        findStop,
        focusedStopId,
        press;
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/browse/grid_sources.dart';
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/browse/browse.dart' show GridPage;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../common/home/support/home_fakes.dart' show FakeHostChecks;
import '../../support/app_golden.dart';
import '../../support/grid_fakes.dart';
import '../../support/silent_cache_manager.dart';
import '../developer/support/fakes.dart' show FakeNavigator;
import '../home/support/home_screen_fakes.dart' show homePhoneFacts, tvLowFacts;

const _site = 'site.test';
const _waits = GridFetchFailed(FailureReason.needsCheck, host: _site);
const _en = Locale('en');
const _ar = Locale('ar');

const _filters = [
  GridFilter(id: 'drama', label: 'Drama'),
  GridFilter(id: 'comedy', label: 'Comedy'),
];

final class _Page {
  _Page(this.tester, this.source, this.locale);

  final WidgetTester tester;
  final FakeGridSource source;
  final Locale locale;
  final checks = FakeHostChecks();

  /// The press toward the page's end, and the one toward its start.
  String get end => locale == _ar ? 'L' : 'R';
  String get start => locale == _ar ? 'R' : 'L';

  double get offset => tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position
      .pixels;

  /// The site's check is in [state] from now on, and that is told.
  void file(HostCheckState state) {
    final at = DateTime(2026, 12, 23, 9);
    checks.checks
      ..clear()
      ..add(HostCheck(host: _site, state: state, since: at, metAt: at));
    checks.emit();
  }

  /// How long after its page has gone a check that was passed clears.
  Duration clearsAfter = Duration.zero;

  /// Verify opens the check's page, whose one stop is `check`. Closed as passed
  /// it tells of the clear [clearsAfter] it has gone, as the app's solver does,
  /// which looks at the site first.
  void opensCheck() {
    checks.verifyAnswer = (_) async {
      file(HostCheckState.opening);
      final passed = await showDialog<bool>(
        context: tester.element(find.byType(GridPage)),
        builder: (_) => const Center(child: TestStop('check', autofocus: true)),
      );
      if (clearsAfter > Duration.zero) await Future<void>.delayed(clearsAfter);
      file(passed! ? HostCheckState.cleared : HostCheckState.needsPerson);
      return passed;
    };
  }

  /// The check's page goes: the person has [passed] it, or closed it.
  Future<void> closeCheck({required bool passed}) async {
    Navigator.of(
      tester.element(find.byType(GridPage)),
      rootNavigator: true,
    ).pop(passed);
    await settle();
  }

  Future<void> settle() async {
    await settleGridPage(tester);
    await settleGridPage(tester);
  }

  Future<void> go(String keys, String stop) async {
    await press(tester, keys);
    await settle();
    expect(focusedStopId(), stop, reason: '$locale, $keys');
  }

  Future<void> tap(String label) async {
    await tester.tap(find.widgetWithText(NfButton, label));
    await settle();
  }

  Future<void> answer(int count, {int from = 0, bool more = false}) async {
    source.fetches.last.answer(gridItems(count, from: from), more: more);
    await settle();
  }

  Future<void> fail(GridFetchFailed failure) async {
    source.fetches.last.fail(failure);
    await settle();
  }

  /// What was asked for, in order: each page, and how many items before it.
  List<(int, int)> get asked => [
    for (final request in source.requests) (request.page, request.loaded),
  ];
}

Future<_Page> _pump(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  DeviceFacts facts = homePhoneFacts,
  Locale locale = _en,
  List<GridFilter> filters = const [],
}) async {
  final page = _Page(tester, FakeGridSource(filters: filters), locale)
    ..file(HostCheckState.needsPerson)
    ..opensCheck();
  await pumpAppScreen(
    tester,
    NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: SilentCacheManager(),
      child: const GridPage(
        target: ProviderSectionGrid('home-providers', 'trending'),
      ),
    ),
    preset: preset,
    locale: locale,
    overrides: [
      gridSourceProvider.overrideWith((ref, target) => page.source),
      appNavigatorProvider.overrideWithValue(FakeNavigator()),
      deviceFactsProvider.overrideWithValue(facts),
      hostChecksProvider.overrideWithValue(page.checks),
    ],
  );
  return page;
}

/// The page on a weak TV read in [locale]'s direction.
Future<_Page> _onTv(
  WidgetTester tester,
  Locale locale, {
  List<GridFilter> filters = const [],
}) async {
  // Another page than the last case's.
  await tester.pumpWidget(const SizedBox.shrink());
  return _pump(
    tester,
    preset: FormFactorPreset.tv,
    facts: tvLowFacts,
    locale: locale,
    filters: filters,
  );
}

void main() {
  // The labels' real widths.
  setUpAll(loadAppTestFonts);

  testWidgets('a first page and a later one have Verify after Retry only where '
      'they wait for a check; a tap opens it, and once it clears the page goes '
      'on with no focus', (tester) async {
    final page = await _pump(tester);
    await page.fail(const GridFetchFailed(FailureReason.needsCheck));
    expect(find.widgetWithText(NfButton, 'Retry'), findsOneWidget);
    expect(find.text('Verify'), findsNothing);

    await page.tap('Retry');
    await page.fail(_waits);
    expect(find.text('Its site wants a check'), findsOneWidget);
    expect(find.textContaining(_site), findsNothing);
    expect(
      [
        for (final button in tester.widgetList<NfButton>(find.byType(NfButton)))
          (button.label, button.stopId),
      ],
      [('Retry', 'grid-retry'), ('Verify', 'grid-verify')],
    );

    await page.tap('Verify');
    expect(page.checks.verifyCalls, [_site]);
    await page.closeCheck(passed: false);
    expect(find.text('Verify'), findsOneWidget);
    expect(page.asked, [(0, 0), (0, 0)]);

    await page.tap('Verify');
    await page.closeCheck(passed: true);
    expect(page.asked, [(0, 0), (0, 0), (0, 0)]);
    await page.answer(3, more: true);
    expect(find.byType(NfPosterCard), findsNWidgets(3));
    expect(focusedStopId(), isNull);

    // The next page, with no check to pass, then with one.
    await page.fail(const GridFetchFailed(FailureReason.needsCheck));
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Verify'), findsNothing);
    await page.tap('Retry');
    page.file(HostCheckState.needsPerson);
    await page.fail(_waits);
    expect(
      [
        for (final button in tester.widgetList<NfButton>(find.byType(NfButton)))
          (button.label, button.stopId),
      ],
      [('Retry', 'grid-more-retry'), ('Verify', 'grid-more-verify')],
    );
    await page.tap('Verify');
    await page.closeCheck(passed: true);
    expect(page.checks.verifyCalls, [_site, _site, _site]);
    expect(page.asked.sublist(3), [(1, 3), (1, 3), (1, 3)]);
    await page.answer(3, from: 3);
    expect(find.byType(NfPosterCard), findsNWidgets(6));
    expect(find.text('Verify'), findsNothing);
    expect(focusedStopId(), isNull);
  });

  testWidgets(
    'at 320 dp and 200 % text both buttons are whole, on a first page '
    'and under a list',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final code in ['en', 'hi', 'kn', 'de', 'ar']) {
        await tester.pumpWidget(const SizedBox.shrink());
        final locale = Locale(code);
        final l10n = lookupAppLocalizations(locale);
        final page = await _pump(tester, locale: locale);
        tester.view.physicalSize =
            const Size(320, 640) * tester.view.devicePixelRatio;
        addTearDown(tester.view.resetPhysicalSize);
        await page.fail(_waits);

        Future<void> whole(List<String> stops) async {
          await tester.scrollUntilVisible(
            findStop(stops.last),
            100,
            scrollable: find.byType(Scrollable).first,
          );
          await page.settle();
          expect(tester.takeException(), isNull, reason: code);
          for (final (stop, label) in [
            (stops.first, l10n.retry),
            (stops.last, l10n.clearanceVerify),
          ]) {
            final why = '$code $stop';
            final box = tester.getRect(findStop(stop));
            expect(box.left, greaterThanOrEqualTo(0), reason: why);
            expect(box.right, lessThanOrEqualTo(320), reason: why);
            // Hindi, Kannada and Arabic have no face here: a letter is a
            // square, far wider than a device draws it.
            if (code != 'en' && code != 'de') continue;
            final said = find.descendant(
              of: findStop(stop),
              matching: find.text(label),
            );
            expect(
              tester.renderObject<RenderParagraph>(said).didExceedMaxLines,
              isFalse,
              reason: why,
            );
          }
          expect(
            tester
                .getRect(findStop(stops.first))
                .overlaps(tester.getRect(findStop(stops.last))),
            isFalse,
            reason: code,
          );
        }

        await whole(['grid-retry', 'grid-verify']);
        page.file(HostCheckState.cleared);
        await page.settle();
        await page.answer(2, more: true);
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, -2000),
        );
        await page.settle();
        page.file(HostCheckState.needsPerson);
        await page.fail(_waits);
        await whole(['grid-more-retry', 'grid-more-verify']);
      }
    },
  );

  testWidgets(
    'on a weak TV focus starts on Retry with Verify one press on; the '
    'check closed gives focus back to Verify, and passed the first card has '
    'it',
    (tester) async {
      for (final locale in [_en, _ar]) {
        for (final (filters, after) in [
          (const <GridFilter>[], Duration.zero),
          (_filters, Duration.zero),
          (_filters, const Duration(milliseconds: 100)),
        ]) {
          final page = await _onTv(tester, locale, filters: filters)
            ..clearsAfter = after;
          await page.fail(_waits);
          expectFocus('grid-retry');
          if (filters.isNotEmpty) {
            // The chips have had focus: it isn't theirs to take back.
            await press(tester, 'UD');
            await page.settle();
            expectFocus('grid-retry');
          }
          await page.go(page.end, 'grid-verify');
          await page.go(page.start, 'grid-retry');
          await page.go(page.end, 'grid-verify');

          await page.go('O', 'check');
          expect(page.checks.verifyCalls, [_site]);
          await page.closeCheck(passed: false);
          expectFocus('grid-verify');
          expect(page.asked, hasLength(1));

          await page.go('O', 'check');
          // Keys that the person needs to pass it end no wait.
          await press(tester, 'DU');
          await page.closeCheck(passed: true);
          expect(page.asked, [(0, 0), (0, 0)]);
          await page.answer(12);
          expectFocus('grid.0');
        }
      }
    },
  );

  testWidgets('on a TV a first page that lands with the check still open, or '
      'that waits again, has focus where a Retry would put it', (tester) async {
    for (final filters in [const <GridFilter>[], _filters]) {
      // The check clears by itself, or for another page, under its own page.
      final page = await _onTv(tester, _en, filters: filters);
      await page.fail(_waits);
      await page.go(page.end, 'grid-verify');
      await page.go('O', 'check');
      page.file(HostCheckState.cleared);
      await page.settle();
      await page.answer(12);
      expectFocus('check');
      await page.closeCheck(passed: true);
      expectFocus('grid.0');
      expect(page.asked, hasLength(2));

      final again = await _onTv(tester, _en, filters: filters);
      await again.fail(_waits);
      await again.go(again.end, 'grid-verify');
      again.file(HostCheckState.cleared);
      await again.settle();
      again.file(HostCheckState.needsPerson);
      await again.fail(_waits);
      expectFocus('grid-retry');
    }
  });

  testWidgets('on a weak TV a later page has both buttons under the list; the '
      'check passed, focus is on the card it came from, at its place', (
    tester,
  ) async {
    for (final locale in [_en, _ar]) {
      for (final (under, after) in [
        (false, Duration.zero),
        (false, const Duration(milliseconds: 100)),
        (true, Duration.zero),
      ]) {
        final why = '$locale, under its page: $under, after: $after';
        final page = await _onTv(tester, locale)
          ..clearsAfter = after;
        await page.answer(24, more: true);
        await press(tester, 'DDD');
        await page.settle();
        expect(focusedStopId(), 'grid.18', reason: why);
        expect(page.asked.last, (1, 24), reason: why);
        await page.fail(_waits);
        await page.go(page.end, 'grid.19');
        await press(tester, 'D');
        await page.settle();
        expect(focusedStopId(), startsWith('grid-more-'), reason: why);
        if (focusedStopId() != 'grid-more-verify') {
          await page.go(page.end, 'grid-more-verify');
        }
        await page.go(page.start, 'grid-more-retry');
        await page.go(page.end, 'grid-more-verify');
        final place = page.offset;

        await page.go('O', 'check');
        await page.closeCheck(passed: false);
        expect(focusedStopId(), 'grid-more-verify', reason: why);
        expect(page.offset, place, reason: why);
        expect(page.asked, hasLength(2), reason: why);

        await page.go('O', 'check');
        if (under) {
          page.file(HostCheckState.cleared);
          await page.settle();
          expectFocus('check');
        }
        await page.closeCheck(passed: true);
        expect(focusedStopId(), 'grid.19', reason: why);
        expect(page.asked, [(0, 0), (1, 24), (1, 24)], reason: why);
        final kept = page.offset;
        expect(kept, greaterThan(0), reason: 'not back at the top: $why');
        await page.answer(6, from: 24);
        expect(focusedStopId(), 'grid.19', reason: why);
        expect(page.offset, kept, reason: why);
        await page.go('D', 'grid.25');
      }
    }
  });
}
