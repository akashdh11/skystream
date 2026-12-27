// A page's grid as any page may show it (plan 3S, Task 3S-11): under a header
// of the page's own or none, in the width the page gives it, with the ids the
// page names. What the grid does under the grid page is
// test/features/browse/grid_page_test.dart's.

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        NfArtworkScope,
        NfContext,
        NfEmptyState,
        NfIcons,
        NfPosterCard,
        NfPosterGrid,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart'
    show GridTarget, ProviderSectionGrid, SettingsPage;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/common/browse/grid_page_body.dart';
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/browse/grid_sources.dart';
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/net/sign_in_probe.dart'
    show signInProbeProvider;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../features/developer/support/fakes.dart' show FakeNavigator;
import '../../support/app_golden.dart';
import '../../support/fake_sign_in_probe.dart';
import '../../support/grid_fakes.dart';
import '../../support/silent_cache_manager.dart';

const _target = ProviderSectionGrid('home-providers', 'trending');

const _ids = GridPageIds(
  cards: 'other',
  filters: 'other-filters',
  retry: 'other-retry',
  verify: 'other-verify',
  moreRetry: 'other-more-retry',
  moreVerify: 'other-more-verify',
  addons: 'other-addons',
);

const _failed = GridFetchFailed(FailureReason.other);

/// Pumps the grid under [header] in a box [width] wide at the window's start,
/// the whole window when null. It shows what [targets] says, one list unless
/// given. Page 0 is asked for, and not answered.
Future<FakeGridSource> _pump(
  WidgetTester tester, {
  double? width,
  Widget? header,
  List<GridFilter> filters = const [],
  FormFactorPreset preset = FormFactorPreset.desktop,
  NfEmptyState? empty,
  ValueListenable<GridTarget>? targets,
  bool takesFirstFocus = true,
  ScrollCacheExtent? scrollCacheExtent,
  FakeSignInProbe? wifi,
}) async {
  final source = FakeGridSource(filters: filters);
  await pumpAppScreen(
    tester,
    NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: SilentCacheManager(),
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: SizedBox(
          width: width,
          child: ValueListenableBuilder(
            valueListenable: targets ?? const AlwaysStoppedAnimation(_target),
            builder: (context, target, _) => GridPageBody(
              key: ValueKey(target),
              target: target,
              ids: _ids,
              header: header,
              empty: empty,
              takesFirstFocus: takesFirstFocus,
              scrollCacheExtent: scrollCacheExtent,
            ),
          ),
        ),
      ),
    ),
    preset: preset,
    overrides: [
      gridSourceProvider.overrideWith((ref, target) => source),
      appNavigatorProvider.overrideWithValue(FakeNavigator()),
      if (wifi != null) signInProbeProvider.overrideWithValue(wifi),
    ],
  );
  return source;
}

/// Answers the page asked for last with [count] items, then lets it land.
Future<void> _answer(
  WidgetTester tester,
  FakeGridSource source,
  int count, {
  bool more = false,
}) async {
  source.fetches.last.completer.complete(
    GridBatch(items: gridItems(count), more: more),
  );
  await settleGridPage(tester);
}

/// Fails the page asked for last, then lets that land.
Future<void> _fail(WidgetTester tester, FakeGridSource source) async {
  source.fetches.last.completer.completeError(_failed);
  await settleGridPage(tester);
}

/// The add-ons' own grid with none switched on: nobody to ask.
final class _NoAddons implements EveryAddonGridSource {
  const _NoAddons();

  @override
  String? get title => null;

  @override
  String? get subtitle => null;

  @override
  List<GridFilter> get filters => const [];

  @override
  String? get initialFilter => null;

  @override
  int get captionLines => 2;

  @override
  Future<GridBatch> fetch(GridRequest request) async =>
      throw const GridUnavailable();
}

void main() {
  testWidgets('page 0 that failed on a Wi-Fi that wants a sign-in says so, and '
      'loads by itself once that is done', (tester) async {
    final wifi = FakeSignInProbe()..wanted = true;
    final source = await _pump(tester, wifi: wifi);
    expect(wifi.asks, 0);
    await _fail(tester, source);
    await tester.pump();
    expect(find.text('This Wi-Fi needs a sign-in'), findsOneWidget);
    final asked = source.fetches.length;

    wifi.wanted = false;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settleGridPage(tester);
    expect(source.fetches, hasLength(asked + 1));
    expect(find.text('This Wi-Fi needs a sign-in'), findsNothing);
  });

  testWidgets(
    'a list that came empty on such a Wi-Fi says so too, and is asked '
    'for again once the sign-in is done',
    (tester) async {
      final wifi = FakeSignInProbe()..wanted = true;
      final source = await _pump(tester, wifi: wifi);
      await _answer(tester, source, 0);
      await tester.pump();
      expect(find.text('This Wi-Fi needs a sign-in'), findsOneWidget);
      final asked = source.fetches.length;

      wifi.wanted = false;
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settleGridPage(tester);
      expect(source.fetches, hasLength(asked + 1));
      await _answer(tester, source, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('This Wi-Fi needs a sign-in'), findsNothing);
      expect(source.fetches, hasLength(asked + 1), reason: 'once by itself');
    },
  );

  testWidgets('on a TV the focus goes from the way to the sign-in to the first '
      'card of the list that then loads', (tester) async {
    final wifi = FakeSignInProbe()..wanted = true;
    final source = await _pump(tester, preset: FormFactorPreset.tv, wifi: wifi);
    await _fail(tester, source);
    await tester.pumpAndSettle();
    expectFocus(_ids.retry);
    await press(tester, 'L');
    expectFocus('${_ids.retry}.sign-in');
    await press(tester, 'O');
    expect(wifi.opened, 1);

    wifi.wanted = false;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settleGridPage(tester);
    await _answer(tester, source, 8);
    expectFocus(_ids.cardAt(0));
  });

  testWidgets('its columns share the width its page gives it', (tester) async {
    const width = 700.0;
    final source = await _pump(tester, width: width);
    await _answer(tester, source, 12);

    final context = tester.element(find.byType(NfPosterGrid));
    final gutter = context.nf.spacing.gutter;
    final layout = NfPosterGrid.layoutOf(context, width, captionLines: 2);
    final cards = [
      for (final card in find.byType(NfPosterCard).evaluate())
        tester.getRect(find.byWidget(card.widget)),
    ];
    final firstRow = cards.where((card) => card.top == cards.first.top);
    expect(firstRow, hasLength(layout.columns));
    expect(firstRow.first.left, gutter);
    expect(firstRow.last.right, moreOrLessEquals(width - gutter));
  });

  testWidgets('with no header the grid starts at the top of its box', (
    tester,
  ) async {
    final source = await _pump(tester);
    await _answer(tester, source, 3);

    final gap = tester
        .element(find.byType(NfPosterGrid))
        .nf
        .spacing
        .headerToCards;
    expect(tester.getTopLeft(find.byType(NfPosterCard).first).dy, gap);
  });

  testWidgets("a page's header stands above the grid and scrolls with it", (
    tester,
  ) async {
    const header = SizedBox(height: 100, child: Text('A header'));
    final source = await _pump(
      tester,
      header: const SliverToBoxAdapter(child: header),
    );
    await _answer(tester, source, 60);

    final card = find.byType(NfPosterCard).first;
    final gap = tester.element(card).nf.spacing.headerToCards;
    expect(tester.getTopLeft(find.text('A header')).dy, 0);
    expect(tester.getTopLeft(card).dy, 100 + gap);

    // How far the list went, as a drag gives its slop away first.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -60));
    await tester.pump();
    final moved = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .pixels;
    expect(moved, inExclusiveRange(0, 100));
    expect(tester.getTopLeft(find.text('A header')).dy, -moved);
    expect(tester.getTopLeft(card).dy, 100 + gap - moved);
  });

  testWidgets('its cards, chips and buttons have the ids its page names', (
    tester,
  ) async {
    final source = await _pump(
      tester,
      filters: const [GridFilter(id: 'drama', label: 'Drama')],
    );
    await _fail(tester, source);
    expect(findStop('other-filters.0'), findsOne);
    expect(findStop('other-filters.1'), findsOne);
    expect(findStop('other-retry'), findsOne);

    await tester.tap(findStop('other-retry'));
    await tester.pump();
    await _answer(tester, source, 3, more: true);
    expect(findStop('other.0'), findsOne);
    expect(findStop('other.2'), findsOne);

    await _fail(tester, source);
    expect(findStop('other-more-retry'), findsOne);
    expect(findStop('grid.0'), findsNothing);
  });

  testWidgets('on a TV focus follows what lands by those ids', (tester) async {
    final source = await _pump(tester, preset: FormFactorPreset.tv);
    await _fail(tester, source);
    expectFocus('other-retry');

    await press(tester, 'O');
    await _answer(tester, source, 3, more: true);
    expectFocus('other.0');

    await press(tester, 'R');
    expectFocus('other.1');

    // The footer's Retry gives focus back to the card it was reached from.
    await _fail(tester, source);
    await press(tester, 'D');
    expectFocus('other-more-retry');
    await press(tester, 'O');
    expectFocus('other.1');
  });

  testWidgets(
    'on a TV a grid that gives no first focus takes none as it lands, '
    'loaded or failed, but what a Retry pressed there brings',
    (tester) async {
      for (final loaded in [true, false]) {
        final source = await _pump(
          tester,
          preset: FormFactorPreset.tv,
          takesFirstFocus: false,
        );
        loaded ? await _answer(tester, source, 8) : await _fail(tester, source);
        expect(focusedStopId(), isNull, reason: 'loaded: $loaded');
        if (loaded) {
          await tester.pumpWidget(const SizedBox.shrink());
          continue;
        }
        final retry = tester.element(findStop(_ids.retry));
        FocusEngine.of(retry)
            .focusStop(FocusMemory.routeKeyOf(retry), _ids.retry);
        await tester.pump();
        await press(tester, 'O');
        await _answer(tester, source, 8);
        expectFocus(_ids.cardAt(0));
      }
    },
  );

  testWidgets('it builds as far past its view as its page says', (
    tester,
  ) async {
    for (final extent in [null, const ScrollCacheExtent.pixels(0)]) {
      final source = await _pump(
        tester,
        preset: FormFactorPreset.tv,
        scrollCacheExtent: extent,
      );
      await _answer(tester, source, 60);
      final last = tester
          .widgetList<NfPosterCard>(
            find.byType(NfPosterCard, skipOffstage: false),
          )
          .length;
      // 540 dp hold two rows of six and the top of a third; the framework's
      // own 250 dp hold the fourth.
      expect(last, extent == null ? 24 : 18);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a list that ends with no items says what its page gives it', (
    tester,
  ) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    const none = NfEmptyState(icon: NfIcons.search, title: 'None of these');
    for (final empty in [null, none]) {
      final source = await _pump(tester, empty: empty);
      await _answer(tester, source, 0);
      expect(
        find.text('None of these'),
        empty == null ? findsNothing : findsOneWidget,
      );
      expect(
        find.text(l10n.gridEmpty),
        empty == null ? findsOneWidget : findsNothing,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  // Plan 3S, Task 3S-16.
  testWidgets('a grid over every add-on says so where there is none, with a '
      'button to them, and not that nothing was found', (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final navigator = FakeNavigator();
    await pumpAppScreen(
      tester,
      const GridPageBody(
        target: _target,
        ids: _ids,
        empty: NfEmptyState(icon: NfIcons.search, title: 'Nothing found'),
      ),
      preset: FormFactorPreset.tv,
      overrides: [
        gridSourceProvider.overrideWith((ref, target) => const _NoAddons()),
        appNavigatorProvider.overrideWithValue(navigator),
      ],
    );
    await settleGridPage(tester);
    expect(find.text(l10n.exploreNoAddons), findsOneWidget);
    expect(find.text(l10n.exploreNoAddonsHint), findsOneWidget);
    expect(find.text('Nothing found'), findsNothing);
    expectFocus('other-addons');
    await press(tester, 'O');
    expect(navigator.pages, [SettingsPage.stremioDiscover]);
  });

  testWidgets('another target on the same page starts at its top', (
    tester,
  ) async {
    final target = ValueNotifier<GridTarget>(_target);
    addTearDown(target.dispose);
    final source = await _pump(tester, targets: target);
    await _answer(tester, source, 80);
    ScrollPosition scroll() => tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(GridPageBody),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position;
    scroll().jumpTo(600);
    await tester.pumpAndSettle();

    target.value = const ProviderSectionGrid('home-providers', 'newest');
    await tester.pump();
    await _answer(tester, source, 80);
    expect(source.fetches, hasLength(2));
    expect(scroll().pixels, 0);
  });
}
