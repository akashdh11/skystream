// Plan 3F (Task 3F-13b; Rulings 3F-13 and 3F-18; carry C-A; a case moved
// from Task 3F-14 by Ruling 3F-76): Explore's tab return and its cover.
//
// - The return (the owner's decision of 2026-11-25): a tab return keeps the
//   mode, each mode's offset, the hero's slide, the chip row's and each
//   rail's offsets, all in the route's page storage, and asks nothing but
//   what the leave cut, once. A mode that passed through a state comes back
//   at its top, as the state's page is no longer than the view.
// - The cover (Ruling 3F-13): a title page over Explore cuts its requests,
//   and Back asks them again; while it covers Explore, a resize and a new
//   locale ask nothing (carry C-A), after a drop under it too, in either
//   mode: the feed holds what the page asks for while Explore is hidden,
//   and Back asks each row once (Ruling 3F-82, I1).
// - The drop: by each of its three ways, by a tab and by a cover, Explore
//   comes back fresh at its top, a new screen with a new header, its
//   filters and languages kept. Under a title page the shell builds it
//   afresh as the feed drops, so after Back, a scroll and a tab return
//   keep the place reached after Back, and on a TV the card (Ruling 3F-82,
//   I2).
// - The phone's pill (plan 3S, Task 3S-14; 3F's device round): it comes back
//   over a page that stands at its top with no scroll to say so, as the other
//   mode is chosen on a scrolled page, and after a drop under a title page.
// - The words: a locale change while Explore is away, covered or on another
//   tab, builds every card's strings again.
// - On a TV: the remembered card on a return, and the hero at the top
//   after a drop, by a tab or under a title page (the case moved from Task
//   3F-14); and where focus lands when the stop the route focused last is
//   gone on the return: a skeleton whose row landed empty while Explore was
//   away, a card of a generation gone, and a hero that loads anew or the
//   button of a state left, which the header holds focus for (plan 3S, Task
//   3S-1b); and a glide down the page
//   leaves the route's storage where the page was until the glide ends,
//   which saves it (Ruling 3F-82, M1).
// - On a TV, as a person with a remote meets the hero (plan 3S, decisions 6
//   and 13): Explore opened from the rail while it loads, the way into the
//   rail and back meanwhile, in both directions; and Back from the title page
//   the hero opened.
//
// Every case runs the app's real router (pumpRouterApp). Most run Explore's
// real feed over the app's own clients and a scripted network
// (exploreClientOverrides), with the preferences in memory; the cases of a
// stop gone or awaited run the fixed feed (FixedExploreFeed), whose state a
// case changes while Explore is away or loads. The router's harness has no
// artwork scope, and no title has art, so no art is fetched.
//
// Every title, id, host and address is made up.
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfBottomPill, NfInteractive, NfPosterCard, NfRail, NfTopPill;
import 'package:sky_core/sky_core.dart'
    show AppDestination, DeviceFacts, MemoryPressureLevel;
import 'package:sky_data/sky_data.dart' show AniListTitleLanguage;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_row_titles.dart'
    show exploreTmdbRowTitleOf;
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/explore/application/explore_controller.dart';
import 'package:skystream/features/explore/application/explore_view_state.dart';
import 'package:skystream/features/explore/presentation/explore_chip_row.dart'
    show ExploreChipRow;
import 'package:skystream/features/explore/presentation/explore_header.dart'
    show ExploreHeader;
import 'package:skystream/features/explore/presentation/explore_rows.dart'
    show ExploreRowSlot;
import 'package:skystream/features/explore/presentation/explore_screen.dart';
import 'package:skystream/features/title/title.dart' show TitleScreen;
import 'package:skystream/l10n/generated/app_localizations.dart'
    show AppLocalizations, lookupAppLocalizations;

import '../../app/support/test_preferences.dart';
import '../../support/library_page.dart' show libraryWithoutStop;
import '../../support/pump_router_app.dart';
import 'support/explore_fakes.dart';

// -- Made-up filters ------------------------------------------------------------

/// TMDB's genre a chip names, made up.
const _action = ExploreGenre('28', 'Made-up Action');

/// TMDB mode's filters: a genre, a year and a rating, each a chip.
const _tmdbFilters = ExploreFilters(genre: _action, year: 2020, rating: 7);

/// Anime mode's filters: AniList's first genre and a year.
final _animeFilters = ExploreFilters(
  genre: kExploreAniListGenres.first,
  year: 2024,
);

/// An Explore language other than en-US, which the Language chip names.
const _french = 'fr-FR';

/// The list of TMDB's row 2, the week's trending series, whose path is its
/// own.
bool _rowTwo(ExploreAsk ask) => ask.path == '/trending/tv/week';

/// The day's trending of films and series, the TMDB hero's list.
bool _heroList(ExploreAsk ask) => ask.path == '/trending/all/day';

/// A title's details, which TMDB's hero asks for each of its slides.
bool _details(ExploreAsk ask) =>
    RegExp(r'^/(movie|tv)/\d+$').hasMatch(ask.path);

// -- The harness ------------------------------------------------------------------

/// Explore as a case runs it: the app over the real router, the script its
/// clients play, and every state the feed gives.
final class _Explore {
  _Explore(this.tester, this.app, this.script) {
    // Heard through a weak listener, which neither builds the feed nor keeps
    // it listened to, as the shell's own.
    app.container.listen<ExploreFeedState>(
      exploreFeedProvider,
      (_, next) => feed.add(next),
      weak: true,
    );
  }

  final WidgetTester tester;
  final RouterHarness app;
  final ExploreScript script;

  /// Every state the feed gave after the case began to listen.
  final feed = <ExploreFeedState>[];

  ProviderContainer get container => app.container;

  /// The view Explore shows. Read while Explore shows, so the read keeps
  /// nothing alive and leaves nothing.
  ExploreViewState get view => container.read(exploreControllerProvider);

  /// Explore's controller, while Explore shows.
  ExploreController get controller =>
      container.read(exploreControllerProvider.notifier);

  /// The feed's mode [mode], while Explore shows.
  ExploreModeFeed feedOf(ExploreMode mode) =>
      (container.read(exploreFeedProvider) as ExploreFeedLive).feedOf(mode);

  /// Goes to the tab [tab], as the app's navigator does, and lets the
  /// feed's return ask, a microtask on, and land.
  Future<void> goTab(AppDestination tab) async {
    container.read(appNavigatorProvider).goTab(tab);
    await tester.pumpAndSettle();
    await _settle(tester);
    await tester.pumpAndSettle();
  }

  /// Opens the title of the card [stop] over Explore, TMDB's row 1's first
  /// unless given, with a tap, the card brought into the view's middle
  /// first.
  Future<void> openTitle([String stop = 'explore-tmdb.0.0']) async {
    await _bringToMiddle(tester, findStop(stop));
    await tester.tap(findStop(stop));
    await tester.pumpAndSettle();
    await _settle(tester);
    expect(find.byType(TitleScreen), findsOneWidget, reason: 'it covers');
  }

  /// Back from the page over Explore, as the system's Back is.
  Future<void> back() async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _settle(tester);
    await tester.pumpAndSettle();
  }

  /// Chooses [mode], as a pick in the source's picker does, and lets it land.
  Future<void> choose(ExploreMode mode) async {
    controller.setMode(mode);
    await tester.pumpAndSettle();
    await _settle(tester);
    await tester.pumpAndSettle();
  }

  /// Applies [filters] to the mode shown, with [language] and
  /// [titleLanguage] when given, as the filters' Apply does, and lets it
  /// land.
  Future<void> apply(
    ExploreFilters filters, {
    String? language,
    AniListTitleLanguage? titleLanguage,
  }) async {
    controller.applyDraft(
      filters,
      language: language,
      titleLanguage: titleLanguage,
    );
    await tester.pumpAndSettle();
    await _settle(tester);
    await tester.pumpAndSettle();
  }

  /// A critical memory warning, as the platform gives one, with talker's
  /// line for it kept off the console.
  void warn() {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    try {
      container
          .read(memoryPressureBusProvider)
          .emit(MemoryPressureLevel.critical);
    } finally {
      debugPrint = printing;
      talker.cleanHistory();
    }
  }
}

/// Pumps the app on Explore's tab, laid out like [preset] (a phone unless
/// given), on a device of [facts] when given (else the harness's), over
/// Explore's real feed on the app's own clients over [script]'s network
/// (every answer at once unless the script holds one), preferences in
/// memory, in the language [locale] gives (English unless given); and lets
/// what Explore asks land.
Future<_Explore> _start(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  DeviceFacts? facts,
  ExploreScript? script,
  ValueListenable<Locale>? locale,
}) async {
  final played = script ?? ExploreScript();
  final preferences = await testPreferences();
  final app = await pumpRouterApp(
    tester,
    preset: preset,
    location: '/explore',
    locale: locale,
    overrides: [
      exploreFeedProvider.overrideWith(ExploreFeed.new),
      ...exploreClientOverrides(played),
      preferencesProvider.overrideWithValue(preferences),
      appLocaleProvider.overrideWithBuild((ref, _) => const Locale('en')),
      if (facts != null) deviceFactsProvider.overrideWithValue(facts),
    ],
  );
  final explore = _Explore(tester, app, played);
  await _settle(tester);
  await tester.pumpAndSettle();
  expect(find.byType(ExploreScreen), findsOneWidget, reason: 'routed');
  return explore;
}

/// Pumps the app on Explore's tab on a TV of [facts] over the fixed feed at
/// [state], and returns the app and the feed.
Future<(RouterHarness, FixedExploreFeed)> _startFixed(
  WidgetTester tester,
  ExploreFeedState state,
  DeviceFacts facts,
) async {
  final app = await pumpRouterApp(
    tester,
    preset: FormFactorPreset.tv,
    location: '/explore',
    overrides: [
      exploreFeedProvider.overrideWith(() => FixedExploreFeed(state)),
      deviceFactsProvider.overrideWithValue(facts),
    ],
  );
  await tester.pumpAndSettle();
  expect(find.byType(ExploreScreen), findsOneWidget, reason: 'routed');
  final feed = app.container.read(exploreFeedProvider.notifier);
  return (app, feed as FixedExploreFeed);
}

/// Lets what is in flight land: the microtasks, the zero-time timers the
/// clients start their requests on, and the frames they ask for.
Future<void> _settle(WidgetTester tester) async {
  for (var turn = 0; turn < 10; turn++) {
    await tester.pump(Duration.zero);
  }
}

/// Runs [body] on each TV class, TV-low then a 4 GB TV, with words that say
/// which.
Future<void> _onEachTv(
  Future<void> Function(DeviceFacts facts, String why) body,
) async {
  for (final facts in const [exploreTvLowFacts, exploreTvMidFacts]) {
    await body(facts, facts == exploreTvLowFacts ? 'TV-low' : 'a 4 GB TV');
  }
}

/// Explore's page: its vertical scrollable.
Finder get _page => find
    .descendant(
      of: find.byType(ExploreScreen),
      matching: find.byType(Scrollable),
    )
    .first;

/// Explore's page's offset.
double _pageOffset(WidgetTester tester) =>
    tester.state<ScrollableState>(_page).position.pixels;

/// Scrolls the page, with a jump, so that [finder]'s widget lies in the
/// middle of the view.
Future<void> _bringToMiddle(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await _settle(tester);
  await tester.pumpAndSettle();
}

/// The rail [id], built.
Finder _rail(String id) => find.byWidgetPredicate(
  (widget) => widget is NfRail && widget.id == id,
  description: 'rail $id',
  skipOffstage: false,
);

/// The offset of the rail [id], built.
double _railOffset(WidgetTester tester, String id) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: _rail(id),
            matching: find.byType(Scrollable, skipOffstage: false),
            skipOffstage: false,
          )
          .first,
    )
    .position
    .pixels;

/// Whether the phone's pill, on show or covered, has given way to the page:
/// shrunk on a phone held upright, hidden on one held sideways.
bool _pillGaveWay(WidgetTester tester) {
  final small = find.byType(NfBottomPill, skipOffstage: false);
  if (small.evaluate().isNotEmpty) {
    return tester.widget<NfBottomPill>(small).compact;
  }
  return tester
      .widget<NfTopPill>(find.byType(NfTopPill, skipOffstage: false))
      .hidden;
}

/// The chip row's scrollable, built, in view or not.
Finder get _chips => find
    .descendant(
      of: find.byType(ExploreChipRow, skipOffstage: false),
      matching: find.byType(Scrollable, skipOffstage: false),
      skipOffstage: false,
    )
    .first;

/// The chip row's offset.
double _chipsOffset(WidgetTester tester) =>
    tester.state<ScrollableState>(_chips).position.pixels;

/// The hero's art, while the hero shows slides, built, in view or not.
Finder get _art => find.byWidgetPredicate(
  (widget) => widget is NfInteractive && widget.stopId == 'explore-hero.art',
  description: "the hero's art",
  skipOffstage: false,
);

/// What a screen reader hears of the hero's art: the slide shown and its
/// place.
String? _slide(WidgetTester tester) =>
    tester.widget<NfInteractive>(_art).semanticLabel;

/// Where the slide a screen reader hears as [label] lies in the hero's
/// queue, the words after its title: "1 of 5". A list asked again
/// answers with other titles, so a drop's fresh hero is read by its place.
String? _slideAt(String? label) => label?.split(', ').last;

/// The rows whose slots the page has built.
List<int> _builtRows(WidgetTester tester) => [
  for (final slot in tester.widgetList<ExploreRowSlot>(
    find.byType(ExploreRowSlot, skipOffstage: false),
  ))
    slot.index,
];

/// Drags the page by [by] and lets what it builds ask and land.
Future<void> _dragPage(WidgetTester tester, double by) async {
  await tester.drag(_page, Offset(0, -by));
  await tester.pumpAndSettle();
  await _settle(tester);
  await tester.pumpAndSettle();
}

/// A taller, wider window, then the window back, each let settle: a page
/// that a title page covers is built again, and laid out again where its
/// layout is dirty.
Future<void> _resize(WidgetTester tester) async {
  final size = tester.view.physicalSize;
  tester.view.physicalSize = Size(size.width * 1.5, size.height * 2);
  await tester.pumpAndSettle();
  await _settle(tester);
  tester.view.physicalSize = size;
  await tester.pumpAndSettle();
  await _settle(tester);
}

/// A larger text, then the text back, each let settle.
Future<void> _textSize(WidgetTester tester) async {
  tester.platformDispatcher.textScaleFactorTestValue = 1.3;
  await tester.pumpAndSettle();
  await _settle(tester);
  tester.platformDispatcher.clearTextScaleFactorTestValue();
  await tester.pumpAndSettle();
  await _settle(tester);
}

/// Where Explore's route was left in one mode: the page's offset, the
/// hero's slide, the offset of row 1's rail, and the chip row's. Row 1, as row
/// 2 is gone while a filter or a language narrows TMDB mode (plan 3S, decision
/// 18).
typedef _Place = ({double page, String? slide, double rail, double chips});

/// Explore's place in the mode [mode], shown.
_Place _placeOf(WidgetTester tester, ExploreMode mode) => (
  page: _pageOffset(tester),
  slide: _slide(tester),
  rail: _railOffset(tester, 'explore-${mode.name}.0'),
  chips: _chipsOffset(tester),
);

/// Moves Explore's place in the mode [mode], shown at its top: the hero
/// paged on with a fling, the chip row dragged towards its end, row 1
/// brought into the view's middle and its rail dragged towards its end, and
/// the page then dragged by [nudge].
Future<void> _move(WidgetTester tester, ExploreMode mode, double nudge) async {
  await tester.fling(_art, const Offset(-300, 0), 1500);
  await tester.pumpAndSettle();
  await tester.drag(_chips, const Offset(-200, 0));
  await tester.pumpAndSettle();
  final rail = _rail('explore-${mode.name}.0');
  await _bringToMiddle(tester, rail);
  await tester.drag(
    find.descendant(of: rail, matching: find.byType(Scrollable)).first,
    const Offset(-300, 0),
  );
  await tester.pumpAndSettle();
  await _dragPage(tester, nudge);
}

/// Fails unless every built card, rail and way to all of TMDB mode's page says
/// its words in [l10n]'s language.
void _expectWordsIn(WidgetTester tester, AppLocalizations l10n, String why) {
  final cards = tester.widgetList<NfPosterCard>(
    find.byType(NfPosterCard, skipOffstage: false),
  );
  expect(cards, isNotEmpty, reason: why);
  for (final card in cards) {
    expect(card.moreLabel, l10n.moreOptions, reason: '$why: a card');
  }
  final rails = tester.widgetList<NfRail>(
    find.byType(NfRail, skipOffstage: false),
  );
  expect(rails, isNotEmpty, reason: why);
  for (final rail in rails) {
    final row = int.parse(rail.id.split('.').last);
    expect(
      rail.title,
      exploreTmdbRowTitleOf(kExploreTmdbRows[row], l10n),
      reason: '$why: ${rail.id}',
    );
    expect(rail.end?.label, l10n.viewAll, reason: '$why: ${rail.id}');
  }
}

// -- The cases ------------------------------------------------------------------

void main() {
  testWidgets("a tab return keeps the mode, each mode's offset and the hero's "
      'slide, and asks nothing', (tester) async {
    final explore = await _start(tester);
    // Each mode narrowed, so each shows its chips, TMDB's more than the
    // window's width holds; and each moved.
    await explore.apply(_tmdbFilters, language: _french);
    final first = _slide(tester);
    await _move(tester, ExploreMode.tmdb, 120);
    final tmdb = _placeOf(tester, ExploreMode.tmdb);
    expect(
      [tmdb.page, tmdb.rail, tmdb.chips],
      everyElement(isPositive),
      reason: 'TMDB moved',
    );
    expect(tmdb.slide, isNot(first), reason: 'TMDB paged on');
    await explore.choose(ExploreMode.anime);
    await explore.apply(
      _animeFilters,
      titleLanguage: AniListTitleLanguage.romaji,
    );
    final animeFirst = _slide(tester);
    await _move(tester, ExploreMode.anime, -80);
    final anime = _placeOf(tester, ExploreMode.anime);
    expect([anime.page, anime.rail], everyElement(isPositive));
    expect(anime.slide, isNot(animeFirst), reason: 'Anime paged on');
    expect(anime.page, isNot(tmdb.page));

    // Away on Search, and back: Anime mode, where it was; then TMDB mode,
    // where it was. Nothing is asked.
    final asked = explore.script.asked.length;
    await explore.goTab(AppDestination.search);
    expect(find.byType(ExploreScreen), findsNothing, reason: 'unmounted');
    await explore.goTab(AppDestination.explore);
    expect(explore.view.mode, ExploreMode.anime, reason: 'the mode kept');
    expect(_placeOf(tester, ExploreMode.anime), anime, reason: 'Anime kept');
    await explore.choose(ExploreMode.tmdb);
    expect(_placeOf(tester, ExploreMode.tmdb), tmdb, reason: 'TMDB kept');
    expect(
      explore.script.asked.skip(asked),
      isEmpty,
      reason: 'a return asks nothing, and each kept row had landed',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a row cut by the leave is asked again on the return, once', (
    tester,
  ) async {
    // Row 2's list waits: row 2 loads while Explore shows.
    final script = ExploreScript(hold: _rowTwo);
    final explore = await _start(tester, script: script);
    expect(_builtRows(tester), contains(1));
    expect(script.held, 1);
    expect(explore.feedOf(ExploreMode.tmdb).rows[1], isA<ExploreRowLoading>());
    final heard = explore.feed.length;

    // The leave cuts it, and sets nothing.
    await explore.goTab(AppDestination.search);
    expect(script.cancels, 1, reason: 'cut as Explore was left');
    expect(explore.feed.skip(heard), isEmpty, reason: 'a leave sets nothing');

    // The return asks it once, and nothing else; it lands.
    script.hold = null;
    var asked = script.asked.length;
    await explore.goTab(AppDestination.explore);
    final again = script.asked.skip(asked).toList();
    expect(again, hasLength(1), reason: '$again');
    expect(_rowTwo(again.single), isTrue, reason: '$again');
    expect(explore.feedOf(ExploreMode.tmdb).rows[1], isA<ExploreRowShown>());

    // A second leave cut nothing: the next return asks nothing.
    asked = script.asked.length;
    await explore.goTab(AppDestination.search);
    await explore.goTab(AppDestination.explore);
    expect(script.asked.skip(asked), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a title page pushed over Explore cuts its requests, and Back '
      'asks them again', (tester) async {
    // Row 2's list and the hero's wait.
    final script = ExploreScript(hold: (ask) => _rowTwo(ask) || _heroList(ask));
    final explore = await _start(tester, script: script);
    expect(script.held, 2);
    final tmdb = explore.feedOf(ExploreMode.tmdb);
    expect(tmdb.rows[1], isA<ExploreRowLoading>());
    expect(tmdb.hero, isA<ExploreHeroLoading>());

    // The title page covers Explore: both are cut, and stay loading. The page
    // scrolls to the card first, and a row that builds as it does asks.
    await _bringToMiddle(tester, findStop('explore-tmdb.0.0'));
    final heard = explore.feed.length;
    await explore.openTitle();
    expect(script.cancels, 2, reason: 'cut as the page covered Explore');
    expect(explore.feed.skip(heard), isEmpty, reason: 'a leave sets nothing');

    // Back asks both again, once each, then the hero's slides' details.
    script.hold = null;
    final asked = script.asked.length;
    await explore.back();
    expect(find.byType(TitleScreen), findsNothing);
    final again = script.asked.skip(asked).toList();
    expect(again.where(_rowTwo), hasLength(1), reason: '$again');
    expect(again.where(_heroList), hasLength(1), reason: '$again');
    expect(
      again.where((ask) => !_rowTwo(ask) && !_heroList(ask)).every(_details),
      isTrue,
      reason: '$again',
    );
    final back = explore.feedOf(ExploreMode.tmdb);
    expect(back.rows[1], isA<ExploreRowShown>());
    expect(back.hero, isA<ExploreHeroShown>());
    expect(tester.takeException(), isNull);
  });

  // Carry C-A (Ruling 3F-69): a covered page's rebuild, at a resize or a
  // new locale, sends nothing while Explore is hidden. The covered route is
  // offstage in the navigator's overlay, which lays it out no more, but it
  // is still built, and laid out again where its layout is dirty, so a slot
  // may be built and ask there, as the next case's drop makes them do; the
  // feed holds every ask made while Explore isn't watched (Ruling 3F-82,
  // I1), and Back asks it once. Here no generation moves: Back asks only
  // the row the cover cut.
  testWidgets('while a title page covers Explore, a resize and a new locale '
      'ask nothing, and Back asks only what the cover cut', (tester) async {
    final locale = ValueNotifier(const Locale('en'));
    addTearDown(locale.dispose);
    final script = ExploreScript(hold: _rowTwo);
    final explore = await _start(tester, script: script, locale: locale);
    await explore.openTitle();
    expect(script.cancels, 1);
    final rows = _builtRows(tester);
    script.hold = null;

    // A taller, wider window, then Hindi, then the window back.
    final asked = script.asked.length;
    final size = tester.view.physicalSize;
    tester.view.physicalSize = Size(size.width * 1.5, size.height * 2);
    await tester.pumpAndSettle();
    await _settle(tester);
    locale.value = const Locale('hi');
    await tester.pumpAndSettle();
    await _settle(tester);
    expect(
      script.asked.skip(asked),
      isEmpty,
      reason: 'nothing leaves while Explore is covered',
    );
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
    await _settle(tester);
    expect(script.asked.skip(asked), isEmpty, reason: 'still covered');

    // Back: the row the cover cut, once, and nothing more.
    await explore.back();
    final again = script.asked.skip(asked).toList();
    expect(again, hasLength(1), reason: '$again');
    expect(_rowTwo(again.single), isTrue, reason: '$again');
    expect(_builtRows(tester), rows);
    expect(tester.takeException(), isNull);
  });

  // Carry C-A after a drop (Ruling 3F-82, I1): a drop under a title page
  // gives the feed a new generation, and the shell builds Explore afresh
  // under the page; a resize and a new text size build it again there. The
  // feed holds whatever the page asks for while Explore is hidden, so
  // nothing leaves, and Back asks each row once. In TMDB mode, and in Anime
  // mode with row 2 loading at the cover, behind AniList's one queue.
  testWidgets('after a drop under a title page, a covered resize and a '
      'covered text size ask nothing, and Back asks each row once', (
    tester,
  ) async {
    for (final mode in kExploreFeedModes) {
      final why = mode.name;
      // Row 2's list waits: row 2 loads as the title page covers Explore.
      final script = ExploreScript(
        hold: (ask) => switch (mode) {
          ExploreMode.tmdb => _rowTwo(ask),
          _ => ask.section == kExploreAnimeRows[1],
        },
      );
      final explore = await _start(tester, script: script);
      if (mode == ExploreMode.anime) await explore.choose(mode);
      expect(
        explore.feedOf(mode).rows[1],
        isA<ExploreRowLoading>(),
        reason: why,
      );
      await _dragPage(tester, 300);
      await explore.openTitle('explore-${mode.name}.0.0');
      // Covered from here: nothing may leave until Back, the drop's fresh
      // screen included.
      script.hold = null;
      final asked = script.asked.length;
      final heard = explore.feed.length;
      explore.warn();
      await tester.pump();
      expect(explore.feed[heard], isA<ExploreFeedDropped>(), reason: why);
      expect(
        explore.feed.skip(heard).whereType<ExploreFeedDropped>(),
        hasLength(1),
        reason: why,
      );

      // Under the title page, the window resized and back, then the text
      // larger and back: nothing is asked.
      await _resize(tester);
      await _textSize(tester);
      expect(
        script.asked.skip(asked),
        isEmpty,
        reason: '$why: nothing leaves while Explore is covered',
      );
      expect(find.byType(TitleScreen), findsOneWidget, reason: why);
      // Held, not asked: the covered page wanted its slots, and the new
      // generation's rows and hero stay idle until Back.
      final held = (explore.feed.last as ExploreFeedLive).feedOf(mode);
      expect(held.hero, isA<ExploreHeroIdle>(), reason: why);
      expect(held.rows, everyElement(isA<ExploreRowIdle>()), reason: why);

      // Back: each row the page builds, and the hero, asked once and shown.
      await explore.back();
      final again = [for (final ask in script.asked.skip(asked)) '$ask'];
      expect(again, isNotEmpty, reason: why);
      expect(again.toSet(), hasLength(again.length), reason: '$why: $again');
      final feed = explore.feedOf(mode);
      final rows = _builtRows(tester);
      expect(rows, isNotEmpty, reason: why);
      for (final row in rows) {
        expect(feed.rows[row], isA<ExploreRowShown>(), reason: '$why: $row');
      }
      expect(feed.hero, isA<ExploreHeroShown>(), reason: why);
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  testWidgets('a return after the other mode was chosen shows that mode, at '
      'its own offset', (tester) async {
    final explore = await _start(tester);
    await _dragPage(tester, 400);
    final tmdb = _pageOffset(tester);
    expect(tmdb, isPositive);

    // Anime chosen, and Explore left at once: back on Anime, at its top,
    // not at TMDB's offset.
    await explore.choose(ExploreMode.anime);
    expect(_pageOffset(tester), 0);
    await explore.goTab(AppDestination.search);
    await explore.goTab(AppDestination.explore);
    expect(explore.view.mode, ExploreMode.anime);
    expect(_pageOffset(tester), 0, reason: "Anime's own offset");

    // Anime scrolled, TMDB chosen, Explore left: back on TMDB at its own;
    // then Anime at its own.
    await _dragPage(tester, 250);
    final anime = _pageOffset(tester);
    expect(anime, allOf(isPositive, isNot(tmdb)));
    await explore.choose(ExploreMode.tmdb);
    expect(_pageOffset(tester), tmdb);
    await explore.goTab(AppDestination.search);
    await explore.goTab(AppDestination.explore);
    expect(explore.view.mode, ExploreMode.tmdb);
    expect(_pageOffset(tester), tmdb, reason: "TMDB's own offset");
    await explore.choose(ExploreMode.anime);
    expect(_pageOffset(tester), anime, reason: "Anime's own offset");
    expect(tester.takeException(), isNull);
  });

  // The dispatch's pin: while a state shows, the page is no longer than the
  // view, so its offset goes to 0 and is kept so; a mode that passed through
  // a state comes back at its top, through a return too. Accepted.
  testWidgets('a mode that passed through a state comes back at its top, '
      'through a return', (tester) async {
    final explore = await _start(tester);
    await _dragPage(tester, 400);
    expect(_pageOffset(tester), isPositive);

    // An apply while every list fails: the page's failure, at the top.
    explore.script.fail = (ask) => !_heroList(ask) && !_details(ask);
    await explore.apply(_tmdbFilters);
    expect(explore.view.body, isA<ExploreFailed>());
    expect(_pageOffset(tester), 0);

    // Retry, the outage over: the page back, at its top, through a return.
    explore.script.fail = null;
    await tester.tap(findStop('explore-state.retry'));
    await _settle(tester);
    await tester.pumpAndSettle();
    expect(explore.view.body, isA<ExplorePage>());
    expect(_pageOffset(tester), 0);
    await explore.goTab(AppDestination.search);
    await explore.goTab(AppDestination.explore);
    expect(explore.view.body, isA<ExplorePage>());
    expect(_pageOffset(tester), 0, reason: 'at its top');
    expect(tester.takeException(), isNull);
  });

  testWidgets('after a drop Explore comes back fresh at its top, with its '
      'filters and languages kept', (tester) async {
    for (final way in _DropWay.values) {
      final why = way.why;
      final explore = await _start(tester);
      final first = _slide(tester);
      // Anime narrowed, its titles in romaji; then TMDB narrowed in French,
      // and moved.
      await explore.choose(ExploreMode.anime);
      await explore.apply(
        _animeFilters,
        titleLanguage: AniListTitleLanguage.romaji,
      );
      await explore.choose(ExploreMode.tmdb);
      await explore.apply(_tmdbFilters, language: _french);
      await _move(tester, ExploreMode.tmdb, 120);
      final moved = _placeOf(tester, ExploreMode.tmdb);
      expect([moved.page, moved.rail], everyElement(isPositive), reason: why);
      expect(moved.slide, isNot(first), reason: why);
      final header = tester.element(
        find.byType(ExploreHeader, skipOffstage: false),
      );
      final heard = explore.feed.length;
      bool isDrop(ExploreFeedState state) =>
          state is ExploreFeedDropped &&
          state.tmdbFilters == _tmdbFilters &&
          state.animeFilters == _animeFilters;
      // A card that row 1's moved rail shows.
      const card = 'explore-tmdb.0.3';

      switch (way) {
        case _DropWay.away:
          await explore.goTab(AppDestination.search);
          explore.warn();
          await tester.pump();
          expect(explore.feed.skip(heard).where(isDrop), hasLength(1));
          await explore.goTab(AppDestination.explore);
        case _DropWay.left:
          explore.warn();
          await tester.pumpAndSettle();
          expect(explore.feed.skip(heard), isEmpty, reason: '$why: shown');
          await explore.goTab(AppDestination.search);
          expect(explore.feed.skip(heard).where(isDrop), hasLength(1));
          await explore.goTab(AppDestination.explore);
        case _DropWay.covered:
          await explore.openTitle(card);
          explore.warn();
          await tester.pump();
          expect(explore.feed.skip(heard).where(isDrop), hasLength(1));
          await explore.back();
        case _DropWay.leftByCover:
          explore.warn();
          await tester.pumpAndSettle();
          expect(explore.feed.skip(heard), isEmpty, reason: '$why: shown');
          await explore.openTitle(card);
          expect(explore.feed.skip(heard).where(isDrop), hasLength(1));
          await explore.back();
      }

      // Fresh, at its top: the hero on its first slide, row 1's rail at its
      // start; the mode, the filters, the language and the title language
      // kept.
      expect(explore.view.mode, ExploreMode.tmdb, reason: why);
      expect(explore.view.filters, _tmdbFilters, reason: why);
      expect(explore.view.language, _french, reason: why);
      expect(_pageOffset(tester), 0, reason: '$why: at its top');
      expect(
        _slideAt(_slide(tester)),
        _slideAt(first),
        reason: '$why: the first slide',
      );
      expect(_railOffset(tester, 'explore-tmdb.0'), 0, reason: why);
      // By every way a new screen, built afresh under the title page too
      // (Ruling 3F-82, I2): its header is a new one, built with no clash,
      // and its chip row starts where it starts.
      expect(
        tester.element(find.byType(ExploreHeader, skipOffstage: false)),
        isNot(same(header)),
        reason: why,
      );
      expect(_chipsOffset(tester), 0, reason: why);
      await explore.choose(ExploreMode.anime);
      expect(explore.view.filters, _animeFilters, reason: why);
      expect(
        explore.view.titleLanguage,
        AniListTitleLanguage.romaji,
        reason: why,
      );
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  // Ruling 3F-82, I2: a title page over the shell changes nothing of the
  // tab's route, so the shell's forget at a drop reaches Explore's root
  // page itself, which builds Explore afresh under the page, on its new
  // page storage. What the viewer does after Back is Explore's own again,
  // and a tab return keeps it.
  testWidgets('after a drop under a title page and Back, a tab return keeps '
      'the place reached after Back', (tester) async {
    final explore = await _start(tester);
    await explore.apply(_tmdbFilters);
    await _dragPage(tester, 300);
    await explore.openTitle();
    final heard = explore.feed.length;
    explore.warn();
    await tester.pump();
    expect(explore.feed[heard], isA<ExploreFeedDropped>());
    expect(
      explore.feed.skip(heard).whereType<ExploreFeedDropped>(),
      hasLength(1),
    );
    await explore.back();
    expect(_pageOffset(tester), 0, reason: 'fresh, at its top');

    // The hero paged on, the chips, row 1's rail and the page moved; then
    // away on Search, and back.
    final first = _slide(tester);
    await _move(tester, ExploreMode.tmdb, 120);
    final moved = _placeOf(tester, ExploreMode.tmdb);
    expect(
      [moved.page, moved.rail, moved.chips],
      everyElement(isPositive),
      reason: 'moved after Back',
    );
    expect(moved.slide, isNot(first), reason: 'paged on');
    await explore.goTab(AppDestination.search);
    await explore.goTab(AppDestination.explore);
    expect(_placeOf(tester, ExploreMode.tmdb), moved, reason: 'kept');
    expect(tester.takeException(), isNull);
  });

  // Plan 3S, Task 3S-14: a page may stand at its top with no scroll to say
  // so. The other mode is another list; and the fresh page after a drop is
  // laid out under the title page. The pill stayed small over either, and on
  // a phone held sideways away, until the next drag.
  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.phoneLandscape,
  ]) {
    testWidgets('${preset.name}: Explore Anime chosen on a scrolled page puts '
        'the pill back over its top', (tester) async {
      final explore = await _start(tester, preset: preset);
      // A status bar of 47 dp: the header is in view still once the page has
      // moved as far as the pill needs.
      final bar = FakeViewPadding(top: 47 * preset.devicePixelRatio);
      tester.view
        ..viewPadding = bar
        ..padding = bar;
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetPadding);
      await tester.pumpAndSettle();
      await _dragPage(tester, 50);
      expect(_pageOffset(tester), isPositive);
      expect(_pillGaveWay(tester), isTrue);
      if (preset == FormFactorPreset.phoneLandscape) {
        // The source's pill is away with the shell's: chosen in a picker that was
        // opened before the page's last glide.
        await explore.choose(ExploreMode.anime);
      } else {
        await tester.tap(findStop('explore-source'));
        await tester.pumpAndSettle();
        await tester.tap(findStop('explore-sources.anime'));
        await tester.pumpAndSettle();
        await _settle(tester);
        await tester.pumpAndSettle();
      }
      expect(explore.view.mode, ExploreMode.anime);
      expect(_pageOffset(tester), 0);
      expect(_pillGaveWay(tester), isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('${preset.name}: after a drop under a title page, Back shows '
        'the pill over the fresh page', (tester) async {
      final explore = await _start(tester, preset: preset);
      await _dragPage(tester, 200);
      await explore.openTitle();
      expect(_pillGaveWay(tester), isTrue, reason: 'under the title page');
      final heard = explore.feed.length;
      explore.warn();
      await tester.pump();
      expect(explore.feed[heard], isA<ExploreFeedDropped>());
      await explore.back();
      expect(find.byType(TitleScreen), findsNothing);
      expect(_pageOffset(tester), 0);
      expect(_pillGaveWay(tester), isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('on a TV, after a drop under a title page and Back, a walk to '
      'a card, then a tab return: the card and the place kept', (tester) async {
    await _onEachTv((facts, why) async {
      final explore = await _start(
        tester,
        preset: FormFactorPreset.tv,
        facts: facts,
      );
      // The title page of row 3's card 7, a drop under it, and Back: the
      // hero, the page at its top.
      await press(tester, 'DDD');
      await tester.pumpAndSettle();
      await _settle(tester);
      await press(tester, 'RRRRRR');
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-tmdb.2.6', reason: why);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      await _settle(tester);
      expect(find.byType(TitleScreen), findsOneWidget, reason: why);
      final heard = explore.feed.length;
      explore.warn();
      await tester.pump();
      expect(explore.feed[heard], isA<ExploreFeedDropped>(), reason: why);
      expect(
        explore.feed.skip(heard).whereType<ExploreFeedDropped>(),
        hasLength(1),
        reason: why,
      );
      await explore.back();
      expect(focusedStopId(), 'explore-hero.art', reason: '$why: fresh');
      expect(_pageOffset(tester), 0, reason: '$why: at its top');

      // A walk to row 3's card 5, then away on Search, and back.
      await press(tester, 'DDD');
      await tester.pumpAndSettle();
      await _settle(tester);
      await press(tester, 'RRRR');
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-tmdb.2.4', reason: why);
      final page = _pageOffset(tester);
      final rail = _railOffset(tester, 'explore-tmdb.2');
      expect([page, rail], everyElement(isPositive), reason: why);
      await explore.goTab(AppDestination.search);
      await explore.goTab(AppDestination.explore);
      expect(focusedStopId(), 'explore-tmdb.2.4', reason: '$why: the card');
      expect(_pageOffset(tester), page, reason: '$why: the place');
      expect(_railOffset(tester, 'explore-tmdb.2'), rail, reason: why);
      expect(tester.takeException(), isNull, reason: why);
    });
  });

  testWidgets("a locale change while away builds every card's strings again", (
    tester,
  ) async {
    final locale = ValueNotifier(const Locale('en'));
    addTearDown(locale.dispose);
    final explore = await _start(tester, locale: locale);
    _expectWordsIn(tester, lookupAppLocalizations(const Locale('en')), 'en');

    // Covered by a title page: Hindi, then Back.
    await explore.openTitle();
    locale.value = const Locale('hi');
    await tester.pumpAndSettle();
    await explore.back();
    _expectWordsIn(
      tester,
      lookupAppLocalizations(const Locale('hi')),
      'hi, after a cover',
    );

    // On another tab: Kannada, then back.
    await explore.goTab(AppDestination.search);
    locale.value = const Locale('kn');
    await tester.pumpAndSettle();
    await explore.goTab(AppDestination.explore);
    _expectWordsIn(
      tester,
      lookupAppLocalizations(const Locale('kn')),
      'kn, after a tab',
    );
    expect(tester.takeException(), isNull);
  });

  // Moved from Task 3F-14 (Ruling 3F-76): the return's remembered card, and
  // the drop's fresh entry (Ruling 3F-18), by a tab and under a title page.
  testWidgets('a tab return lands on the remembered card, and after a drop on '
      'the hero at the top', (tester) async {
    await _onEachTv((facts, why) async {
      final explore = await _start(
        tester,
        preset: FormFactorPreset.tv,
        facts: facts,
      );
      expectFocus('explore-hero.art');
      await press(tester, 'DDD');
      await tester.pumpAndSettle();
      await _settle(tester);
      await press(tester, 'RRRRRR');
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-tmdb.2.6', reason: why);
      final page = _pageOffset(tester);
      final rail = _railOffset(tester, 'explore-tmdb.2');
      expect([page, rail], everyElement(isPositive), reason: why);

      final asked = explore.script.asked.length;
      await explore.goTab(AppDestination.search);
      await explore.goTab(AppDestination.explore);
      expect(focusedStopId(), 'explore-tmdb.2.6', reason: '$why: remembered');
      expect(_pageOffset(tester), page, reason: why);
      expect(_railOffset(tester, 'explore-tmdb.2'), rail, reason: why);
      expect(explore.script.asked.skip(asked), isEmpty, reason: why);

      // Dropped while away: the hero, the page at its top.
      await explore.goTab(AppDestination.search);
      explore.warn();
      await tester.pump();
      expect(explore.feed.last, isA<ExploreFeedDropped>(), reason: why);
      await explore.goTab(AppDestination.explore);
      expect(focusedStopId(), 'explore-hero.art', reason: '$why: fresh');
      expect(_pageOffset(tester), 0, reason: '$why: at its top');

      // Dropped under the title page of row 3's card 7: Back lands on the
      // hero too, the page at its top.
      await press(tester, 'DDD');
      await tester.pumpAndSettle();
      await _settle(tester);
      await press(tester, 'RRRRRR');
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-tmdb.2.6', reason: '$why: again');
      expect(_pageOffset(tester), isPositive, reason: why);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      await _settle(tester);
      expect(find.byType(TitleScreen), findsOneWidget, reason: why);
      final heard = explore.feed.length;
      explore.warn();
      await tester.pump();
      // The drop, heard; the shell then builds Explore afresh under the
      // title page, which builds the feed again (Ruling 3F-82, I2).
      expect(explore.feed[heard], isA<ExploreFeedDropped>(), reason: why);
      expect(
        explore.feed.skip(heard).whereType<ExploreFeedDropped>(),
        hasLength(1),
        reason: why,
      );
      await explore.back();
      expect(
        focusedStopId(),
        'explore-hero.art',
        reason: '$why: fresh after a cover',
      );
      expect(_pageOffset(tester), 0, reason: '$why: at its top, uncovered');
      expect(tester.takeException(), isNull, reason: why);
    });
  });

  // The dispatch's two situations: the stop the route focused last is gone
  // when Explore comes back, which a live landing under focus would have
  // moved on (Ruling 3F-41). Focus lands in view, on a stop that exists, by
  // the entry rule.
  testWidgets("on a TV, a return after the focused skeleton's row landed "
      'empty while away enters the next row that holds a stop', (tester) async {
    await _onEachTv((facts, why) async {
      ExploreFeedLive page(ExploreRowLoad four) => exploreLive(
        tmdb: exploreModeFeed(
          ExploreMode.tmdb,
          hero: exploreTmdbHero(3),
          every: exploreTmdbRow(8),
          rows: {3: four},
        ),
      );
      final (app, feed) = await _startFixed(
        tester,
        page(const ExploreRowLoading()),
        facts,
      );
      expectFocus('explore-hero.art');
      for (final row in [0, 1, 2, 3]) {
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'explore-tmdb.$row.0', reason: why);
      }
      final navigator = app.container.read(appNavigatorProvider);
      navigator.goTab(AppDestination.search);
      await tester.pumpAndSettle();
      feed.emit(page(const ExploreRowEmpty()));
      navigator.goTab(AppDestination.explore);
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-tmdb.4.0', reason: '$why: row 5');
      final card = tester.getRect(findStop('explore-tmdb.4.0'));
      final view = tester.getRect(_page);
      expect(card.top, greaterThanOrEqualTo(view.top), reason: why);
      expect(card.bottom, lessThanOrEqualTo(view.bottom), reason: why);
      expect(tester.takeException(), isNull, reason: why);
    });
  });

  testWidgets('on a TV, a return after a new generation came while away '
      "lands on the focused row's first stop, every row's card forgotten", (
    tester,
  ) async {
    await _onEachTv((facts, why) async {
      ExploreFeedLive page(int generation, ExploreRowLoad every) => exploreLive(
        tmdb: exploreModeFeed(
          ExploreMode.tmdb,
          generation: generation,
          hero: exploreTmdbHero(3),
          every: every,
        ),
      );
      final (app, feed) = await _startFixed(
        tester,
        page(1, exploreTmdbRow(8)),
        facts,
      );
      // Row 3's card 6 remembered, then a card of row 4 past its first
      // focused.
      await press(tester, 'DDD');
      await tester.pumpAndSettle();
      await press(tester, 'RRRRR');
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-tmdb.2.5', reason: why);
      await press(tester, 'D');
      await tester.pumpAndSettle();
      await press(tester, 'R');
      await tester.pumpAndSettle();
      final left = focusedStopId();
      expect(left, startsWith('explore-tmdb.3.'), reason: why);
      expect(left, isNot('explore-tmdb.3.0'), reason: why);
      final offset = _pageOffset(tester);

      // A new generation while away, as a language changed in Settings
      // makes: its rows load.
      final navigator = app.container.read(appNavigatorProvider);
      navigator.goTab(AppDestination.search);
      await tester.pumpAndSettle();
      feed.emit(page(3, const ExploreRowLoading()));
      navigator.goTab(AppDestination.explore);
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-tmdb.3.0', reason: '$why: row 4');
      expect(_pageOffset(tester), offset, reason: '$why: where it was');

      // The rows land: row 3 is entered on its first card, not its card 6.
      feed.emit(page(3, exploreTmdbRow(8)));
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-tmdb.3.0', reason: why);
      await press(tester, 'U');
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-tmdb.2.0', reason: '$why: forgotten');
      expect(tester.takeException(), isNull, reason: why);
    });
  });

  // Plan 3S, Task 3S-1b: the stop the route focused last is gone, and the page
  // is entered on its hero, which still loads. The header holds focus until it
  // lands; the kit's first focus stays where focus sits, and waits for nothing
  // more.
  testWidgets('on a TV, a return while the hero focused last loads anew, or '
      "with the TMDB key set meanwhile, waits on the header's Search and goes to "
      'the hero as it lands; a key pressed meanwhile keeps focus where it '
      'went', (tester) async {
    await _onEachTv((facts, why) async {
      ExploreFeedLive page(
        ExploreHeroLoad hero, {
        int generation = 1,
        ExploreRowLoad every = const ExploreRowLoading(),
        ExploreKeyState key = ExploreKeyState.usable,
      }) => exploreLive(
        tmdb: exploreModeFeed(
          ExploreMode.tmdb,
          generation: generation,
          key: key,
          hero: hero,
          every: every,
        ),
      );
      for (final (before, stop) in [
        (
          page(exploreTmdbHero(3), every: exploreTmdbRow(8)),
          'explore-hero.art',
        ),
        (
          page(const ExploreHeroIdle(), key: ExploreKeyState.missing),
          'explore-state.anime',
        ),
        (
          page(const ExploreHeroIdle(), key: ExploreKeyState.missing),
          'explore-state.key',
        ),
      ]) {
        for (final pressed in [false, true]) {
          final how = '$why, from $stop${pressed ? ', a key pressed' : ''}';
          final (app, feed) = await _startFixed(tester, before, facts);
          if (stop == 'explore-state.key') await press(tester, 'RR');
          expect(focusedStopId(), stop, reason: how);
          final navigator = app.container.read(appNavigatorProvider);
          navigator.goTab(AppDestination.search);
          await tester.pumpAndSettle();
          feed.emit(page(const ExploreHeroLoading(), generation: 3));
          navigator.goTab(AppDestination.explore);
          await tester.pumpAndSettle();
          expect(focusedStopId(), 'explore-search', reason: '$how: waits');
          if (pressed) {
            await press(tester, 'R');
            await tester.pumpAndSettle();
            expect(focusedStopId(), 'explore-filters', reason: how);
          }
          feed.emit(
            page(exploreTmdbHero(3), generation: 3, every: exploreTmdbRow(8)),
          );
          await tester.pumpAndSettle();
          expect(
            focusedStopId(),
            pressed ? 'explore-filters' : 'explore-hero.art',
            reason: how,
          );
          expect(_pageOffset(tester), 0, reason: '$how: at its top');
          expect(tester.takeException(), isNull, reason: how);
        }
      }
    });
  });

  // Plan 3S, decision 13: a person with a remote opens Explore while the list
  // its hero shows is on its way, and either waits or goes back into the rail.
  testWidgets('on a TV, Explore opened from the rail while it loads: focus '
      "waits on the header's Search and goes to the hero as it lands; a way "
      'into the rail meanwhile keeps focus there, the way back leads to the '
      'header, and one Down from it to the hero', (tester) async {
    ExploreFeedLive page(
      ExploreHeroLoad hero, [
      ExploreRowLoad every = const ExploreRowLoading(),
    ]) => exploreLive(
      tmdb: exploreModeFeed(ExploreMode.tmdb, hero: hero, every: every),
    );
    await _onEachTv((facts, why) async {
      for (final rtl in [false, true]) {
        for (final leaves in [false, true]) {
          final how = [
            why,
            if (rtl) 'right to left' else 'left to right',
            if (leaves) 'into the rail',
          ].join(', ');
          final app = await pumpRouterApp(
            tester,
            preset: FormFactorPreset.tv,
            location: '/library',
            textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
            overrides: [
              libraryWithoutStop(),
              exploreFeedProvider.overrideWith(
                () => FixedExploreFeed(page(const ExploreHeroLoading())),
              ),
              deviceFactsProvider.overrideWithValue(facts),
            ],
          );
          await tester.pumpAndSettle();
          expect(focusedStopId(), 'rail.library', reason: how);
          await press(tester, 'U');
          expect(focusedStopId(), 'rail.explore', reason: how);
          await press(tester, 'O');
          await tester.pumpAndSettle();
          expect(find.byType(ExploreScreen), findsOneWidget, reason: how);
          expect(focusedStopId(), 'explore-search', reason: '$how: waits');
          if (leaves) {
            // Past the source, the header's first.
            await press(tester, rtl ? 'R' : 'L');
            expect(focusedStopId(), 'explore-source', reason: how);
            await press(tester, rtl ? 'R' : 'L');
            expect(focusedStopId(), 'rail.explore', reason: how);
          }
          final feed = app.container.read(exploreFeedProvider.notifier);
          (feed as FixedExploreFeed).emit(
            page(exploreTmdbHero(3), exploreTmdbRow(8)),
          );
          await tester.pumpAndSettle();
          if (leaves) {
            expect(focusedStopId(), 'rail.explore', reason: '$how: stays');
            await press(tester, rtl ? 'L' : 'R');
            expect(focusedStopId(), 'explore-source', reason: how);
            await press(tester, 'D');
          }
          expect(focusedStopId(), 'explore-hero.art', reason: how);
          expect(_pageOffset(tester), 0, reason: '$how: at its top');
          expect(tester.takeException(), isNull, reason: how);
        }
      }
    });
  });

  testWidgets("on a TV, OK on the hero opens its slide's title page, and Back "
      'lands on the hero, on that slide, at the top of the page', (
    tester,
  ) async {
    await _onEachTv((facts, why) async {
      final explore = await _start(
        tester,
        preset: FormFactorPreset.tv,
        facts: facts,
      );
      expect(focusedStopId(), 'explore-hero.art', reason: why);
      await press(tester, 'R');
      await tester.pumpAndSettle();
      final slide = _slide(tester);
      expect(_slideAt(slide), startsWith('2 of'), reason: why);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      await _settle(tester);
      expect(find.byType(TitleScreen), findsOneWidget, reason: why);
      await explore.back();
      expect(find.byType(TitleScreen), findsNothing, reason: why);
      expect(focusedStopId(), 'explore-hero.art', reason: why);
      expect(_slide(tester), slide, reason: why);
      expect(_pageOffset(tester), 0, reason: why);
      // It rests under focus: past a slide's dwell, the slide is still there.
      await tester.pump(const Duration(seconds: 12));
      expect(_slide(tester), slide, reason: '$why: at rest');
      expect(tester.takeException(), isNull, reason: why);
    });
  });

  // Plan 3S, decision 13, and Ruling 3F-82, I2: the page built afresh under the
  // title page already waits for its hero as the remote's Back, a key, goes
  // down.
  testWidgets("on a TV, the remote's Back from a title page under which the "
      "feed dropped: focus waits on the header's Search while the hero loads, "
      'and goes to the hero as it lands; with no slide, to the first row that '
      "shows, one the page hasn't built among them", (tester) async {
    Future<void> openFirstCard(String why) async {
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-tmdb.0.0', reason: why);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      await _settle(tester);
      expect(find.byType(TitleScreen), findsOneWidget, reason: why);
    }

    Future<void> pressBack(String why) async {
      await press(tester, 'B');
      await tester.pumpAndSettle();
      await _settle(tester);
      await tester.pumpAndSettle();
      expect(find.byType(TitleScreen), findsNothing, reason: why);
    }

    await _onEachTv((facts, why) async {
      final explore = await _start(
        tester,
        preset: FormFactorPreset.tv,
        facts: facts,
      );
      await openFirstCard(why);
      explore.script.hold = _heroList;
      explore.warn();
      await tester.pump();
      await pressBack(why);
      expect(explore.script.held, 1, reason: '$why: the hero loads');
      expect(focusedStopId(), 'explore-search', reason: '$why: waits');
      explore.script.release();
      await _settle(tester);
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-hero.art', reason: why);
      expect(_pageOffset(tester), 0, reason: '$why: at its top');

      // No slide, and rows 1 and 2 empty: row 3, below TV-low's view.
      ExploreFeedLive page(
        int generation,
        ExploreHeroLoad hero,
        ExploreRowLoad first,
      ) => exploreLive(
        tmdb: exploreModeFeed(
          ExploreMode.tmdb,
          generation: generation,
          hero: hero,
          every: exploreTmdbRow(8),
          rows: {0: first, 1: first},
        ),
      );
      final (_, feed) = await _startFixed(
        tester,
        page(1, exploreTmdbHero(3), exploreTmdbRow(8)),
        facts,
      );
      await openFirstCard(why);
      feed.emit(
        const ExploreFeedDropped(
          tmdbFilters: ExploreFilters(),
          animeFilters: ExploreFilters(),
        ),
      );
      await tester.pump();
      feed.emit(page(2, const ExploreHeroNone(), const ExploreRowEmpty()));
      await tester.pump();
      await pressBack(why);
      expect(focusedStopId(), 'explore-tmdb.2.0', reason: '$why: no slide');
      expect(tester.takeException(), isNull, reason: why);
    });
  });

  // Ruling 3F-82, M1: the page writes its offset to the route's page storage
  // as a change of its extents moves it, and not as it scrolls, whose own
  // end saves the offset: so a glide down the page leaves the storage where
  // the page was until the glide ends.
  testWidgets("on a TV, a glide down the page leaves the route's storage "
      'where the page was until the glide ends', (tester) async {
    await _onEachTv((facts, why) async {
      await _startFixed(
        tester,
        exploreLive(
          tmdb: exploreModeFeed(
            ExploreMode.tmdb,
            hero: exploreTmdbHero(3),
            every: exploreTmdbRow(8),
          ),
        ),
        facts,
      );
      final page = tester.state<ScrollableState>(_page);
      Object? stored() =>
          PageStorage.maybeOf(page.context)?.readState(page.context);
      // Down to row 3, the page moved; then each Down glides on.
      await press(tester, 'DDD');
      await tester.pumpAndSettle();
      var frames = 0;
      for (var downs = 0; downs < 3; downs++) {
        final from = page.position.pixels;
        expect(stored(), from, reason: '$why: kept where it rests');
        await press(tester, 'D');
        while (page.position.isScrollingNotifier.value) {
          frames++;
          expect(stored(), from, reason: '$why: mid-glide, down $downs');
          await tester.pump(const Duration(milliseconds: 16));
        }
        await tester.pumpAndSettle();
        expect(
          stored(),
          page.position.pixels,
          reason: '$why: kept as the glide ended',
        );
      }
      expect(frames, isPositive, reason: '$why: the page glided');
      expect(tester.takeException(), isNull, reason: why);
    });
  });
}

/// The ways Explore's feed drops, the second and the third each by a tab and
/// by a cover: at once while another tab shows; while Explore shows, once it
/// is left; and at once while a page covers it.
enum _DropWay {
  away('dropped at once on another tab'),
  left('dropped as Explore was left for another tab'),
  covered('dropped at once under a title page'),
  leftByCover('dropped as a title page covered Explore');

  const _DropWay(this.why);

  /// What the way is, in a reason's words.
  final String why;
}
