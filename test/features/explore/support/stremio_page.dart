// Explore's screen in Stremio mode for its widget tests (plan 3S, Task 3S-10):
// the whole screen over the catalogs a case gives, and where its rows stand,
// each by its place in the add-ons' order and by its catalog's id.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfArtworkScope, PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/features/explore/application/explore_catalogs.dart';
import 'package:skystream/features/explore/application/explore_controller.dart';
import 'package:skystream/features/explore/application/explore_view_state.dart';
import 'package:skystream/features/explore/presentation/explore_rows.dart';
import 'package:skystream/features/explore/presentation/explore_screen.dart';

import '../../../common/home/support/home_fakes.dart' show FakeHostChecks;
import '../../../support/app_golden.dart';
import '../../../support/silent_cache_manager.dart';
import '../../developer/support/fakes.dart' show FakeNavigator;
import 'explore_catalogs_fakes.dart';
import 'explore_fakes.dart';

/// Explore's screen over made-up catalogs, as [pumpStremioPage] pumped it.
final class StremioPage {
  StremioPage._(this._tester);

  final WidgetTester _tester;

  /// What notes each title, grid and Settings page the screen opens.
  final navigator = FakeNavigator();

  /// What notes each site whose check it asks for.
  final checks = FakeHostChecks();

  ProviderContainer get _container => ProviderScope.containerOf(
    _tester.element(find.byType(ExploreScreen)),
    listen: false,
  );

  FixedExploreCatalogs get catalogs =>
      _container.read(exploreCatalogsProvider.notifier) as FixedExploreCatalogs;

  FixedExploreFeed get feed =>
      _container.read(exploreFeedProvider.notifier) as FixedExploreFeed;

  ExploreViewState get view => _container.read(exploreControllerProvider);

  /// The page's rows by their catalogs' ids, top down, the empty ones too.
  List<String> get ids => [
    for (final row in (view.body as ExplorePage).rows) row.id,
  ];

  /// Gives the page [next], and draws the frame it lands in and the one after.
  /// Returns where the row [watched] was in each, if one is given ([topOf]).
  Future<List<double>> show(
    ExploreCatalogsState next, {
    String? watched,
  }) async {
    catalogs.emit(next);
    final tops = <double>[];
    for (var frame = 0; frame < 2; frame++) {
      await _tester.pump();
      if (watched != null) tops.add(topOf(watched));
    }
    return tops;
  }

  /// The page's scroll view.
  Finder get pageView =>
      find.byKey(const PageStorageKey<String>('explore.stremio'));

  ScrollPosition get position => _tester
      .state<ScrollableState>(
        find.descendant(of: pageView, matching: find.byType(Scrollable)).first,
      )
      .position;

  /// Scrolls the page until the row [id] is [top] from the view's top, and lets
  /// it rest.
  Future<void> bringTo(String id, double top) async {
    while (!built.contains(id)) {
      position.jumpTo(position.pixels + 200);
      await _tester.pump();
    }
    position.jumpTo(position.pixels + topOf(id) - top);
    await _tester.pump();
    await _tester.pump(const Duration(milliseconds: 150));
  }

  /// The slot of the row [id], built, in view or not.
  Finder slot(String id) => find.byWidgetPredicate(
    (widget) => widget is ExploreRowSlot && widget.row.id == id,
    description: 'the slot of the row $id',
    skipOffstage: false,
  );

  /// The rows whose slots the page has built, by their ids.
  List<String> get built => [
    for (final slot in _tester.widgetList<ExploreRowSlot>(
      find.byType(ExploreRowSlot, skipOffstage: false),
    ))
      slot.row.id,
  ];

  /// Where the slot of the row [id] lies, from the top of the page's view.
  Rect placeOf(String id) =>
      _tester.getRect(slot(id)).shift(-_tester.getRect(pageView).topLeft);

  double topOf(String id) => placeOf(id).top;

  /// What [finder] finds in the slot of the row [id], in view or not.
  Finder inRow(String id, Finder finder) =>
      find.descendant(of: slot(id), matching: finder, skipOffstage: false);
}

/// Pumps Explore's screen over [catalogs], in Stremio mode unless [feed] says
/// otherwise, laid out like [preset], or in a window of [size] of that device,
/// at [textScale], on a device of [facts] (a TV's of the middle class on a TV,
/// else a phone's, unless given), in [locale], with the shell's chrome [insets]
/// round it when given, and lets the view and first focus land.
Future<StremioPage> pumpStremioPage(
  WidgetTester tester, {
  required ExploreCatalogsState catalogs,
  ExploreFeedLive? feed,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Size? size,
  double textScale = 1,
  DeviceFacts? facts,
  Locale locale = const Locale('en'),
  EdgeInsetsDirectional? insets,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final page = StremioPage._(tester);
  Widget screen = const ExploreScreen();
  if (insets != null) screen = ShellInsets(insets: insets, child: screen);
  await pumpAppScreen(
    tester,
    NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: SilentCacheManager(),
      child: screen,
    ),
    preset: preset,
    locale: locale,
    overrides: [
      ...exploreScreenOverrides(
        state: feed ?? exploreStremioFeed,
        catalogs: catalogs,
        facts: facts ?? (preset.isTv ? exploreTvMidFacts : explorePhoneFacts),
        navigator: page.navigator,
        locale: locale,
      ),
      hostChecksProvider.overrideWithValue(page.checks),
    ],
  );
  if (size != null) {
    tester.view.physicalSize = size * preset.devicePixelRatio;
  }
  await tester.pump();
  await tester.pump();
  if (preset.isTv) await tester.pumpAndSettle();
  return page;
}
