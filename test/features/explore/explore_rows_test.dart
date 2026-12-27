// Plan 3F (Task 3F-12; Rulings 3F-6, 3F-17, 3F-34, 3F-36 and 3F-39, N4, N5,
// N6 and N9; R3-46, SRCH-26 to SRCH-28, TVN-10): Explore's rows,
// ExploreRowSlot over the kit's NfRail.
//
// - Its slot: exploreRowExtentOf, the row gap over a poster rail's height
//   with two caption lines and the heading that opens it, in every state but one: a row
//   that came back empty is 0 high, with no word and no stop (plan 3S, Task
//   3S-7, decision 17).
// - Loading: the row's title over static skeleton posters in the group
//   explore-<mode>.<k>. On a TV, either class, the first is the row's one
//   stop, explore-<mode>.<k>.0, the id its first card takes, ringed as the
//   card rings its art, and OK on it does nothing; off a TV the row has no
//   stop, and says it loads in a live region.
// - Shown: the rail explore-<mode>.<k> of up to 20 posters, each with its
//   year, a TMDB card's hover line on a desktop alone, its tap and its menu,
//   and the heading that opens the row's page, a TV's end tile.
// - Failed: the row's title, the reason's own line, and Retry, which asks that
//   row alone.
// - Its asks (Ruling 3F-36; plan 3S, decision 14): it says that its slot was
//   built, and that it is gone, once each, and both again when feedGeneration
//   or the mode changes, a slot 0 high too; a slot built afresh says it though
//   neither moved (carry C-B). When the row is asked is the feed's
//   (explore_feed_refresh_test).
// - The last row's title in TMDB mode, narrowed or not (decision 18).
// - The rail's generation, the slot's own (N4): moved when the row's items
//   differ and at a locale change, and kept for items equal by value.
// - hi and kn, and right to left.
//
// The rows are pumped as Explore's page will hold them (pumpAppScreen), each
// given its row of the view Explore's controller shows over the fixed feed
// (FixedExploreFeed), whose calls a case reads and whose next state a case
// gives with `emit`, under the screen's BookmarkAdds and an NfArtworkScope
// whose cache manager never answers (SilentCacheManager), so nothing is
// fetched. The screen is Task 3F-13a's, and the bands and the loading row's
// handover Task 3F-14's.
//
// Every title, id and address is made up.
import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusGroup,
        FocusStop,
        NfArtworkScope,
        NfContext,
        NfFocusRing,
        NfInteractionKind,
        NfInteractive,
        NfMenuRow,
        NfPosterCard,
        NfRail,
        NfRailArt,
        NfRailEndKind,
        NfRingPainter,
        NfRingPlacement,
        NfSkeleton,
        NfToastHost,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart'
    show
        AniListSectionGrid,
        AniListTitle,
        DeviceFacts,
        MultimediaContentType,
        TmdbKind,
        TmdbListGrid,
        TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show AniListTitleLanguage, Bookmark, BookmarkStore, TmdbListItem;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, press, stopNode;
import 'package:skystream/common/browse/bookmark_add.dart' show BookmarkAdds;
import 'package:skystream/common/browse/bookmark_toggle.dart'
    show BookmarkToggle, bookmarkToggleProvider;
import 'package:skystream/common/browse/browse_item.dart' show BrowseItem;
import 'package:skystream/common/browse/listing_address.dart'
    show listingAddressOf;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/metadata/explore_feed.dart'
    show
        ExploreFeedLive,
        ExploreFeedState,
        ExploreHeroIdle,
        ExploreKeyState,
        ExploreModeFeed,
        ExploreRowEmpty,
        ExploreRowFailed,
        ExploreRowIdle,
        ExploreRowLoad,
        ExploreRowLoading,
        ExploreRowShown,
        ExploreTmdbItem,
        exploreFeedProvider;
import 'package:skystream/common/metadata/explore_words.dart'
    show ExploreFilters, ExploreGenre, ExploreMode;
import 'package:skystream/common/widgets/page_rest.dart';
import 'package:skystream/features/explore/application/explore_controller.dart';
import 'package:skystream/features/explore/application/explore_view_state.dart'
    show ExplorePage, ExploreRowShape;
import 'package:skystream/features/explore/presentation/explore_rows.dart';
import 'package:skystream/l10n/generated/app_localizations.dart'
    show lookupAppLocalizations;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import '../../support/silent_cache_manager.dart';
import '../../support/title_seed_of.dart' show takeTitleSeed;
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/explore_fakes.dart';

final _l10n = AppLocalizationsEn();

// -- Made-up states -------------------------------------------------------------

/// TMDB mode's feed at [generation] with row 0 in the state [row] and row 1
/// in the state [next], loading unless given, which holds the page whatever
/// row 0 shows, and the hero and every other row idle.
///
/// A case that wants a new view with row 0 as it was changes [next]: the
/// hero can't do it, as an idle hero and a loading one both read as loading.
ExploreFeedLive _tmdbRow0(
  ExploreRowLoad row, {
  int generation = 1,
  ExploreRowLoad next = const ExploreRowLoading(),
}) => exploreLive(
  tmdb: exploreModeFeed(
    ExploreMode.tmdb,
    generation: generation,
    rows: {0: row, 1: next},
  ),
);

/// TMDB mode's rows in their four states: row 0 shown with three films, row
/// 1 loading, row 2 empty, and row 3 failed for [reason].
ExploreFeedLive _fourStates({FailureReason reason = FailureReason.other}) =>
    exploreLive(
      tmdb: exploreModeFeed(
        ExploreMode.tmdb,
        rows: {
          0: exploreTmdbRow(3),
          1: const ExploreRowLoading(),
          2: const ExploreRowEmpty(),
          3: ExploreRowFailed(reason),
        },
      ),
    );

/// [mode]'s feed with its key in [state], at generation 1, its hero and
/// every row idle.
ExploreModeFeed _feedWithKey(ExploreMode mode, ExploreKeyState state) =>
    ExploreModeFeed(
      filters: const ExploreFilters(),
      generation: 1,
      key: state,
      hero: const ExploreHeroIdle(),
      rows: List.unmodifiable([
        for (var row = 0; row < exploreRowCountOf(mode); row++)
          const ExploreRowIdle(),
      ]),
    );

// -- The fakes ------------------------------------------------------------------

/// The bookmarks, faked: none was made from any address. Every address
/// watched is noted in [watched]. A watch's cancel hands back no future, so
/// a menu's one read (`watchMadeFrom(address).first`) completes in fake
/// time.
final class _Bookmarks extends Fake implements BookmarkStore {
  /// Every address watched, in order.
  final watched = <String>[];

  @override
  Stream<Bookmark?> watchMadeFrom(String address) {
    watched.add(address);
    late final StreamController<Bookmark?> out;
    out = StreamController<Bookmark?>(onListen: () => out.add(null));
    return out.stream;
  }
}

/// One add a [_Toggle] was asked: the item, the address it is made from, and
/// the scope its load runs under.
typedef _Add = ({BrowseItem item, String madeFrom, CallScope scope});

/// [BookmarkToggle], faked: it notes each add, and answers it when the case
/// completes [pending], else at once.
final class _Toggle implements BookmarkToggle {
  final adds = <_Add>[];
  Completer<bool>? pending;

  @override
  Future<bool> add(
    BrowseItem item, {
    required String madeFrom,
    required CallScope scope,
  }) async {
    adds.add((item: item, madeFrom: madeFrom, scope: scope));
    return pending?.future ?? true;
  }

  @override
  Future<void> remove(Bookmark bookmark) async {}
}

// -- The harness ------------------------------------------------------------------

/// The rows of [rows] as Explore's page will hold them: each given its row,
/// the mode and the feed generation of the view Explore's controller shows,
/// in a column that scrolls, and none while the view isn't the page.
class _Rows extends ConsumerWidget {
  _Rows({required this.rows});

  /// The page never scrolls here.
  final PageRest _rest = PageRest();

  final List<int> rows;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(exploreControllerProvider);
    final body = view.body;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (body is ExplorePage)
            for (final k in rows)
              ExploreRowSlot(
                mode: view.mode,
                index: k,
                row: body.rows[k],
                feedGeneration: body.feedGeneration,
                rest: _rest,
              ),
        ],
      ),
    );
  }
}

/// The rows as a case pumped them, with their fakes.
final class _Explore {
  _Explore(this.tester);

  final WidgetTester tester;

  /// What notes each title and grid the rows open.
  final navigator = FakeNavigator();

  /// The bookmarks the card menu reads.
  final bookmarks = _Bookmarks();

  /// What a card menu's add goes through.
  final toggle = _Toggle();

  /// The scope of the screen's BookmarkAdds, which the screen cancels as it
  /// goes.
  final scope = CallScope();

  /// The feed, held at what the case gives.
  FixedExploreFeed get feed =>
      _feedOf(tester.element(find.byType(BookmarkAdds)));
}

/// The fixed feed of the app [context] lies in.
FixedExploreFeed _feedOf(BuildContext context) => ProviderScope.containerOf(
  context,
  listen: false,
).read(exploreFeedProvider.notifier) as FixedExploreFeed;

/// What the slots told [feed], in order: `+tmdb 0` as TMDB mode's row 0 was
/// built, `-tmdb 0` as it was gone; and each row asked outright, which none is.
List<String> _slots(FixedExploreFeed feed) => [
  for (final call in feed.calls)
    if (call.startsWith('slotBuilt '))
      '+${call.substring(10)}'
    else if (call.startsWith('slotGone '))
      '-${call.substring(9)}'
    else if (call.startsWith('want '))
      call,
];

/// Pumps the rows [rows] over [state] laid out like [preset], on a device of
/// [facts] (a TV's of the middle class on a TV, else a phone's, unless
/// given), in [locale], or in the locale [localeOf] holds as it changes, at
/// the text scale [textScale], under Reduce Motion when [reduceMotion], under
/// the screen's BookmarkAdds, and lets the controller's state land. With
/// [shown], the rows are there only while it says so.
Future<_Explore> _pump(
  WidgetTester tester, {
  required ExploreFeedState state,
  List<int> rows = const [0],
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  DeviceFacts? facts,
  Locale? locale,
  ValueListenable<Locale>? localeOf,
  double? textScale,
  bool reduceMotion = false,
  ValueListenable<bool>? shown,
}) async {
  final explore = _Explore(tester);
  Widget page = _Rows(rows: rows);
  if (textScale != null) {
    final scaled = page;
    page = Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: scaled,
      ),
    );
  }
  if (localeOf != null) {
    page = ValueListenableBuilder<Locale>(
      valueListenable: localeOf,
      builder: (context, shown, rows) =>
          Localizations.override(context: context, locale: shown, child: rows),
      child: page,
    );
  }
  if (shown != null) {
    page = ValueListenableBuilder<bool>(
      valueListenable: shown,
      builder: (context, on, rows) => on ? rows! : const SizedBox.shrink(),
      child: page,
    );
  }
  final screen = page;
  await pumpAppScreen(
    tester,
    // The app's toast host lies above every screen.
    NfToastHost(
      suppressed: const AlwaysStoppedAnimation<bool>(false),
      child: NfArtworkScope(
        resolver: const PassThroughArtworkUrlResolver(),
        cacheManager: SilentCacheManager(),
        child: Builder(
          builder: (context) =>
              BookmarkAdds(scope: explore.scope, host: context, child: screen),
        ),
      ),
    ),
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: [
      ...exploreScreenOverrides(
        state: state,
        facts: facts ?? (preset.isTv ? exploreTvMidFacts : explorePhoneFacts),
        navigator: explore.navigator,
        locale: locale ?? const Locale('en'),
        bookmarks: explore.bookmarks,
      ),
      bookmarkToggleProvider.overrideWithValue(explore.toggle),
    ],
  );
  await _land(tester);
  return explore;
}

/// Lets the controller's state land after a change, a microtask on, and
/// draws the frame it lands in.
Future<void> _land(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

/// Builds what is dirty now and lets go of what left, with no frame: what a
/// frame's build does, without its layout, its paint, or the callbacks
/// queued for after it.
void _buildNow(WidgetTester tester) {
  tester.binding.buildOwner!
    ..buildScope(tester.binding.rootElement!)
    ..finalizeTree();
}

/// The slot of row [k].
Finder _slot(int k) => find.byWidgetPredicate(
  (widget) => widget is ExploreRowSlot && widget.index == k,
  description: 'the slot of row $k',
);

/// The rail whose id is [id].
Finder _rail(String id) => find.byWidgetPredicate(
  (widget) => widget is NfRail && widget.id == id,
  description: 'rail $id',
);

/// The focus group whose id is [id].
Finder _group(String id) => find.byWidgetPredicate(
  (widget) => widget is FocusGroup && widget.id == id,
  description: 'focus group $id',
);

/// The card whose stop is [stopId], built.
Finder _card(String stopId) => find.byWidgetPredicate(
  (widget) => widget is NfPosterCard && widget.stopId == stopId,
  description: 'card $stopId',
  skipOffstage: false,
);

/// The control whose stop is [stopId].
Finder _control(String stopId) => find.byWidgetPredicate(
  (widget) => widget is NfInteractive && widget.stopId == stopId,
  description: 'control $stopId',
);

/// The skeletons in the slot of row [k], in their order.
Finder _skeletons(int k) =>
    find.descendant(of: _slot(k), matching: find.byType(NfSkeleton));

/// The cards the rail [id] has built, in their order.
List<NfPosterCard> _cards(WidgetTester tester, String id) => tester
    .widgetList<NfPosterCard>(
      find.descendant(of: _rail(id), matching: find.byType(NfPosterCard)),
    )
    .toList();

/// A row of the card menu, by its label.
Finder _menuRow(String label) => find.widgetWithText(NfMenuRow, label);

/// [text] in the slot of row [k].
Finder _textIn(int k, String text) =>
    find.descendant(of: _slot(k), matching: find.text(text));

/// The ring round the art of what [of] finds, and how far it has grown.
(NfFocusRing, double) _ringOf(WidgetTester tester, Finder of) {
  final ring = find.descendant(of: of, matching: find.byType(NfFocusRing));
  final paint = find.descendant(
    of: ring,
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint && widget.foregroundPainter is NfRingPainter,
    ),
  );
  final painter =
      tester.widget<CustomPaint>(paint.first).foregroundPainter!
          as NfRingPainter;
  return (tester.widget<NfFocusRing>(ring), painter.progress);
}

/// Fails unless nothing animates or waits for a frame, now and after a
/// while: the skeletons draw once and ask for nothing after.
Future<void> _expectStill(WidgetTester tester, String why) async {
  expect(tester.hasRunningAnimations, isFalse, reason: why);
  expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
  await tester.binding.delayed(const Duration(seconds: 5));
  expect(tester.binding.hasScheduledFrame, isFalse, reason: '$why, later');
  expect(tester.hasRunningAnimations, isFalse, reason: '$why, later');
}

/// Fails unless row [k] loads: [title] over skeleton posters, each at the
/// poster card's size, the first at the gutter.
void _expectLoading(WidgetTester tester, int k, String title, String why) {
  final heading = _textIn(k, title);
  expect(heading, findsOneWidget, reason: why);
  final skeletons = _skeletons(k);
  expect(skeletons, findsAtLeastNWidgets(2), reason: why);
  final context = tester.element(_slot(k));
  final poster = context.nf.sizes.poster;
  final count = skeletons.evaluate().length;
  for (var i = 0; i < count; i++) {
    expect(tester.getSize(skeletons.at(i)), poster, reason: '$why: $i');
  }
  final first = tester.getRect(skeletons.first);
  expect(
    first.left - tester.getRect(_slot(k)).left,
    context.nf.spacing.gutter,
    reason: why,
  );
  expect(tester.getRect(heading).bottom, lessThan(first.top), reason: why);
  expect(
    find.descendant(of: _slot(k), matching: find.byType(NfRail)),
    findsNothing,
    reason: why,
  );
}

void main() {
  testWidgets("a row keeps its slot's height loading, shown and failed, and is "
      '0 high, with no word and no stop, once it came back empty', (
    tester,
  ) async {
    for (final (preset, scale) in [
      (FormFactorPreset.phonePortrait, 1.0),
      (FormFactorPreset.phonePortrait, 2.0),
      (FormFactorPreset.tabletLandscape, 1.0),
      (FormFactorPreset.desktop, 1.0),
      (FormFactorPreset.tv, 1.0),
    ]) {
      final why = '${preset.name} at ${(scale * 100).round()} %';
      final explore = await _pump(
        tester,
        state: _tmdbRow0(const ExploreRowLoading()),
        rows: const [0, 1],
        preset: preset,
        textScale: scale,
      );
      final context = tester.element(_slot(0));
      // A rail's height, the row gap above it its own (plan 3I, decision 17).
      final extent = exploreRowExtentOf(context, ExploreRowShape.posters);
      expect(
        extent,
        NfRail.heightOf(
          context,
          art: NfRailArt.poster,
          captionLines: 2,
          end: NfRailEndKind.page,
          gap: context.nf.spacing.rowGap,
        ),
        reason: why,
      );
      expect(exploreRowExtentOf(context, ExploreRowShape.gone), 0);
      final top = tester.getTopLeft(_slot(0)).dy;
      double height() => tester.getSize(_slot(0)).height;
      // The header's title: a TV's end tile names the row too.
      double titleTop() =>
          tester.getTopLeft(_textIn(0, _l10n.popularMovies).first).dy - top;

      // Loading.
      expect(height(), extent, reason: '$why: loading');
      final title = titleTop();
      final skeleton = tester.getRect(_skeletons(0).first);

      // Shown: the rail, its first card where the first skeleton was.
      explore.feed.emit(_tmdbRow0(exploreTmdbRow(3)));
      await _land(tester);
      expect(height(), extent, reason: '$why: shown');
      final shown = tester.getRect(_rail('explore-tmdb.0'));
      expect(shown.top, top, reason: '$why: shown');
      expect(shown.height, moreOrLessEquals(extent), reason: '$why: shown');
      expect(
        tester.getRect(_card('explore-tmdb.0.0')).topLeft,
        skeleton.topLeft,
        reason: '$why: the first card stands where the first skeleton did',
      );
      expect(titleTop(), title, reason: '$why: shown');

      // Gone: the next row takes its place.
      explore.feed.emit(_tmdbRow0(const ExploreRowEmpty()));
      await _land(tester);
      expect(height(), 0, reason: '$why: empty');
      expect(tester.getTopLeft(_slot(1)).dy, top, reason: '$why: empty');
      for (final left in [Text, FocusStop, Semantics]) {
        expect(
          find.descendant(of: _slot(0), matching: find.byType(left)),
          findsNothing,
          reason: '$why: empty, no $left',
        );
      }

      // Back, failed, then loading again at a new generation.
      for (final (state, name) in [
        (_tmdbRow0(const ExploreRowFailed(FailureReason.other)), 'failed'),
        (_tmdbRow0(const ExploreRowFailed(FailureReason.offline)), 'offline'),
        (_tmdbRow0(const ExploreRowIdle(), generation: 2), 'loading again'),
      ]) {
        explore.feed.emit(state);
        await _land(tester);
        expect(height(), extent, reason: '$why: $name');
        expect(titleTop(), title, reason: '$why: $name');
      }
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  testWidgets('loading is the title over static skeleton cards with no '
      'timer; on a TV the first is a stop under explore-<mode>.<k>.0 in the '
      'group explore-<mode>.<k>, on which OK does nothing; on a phone there '
      'is no stop, and the row says loading in a live region', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      // Off a TV: a phone, and a desktop.
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
      ]) {
        final why = preset.name;
        await _pump(
          tester,
          state: exploreLive(),
          rows: const [0, 1],
          preset: preset,
        );
        for (final (k, title) in [
          (0, _l10n.popularMovies),
          (1, _l10n.exploreTrendingTvShows),
        ]) {
          _expectLoading(tester, k, title, '$why: row $k');
          expect(
            find.descendant(
              of: _group('explore-tmdb.$k'),
              matching: find.byType(NfSkeleton),
            ),
            findsAtLeastNWidgets(2),
            reason: '$why: row $k',
          );
          expect(
            find.descendant(of: _slot(k), matching: find.byType(FocusStop)),
            findsNothing,
            reason: '$why: row $k',
          );
          final loading = find.descendant(
            of: _slot(k),
            matching: find.bySemanticsLabel('Loading…'),
          );
          expect(loading, findsOneWidget, reason: '$why: row $k');
          expect(
            tester.getSemantics(loading),
            // Not live: each row would say it as the page is scrolled (7C).
            isSemantics(label: 'Loading…', isLiveRegion: false),
            reason: '$why: row $k',
          );
        }
        expect(findStop('explore-tmdb.0.0', skipOffstage: false), findsNothing);
        await _expectStill(tester, why);
      }

      // On a TV, of either class: TMDB's row 0, and Anime's row 2.
      for (final facts in [exploreTvMidFacts, exploreTvLowFacts]) {
        for (final (mode, k, title) in [
          (ExploreMode.tmdb, 0, _l10n.popularMovies),
          (ExploreMode.anime, 2, 'Top of the season'),
        ]) {
          final why =
              '${facts.isTvLow ? 'TV-low' : 'a 4 GB TV'}, ${mode.name} row $k';
          final explore = await _pump(
            tester,
            state: exploreLive(mode: mode),
            rows: [k],
            preset: FormFactorPreset.tv,
            facts: facts,
          );
          final id = 'explore-${mode.name}.$k';
          _expectLoading(tester, k, title, why);
          // The row's one stop, the first skeleton, under the id its first
          // card takes, in the row's group.
          expect(
            find.descendant(of: _slot(k), matching: find.byType(FocusStop)),
            findsOneWidget,
            reason: why,
          );
          expect(
            find.descendant(of: _group(id), matching: findStop('$id.0')),
            findsOneWidget,
            reason: why,
          );
          expect(
            find.descendant(
              of: _control('$id.0'),
              matching: find.byType(NfSkeleton),
            ),
            findsOneWidget,
            reason: why,
          );
          expect(
            tester.getRect(_control('$id.0')),
            tester.getRect(_skeletons(k).first),
            reason: why,
          );
          // No loading label on a TV: the stop says the row's title.
          expect(find.bySemanticsLabel('Loading…'), findsNothing, reason: why);
          await _expectStill(tester, why);

          // OK on it does nothing: focus stays, and nothing is asked or
          // opened.
          stopNode('$id.0')!.requestFocus();
          await tester.pump();
          expectFocus('$id.0');
          final calls = [...explore.feed.calls];
          await press(tester, 'O');
          expectFocus('$id.0');
          expect(explore.feed.calls, calls, reason: why);
          expect(explore.navigator.targets, isEmpty, reason: why);
          expect(explore.navigator.grids, isEmpty, reason: why);
          expect(tester.takeException(), isNull, reason: why);
          // It is a card's kind of control, with no tap, its place first, and
          // the row's title its label.
          final stop = tester.widget<NfInteractive>(_control('$id.0'));
          expect(stop.kind, NfInteractionKind.artwork, reason: why);
          expect(stop.onTap, isNull, reason: why);
          expect(stop.order, 0, reason: why);
          expect(stop.semanticLabel, title, reason: why);
        }
      }
    } finally {
      semantics.dispose();
    }
  });

  testWidgets("on a TV the focused skeleton shows the card's ring, and none "
      'at rest', (tester) async {
    for (final reduceMotion in [false, true]) {
      final why = reduceMotion ? 'under Reduce Motion' : 'with motion';
      final explore = await _pump(
        tester,
        state: _tmdbRow0(const ExploreRowLoading()),
        preset: FormFactorPreset.tv,
        reduceMotion: reduceMotion,
      );
      final stop = _control('explore-tmdb.0.0');
      final cardShape = RoundedRectangleBorder(
        borderRadius: BorderRadius.all(
          Radius.circular(tester.element(_slot(0)).nf.radii.card),
        ),
      );

      // At rest: no ring.
      expect(stopNode('explore-tmdb.0.0')!.hasFocus, isFalse, reason: why);
      var (ring, grown) = _ringOf(tester, stop);
      expect(ring.visible, isFalse, reason: why);
      expect(ring.placement, NfRingPlacement.artwork, reason: why);
      expect(ring.shape, cardShape, reason: why);
      expect(grown, 0, reason: why);

      // Focused by a remote: the card's ring round the skeleton, grown at
      // once under Reduce Motion, else over the ring's time.
      stopNode('explore-tmdb.0.0')!.requestFocus();
      await press(tester, 'O');
      expectFocus('explore-tmdb.0.0');
      (ring, grown) = _ringOf(tester, stop);
      expect(ring.visible, isTrue, reason: why);
      if (reduceMotion) {
        expect(grown, 1, reason: why);
      } else {
        expect(grown, inExclusiveRange(0, 1), reason: why);
      }
      await tester.pump(const Duration(milliseconds: 300));
      (ring, grown) = _ringOf(tester, stop);
      expect(grown, 1, reason: why);
      final skeleton = tester.getRect(_skeletons(0).first);

      // Focus gone: at rest again.
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pump(const Duration(milliseconds: 300));
      (ring, grown) = _ringOf(tester, stop);
      expect(ring.visible, isFalse, reason: why);
      expect(grown, 0, reason: why);

      // The card that lands wears the same ring round its art, where the
      // skeleton's was.
      explore.feed.emit(_tmdbRow0(exploreTmdbRow(3)));
      await _land(tester);
      final card = _card('explore-tmdb.0.0');
      final (cardRing, _) = _ringOf(tester, card);
      expect(cardRing.shape, ring.shape, reason: why);
      expect(cardRing.placement, ring.placement, reason: why);
      expect(
        tester.getRect(
          find.descendant(of: card, matching: find.byType(NfFocusRing)),
        ),
        skeleton,
        reason: why,
      );
    }
  });

  testWidgets('shown is the rail explore-<mode>.<k> of up to 20 cards, each '
      'with its year under it, and a heading that opens its page', (
    tester,
  ) async {
    // 23 films, more than a row's 20, the second with no year.
    final films = ExploreRowShown([
      for (var n = 1; n <= 23; n++)
        ExploreTmdbItem(
          n == 2
              ? const TmdbListItem(
                  kind: TmdbKind.movie,
                  id: 2,
                  title: 'Made-up film 2',
                  originalLanguage: 'en',
                )
              : exploreFilm(n),
        ),
    ]);
    await _pump(
      tester,
      state: exploreLive(
        tmdb: exploreModeFeed(ExploreMode.tmdb, rows: {2: films}),
      ),
      rows: const [2],
    );
    final rail = tester.widget<NfRail>(_rail('explore-tmdb.2'));
    expect(rail.title, _l10n.popularTVShows);
    expect(rail.itemCount, 23);
    expect(rail.maxItems, 20);
    expect(rail.art, NfRailArt.poster);
    expect(rail.captionLines, 2);
    expect(rail.end!.label, _l10n.viewAll);
    expect(rail.end!.isPage, isTrue);
    expect(rail.tag, isNull);
    expect(rail.note, isNull);
    expect(findStop('explore-tmdb.2.viewAll'), findsOneWidget);
    expect(
      find.descendant(of: _slot(2), matching: _rail('explore-tmdb.2')),
      findsOneWidget,
    );

    // Each card built: its title, its year under it when it has one, its
    // stop and its place.
    void expectCards() {
      final cards = _cards(tester, 'explore-tmdb.2');
      expect(cards, isNotEmpty);
      for (final card in cards) {
        final i = card.order!;
        final n = i + 1;
        expect(card.stopId, 'explore-tmdb.2.$i');
        expect(card.title, 'Made-up film $n');
        expect(card.subtitle, n == 2 ? isNull : '2024', reason: 'card $i');
        if (n != 2) {
          final year = find.descendant(
            of: _card('explore-tmdb.2.$i'),
            matching: find.text('2024'),
          );
          final title = find.descendant(
            of: _card('explore-tmdb.2.$i'),
            matching: find.text('Made-up film $n'),
          );
          expect(year, findsOneWidget, reason: 'card $i');
          expect(
            tester.getRect(year).top,
            greaterThanOrEqualTo(tester.getRect(title).bottom),
            reason: 'card $i',
          );
        }
      }
    }

    expectCards();
    // At the row's end: the 20th card is its last.
    await tester.drag(
      find
          .descendant(
            of: _rail('explore-tmdb.2'),
            matching: find.byType(Scrollable),
          )
          .first,
      const Offset(-20000, 0),
    );
    await tester.pumpAndSettle();
    expect(_card('explore-tmdb.2.19'), findsOneWidget);
    expect(_card('explore-tmdb.2.20'), findsNothing);
    expectCards();

    // Anime's row 1 on a TV: its end is the end tile, past its last card.
    await _pump(
      tester,
      state: exploreLive(
        mode: ExploreMode.anime,
        anime: exploreModeFeed(
          ExploreMode.anime,
          generation: 2,
          rows: {1: exploreAnimeRow(3)},
        ),
      ),
      rows: const [1],
      preset: FormFactorPreset.tv,
    );
    final tv = tester.widget<NfRail>(_rail('explore-anime.1'));
    expect(tv.title, 'Recently started');
    expect(tv.end!.label, _l10n.viewAll);
    expect(
      findStop('explore-anime.1.end', skipOffstage: false),
      findsOneWidget,
    );
    expect(
      findStop('explore-anime.1.viewAll', skipOffstage: false),
      findsNothing,
    );
    final cards = _cards(tester, 'explore-anime.1');
    expect(cards.map((card) => card.stopId), [
      'explore-anime.1.0',
      'explore-anime.1.1',
      'explore-anime.1.2',
    ]);
    expect(cards.map((card) => card.subtitle), ['2024', '2024', '2024']);
  });

  testWidgets('the last row of Movies & Shows is Airing Today, and New TV '
      'Shows while a filter or a language narrows it', (tester) async {
    final last = exploreRowCountOf(ExploreMode.tmdb) - 1;
    for (final (filters, language, title) in const [
      (ExploreFilters(), 'en-US', 'Airing today'),
      (ExploreFilters(year: 2024), 'en-US', 'New TV shows'),
      (ExploreFilters(rating: 7), 'en-US', 'New TV shows'),
      (ExploreFilters(), 'hi-IN', 'New TV shows'),
    ]) {
      for (final row in [
        exploreTmdbRow(3),
        const ExploreRowLoading(),
        const ExploreRowFailed(FailureReason.other),
      ]) {
        final why = '$filters, $language, ${row.runtimeType}';
        await _pump(
          tester,
          state: exploreLive(
            language: language,
            tmdb: exploreModeFeed(
              ExploreMode.tmdb,
              filters: filters,
              rows: {last: row},
            ),
          ),
          rows: [last],
        );
        expect(_textIn(last, title), findsOneWidget, reason: why);
      }
    }
  });

  testWidgets("failed shows the reason's own line and Retry, which asks that "
      'row alone', (tester) async {
    const lines = [
      "Couldn't connect",
      'It took too long to answer',
      'Its site wants a check',
      "Couldn't load this row",
    ];
    for (final mode in kExploreFeedModes) {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ]) {
        final why = '${mode.name}, ${preset.name}';
        final rows = {
          0: const ExploreRowFailed(FailureReason.offline),
          1: const ExploreRowFailed(FailureReason.timeout),
          2: const ExploreRowFailed(FailureReason.needsCheck),
          3: const ExploreRowFailed(FailureReason.other),
          4: const ExploreRowLoading(),
        };
        final explore = await _pump(
          tester,
          state: exploreLive(
            mode: mode,
            tmdb: exploreModeFeed(ExploreMode.tmdb, rows: rows),
            anime: exploreModeFeed(
              ExploreMode.anime,
              generation: 2,
              rows: rows,
            ),
          ),
          rows: const [0, 1, 2, 3],
          preset: preset,
        );
        final name = mode.name;
        for (var k = 0; k < 4; k++) {
          for (final line in lines) {
            expect(
              _textIn(k, line),
              line == lines[k] ? findsOneWidget : findsNothing,
              reason: '$why: row $k',
            );
          }
          // Retry, the row's one stop, in its group.
          expect(_textIn(k, 'Retry'), findsOneWidget, reason: why);
          expect(
            find.descendant(
              of: _group('explore-$name.$k'),
              matching: findStop('explore-$name.$k.retry'),
            ),
            findsOneWidget,
            reason: why,
          );
          expect(
            find.descendant(of: _slot(k), matching: find.byType(FocusStop)),
            findsOneWidget,
            reason: why,
          );
          expect(_skeletons(k), findsNothing, reason: why);
        }
        final before = explore.feed.calls.length;
        if (preset.isTv) {
          stopNode('explore-$name.1.retry')!.requestFocus();
          await tester.pump();
          await press(tester, 'O');
        } else {
          await tester.tap(findStop('explore-$name.1.retry'));
          await tester.pump();
        }
        expect(explore.feed.calls.sublist(before), [
          'retryRow $name 1',
        ], reason: why);
        await tester.tap(findStop('explore-$name.0.retry'));
        await tester.pump();
        expect(explore.feed.calls.sublist(before), [
          'retryRow $name 1',
          'retryRow $name 0',
        ], reason: why);
      }
    }
  });

  testWidgets('a row says once that its slot was built, and that it is gone, '
      'and both again when feedGeneration changes', (tester) async {
    final shown = ValueNotifier<bool>(true);
    addTearDown(shown.dispose);
    final explore = await _pump(
      tester,
      state: _tmdbRow0(const ExploreRowIdle()),
      rows: const [0, 1],
      shown: shown,
    );
    final feed = explore.feed;
    final told = ['+tmdb 0', '+tmdb 1'];
    expect(_slots(feed), told);

    // More frames, and builds at the same generation as row 0 lands, goes and
    // comes back, say nothing more: a slot 0 high is still its row's.
    await tester.pump();
    for (final row in [
      exploreTmdbRow(3),
      const ExploreRowEmpty(),
      exploreTmdbRow(3),
      const ExploreRowEmpty(),
    ]) {
      explore.feed.emit(_tmdbRow0(row));
      await _land(tester);
      expect(_slots(feed), told, reason: '${row.runtimeType}');
    }

    // A new generation, as an apply makes, finds each built again, the one 0
    // high too.
    explore.feed.emit(_tmdbRow0(const ExploreRowIdle(), generation: 3));
    await _land(tester);
    told.addAll(['-tmdb 0', '+tmdb 0', '-tmdb 1', '+tmdb 1']);
    expect(_slots(feed), told);

    // The slots go: each says so, once.
    shown.value = false;
    await tester.pump();
    expect(find.byType(ExploreRowSlot), findsNothing);
    expect(
      _slots(feed).sublist(told.length),
      unorderedEquals(['-tmdb 0', '-tmdb 1']),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a slot built and gone with no frame between says both', (
    tester,
  ) async {
    final shown = ValueNotifier<bool>(false);
    addTearDown(shown.dispose);
    final explore = await _pump(tester, state: exploreLive(), shown: shown);
    expect(find.byType(ExploreRowSlot), findsNothing);
    final feed = explore.feed;
    shown.value = true;
    _buildNow(tester);
    expect(find.byType(ExploreRowSlot), findsOneWidget);
    shown.value = false;
    _buildNow(tester);
    expect(find.byType(ExploreRowSlot), findsNothing);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(_slots(feed), ['+tmdb 0', '-tmdb 0']);
  });

  testWidgets(
    "a switch between two modes of equal generations gives up the old "
    "mode's rows and says the new one's",
    (tester) async {
      // Ruling 3F-72: the slot must not rest on the feed handing out every
      // generation from one counter.
      ExploreFeedLive live(ExploreMode mode) => exploreLive(
        mode: mode,
        tmdb: exploreModeFeed(ExploreMode.tmdb, generation: 4),
        anime: exploreModeFeed(ExploreMode.anime, generation: 4),
      );
      final explore = await _pump(
        tester,
        state: live(ExploreMode.tmdb),
        rows: const [0, 1],
      );
      expect(_slots(explore.feed), ['+tmdb 0', '+tmdb 1']);

      explore.feed.emit(live(ExploreMode.anime));
      await _land(tester);
      expect(_slots(explore.feed).sublist(2), [
        '-tmdb 0',
        '+anime 0',
        '-tmdb 1',
        '+anime 1',
      ]);

      // And back, still at the same generation.
      explore.feed.emit(live(ExploreMode.tmdb));
      await _land(tester);
      expect(_slots(explore.feed).sublist(6), [
        '-anime 0',
        '+tmdb 0',
        '-anime 1',
        '+tmdb 1',
      ]);
    },
  );

  testWidgets('a slot built afresh says so though feedGeneration has not '
      'moved, as when a refused key is usable again (carry C-B)', (
    tester,
  ) async {
    // The feed sets TMDB's rows idle with no new generation, and the page
    // shows that TMDB refused the key, with no slot.
    final explore = await _pump(
      tester,
      state: exploreLive(
        tmdb: _feedWithKey(ExploreMode.tmdb, ExploreKeyState.refused),
      ),
      rows: const [0, 1],
    );
    expect(find.byType(ExploreRowSlot), findsNothing);
    expect(_slots(explore.feed), isEmpty);

    // The key usable again, at the same generation: the slots built anew.
    explore.feed.emit(
      exploreLive(tmdb: _feedWithKey(ExploreMode.tmdb, ExploreKeyState.usable)),
    );
    await _land(tester);
    expect(find.byType(ExploreRowSlot), findsNWidgets(2));
    expect(_slots(explore.feed), ['+tmdb 0', '+tmdb 1']);
  });

  testWidgets("a card's tap opens its title, a TmdbTitle or an AniListTitle", (
    tester,
  ) async {
    final state = exploreLive(
      tmdb: exploreModeFeed(
        ExploreMode.tmdb,
        rows: {
          0: ExploreRowShown([
            ExploreTmdbItem(exploreFilm(1)),
            ExploreTmdbItem(exploreSeries(2)),
          ]),
        },
      ),
      anime: exploreModeFeed(
        ExploreMode.anime,
        generation: 2,
        rows: {0: exploreAnimeRow(2, from: 5)},
      ),
    );
    final explore = await _pump(tester, state: state);
    await tester.tap(_card('explore-tmdb.0.0'));
    await tester.pump();
    await tester.tap(_card('explore-tmdb.0.1'));
    await tester.pump();
    expect(explore.navigator.targets, [
      const TmdbTitle(TmdbKind.movie, 1, name: 'Made-up film 1'),
      const TmdbTitle(TmdbKind.tv, 2, name: 'Made-up series 2'),
    ]);
    expect(explore.navigator.autoPlays, [false, false]);
    // The last one's card is there for its page (plan 4A, contract 4).
    final seed = takeTitleSeed(
      tester,
      NfRail,
      const TmdbTitle(TmdbKind.tv, 2, name: 'Made-up series 2'),
    );
    expect(seed?.item.title, 'Made-up series 2');
    expect(seed?.item.type, MultimediaContentType.series);

    explore.feed.emit(
      exploreLive(
        mode: ExploreMode.anime,
        tmdb: state.tmdb,
        anime: state.anime,
      ),
    );
    await _land(tester);
    await tester.tap(_card('explore-anime.0.1'));
    await tester.pump();
    expect(
      explore.navigator.targets.last,
      const AniListTitle(6, name: 'Made-up anime 6'),
    );

    // On a TV, OK on a card.
    final tv = await _pump(tester, state: state, preset: FormFactorPreset.tv);
    stopNode('explore-tmdb.0.1')!.requestFocus();
    await tester.pump();
    await press(tester, 'O');
    expect(tv.navigator.targets, [
      const TmdbTitle(TmdbKind.tv, 2, name: 'Made-up series 2'),
    ]);
  });

  testWidgets("a card's menu offers View details and the bookmark, and an "
      "Anime card's bookmark is made from anilist:<id>", (tester) async {
    final state = exploreLive(
      tmdb: exploreModeFeed(ExploreMode.tmdb, rows: {0: exploreTmdbRow(2)}),
      anime: exploreModeFeed(
        ExploreMode.anime,
        generation: 2,
        rows: {0: exploreAnimeRow(2, from: 30)},
      ),
    );
    final explore = await _pump(tester, state: state);
    const film = TmdbTitle(TmdbKind.movie, 2, name: 'Made-up film 2');
    final address = listingAddressOf(film)!;

    // A TMDB card: its state read from where it lists its title, then View
    // details and Add to bookmarks.
    await tester.longPress(_card('explore-tmdb.0.1'));
    await tester.pumpAndSettle();
    expect(explore.bookmarks.watched, [address]);
    expect(find.text('View details'), findsOneWidget);
    expect(find.text('Add to bookmarks'), findsOneWidget);
    await tester.tap(_menuRow('Add to bookmarks'));
    await tester.pumpAndSettle();
    expect(explore.toggle.adds, hasLength(1));
    expect(explore.toggle.adds.single.item.target, film);
    expect(explore.toggle.adds.single.madeFrom, address);
    // Nothing on the card shows it, so a toast says it (plan 3I, decision 21).
    expect(find.text('Added to bookmarks'), findsOneWidget);
    // View details opens the title.
    await tester.longPress(_card('explore-tmdb.0.1'));
    await tester.pumpAndSettle();
    await tester.tap(_menuRow('View details'));
    await tester.pumpAndSettle();
    expect(explore.navigator.targets, [film]);
    expect(explore.navigator.autoPlays, [false]);

    // An Anime card: made from anilist:<id>, its add held by the screen's
    // BookmarkAdds, whose scope the screen cancels as it goes.
    explore.feed.emit(
      exploreLive(
        mode: ExploreMode.anime,
        tmdb: state.tmdb,
        anime: state.anime,
      ),
    );
    await _land(tester);
    await tester.longPress(_card('explore-anime.0.0'));
    await tester.pumpAndSettle();
    expect(explore.bookmarks.watched.last, 'anilist:30');
    expect(find.text('View details'), findsOneWidget);
    expect(find.text('Add to bookmarks'), findsOneWidget);
    final pending = explore.toggle.pending = Completer<bool>();
    await tester.tap(_menuRow('Add to bookmarks'));
    await tester.pumpAndSettle();
    final add = explore.toggle.adds.last;
    expect(add.madeFrom, 'anilist:30');
    expect(add.item.target, const AniListTitle(30, name: 'Made-up anime 30'));
    expect(add.scope.isCancelled, isFalse);
    explore.scope.cancel();
    expect(add.scope.isCancelled, isTrue);
    pending.complete(true);
    await tester.pumpAndSettle();
    await tester.longPress(_card('explore-anime.0.0'));
    await tester.pumpAndSettle();
    await tester.tap(_menuRow('View details'));
    await tester.pumpAndSettle();
    expect(
      explore.navigator.targets.last,
      const AniListTitle(30, name: 'Made-up anime 30'),
    );
  });

  testWidgets("on a desktop a TMDB card's hover line reads 'Series · 2025 · ★ "
      "7.4', and an Anime card has none", (tester) async {
    final series = TmdbListItem(
      kind: TmdbKind.tv,
      id: 7,
      title: 'Made-up series 7',
      releaseDate: DateTime.utc(2025, 3, 1),
      voteAverage: 7.4,
      originalLanguage: 'en',
    );
    final state = exploreLive(
      tmdb: exploreModeFeed(
        ExploreMode.tmdb,
        rows: {
          0: ExploreRowShown([
            ExploreTmdbItem(series),
            ExploreTmdbItem(exploreFilm(8)),
          ]),
        },
      ),
      anime: exploreModeFeed(
        ExploreMode.anime,
        generation: 2,
        rows: {0: exploreAnimeRow(2)},
      ),
    );
    final explore = await _pump(
      tester,
      state: state,
      preset: FormFactorPreset.desktop,
    );
    expect(
      tester.widget<NfPosterCard>(_card('explore-tmdb.0.0')).hoverLine,
      'Series · 2025 · ★ 7.4',
    );
    expect(
      tester.widget<NfPosterCard>(_card('explore-tmdb.0.1')).hoverLine,
      'Movie · 2024 · ★ 7.5',
    );
    // A pointer over the card shows it in the year's place.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(_card('explore-tmdb.0.0')));
    await tester.pumpAndSettle();
    expect(find.text('Series · 2025 · ★ 7.4'), findsOneWidget);
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();

    // Anime's cards have none.
    explore.feed.emit(
      exploreLive(
        mode: ExploreMode.anime,
        tmdb: state.tmdb,
        anime: state.anime,
      ),
    );
    await _land(tester);
    final anime = _cards(tester, 'explore-anime.0');
    expect(anime, hasLength(2));
    for (final card in anime) {
      expect(card.hoverLine, isNull, reason: card.stopId);
    }

    // Nor has a TMDB card off a desktop.
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletLandscape,
      FormFactorPreset.tv,
    ]) {
      await _pump(tester, state: state, preset: preset);
      for (final card in _cards(tester, 'explore-tmdb.0')) {
        expect(
          card.hoverLine,
          isNull,
          reason: '${preset.name}: ${card.stopId}',
        );
      }
    }
  });

  // macOS step 2's ⋯ (Task 3F-17, fix round 1): the hover line comes with
  // the card's ⋯, More options, a pointer's way to its menu (LIB-23), and
  // both go with the pointer.
  testWidgets("on a desktop a pointer over a TMDB card shows its ⋯, More "
      'options, with its hover line', (tester) async {
    await _pump(
      tester,
      state: exploreLive(
        tmdb: exploreModeFeed(ExploreMode.tmdb, rows: {0: exploreTmdbRow(2)}),
      ),
      preset: FormFactorPreset.desktop,
    );
    final card = _card('explore-tmdb.0.0');
    final line = tester.widget<NfPosterCard>(card).hoverLine;
    expect(line, 'Movie · 2024 · ★ 7.5');
    final shown = find.descendant(of: card, matching: find.text(line!));
    final more = find.descendant(
      of: card,
      matching: find.byWidgetPredicate(
        (widget) => widget is NfInteractive && widget.tooltip == 'More options',
      ),
    );
    expect([shown, more], everyElement(findsNothing));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(card));
    await tester.pumpAndSettle();
    expect(shown, findsOneWidget);
    expect(more, findsOneWidget, reason: "the card's ⋯, More options");
    // At the art's top end, inside the card.
    final box = tester.getRect(card);
    final disc = tester.getCenter(more);
    expect(box.contains(disc), isTrue, reason: '$disc in $box');
    expect(disc.dx, greaterThan(box.center.dx));
    expect(disc.dy, lessThan(box.center.dy));
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect([shown, more], everyElement(findsNothing));
  });

  testWidgets("a row's heading opens its grid with its filters, its language "
      'or title language, and its title', (tester) async {
    const tmdbFilters = ExploreFilters(
      genre: ExploreGenre('28', 'Made-up Action'),
      year: 2020,
      rating: 7,
    );
    const animeFilters = ExploreFilters(
      genre: ExploreGenre('Action', 'Action'),
      year: 2021,
      rating: 8,
    );
    final state = exploreLive(
      language: 'hi-IN',
      titleLanguage: AniListTitleLanguage.romaji,
      tmdb: exploreModeFeed(
        ExploreMode.tmdb,
        filters: tmdbFilters,
        rows: {2: exploreTmdbRow(3)},
      ),
      anime: exploreModeFeed(
        ExploreMode.anime,
        generation: 2,
        filters: animeFilters,
        rows: {3: exploreAnimeRow(3)},
      ),
    );
    final explore = await _pump(tester, state: state, rows: const [2, 3]);
    await tester.tap(_textIn(2, _l10n.popularTVShows));
    await tester.pump();
    expect(explore.navigator.grids, [
      const TmdbListGrid(
        'popularTv',
        genre: '28',
        year: 2020,
        minRating: 7,
        language: 'hi-IN',
        name: 'Popular TV shows',
      ),
    ]);

    explore.feed.emit(
      exploreLive(
        mode: ExploreMode.anime,
        language: 'hi-IN',
        titleLanguage: AniListTitleLanguage.romaji,
        tmdb: state.tmdb,
        anime: state.anime,
      ),
    );
    await _land(tester);
    await tester.tap(_textIn(3, 'Best of last season'));
    await tester.pump();
    expect(
      explore.navigator.grids.last,
      const AniListSectionGrid(
        'bestLastSeason',
        genre: 'Action',
        year: 2021,
        minScore: 80,
        titleLanguage: 'romaji',
        name: 'Best of last season',
      ),
    );

    // In en-US with no filters, the grid has no language; on a TV, the end
    // tile opens it.
    final tv = await _pump(
      tester,
      state: exploreLive(
        tmdb: exploreModeFeed(ExploreMode.tmdb, rows: {0: exploreTmdbRow(3)}),
      ),
      preset: FormFactorPreset.tv,
    );
    stopNode('explore-tmdb.0.end')!.requestFocus();
    await tester.pump();
    await press(tester, 'O');
    expect(tv.navigator.grids, [
      const TmdbListGrid('popularMovies', name: 'Popular movies'),
    ]);
  });

  testWidgets("the rail's generation moves when the row's items differ and at "
      'a locale change, so every built card is built again, and items equal '
      'by value keep the built cards', (tester) async {
    final locale = ValueNotifier<Locale>(const Locale('en'));
    addTearDown(locale.dispose);
    final explore = await _pump(
      tester,
      state: _tmdbRow0(exploreTmdbRow(3)),
      localeOf: locale,
    );
    final first = _cards(tester, 'explore-tmdb.0');
    expect(first.map((card) => card.title), [
      'Made-up film 1',
      'Made-up film 2',
      'Made-up film 3',
    ]);

    // Items equal by value, in a new view, row 1 now empty: the slot is
    // given a new row, equal to the last, and the built cards are kept.
    final given = tester.widget<ExploreRowSlot>(_slot(0)).row;
    explore.feed.emit(
      _tmdbRow0(exploreTmdbRow(3), next: const ExploreRowEmpty()),
    );
    await _land(tester);
    final again = tester.widget<ExploreRowSlot>(_slot(0)).row;
    expect(identical(again, given), isFalse);
    expect(identical(again.items, given.items), isFalse);
    expect(again, given);
    final kept = _cards(tester, 'explore-tmdb.0');
    expect(kept, hasLength(3));
    for (var i = 0; i < 3; i++) {
      expect(identical(kept[i], first[i]), isTrue, reason: 'card $i');
    }

    // Items that differ: every built card is built again, with them.
    explore.feed.emit(
      _tmdbRow0(exploreTmdbRow(3, from: 11), next: const ExploreRowEmpty()),
    );
    await _land(tester);
    final landed = _cards(tester, 'explore-tmdb.0');
    expect(landed.map((card) => card.title), [
      'Made-up film 11',
      'Made-up film 12',
      'Made-up film 13',
    ]);

    // One item that differs, the count the same: every card built again.
    explore.feed.emit(
      _tmdbRow0(
        ExploreRowShown([
          ExploreTmdbItem(exploreFilm(11)),
          ExploreTmdbItem(exploreSeries(12)),
          ExploreTmdbItem(exploreFilm(13)),
        ]),
        next: const ExploreRowEmpty(),
      ),
    );
    await _land(tester);
    final changed = _cards(tester, 'explore-tmdb.0');
    expect(changed.map((card) => card.title), [
      'Made-up film 11',
      'Made-up series 12',
      'Made-up film 13',
    ]);
    for (var i = 0; i < 3; i++) {
      expect(identical(changed[i], landed[i]), isFalse, reason: 'card $i');
    }

    // A locale change: every built card is built again, in its words.
    expect(changed.map((card) => card.moreLabel), everyElement('More options'));
    locale.value = const Locale('hi');
    await tester.pump();
    final hi = lookupAppLocalizations(const Locale('hi'));
    final words = _cards(tester, 'explore-tmdb.0');
    expect(words, hasLength(3));
    for (var i = 0; i < 3; i++) {
      expect(identical(words[i], changed[i]), isFalse, reason: 'card $i');
      expect(words[i].moreLabel, hi.moreOptions, reason: 'card $i');
    }
    expect(_textIn(0, hi.popularMovies), findsOneWidget);
  });

  testWidgets('in Anime mode a title-language change draws the built cards\' '
      'new titles, with no request', (tester) async {
    ExploreFeedLive live(AniListTitleLanguage titleLanguage) => exploreLive(
      mode: ExploreMode.anime,
      titleLanguage: titleLanguage,
      anime: exploreModeFeed(
        ExploreMode.anime,
        generation: 2,
        rows: {0: exploreAnimeRow(3)},
      ),
    );
    final explore = await _pump(
      tester,
      state: live(AniListTitleLanguage.english),
    );
    List<String> titles() => [
      for (final card in _cards(tester, 'explore-anime.0')) card.title,
    ];
    expect(titles(), ['Made-up anime 1', 'Made-up anime 2', 'Made-up anime 3']);
    final calls = [...explore.feed.calls];

    for (final (language, names) in [
      (
        AniListTitleLanguage.romaji,
        ['Meido appu 1', 'Meido appu 2', 'Meido appu 3'],
      ),
      (
        AniListTitleLanguage.native,
        ['Tsukurimono 1', 'Tsukurimono 2', 'Tsukurimono 3'],
      ),
    ]) {
      explore.feed.emit(live(language));
      await _land(tester);
      expect(titles(), names, reason: language.name);
      for (final name in names) {
        expect(_textIn(0, name), findsOneWidget, reason: language.name);
      }
      expect(
        _textIn(0, 'Made-up anime 1'),
        findsNothing,
        reason: language.name,
      );
      expect(explore.feed.calls, calls, reason: language.name);
    }
  });

  testWidgets('in hi and kn, and right to left', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      for (final code in ['hi', 'kn']) {
        final locale = Locale(code);
        final l10n = lookupAppLocalizations(locale);
        await _pump(
          tester,
          state: _fourStates(reason: FailureReason.offline),
          rows: const [0, 1, 2, 3],
          locale: locale,
        );
        // Shown: its title, which a screen reader hears with View all, and
        // the cards' words.
        final title = _textIn(0, l10n.popularMovies);
        expect(title, findsOneWidget, reason: code);
        expect(
          tester.getSemantics(title),
          isSemantics(
            label: '${l10n.popularMovies}, ${l10n.viewAll}',
            isHeader: true,
            isButton: true,
          ),
          reason: code,
        );
        final rail = tester.widget<NfRail>(_rail('explore-tmdb.0'));
        expect(rail.end!.label, l10n.viewAll, reason: code);
        for (final card in _cards(tester, 'explore-tmdb.0')) {
          expect(card.moreLabel, l10n.moreOptions, reason: code);
        }
        // Loading: its title, and its words for loading.
        expect(_textIn(1, l10n.exploreTrendingTvShows), findsOneWidget);
        final loading = find.descendant(
          of: _slot(1),
          matching: find.bySemanticsLabel(l10n.loading),
        );
        expect(loading, findsOneWidget, reason: code);
        expect(
          tester.getSemantics(loading),
          isSemantics(label: l10n.loading, isLiveRegion: false),
          reason: code,
        );
        // Failed.
        expect(_textIn(3, l10n.newMovies), findsOneWidget, reason: code);
        expect(
          _textIn(3, l10n.extensionFailedOffline),
          findsOneWidget,
          reason: code,
        );
        expect(_textIn(3, l10n.retry), findsOneWidget, reason: code);
        expect(tester.takeException(), isNull, reason: code);
      }
    } finally {
      semantics.dispose();
    }

    // Right to left, in Arabic: each row starts at the right, past the
    // gutter.
    await _pump(
      tester,
      state: _fourStates(),
      rows: const [0, 1, 2, 3],
      locale: const Locale('ar'),
    );
    final width = tester.getSize(find.byType(_Rows)).width;
    final gutter = tester.element(_slot(0)).nf.spacing.gutter;
    final card0 = tester.getRect(_card('explore-tmdb.0.0'));
    final card1 = tester.getRect(_card('explore-tmdb.0.1'));
    expect(card0.right, moreOrLessEquals(width - gutter));
    expect(card1.right, lessThan(card0.left));
    final skeleton0 = tester.getRect(_skeletons(1).at(0));
    final skeleton1 = tester.getRect(_skeletons(1).at(1));
    expect(skeleton0.right, moreOrLessEquals(width - gutter));
    expect(skeleton1.right, lessThan(skeleton0.left));
    final ar = lookupAppLocalizations(const Locale('ar'));
    expect(
      tester.getRect(_textIn(3, ar.exploreRowFailed)).right,
      moreOrLessEquals(width - gutter),
    );
    expect(tester.takeException(), isNull);
  });
}
