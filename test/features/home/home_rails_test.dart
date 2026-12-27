// Plan 3E (Task 3E-7; Rulings 3E-9, 3E-10 and 3E-14, the rails' part;
// Rulings 3E-28 N2, 3E-33(b), 3E-36 M2, 3E-41(a) and 3E-42; the pre-flight's
// I2, N2 and M11; R3-13, R3-24, R3-25, R3-65, R3-70, HOME-28, HOME-29,
// TVN-10): Home's provider rails, HomeRailView over the kit's NfRail, and
// its page.
//
// - A rail per section of the shown feed, the hero's included, in the
//   feed's order, `home-row.<k>` by index (M11), titled by its section's key
//   on one line and heard whole; its cards posters with one caption line,
//   which open their title, and whose menu offers View details and
//   bookmarks (the shared showCardActions, one menu at a time).
// - Every rail has View all, whatever its count, which opens the section's
//   grid with the rail's items seeded under it (HomeController.openSection);
//   on a TV the row's end tile, which Right stays on and OK opens.
// - The page's rails in one lazy sliver list at NfRail.heightOf's extents:
//   a section that lands rebuilds its own rail alone, and its cards when its
//   generation moves (I2), which is by position, so a live section inserted
//   above leaves each rail showing its own section (N2); each rail fades in
//   once as Home's rows first show, out of the skeleton's row in its place,
//   never at a landing, and at once under Reduce Motion.
// - A locale change rebuilds the rails' cards with the new strings, though
//   their generation holds: each card reads its strings through its own
//   context (Ruling 3E-33(b)).
// - The page's scroll shrinks the phone's bottom pill and hides the
//   landscape top pill (over the real router); 200 % text; right to left.
//
// Home is pumped as the shell hosts it (pumpAppScreen), in the state
// homeScreenOverrides makes (Task 3E-2b), under an NfArtworkScope whose cache
// manager never answers (SilentCacheManager), so every picture stays loading,
// and under a toast host, as the app's. The bookmarks are faked so their
// state streams in fake time, and so is the toggle. Right to left is Arabic
// (1E Ruling 30). The goldens skip off Linux (skipGoldens); the kit-goldens
// workflow and the Ubuntu round draw them, and none is committed.
//
// Every package, provider, title, address and header is made up.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        NfArtwork,
        NfArtworkScope,
        NfBottomPill,
        NfContext,
        NfHero,
        NfMenuRow,
        NfPosterCard,
        NfRail,
        NfRailArt,
        NfRailEndKind,
        NfSkeleton,
        NfToastHost,
        NfTopPill,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart'
    show
        MultimediaContentType,
        ProviderSectionGrid,
        ProviderTitle,
        sectionNameOf;
import 'package:sky_data/sky_data.dart' show Bookmark, BookmarkStore;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, press, skipGoldens, stopNode;
import 'package:skystream/common/browse/bookmark_toggle.dart';
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/listing_address.dart';
import 'package:skystream/common/browse/provider_section_seeds.dart';
import 'package:skystream/common/browse/row_shape.dart' show RowShape;
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/home/continue_watching.dart';
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/home/application/home_controller.dart';
import 'package:skystream/features/home/application/home_view_state.dart';
import 'package:skystream/features/home/home.dart';
import 'package:skystream/features/home/presentation/home_hero.dart';
import 'package:skystream/features/home/presentation/home_rails.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../common/home/support/home_fakes.dart'
    show FakeHostChecks, alphaBase;
import '../../support/app_golden.dart';
import '../../support/pump_router_app.dart';
import '../../support/silent_cache_manager.dart';
import '../../support/title_seed_of.dart' show takeTitleSeed;
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/home_screen_fakes.dart';

final _english = AppLocalizationsEn();

/// `Alpha` chosen, and the view listing it, ready.
final _chosen = HomeChosen(alphaBase.id);
const _listed = AsyncData(HomeProviders([alphaBase]));

/// The headers Alpha's live art is fetched with.
const _headers = {'Referer': 'https://home.test/'};

/// The [i]th title of the section [key], as Home's snapshot holds it:
/// `<key> <i>` at `https://home.test/<key>/<i>`, with its poster and a year,
/// which a provider row never shows; or, [fresh], as it lands live:
/// `<key> <i>, fresh`, with its live poster and art headers. With no
/// [poster], it carries none, as over the real router, which has no
/// NfArtworkScope (Ruling 3B-33, M3).
BrowseItem _title(String key, int i, {bool fresh = false, bool poster = true}) {
  final title = fresh ? '$key $i, fresh' : '$key $i';
  return BrowseItem(
    title: title,
    target: ProviderTitle(
      alphaBase.plugin,
      'https://home.test/$key/$i',
      provider: alphaBase.provider,
      name: title,
    ),
    posterUrl: !poster
        ? null
        : fresh
        ? 'https://img.home.test/live/$key/$i.jpg'
        : 'https://img.home.test/$key/$i.jpg',
    artHeaders: fresh ? _headers : null,
    type: MultimediaContentType.movie,
    year: 2020 + i,
  );
}

/// The section [key] of [count] titles, `<key> 1` up, as the snapshot holds
/// them, or, [live], as they land live; with no [poster], posterless.
HomeSection _section(
  String key,
  int count, {
  bool live = false,
  bool poster = true,
}) => HomeSection(key, [
  for (var i = 1; i <= count; i++) _title(key, i, fresh: live, poster: poster),
], live: live);

/// Alpha's home, shown, of [sections], at [phase], with [failure].
HomeFeedShown _home(
  List<HomeSection> sections, {
  HomeFeedPhase phase = HomeFeedPhase.loaded,
  FailureReason? failure,
}) => HomeFeedShown(
  providerId: alphaBase.id,
  name: alphaBase.name,
  provider: alphaBase,
  sections: sections,
  phase: phase,
  failure: failure,
);

/// Alpha's home restoring, with no section yet: Home loads.
final _restoring = HomeFeedShown(
  providerId: alphaBase.id,
  name: alphaBase.name,
  provider: alphaBase,
  phase: HomeFeedPhase.restoring,
);

/// A section name longer than any rail's line has room for.
const _longName =
    'A section whose name is far longer than one line of any rail can hold';

/// The bookmarks, faked, so that their state streams in fake time: each
/// address's newest bookmark made from it, which [watchMadeFrom] gives as it
/// is listened to and then as [give] changes it. Every address watched is
/// noted in [watched], the hero's titles' among them.
///
/// A watch's cancel hands back no future: a card's menu reads the state once
/// (`watchMadeFrom(address).first`), and `first` completes only when its
/// cancel's future does. A cancelled subscription's future is one the root
/// zone completed, whose listeners run in the root zone's microtasks, which
/// fake time never runs: the menu would wait until the test ended.
final class _Bookmarks extends Fake implements BookmarkStore {
  final _made = <String, Bookmark?>{};
  final _changes = StreamController<String>.broadcast(sync: true);

  /// Every address watched, in order.
  final watched = <String>[];

  /// Makes [bookmark] the newest made from [address], or none.
  void give(String address, Bookmark? bookmark) {
    _made[address] = bookmark;
    _changes.add(address);
  }

  @override
  Stream<Bookmark?> watchMadeFrom(String address) {
    watched.add(address);
    StreamSubscription<String>? changes;
    late final StreamController<Bookmark?> out;
    out = StreamController<Bookmark?>(
      onListen: () {
        out.add(_made[address]);
        changes = _changes.stream.listen((changed) {
          if (changed == address) out.add(_made[address]);
        });
      },
      onCancel: () {
        final watching = changes;
        if (watching != null) unawaited(watching.cancel());
      },
    );
    return out.stream;
  }
}

/// A bookmark of the title at [url], made from [madeFrom].
Bookmark _bookmark(String url, {required String madeFrom}) => Bookmark(
  url: url,
  title: url,
  posterUrl: '',
  contentType: 'movie',
  addedAtMs: 1,
  madeFrom: madeFrom,
);

/// One add a [_Toggle] was asked: the item, the address it is made from, and
/// the scope its load runs under.
typedef _Add = ({BrowseItem item, String madeFrom, CallScope scope});

/// [BookmarkToggle], faked: it notes each add and remove, and answers each
/// add with [answer], or, while [pending] is set, when the case completes
/// it.
final class _Toggle implements BookmarkToggle {
  final adds = <_Add>[];
  final removes = <Bookmark>[];
  bool answer = true;
  Completer<bool>? pending;
  Completer<void>? removing;

  @override
  Future<bool> add(
    BrowseItem item, {
    required String madeFrom,
    required CallScope scope,
  }) async {
    adds.add((item: item, madeFrom: madeFrom, scope: scope));
    return pending?.future ?? answer;
  }

  @override
  Future<void> remove(Bookmark bookmark) async {
    removes.add(bookmark);
    await removing?.future;
  }
}

/// Home as a case pumped it, with its fakes.
final class _Home {
  _Home(this.tester, this.navigator, this.bookmarks, this.toggle);

  final WidgetTester tester;
  final FakeNavigator navigator;
  final _Bookmarks bookmarks;
  final _Toggle toggle;

  ProviderContainer get _container => ProviderScope.containerOf(
    tester.element(find.byType(NfToastHost)),
    listen: false,
  );

  /// The feed, held at what the case gives.
  FixedHomeFeed get feed =>
      _container.read(homeFeedProvider.notifier) as FixedHomeFeed;

  /// Continue watching, held at what the case gives.
  FixedContinueWatching get history =>
      _container.read(continueWatchingProvider.notifier)
          as FixedContinueWatching;

  /// The seeds Home's View all puts the rail's items in.
  ProviderSectionSeeds get seeds =>
      _container.read(providerSectionSeedsProvider);

  /// Home's view state, as its screen shows it.
  HomeViewState get view => _container.read(homeControllerProvider);
}

/// Pumps Home showing [feed], `Alpha` chosen, as the shell hosts it, laid out
/// like [preset], in [locale], or in the locale [localeOf] holds as it
/// changes, under Reduce Motion when [reduceMotion], Continue watching
/// holding [continueWatching] (no value for null), its art fetched through a
/// cache that never answers, its bookmarks [bookmarks] and its toggle
/// [toggle], under a toast host, which stays while [shown], when given, takes
/// Home away, and under the shell's chrome [insets] when given; then lets the
/// controller's state land.
Future<_Home> _pump(
  WidgetTester tester, {
  required HomeFeedState feed,
  List<ContinueWatchingItem>? continueWatching = const [],
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  ValueListenable<Locale>? localeOf,
  ValueListenable<bool>? shown,
  bool reduceMotion = false,
  _Bookmarks? bookmarks,
  _Toggle? toggle,
  EdgeInsetsDirectional? insets,
}) async {
  final navigator = FakeNavigator();
  final store = bookmarks ?? _Bookmarks();
  final adds = toggle ?? _Toggle();
  Widget screen = const HomeScreen(openPicker: _dismissed);
  // The shell's chrome round Home's page, as the shell keeps it (Task 3F-13c).
  if (insets != null) screen = ShellInsets(insets: insets, child: screen);
  if (localeOf != null) {
    screen = ValueListenableBuilder<Locale>(
      valueListenable: localeOf,
      builder: (context, shown, home) =>
          Localizations.override(context: context, locale: shown, child: home),
      child: screen,
    );
  }
  if (shown != null) {
    screen = ValueListenableBuilder<bool>(
      valueListenable: shown,
      builder: (context, on, home) => on ? home! : const SizedBox.shrink(),
      child: screen,
    );
  }
  await pumpAppScreen(
    tester,
    NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: SilentCacheManager(),
      child: NfToastHost(
        suppressed: const AlwaysStoppedAnimation<bool>(false),
        child: screen,
      ),
    ),
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: [
      ..._overrides(feed, store, adds, continueWatching: continueWatching),
      appNavigatorProvider.overrideWithValue(navigator),
    ],
  );
  await _land(tester);
  return _Home(tester, navigator, store, adds);
}

/// What puts Home on [feed], `Alpha` chosen, with the bookmarks [store], the
/// toggle [toggle] and Continue watching [continueWatching]: without the
/// app's navigator, which a case gives itself, or the router harness does.
List<Override> _overrides(
  HomeFeedState feed,
  _Bookmarks store,
  _Toggle toggle, {
  List<ContinueWatchingItem>? continueWatching = const [],
}) => [
  for (final override in homeScreenOverrides(
    choice: _chosen,
    view: _listed,
    feed: feed,
    continueWatching: continueWatching,
    bookmarks: store,
  ))
    if (override.origin != appNavigatorProvider) override,
  bookmarkToggleProvider.overrideWithValue(toggle),
  hostChecksProvider.overrideWithValue(FakeHostChecks()),
];

/// A picker opener whose picker the person dismisses.
Future<ProviderPick?> _dismissed(
  BuildContext context, {
  required HomeChoiceState choice,
}) async => null;

/// The rows' goldens' home: Trending, the hero's section, and Popular.
final _golden = [
  _section('Trending', 7, live: true),
  _section('Popular', 8, live: true),
];

/// Grows the test's surface, keeping its width, until Home shows
/// its header, its hero and its first two rails whole, as the rows' goldens
/// promise: the preset's own window holds the hero and the top of one rail
/// on a tablet, a desktop and a TV. Home is laid out first on a surface tall
/// enough for both rails, with the hero at its widest, then the surface is
/// cut to the second rail's foot and the page's bottom gap, where the hero
/// keeps that size. Then lets a TV's first focus draw its ring on the hero's
/// art. Gives the surface's size; the test's end puts the preset's back.
Future<Size> _showTwoRails(WidgetTester tester) async {
  final view = tester.view;
  final ratio = view.devicePixelRatio;
  final width = view.physicalSize.width / ratio;
  addTearDown(view.resetPhysicalSize);
  view.physicalSize = Size(width, 2400) * ratio;
  await tester.pumpAndSettle();
  final foot = tester.getRect(_rail(1)).bottom;
  final gap = tester.element(find.byType(HomeScreen)).nf.spacing.s24;
  view.physicalSize = Size(width, foot + gap) * ratio;
  await tester.pumpAndSettle();
  return view.physicalSize / ratio;
}

/// Lets the controller's state land after a change, a microtask on, and
/// draws the frame it lands in.
Future<void> _land(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

/// The rail at [index] on Home, its NfRail `home-row.<index>`: built, on
/// screen or in the page's cache, unless [onstage], on screen alone.
Finder _rail(int index, {bool onstage = false}) => find.byWidgetPredicate(
  (widget) => widget is NfRail && widget.id == 'home-row.$index',
  description: 'rail home-row.$index',
  skipOffstage: onstage,
);

/// The card [i] of the rail at [index], built.
Finder _card(int index, int i) => find.byWidgetPredicate(
  (widget) => widget is NfPosterCard && widget.stopId == 'home-row.$index.$i',
  description: 'card home-row.$index.$i',
  skipOffstage: false,
);

/// The cards the rail at [index] has built, in their order, on screen or
/// not: both finders skip nothing, as `descendant` keeps what its
/// [matching] finder finds on its own.
List<NfPosterCard> _cardsOf(WidgetTester tester, int index) =>
    tester
        .widgetList<NfPosterCard>(
          find.descendant(
            of: _rail(index),
            matching: find.byType(NfPosterCard, skipOffstage: false),
            skipOffstage: false,
          ),
        )
        .toList()
      ..sort((a, b) => a.order!.compareTo(b.order!));

/// The row of the open card menu that says [label]: what takes its tap.
Finder _menuRow(String label) => find.widgetWithText(NfMenuRow, label);

/// Home's page: its vertical scrollable.
Finder get _page => find
    .descendant(
      of: find.byKey(const PageStorageKey<String>('home')),
      matching: find.byType(Scrollable),
    )
    .first;

/// Scrolls Home's page down until the rail at [index] is on screen.
Future<void> _reach(WidgetTester tester, int index) async {
  await tester.dragUntilVisible(
    _rail(index, onstage: true),
    _page,
    const Offset(0, -120),
  );
  await tester.pump();
}

/// How much of [finder] shows through every fade above it, on Home.
double _shown(WidgetTester tester, Finder finder) {
  var shown = 1.0;
  for (final fade in tester.widgetList<FadeTransition>(
    find.ancestor(of: finder, matching: find.byType(FadeTransition)),
  )) {
    shown *= fade.opacity.value;
  }
  for (final opacity in tester.widgetList<Opacity>(
    find.ancestor(of: finder, matching: find.byType(Opacity)),
  )) {
    shown *= opacity.opacity;
  }
  return shown;
}

/// The extent of each provider rail on Home's layout: NfRail.heightOf for a
/// poster rail of one caption line whose heading opens it (Ruling 3E-9), and
/// the row gap above it, which is its own (plan 3I, decision 17).
double _railHeight(WidgetTester tester) {
  final context = tester.element(find.byType(HomeScreen));
  return NfRail.heightOf(
    context,
    art: NfRailArt.poster,
    captionLines: 1,
    end: NfRailEndKind.page,
    gap: context.nf.spacing.rowGap,
  );
}

/// The arrow behind the heading of the rail at [index], built.
Finder _arrow(int index) => find.descendant(
  of: _rail(index),
  matching: find.byKey(const ValueKey<String>('nf.arrow'), skipOffstage: false),
  skipOffstage: false,
);

/// The strings of [locale].
AppLocalizations _l10n(Locale locale) => lookupAppLocalizations(locale);

/// The shell's chrome on a TV: the rail's room at the start, 40 dp, the
/// board's 88 px content line less the gutter (Task 3F-13c).
const _tvChrome = EdgeInsetsDirectional.only(start: 40);

/// How far what [finder] finds starts from the start edge of Home's window:
/// from its left in left-to-right, and from its right in right-to-left.
double _fromStart(WidgetTester tester, Finder finder) {
  final home = tester.element(find.byType(HomeScreen));
  final rect = tester.getRect(finder);
  return Directionality.of(home) == TextDirection.ltr
      ? rect.left
      : MediaQuery.sizeOf(home).width - rect.right;
}

/// The hero's title, whose start is its words'.
final Finder _heroTitle = find.byKey(const ValueKey<String>('nf.hero.title'));
final Finder _heroArt = find.byKey(const ValueKey<String>('nf.hero.art'));

/// The skeleton's row 0 while Home loads: its title's bar, the first of its
/// shapes that has no height of its own, or, with [box], its first card's
/// box, the first that has one.
Finder _skeletonShape({bool box = false}) {
  final shape = find
      .descendant(
        of: find.byKey(
          const ValueKey<String>('home.skeleton.row.0'),
          skipOffstage: false,
        ),
        matching: find.byType(NfSkeleton, skipOffstage: false),
        skipOffstage: false,
      )
      .evaluate()
      .firstWhere(
        (element) => ((element.widget as NfSkeleton).height != null) == box,
      );
  return find.byElementPredicate(
    (element) => element == shape,
    description: box
        ? "the skeleton row's first box"
        : "the skeleton row's title bar",
    skipOffstage: false,
  );
}

/// The title of the rail at [index], [title], built.
Finder _railTitle(int index, String title) => find.descendant(
  of: _rail(index),
  matching: find.text(title, skipOffstage: false),
  skipOffstage: false,
);

/// The row's view of the rail at [index]: its horizontal scrollable, built.
Finder _railView(int index) => find
    .descendant(
      of: _rail(index),
      matching: find.byType(Scrollable, skipOffstage: false),
      skipOffstage: false,
    )
    .first;

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets("a rail per section in the feed's order, the hero's included, "
      'its id home-row.<k> by index, each titled by its section\'s key, its '
      'cards posters with one caption line', (tester) async {
    // Popular, then Trending, the hero's, then a name no id may carry.
    final sections = [
      _section('Popular', 5, live: true),
      _section('Trending', 7, live: true),
      _section('New & Noteworthy: 2026', 3, live: true),
    ];
    final home = await _pump(tester, feed: _home(sections));
    final rails = (home.view.body as HomeRowsBody).rails;
    // The hero shows Trending, and Trending keeps its rail (R3-13).
    expect(
      tester.widget<HomeHeroView>(find.byType(HomeHeroView)).hero.sectionKey,
      'Trending',
    );
    final height = _railHeight(tester);
    double? above;
    for (final (k, section) in sections.indexed) {
      await _reach(tester, k);
      final why = 'rail $k';
      // HomeRailView of index k draws it.
      expect(
        tester
            .widget<HomeRailView>(
              find.ancestor(of: _rail(k), matching: find.byType(HomeRailView)),
            )
            .index,
        k,
        reason: why,
      );
      final rail = tester.widget<NfRail>(_rail(k));
      expect(
        [
          rail.id,
          rail.title,
          rail.itemCount,
          rail.maxItems,
          rail.art,
          rail.captionLines,
          rail.generation,
          rail.end?.label,
          rail.end?.isPage,
        ],
        [
          'home-row.$k',
          section.key,
          section.items.length,
          kHomeRailMaxItems,
          NfRailArt.poster,
          1,
          rails[k].generation,
          _english.viewAll,
          true,
        ],
        reason: why,
      );
      // At NfRail.heightOf's extent, one under the other, in order.
      final box = tester.getRect(_rail(k));
      expect(box.height, height, reason: why);
      if (above != null) {
        expect(box.top, greaterThan(above), reason: why);
      }
      above = box.top;
      final cards = _cardsOf(tester, k);
      expect(cards, isNotEmpty, reason: why);
      for (final card in cards) {
        final i = card.order!;
        final item = section.items[i];
        final art = card.artwork as NfArtwork;
        expect(
          [
            card.stopId,
            card.title,
            card.subtitle,
            card.moreLabel,
            art.url,
            art.kind,
            art.headers,
            art.fallbackTitle,
          ],
          [
            'home-row.$k.$i',
            item.title,
            // One caption line: a provider row shows no year (R3-25).
            null,
            'More options',
            item.posterUrl,
            ArtworkKind.poster,
            item.artHeaders,
            item.title,
          ],
          reason: '$why card $i',
        );
      }
    }
  });

  testWidgets("a tap on the heading of every rail with more titles than are in "
      "sight opens the section's grid with its items seeded", (tester) async {
    // One title, in sight whole; as many as a rail shows; one more; a section
    // whole, 40; and a name whose leading U+FEFF a location drops (M6).
    final sections = [
      _section('One', 1, live: true),
      _section('Twenty', 20, live: true),
      _section('More', 21, live: true),
      _section('Whole', 40, live: true),
      _section('﻿Marked', 12, live: true),
    ];
    final home = await _pump(tester, feed: _home(sections));
    for (final (k, section) in sections.indexed) {
      await _reach(tester, k);
      final why = 'rail $k, ${section.items.length} titles';
      final rail = tester.widget<NfRail>(_rail(k));
      expect(
        [rail.itemCount, rail.end?.label, rail.end?.isPage],
        [section.items.length, _english.viewAll, true],
        reason: why,
      );
      final heading = findStop('home-row.$k.viewAll');
      if (section.items.length == 1) {
        expect(heading, findsNothing, reason: '$why: nothing more to view');
        expect(_arrow(k), findsNothing, reason: '$why: nothing more to view');
        continue;
      }
      expect(heading, findsOneWidget, reason: why);
      expect(_arrow(k), findsOneWidget, reason: why);
      // On the row's own name: no other word says it.
      expect(
        find.descendant(of: _rail(k), matching: find.text(_english.viewAll)),
        findsNothing,
        reason: why,
      );
      await tester.tap(_railTitle(k, section.key));
      await tester.pump();
      final name = sectionNameOf(section.key);
      final target = ProviderSectionGrid(alphaBase.id, name, name: name);
      expect(home.navigator.grids.last, target, reason: why);
      // The section whole, as the rail holds it, not the 20 it shows.
      expect(home.seeds.take(target), section.items, reason: why);
    }
    expect(home.navigator.grids, hasLength(sections.length - 1));
    expect(
      home.navigator.grids.last,
      const ProviderSectionGrid(
        'skystream:dev.skystream.home.alpha',
        'Marked',
        name: 'Marked',
      ),
    );
  });

  // Ruling 3E-64(c), the final review's M2: a section whose name is blank,
  // empty, spaces only or U+FEFF only, has no location its View all could
  // open (its grid's target names no section, so the press opened nothing),
  // so its rail has no end: off a TV its heading is no button and has no
  // arrow, and a TV has no end tile. It shows its first 20 titles, as a rail
  // does, and the rails beside it keep theirs.
  testWidgets('a section whose name is blank has no page of its own, no arrow '
      'and no button, and the rails beside it keep theirs', (tester) async {
    const blank = {1, 2, 3};
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      // Each with more titles than are in sight, and on a TV few enough for the
      // end tile to be built.
      final count = preset == FormFactorPreset.desktop ? 12 : 7;
      final sections = [
        _section('Before', count, live: true),
        _section('', 25, live: true),
        _section('   ', count, live: true),
        _section('\u{FEFF}', count, live: true),
        _section('After', count, live: true),
      ];
      final home = await _pump(tester, feed: _home(sections), preset: preset);
      for (final (k, section) in sections.indexed) {
        await _reach(tester, k);
        final why = '${preset.name}, rail $k';
        final open = !blank.contains(k);
        final rail = tester.widget<NfRail>(_rail(k));
        expect(rail.end?.label, open ? _english.viewAll : null, reason: why);
        expect(
          findStop('home-row.$k.viewAll', skipOffstage: false),
          open && !preset.isTv ? findsOneWidget : findsNothing,
          reason: '$why: the heading, a button off a TV',
        );
        expect(
          _arrow(k),
          open && !preset.isTv ? findsOneWidget : findsNothing,
          reason: '$why: the arrow off a TV',
        );
        expect(
          findStop('home-row.$k.end', skipOffstage: false),
          open && preset.isTv ? findsOneWidget : findsNothing,
          reason: '$why: the end tile on a TV',
        );
        expect(
          math.min(rail.itemCount, rail.maxItems),
          math.min(section.items.length, kHomeRailMaxItems),
          reason: '$why: its first 20 titles',
        );
      }
      expect(home.navigator.grids, isEmpty);
      expect(tester.takeException(), isNull, reason: preset.name);
    }
  });

  testWidgets("a wide row's card tells the title's page that its picture is "
      'wide', (tester) async {
    final HomeSection(:key, :items) = _section('Popular', 4, live: true);
    final home = await _pump(
      tester,
      feed: _home([HomeSection(key, items, live: true, shape: RowShape.wide)]),
    );
    await tester.tap(_card(0, 1));
    await tester.pump();
    expect(home.navigator.targets, [items[1].target]);
    expect(
      takeTitleSeed(tester, HomeScreen, items[1].target),
      TitleSeed(items[1].inLandscape()),
    );
  });

  testWidgets('a card opens its title, and its menu offers View details and '
      'bookmarks', (tester) async {
    final sections = [
      _section('Popular', 4, live: true),
      _section('Trending', 4, live: true),
    ];
    final bookmarks = _Bookmarks();
    final toggle = _Toggle();
    final home = await _pump(
      tester,
      feed: _home(sections),
      bookmarks: bookmarks,
      toggle: toggle,
    );
    final item = sections[0].items[1];
    final address = listingAddressOf(item.target)!;
    final card = _card(0, 1);
    // A tap opens its title, with no auto-play.
    await tester.tap(card);
    await tester.pump();
    expect(home.navigator.targets, [item.target]);
    expect(home.navigator.autoPlays, [false]);
    expect(
      takeTitleSeed(tester, HomeScreen, item.target),
      TitleSeed(item),
      reason: 'the page starts with the card',
    );

    // A long press opens its menu, the state read from where the card lists
    // its title: View details, then Add to bookmarks.
    final watched = bookmarks.watched.length;
    await tester.longPress(card);
    await tester.pumpAndSettle();
    expect(bookmarks.watched.sublist(watched), [address]);
    expect(find.text('View details'), findsOneWidget);
    expect(find.text('Add to bookmarks'), findsOneWidget);
    expect(find.text('Remove from bookmarks'), findsNothing);
    // The add, made from the card's address, its load under a scope of its
    // own, which Home cancels as it goes (rule 11).
    toggle.pending = Completer<bool>();
    await tester.tap(_menuRow('Add to bookmarks'));
    await tester.pumpAndSettle();
    expect(toggle.adds, hasLength(1));
    expect(toggle.adds.single.item, item);
    expect(toggle.adds.single.madeFrom, address);
    expect(toggle.adds.single.scope.isCancelled, isFalse);
    expect(find.text('Added to bookmarks'), findsNothing, reason: 'not yet');
    toggle.pending!.complete(true);
    toggle.pending = null;
    await tester.pumpAndSettle();
    // Nothing on the card shows it, so a toast says it worked, once (plan 3I,
    // decision 21).
    expect(find.text('Added to bookmarks'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('Added to bookmarks'), findsNothing);

    // Bookmarked from that address: Remove from bookmarks, which removes it.
    final mark = _bookmark(item.target.toString(), madeFrom: address);
    bookmarks.give(address, mark);
    await tester.longPress(card);
    await tester.pumpAndSettle();
    expect(find.text('Remove from bookmarks'), findsOneWidget);
    expect(find.text('Add to bookmarks'), findsNothing);
    toggle.removing = Completer<void>();
    await tester.tap(_menuRow('Remove from bookmarks'));
    await tester.pumpAndSettle();
    expect(toggle.removes, [mark]);
    expect(find.text('Removed from bookmarks'), findsNothing, reason: 'yet');
    toggle.removing!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Removed from bookmarks'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    // View details opens the title.
    await tester.longPress(card);
    await tester.pumpAndSettle();
    await tester.tap(_menuRow('View details'));
    await tester.pumpAndSettle();
    expect(home.navigator.targets, [item.target, item.target]);
    expect(home.navigator.autoPlays, [false, false]);
    expect(takeTitleSeed(tester, HomeScreen, item.target), TitleSeed(item));

    // An add still running when Home goes is cancelled with it.
    bookmarks.give(address, null);
    toggle.pending = Completer<bool>();
    await tester.longPress(card);
    await tester.pumpAndSettle();
    await tester.tap(_menuRow('Add to bookmarks'));
    await tester.pumpAndSettle();
    final running = toggle.adds.last.scope;
    expect(running.isCancelled, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(running.isCancelled, isTrue);
  });

  testWidgets('Home gone mid-add, its toast host staying, toasts nothing, its '
      'add cancelled with it', (tester) async {
    // 3G-12b review M1, on Home too: the toast host outlives Home here, as
    // the app's does, so a toast through anything but the mounted screen
    // shows.
    final sections = [
      _section('Popular', 4, live: true),
      _section('Trending', 4, live: true),
    ];
    final toggle = _Toggle();
    final show = ValueNotifier<bool>(true);
    addTearDown(show.dispose);
    await _pump(tester, feed: _home(sections), toggle: toggle, shown: show);
    toggle.pending = Completer<bool>();
    await tester.longPress(_card(0, 1));
    await tester.pumpAndSettle();
    await tester.tap(_menuRow('Add to bookmarks'));
    await tester.pumpAndSettle();
    final running = toggle.adds.single.scope;
    expect(running.isCancelled, isFalse);

    show.value = false;
    await tester.pump();
    expect(find.byType(HomeScreen), findsNothing);
    expect(find.byType(NfToastHost), findsOneWidget);
    expect(running.isCancelled, isTrue, reason: 'cancelled with Home');
    toggle.pending!.complete(false);
    await tester.pumpAndSettle();
    expect(
      find.text("Couldn't add to bookmarks"),
      findsNothing,
      reason: 'a gone Home toasts nothing',
    );
  });

  testWidgets("a rail's failed add says so in a toast, once, with its rail on "
      'screen or after the page has let the rail go (Ruling 3E-46)', (
    tester,
  ) async {
    final sections = [
      for (var s = 1; s <= 12; s++) _section('Section $s', 6, live: true),
    ];
    final toggle = _Toggle();
    await _pump(tester, feed: _home(sections), toggle: toggle);
    const failed = "Couldn't add to bookmarks";
    Future<void> addFromRail0() async {
      await tester.longPress(_card(0, 1));
      await tester.pumpAndSettle();
      await tester.tap(_menuRow('Add to bookmarks'));
      await tester.pumpAndSettle();
    }

    // The rail on screen: the add fails, and the toast says so once.
    toggle.pending = Completer<bool>();
    await addFromRail0();
    toggle.pending!.complete(false);
    await tester.pumpAndSettle();
    expect(find.text(failed), findsOneWidget);
    expect(find.text('Added to bookmarks'), findsNothing);
    // The toast goes after its 4 s, and none was waiting behind it, which would
    // stay for 3 s more.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text(failed), findsNothing);
    expect(find.text('Added to bookmarks'), findsNothing);

    // The page scrolled so far down while the add runs that it lets the rail
    // go: the failure still says so, once, through Home's own toast host.
    toggle.pending = Completer<bool>();
    await addFromRail0();
    await tester.drag(_page, const Offset(0, -2400));
    await tester.pumpAndSettle();
    expect(_rail(0), findsNothing, reason: 'the page let the rail go');
    expect(toggle.adds.last.scope.isCancelled, isFalse);
    toggle.pending!.complete(false);
    await tester.pumpAndSettle();
    expect(find.text(failed), findsOneWidget);
    expect(toggle.adds, hasLength(2));
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
  });

  testWidgets('a bookmark that lands after its rail went still says that it '
      'worked (plan 3I, decision 21)', (tester) async {
    final toggle = _Toggle();
    await _pump(
      tester,
      feed: _home([
        for (var s = 1; s <= 12; s++) _section('Section $s', 6, live: true),
      ]),
      toggle: toggle,
    );
    toggle.pending = Completer<bool>();
    await tester.longPress(_card(0, 1));
    await tester.pumpAndSettle();
    await tester.tap(_menuRow('Add to bookmarks'));
    await tester.pumpAndSettle();
    await tester.drag(_page, const Offset(0, -2400));
    await tester.pumpAndSettle();
    expect(_rail(0), findsNothing, reason: 'the page let the rail go');
    toggle.pending!.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('Added to bookmarks'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  testWidgets('a bookmark that lands while another page covers Home says '
      'nothing there, nor once Home is back', (tester) async {
    final toggle = _Toggle();
    await _pump(
      tester,
      feed: _home([
        _section('Popular', 4, live: true),
        _section('Trending', 4, live: true),
      ]),
      toggle: toggle,
    );
    toggle.pending = Completer<bool>();
    await tester.longPress(_card(0, 1));
    await tester.pumpAndSettle();
    await tester.tap(_menuRow('Add to bookmarks'));
    await tester.pumpAndSettle();
    final pages = Navigator.of(
      tester.element(find.byType(HomeScreen)),
      rootNavigator: true,
    );
    unawaited(
      pages.push(
        PageRouteBuilder<void>(
          pageBuilder: (_, _, _) => const Text('Another title'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Another title'), findsOneWidget);
    toggle.pending!.complete(true);
    await tester.pumpAndSettle();
    // The toasts' host lies under the page here, so it would be off stage.
    final said = find.text('Added to bookmarks', skipOffstage: false);
    expect(said, findsNothing);
    pages.pop();
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(said, findsNothing);
  });

  testWidgets('a section that lands live rebuilds its own rail alone, and '
      'builds its cards again: at the same count the live titles and art '
      'show', (tester) async {
    // Trending, the hero's, then Popular, then New, from the snapshot.
    final snapshot = [
      _section('Trending', 5),
      _section('Popular', 5),
      _section('New', 5),
    ];
    final home = await _pump(
      tester,
      feed: _home(snapshot, phase: HomeFeedPhase.loading),
      preset: FormFactorPreset.tabletPortrait,
    );
    // What each built rail is, and the cards it built.
    Map<int, (NfRail, List<NfPosterCard>)> built() => {
      for (var k = 0; k < snapshot.length; k++)
        if (_rail(k).evaluate().isNotEmpty)
          k: (tester.widget<NfRail>(_rail(k)), _cardsOf(tester, k)),
    };
    final before = built();
    expect(before.keys, [0, 1, 2]);
    // Popular lands live: as many titles, each another.
    final live = _section('Popular', 5, live: true);
    home.feed.emit(
      _home([snapshot[0], live, snapshot[2]], phase: HomeFeedPhase.loading),
    );
    await _land(tester);
    final after = built();
    expect(after.keys, [0, 1, 2]);
    // Popular's rail is built again, under a new generation, and so are its
    // cards: the live titles, posters and headers.
    final (rail, cards) = after[1]!;
    expect(rail, isNot(same(before[1]!.$1)));
    expect(rail.generation, isNot(before[1]!.$1.generation));
    expect(cards, hasLength(before[1]!.$2.length));
    for (final card in cards) {
      final item = live.items[card.order!];
      final art = card.artwork as NfArtwork;
      expect(
        [card.title, art.url, art.headers],
        [item.title, item.posterUrl, _headers],
        reason: 'card ${card.order}',
      );
      expect(card, isNot(same(before[1]!.$2[card.order!])));
    }
    // The others are the same rails, with the same cards: their builders
    // were not called.
    for (final k in [0, 2]) {
      expect(after[k]!.$1, same(before[k]!.$1), reason: 'rail $k');
      final kept = after[k]!.$2;
      expect(kept, hasLength(before[k]!.$2.length), reason: 'rail $k');
      for (var i = 0; i < kept.length; i++) {
        expect(kept[i], same(before[k]!.$2[i]), reason: 'rail $k card $i');
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a live section inserted above shifts the rails below it, and '
      "each shows its own section's posters under its own title", (
    tester,
  ) async {
    final first = [
      _section('Alpha', 4, live: true),
      _section('Beta', 4, live: true),
    ];
    final home = await _pump(
      tester,
      feed: _home(first),
      preset: FormFactorPreset.tabletPortrait,
    );
    // The rails' elements, by position.
    final at0 = tester.element(_rail(0));
    final at1 = tester.element(_rail(1));
    final generations = [
      for (var k = 0; k < 2; k++) tester.widget<NfRail>(_rail(k)).generation,
    ];
    // A live section the snapshot lacked lands above them both.
    final inserted = _section('Gamma', 4, live: true);
    final second = [inserted, ...first];
    home.feed.emit(_home(second));
    await _land(tester);
    for (final (k, section) in second.indexed) {
      final why = 'rail $k, ${section.key}';
      final rail = tester.widget<NfRail>(_rail(k));
      expect(rail.title, section.key, reason: why);
      final cards = _cardsOf(tester, k);
      expect(cards, isNotEmpty, reason: why);
      for (final card in cards) {
        final item = section.items[card.order!];
        expect(
          [card.title, (card.artwork as NfArtwork).url, card.stopId],
          [item.title, item.posterUrl, 'home-row.$k.${card.order}'],
          reason: '$why card ${card.order}',
        );
      }
    }
    // By position (M11, N2): each place keeps its element, which now shows
    // the section at it, under a generation it never had.
    expect(tester.element(_rail(0)), same(at0));
    expect(tester.element(_rail(1)), same(at1));
    for (var k = 0; k < 2; k++) {
      expect(
        tester.widget<NfRail>(_rail(k)).generation,
        isNot(generations[k]),
        reason: 'rail $k',
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('each rail fades in once as its section first shows, never at '
      'a landing; at once under Reduce Motion', (tester) async {
    for (final reduceMotion in [false, true]) {
      final why = reduceMotion ? 'reduced' : 'not reduced';
      // Home loads, the feed restoring, Continue watching not known yet: the
      // skeleton's rows hold the rails' places.
      final home = await _pump(
        tester,
        feed: _restoring,
        continueWatching: null,
        reduceMotion: reduceMotion,
      );
      expect(
        find.byKey(const ValueKey<String>('home.skeleton.row.0')),
        findsOneWidget,
        reason: why,
      );
      expect(_rail(0), findsNothing, reason: why);
      // The snapshot lands: Trending, the hero's, and three more, the last
      // past what the page builds.
      final snapshot = [
        _section('Trending', 5),
        _section('Popular', 5),
        _section('New', 5),
        _section('Last', 5),
      ];
      home.history.give(const []);
      home.feed.emit(_home(snapshot, phase: HomeFeedPhase.waiting));
      await _land(tester);
      expect(
        find.byKey(const ValueKey<String>('home.skeleton.row.0')),
        findsNothing,
        reason: why,
      );
      final shownRails = [
        for (var k = 0; k < snapshot.length; k++)
          if (_rail(k, onstage: true).evaluate().isNotEmpty) k,
      ];
      expect(shownRails, [0, 1], reason: why);
      if (reduceMotion) {
        for (final k in shownRails) {
          expect(_shown(tester, _rail(k)), 1.0, reason: '$why rail $k');
        }
        expect(_shown(tester, find.byType(NfHero)), 1.0, reason: why);
        expect(tester.hasRunningAnimations, isFalse, reason: why);
      } else {
        // One fade of 150 ms each, out of its skeleton's row.
        for (final k in shownRails) {
          expect(_shown(tester, _rail(k)), lessThan(1.0), reason: '$why $k');
        }
        expect(_shown(tester, find.byType(NfHero)), lessThan(1.0));
        expect(tester.hasRunningAnimations, isTrue, reason: why);
        await tester.pump(const Duration(milliseconds: 160));
        for (final k in shownRails) {
          expect(_shown(tester, _rail(k)), 1.0, reason: '$why rail $k');
        }
        expect(_shown(tester, find.byType(NfHero)), 1.0, reason: why);
      }
      await tester.pumpAndSettle();
      // Popular and New land live, each another list: no rail fades again.
      home.feed.emit(
        _home([
          snapshot[0],
          _section('Popular', 5, live: true),
          _section('New', 6, live: true),
          snapshot[3],
        ]),
      );
      await _land(tester);
      for (final k in shownRails) {
        expect(_shown(tester, _rail(k)), 1.0, reason: '$why landing $k');
      }
      expect(tester.hasRunningAnimations, isFalse, reason: '$why landing');
      // A rail the page first builds as it scrolls to it shows at once.
      expect(_rail(3), findsNothing, reason: why);
      await _reach(tester, 3);
      expect(_shown(tester, _rail(3)), 1.0, reason: '$why scrolled');
      expect(tester.hasRunningAnimations, isFalse, reason: '$why scrolled');
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  testWidgets('TV: each row ends in its View all tile, Right on it stays, and '
      'OK opens the grid', (tester) async {
    // One more than are in sight, each.
    final sections = [
      _section('Trending', 7, live: true),
      _section('Popular', 7, live: true),
    ];
    final home = await _pump(
      tester,
      feed: _home(sections),
      preset: FormFactorPreset.tv,
    );
    for (final (k, section) in sections.indexed) {
      final why = 'rail $k';
      // A TV's heading is no button: the row's end tile is, after its last card.
      expect(
        findStop('home-row.$k.viewAll', skipOffstage: false),
        findsNothing,
      );
      final tile = findStop('home-row.$k.end', skipOffstage: false);
      expect(tile, findsOneWidget, reason: why);
      final last = tester.getRect(_card(k, section.items.length - 1));
      expect(tester.getRect(tile).left, greaterThan(last.right), reason: why);
    }
    // Right walks the first row to its tile, and on it stays.
    stopNode('home-row.0.0')!.requestFocus();
    await tester.pump();
    expectFocus('home-row.0.0');
    await press(tester, 'R' * 7);
    expectFocus('home-row.0.end');
    await press(tester, 'R');
    expectFocus('home-row.0.end');
    await press(tester, 'R');
    expectFocus('home-row.0.end');
    expect(home.navigator.grids, isEmpty);
    // OK opens the section's grid, its items seeded.
    await press(tester, 'O');
    const target = ProviderSectionGrid(
      'skystream:dev.skystream.home.alpha',
      'Trending',
      name: 'Trending',
    );
    expect(home.navigator.grids, [target]);
    expect(home.seeds.take(target), sections[0].items);
  });

  testWidgets('phonePortrait: a scroll down Home shrinks the bottom pill and a '
      'scroll up restores it; phoneLandscape: a scroll down hides the top '
      'pill', (tester) async {
    // Posterless: the real router has no NfArtworkScope (Ruling 3B-33, M3).
    final sections = [
      for (var s = 1; s <= 6; s++)
        _section('Section $s', 8, live: true, poster: false),
    ];
    // The phone's bottom pill (HOME-28, R3-65).
    await pumpRouterApp(
      tester,
      overrides: _overrides(_home(sections), _Bookmarks(), _Toggle()),
    );
    await _land(tester);
    NfBottomPill bottom() => tester.widget(find.byType(NfBottomPill));
    expect(bottom().compact, isFalse);
    await tester.drag(_page, const Offset(0, -240));
    await tester.pump();
    expect(bottom().compact, isTrue);
    await tester.drag(_page, const Offset(0, 60));
    await tester.pump();
    expect(bottom().compact, isFalse);

    // The landscape top pill (HOME-29, R3-65).
    await pumpRouterApp(
      tester,
      preset: FormFactorPreset.phoneLandscape,
      overrides: _overrides(_home(sections), _Bookmarks(), _Toggle()),
    );
    await _land(tester);
    NfTopPill top() => tester.widget(find.byType(NfTopPill));
    expect(top().hidden, isFalse);
    await tester.drag(_page, const Offset(0, -240));
    await tester.pump();
    expect(top().hidden, isTrue);
    await tester.drag(_page, const Offset(0, 60));
    await tester.pump();
    expect(top().hidden, isFalse);
    await tester.pumpAndSettle();
  });

  testWidgets("a long section name is cut on its rail's one line and heard "
      'whole, and the heading of a rail of one title is no button', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      for (final locale in [const Locale('en'), const Locale('ar')]) {
        final why = locale.languageCode;
        final home = await _pump(
          tester,
          feed: _home([
            _section(_longName, 6, live: true),
            _section('Solo', 1, live: true),
          ]),
          locale: locale,
        );
        // The rail's own one line, at the page's text scale, cut.
        final title = find.descendant(
          of: _rail(0),
          matching: find.text(_longName),
        );
        final context = tester.element(title);
        expect(
          [
            tester.widget<Text>(title).maxLines,
            tester.renderObject<RenderParagraph>(title).didExceedMaxLines,
            tester.getSize(title).height,
          ],
          [
            1,
            isTrue,
            scaledLineHeight(
              MediaQuery.textScalerOf(context),
              context.nf.typography.titleM,
            ),
          ],
          reason: why,
        );
        // The arrow stands behind the words that are left, inside the page.
        final arrow = tester.getRect(_arrow(0));
        final words = tester.getRect(title);
        expect(arrow.overlaps(words), isFalse, reason: why);
        expect(arrow.left, greaterThanOrEqualTo(0), reason: why);
        expect(
          arrow.right,
          lessThanOrEqualTo(tester.getSize(find.byType(HomeScreen)).width),
          reason: why,
        );
        // Heard whole, as one heading that is a button.
        expect(
          tester.getSemantics(title),
          isSemantics(
            label: '$_longName, ${_l10n(locale).viewAll}',
            isHeader: true,
            isButton: true,
            hasTapAction: true,
          ),
          reason: why,
        );
        // It opens its grid.
        await tester.tap(title);
        await tester.pump();
        expect(home.navigator.grids, [
          ProviderSectionGrid(alphaBase.id, _longName, name: _longName),
        ], reason: why);
        // A rail of one title shows it all.
        await _reach(tester, 1);
        final solo = tester.widget<NfRail>(_rail(1));
        expect(
          [solo.itemCount, solo.end?.label],
          [1, _l10n(locale).viewAll],
          reason: why,
        );
        expect(findStop('home-row.1.viewAll'), findsNothing, reason: why);
        expect(_arrow(1), findsNothing, reason: why);
        expect(
          tester.getSemantics(_railTitle(1, 'Solo')),
          isSemantics(
            label: 'Solo',
            isHeader: true,
            isButton: false,
            hasTapAction: false,
          ),
          reason: why,
        );
      }
    } finally {
      semantics.dispose();
    }
  });

  testWidgets("a locale change rebuilds the rails' cards with their new "
      'strings, though their generation holds (Ruling 3E-33(b))', (
    tester,
  ) async {
    final locale = ValueNotifier<Locale>(const Locale('en'));
    addTearDown(locale.dispose);
    final sections = [
      _section('Trending', 4, live: true),
      _section('Popular', 4, live: true),
    ];
    await _pump(tester, feed: _home(sections), localeOf: locale);
    final generations = [
      for (var k = 0; k < 2; k++) tester.widget<NfRail>(_rail(k)).generation,
    ];
    for (var k = 0; k < 2; k++) {
      for (final card in _cardsOf(tester, k)) {
        expect(card.moreLabel, 'More options', reason: '$k ${card.order}');
      }
    }
    locale.value = const Locale('hi');
    await tester.pump();
    final hindi = _l10n(const Locale('hi'));
    for (var k = 0; k < 2; k++) {
      final rail = tester.widget<NfRail>(_rail(k));
      expect(rail.generation, generations[k], reason: 'rail $k');
      expect(rail.end?.label, hindi.viewAll, reason: 'rail $k');
      final cards = _cardsOf(tester, k);
      expect(cards, isNotEmpty);
      for (final card in cards) {
        expect(card.moreLabel, hindi.moreOptions, reason: '$k ${card.order}');
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('at 200 % text nothing overflows', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final sections = [
      _section(_longName, 6, live: true),
      _section('Solo', 1, live: true),
      _section('Trending', 7, live: true),
    ];
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      final why = preset.name;
      await _pump(tester, feed: _home(sections), preset: preset);
      expect(tester.takeException(), isNull, reason: why);
      final height = _railHeight(tester);
      for (var k = 0; k < sections.length; k++) {
        await _reach(tester, k);
        expect(tester.getSize(_rail(k)).height, height, reason: '$why $k');
        expect(tester.takeException(), isNull, reason: '$why $k');
      }
    }
  });

  testWidgets('the room Home keeps for a row is what the row takes, its names '
      'of two lines at 100 % and at 200 % text', (tester) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // Each name takes both of its lines. The headings are short: one too long for
    // its row is drawn smaller in the same room at 200 %.
    HomeSection named(String key) => HomeSection(key, [
      for (var i = 1; i <= 12; i++)
        BrowseItem(
          title: 'The Long Quiet Road Back to the Lighthouse in Winter $i',
          target: _title(key, i).target,
        ),
    ], live: true);
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      for (final scale in [1.0, 2.0]) {
        final why = '${preset.name} at ${(scale * 100).round()} %';
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await _pump(
          tester,
          feed: _home([named('Popular'), named('Trending')]),
          preset: preset,
        );
        await _reach(tester, 1);
        await tester.pumpAndSettle();
        final context = tester.element(_rail(1));
        final row = tester.getRect(_rail(1));
        final heading = tester.getRect(_railTitle(1, 'Trending'));
        final name = find.descendant(
          of: _card(1, 0),
          matching: find.text(tester.widget<NfPosterCard>(_card(1, 0)).title),
        );
        final words = tester.getRect(name);
        // The heading stands under the row gap, and the last line of a name,
        // with the ring's room under it, ends the row: neither is squeezed,
        // and no room is left over.
        final MediaQueryData(:textScaler) = MediaQuery.of(context);
        final nf = context.nf;
        final line = scaledLineHeight(textScaler, nf.typography.titleM);
        final drawn = math.max(line, nf.sizes.railHeading);
        expect(heading.height, line, reason: why);
        expect(
          heading.center.dy,
          moreOrLessEquals(row.top + nf.spacing.rowGap + drawn / 2),
          reason: why,
        );
        expect(
          words.height,
          (preset.isTv ? 1 : 2) *
              scaledLineHeight(textScaler, nf.typography.label),
          reason: why,
        );
        expect(
          words.bottom + nf.sizes.ringGap + nf.sizes.ringWidth,
          moreOrLessEquals(row.bottom),
          reason: why,
        );
        // And the next row's place begins where this one's ends.
        expect(
          tester.getRect(_rail(0)).bottom,
          moreOrLessEquals(row.top),
          reason: why,
        );
        expect(tester.takeException(), isNull, reason: why);
      }
    }
  });

  testWidgets('right to left, the rows mirror', (tester) async {
    for (final rtl in [false, true]) {
      final why = rtl ? 'rtl' : 'ltr';
      await _pump(
        tester,
        feed: _home([
          _section('Popular', 6, live: true),
          _section('Trending', 6, live: true),
        ]),
        locale: rtl ? const Locale('ar') : const Locale('en'),
      );
      final width = tester.getSize(find.byType(HomeScreen)).width;
      final gutter = tester.element(find.byType(HomeScreen)).nf.spacing.gutter;
      final first = tester.getRect(_card(0, 0));
      final second = tester.getRect(_card(0, 1));
      final title = tester.getRect(
        find.descendant(of: _rail(0), matching: find.text('Popular')),
      );
      // The heading is at the row's start, its arrow right behind its words.
      final arrow = tester.getRect(_arrow(0));
      if (rtl) {
        // From the right: the first card on the gutter, the next to its left;
        // the title at the right, its arrow at its left.
        expect(first.right, moreOrLessEquals(width - gutter), reason: why);
        expect(second.right, lessThan(first.left), reason: why);
        expect(arrow.right, lessThanOrEqualTo(title.left), reason: why);
        expect(title.left - arrow.right, lessThan(4), reason: why);
        expect(title.right, moreOrLessEquals(width - gutter), reason: why);
      } else {
        expect(first.left, moreOrLessEquals(gutter), reason: why);
        expect(second.left, greaterThan(first.right), reason: why);
        expect(arrow.left, greaterThanOrEqualTo(title.right), reason: why);
        expect(arrow.left - title.right, lessThan(4), reason: why);
        expect(title.left, moreOrLessEquals(gutter), reason: why);
      }
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  testWidgets("on a TV inside the shell's chrome, each row's first card and "
      "title sit on the page's line, as the skeleton's row does, in both "
      'directions', (tester) async {
    // The shell lays a TV's page out under its rail, and keeps the rail's
    // room at the page's start (ShellInsets). Home's hero and skeleton start
    // past it and the gutter, 88 dp in, and so do the provider rows' first
    // cards and titles, though their views run the page's whole width (Task
    // 3F-13c, Ruling 3F-79).
    for (final locale in [const Locale('en'), const Locale('ar')]) {
      final why = locale.languageCode;
      // Home loads: the skeleton's rows hold the rails' places.
      final home = await _pump(
        tester,
        feed: _restoring,
        continueWatching: null,
        preset: FormFactorPreset.tv,
        locale: locale,
        insets: _tvChrome,
      );
      final gutter = tester.element(find.byType(HomeScreen)).nf.spacing.gutter;
      final line = _tvChrome.start + gutter;
      expect(
        [
          _fromStart(tester, _skeletonShape()),
          _fromStart(tester, _skeletonShape(box: true)),
        ],
        [line, line],
        reason: "$why: the skeleton's row",
      );
      // The rows land.
      final sections = [
        _section('Trending', 7, live: true),
        _section('Popular', 8, live: true),
        _section('New', 6, live: true),
      ];
      home.history.give(const []);
      home.feed.emit(_home(sections));
      await _land(tester);
      await tester.pumpAndSettle();
      final width = tester.getSize(find.byType(HomeScreen)).width;
      for (final (k, section) in sections.indexed) {
        await _reach(tester, k);
        final view = tester.getRect(_railView(k));
        expect(
          [
            _fromStart(tester, _card(k, 0)),
            _fromStart(tester, _railTitle(k, section.key)),
            view.left,
            view.right,
          ],
          [line, line, 0, width],
          reason: '$why: rail $k',
        );
      }
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  testWidgets("a row's landing moves no card's start", (tester) async {
    // Rail 0's title and first card land where the skeleton's row 0 laid its
    // title's bar and its first card's box out: on a TV inside the shell's
    // chrome, and on a phone held sideways whose cutout lies at its left, a
    // side its chrome leaves, so the room there is the view's padding (1E
    // Ruling 31). In both directions (Task 3F-13c).
    const cutout = 30.0;
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPadding);
    for (final (preset, chrome) in [
      (FormFactorPreset.tv, _tvChrome),
      (
        FormFactorPreset.phoneLandscape,
        const EdgeInsetsDirectional.only(top: 78),
      ),
    ]) {
      final padding = FakeViewPadding(
        left: preset.isTv ? 0 : cutout * preset.devicePixelRatio,
      );
      for (final locale in [const Locale('en'), const Locale('ar')]) {
        final why = '${preset.name} ${locale.languageCode}';
        tester.view.viewPadding = padding;
        tester.view.padding = padding;
        final home = await _pump(
          tester,
          feed: _restoring,
          continueWatching: null,
          preset: preset,
          locale: locale,
          insets: chrome,
        );
        final bar = _fromStart(tester, _skeletonShape());
        final box = _fromStart(tester, _skeletonShape(box: true));
        home.history.give(const []);
        home.feed.emit(
          _home([
            _section('Trending', 7, live: true),
            _section('Popular', 8, live: true),
          ]),
        );
        await _land(tester);
        // On the landing frame, the rail fading in in the skeleton's place.
        expect(
          [
            _fromStart(tester, _railTitle(0, 'Trending')),
            _fromStart(tester, _card(0, 0)),
          ],
          [bar, box],
          reason: why,
        );
        await tester.pumpAndSettle();
        expect(
          [
            _fromStart(tester, _railTitle(0, 'Trending')),
            _fromStart(tester, _card(0, 0)),
          ],
          [bar, box],
          reason: '$why: settled',
        );
        // The hero starts on the rows' line, clear of the same side: its
        // words, and on a TV its card (plan 3S).
        expect(
          _fromStart(tester, preset.isTv ? _heroArt : _heroTitle),
          box,
          reason: why,
        );
        expect(tester.takeException(), isNull, reason: why);
      }
    }
  });

  testWidgets("off a TV, nothing moves: under the shell's chrome a row's "
      'first card and title sit on the gutter, as before, in both '
      "directions, and the hero's words over them (plan 3S)", (tester) async {
    // Off a TV the chrome takes the top or the bottom and never a side, so
    // a page's sides are none, and the rows lie as they did, their views the
    // window's width (Task 3F-13c).
    for (final (preset, chrome) in [
      (
        FormFactorPreset.phonePortrait,
        const EdgeInsetsDirectional.only(bottom: 68),
      ),
      (
        FormFactorPreset.phoneLandscape,
        const EdgeInsetsDirectional.only(top: 78),
      ),
      (
        FormFactorPreset.tabletLandscape,
        const EdgeInsetsDirectional.only(top: 78),
      ),
      (FormFactorPreset.desktop, const EdgeInsetsDirectional.only(top: 80)),
    ]) {
      for (final locale in [const Locale('en'), const Locale('ar')]) {
        final why = '${preset.name} ${locale.languageCode}';
        await _pump(
          tester,
          feed: _home([
            _section('Trending', 7, live: true),
            _section('Popular', 8, live: true),
          ]),
          preset: preset,
          locale: locale,
          insets: chrome,
        );
        final words = _fromStart(tester, _heroTitle);
        await _reach(tester, 0);
        final home = tester.element(find.byType(HomeScreen));
        final gutter = home.nf.spacing.gutter;
        final view = tester.getRect(_railView(0));
        expect(
          [
            words,
            _fromStart(tester, _card(0, 0)),
            _fromStart(tester, _railTitle(0, 'Trending')),
            view.left,
            view.right,
          ],
          [gutter, gutter, gutter, 0, MediaQuery.sizeOf(home).width],
          reason: why,
        );
        expect(tester.takeException(), isNull, reason: why);
      }
    }
  });

  testWidgets("the rows' goldens hold the header, the hero and two whole "
      "rails on a tablet, a desktop and a TV, a TV's once its first focus's "
      'ring has drawn (Ruling 3E-46)', (tester) async {
    for (final preset in [
      FormFactorPreset.tabletLandscape,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      final why = preset.name;
      await _pump(tester, feed: _home(_golden), preset: preset);
      final surface = await _showTwoRails(tester);
      final hero = tester.getRect(find.byType(NfHero));
      expect(hero.top, greaterThanOrEqualTo(0), reason: why);
      for (final index in [0, 1]) {
        final rail = tester.getRect(_rail(index));
        // The row's box holds the gap above its heading, which off a TV lies
        // over the hero's foot (plan 3I, decision 17).
        expect(
          rail.top + tester.element(_rail(index)).nf.spacing.rowGap,
          greaterThanOrEqualTo(hero.bottom),
          reason: why,
        );
        expect(
          rail.bottom,
          lessThanOrEqualTo(surface.height),
          reason: '$why: rail $index whole',
        );
      }
      if (preset.isTv) {
        expectFocus('home-hero.art');
        expect(tester.hasRunningAnimations, isFalse, reason: '$why: drawn');
      }
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  testWidgets("the first row's box holds the gap above its heading, which lies "
      "over the hero's foot; on a TV it lies under the hero", (tester) async {
    for (final preset in FormFactorPreset.values) {
      final why = preset.name;
      await _pump(tester, feed: _home(_golden), preset: preset);
      final hero = tester.getRect(find.byType(NfHero));
      final first = tester.getRect(_rail(0));
      final gap = tester.element(_rail(0)).nf.spacing.rowGap;
      expect(first.top - hero.bottom, preset.isTv ? 0 : -gap, reason: why);
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  // -- Goldens -----------------------------------------------------------------

  // The header, the hero and two rails: Trending, the hero's, and Popular,
  // their posters loading, as the cache never answers. On a tablet, a
  // desktop and a TV the surface is grown to hold both rails whole, and a
  // TV's is drawn once its first focus's ring has (_showTwoRails; Ruling
  // 3E-46). Right to left is Arabic, as the app gets its direction from its
  // locale (1E Ruling 30).
  for (final (dir, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletLandscape,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      testWidgets('golden: home rows, ${preset.name}, $dir', (tester) async {
        await _pump(
          tester,
          feed: _home(_golden),
          preset: preset,
          locale: locale,
        );
        if (preset != FormFactorPreset.phonePortrait) {
          await _showTwoRails(tester);
        }
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(HomeScreen),
          matchesGoldenFile('goldens/home_rows_${preset.name}_$dir.png'),
        );
      }, skip: skipGoldens);
    }
  }
  // The header's status over the rows: offline, showing saved titles, with
  // Retry.
  testWidgets('golden: home rows, offline, phonePortrait, ltr', (tester) async {
    await _pump(
      tester,
      feed: _home(
        _golden,
        phase: HomeFeedPhase.failed,
        failure: FailureReason.offline,
      ),
    );
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(HomeScreen),
      matchesGoldenFile('goldens/home_rows_offline_phonePortrait_ltr.png'),
    );
  }, skip: skipGoldens);
}
