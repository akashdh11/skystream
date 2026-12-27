// Plan 3E (Task 3E-9a; Rulings 3E-9, 3E-11, 3E-13, 3E-15, 3E-35 and
// 3E-43(c); R3-26 to R3-30, R3-69 amended, HOME-13 to HOME-16, HOME-20 to
// HOME-22, LIB-21 to LIB-24, TVN-11, TVN-13; the pre-flight's I2): Continue
// watching on Home, HomeContinueView over the kit's NfRail.
//
// - Its rail, `home-continue`, between the hero and the provider rails, and
//   above every state but loading when it has rows (R3-69 amended): a card
//   per row, newest first, at most 20, each a Continue watching card
//   (NfWideCard), its art the episode's still on a series or anime row, else
//   the banner, else the poster; its bar at the row's progress when its
//   duration is above 0; its provider's tag, with LIVE on a live row; its
//   caption "S1 E4 · 23 min left · The Lighthouse", else "23 min left", or "Live channel ·
//   Lumen".
// - A card opens its title with auto-play, a live one too (TVN-13). Its menu
//   (the shared showCardActions) is headed by the title and its parts, and
//   offers View details and Remove from history, in sentence case
//   (Ruling 3E-43(c)); a pointer's ⋯, a right click at the pointer, none on a
//   TV or touch.
// - Clear all: the header's text button off a TV and the row's end tile on a
//   TV, asking first (R3-30).
// - The rail passes no generation (Ruling 3E-9, I2): a row added at the
//   front shifts every index, and every card shows its own row.
// - Its place is the title, not the slot (Ruling 3E-64(a)): as the rows
//   change under a TV's focused card, focus follows its title, else the card
//   now at its place, else the first; off a TV nothing moves and the row
//   keeps its offset; and over the real router, Home built again after its
//   rows changed while it was hidden comes back to the title, by the tab and
//   by the Back ladder and the rail.
// - Right to left, Reduce Motion, 200 % text, and the goldens.
//
// Home is pumped as the shell hosts it (pumpAppScreen), in the state
// homeScreenOverrides makes (Task 3E-2b), Continue watching held at what a
// case gives (FixedContinueWatching), under an NfArtworkScope whose cache
// manager never answers (SilentCacheManager), so every picture stays
// loading, and under a toast host, as the app's. The history is faked, so a
// case sees what Remove from history and Clear all ask of it, and so are the
// bookmarks the hero reads. A TV's Clear all runs over the real router too
// (pumpRouterApp), its rail and its Back the app's own; it has no artwork
// scope, so those rows carry no art. Right to left is Arabic (1E Ruling 30).
// The goldens skip off Linux (skipGoldens); the kit-goldens workflow and the
// Ubuntu round draw them, and none is committed.
//
// Every package, provider, title and address is made up.
import 'dart:async';

import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        FormFactor,
        NfArtwork,
        NfArtworkScope,
        NfButton,
        NfButtonStyle,
        NfCardBadge,
        NfCardBadgeTone,
        NfContext,
        NfDialogSurface,
        NfEmptyState,
        NfHero,
        NfIcons,
        NfMenuRow,
        NfPickerPill,
        NfPopoverSurface,
        NfRail,
        NfRailArt,
        NfRailEndKind,
        NfSheetSurface,
        NfSkeleton,
        NfToastHost,
        NfWideCard,
        NfWideCardSize,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart' show AppDestination, ProviderTitle;
import 'package:sky_data/sky_data.dart'
    show Bookmark, BookmarkStore, HistoryEntry, HistoryStore;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        MaterialUiFinders,
        expectFocus,
        findStop,
        focusedStopId,
        press,
        skipGoldens,
        stopNode;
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
import 'package:skystream/features/home/application/home_entry.dart'
    show continueCardOf, continuePlaceOf;
import 'package:skystream/features/home/application/home_view_state.dart'
    show ProviderPick;
import 'package:skystream/features/home/home.dart';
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

/// Alpha's home as it shows: two sections of six titles, the first the
/// hero's.
final _home = rowsFeed(sections: 2, items: 6);

/// A minute, in milliseconds.
const _minute = 60000;

/// A row of Continue watching, played [at] minutes past 10:00 on 2026-11-26:
/// `Watched <at>` unless [title] is given, at an address of its own, a [type]
/// row (`movie` unless given) at [position] of [duration]
/// (22 of 45 minutes unless given), with [season], [episode] and
/// [episodeTitle] when given, the episode's [still], the [banner] and the
/// [poster] (`https://img.home.test/poster/<at>.jpg` unless given), its
/// target Alpha's title at its address, and the provider's [label], or none.
ContinueWatchingItem _item(
  int at, {
  String? title,
  String type = 'movie',
  int position = 22 * _minute,
  int duration = 45 * _minute,
  int? season,
  int? episode,
  String? episodeTitle,
  String? still,
  String? banner,
  String? poster,
  String? label,
}) {
  final name = title ?? 'Watched $at';
  final row = HistoryEntry(
    titleUrl: 'https://home.test/watched/$at',
    title: name,
    posterUrl: poster ?? 'https://img.home.test/poster/$at.jpg',
    bannerUrl: banner,
    contentType: type,
    provider: alphaBase.plugin.id,
    positionMs: position,
    durationMs: duration,
    season: season,
    episode: episode,
    episodeTitle: episodeTitle,
    episodePosterUrl: still,
    updatedAtMs: DateTime(2026, 11, 26, 10, at).millisecondsSinceEpoch,
  );
  return ContinueWatchingItem(
    row,
    ProviderTitle(
      alphaBase.plugin,
      row.titleUrl,
      provider: alphaBase.provider,
      name: name,
    ),
    providerLabel: label,
  );
}

/// Glass Harbor, a series at S1 E4, "The Lighthouse", 22 of 45 minutes in,
/// from Orbit, its still and banner known: the menu header's own row.
final _glassHarbor = _item(
  4,
  title: 'Glass Harbor',
  type: 'series',
  season: 1,
  episode: 4,
  episodeTitle: 'The Lighthouse',
  still: 'https://img.home.test/still/glass-harbor-1-4.jpg',
  banner: 'https://img.home.test/banner/glass-harbor.jpg',
  label: 'Orbit',
);

/// Lumen 24, a live channel from Lumen, written 0/0 as the player writes
/// one.
final _lumen = _item(
  3,
  title: 'Lumen 24',
  type: 'livestream',
  position: 0,
  duration: 0,
  label: 'Lumen',
);

/// Night Tide, a film 61 of 90 minutes in, from Nimbus, its banner known.
final _nightTide = _item(
  2,
  title: 'Night Tide',
  position: 61 * _minute,
  duration: 90 * _minute,
  banner: 'https://img.home.test/banner/night-tide.jpg',
  label: 'Nimbus',
);

/// Low Orbit, a film 10 of 100 minutes in, from a provider no longer
/// installed: no label.
final _lowOrbit = _item(
  1,
  title: 'Low Orbit',
  position: 10 * _minute,
  duration: 100 * _minute,
);

/// The rows the goldens draw, newest first.
final _golden = [_glassHarbor, _lumen, _nightTide, _lowOrbit];

/// The history, faked: what Remove from history and Clear all ask of it.
final class _History extends Fake implements HistoryStore {
  /// Each title removed, by its key, in order.
  final removed = <String>[];

  /// How many times the history was cleared.
  var clears = 0;

  /// Held open, a removal and a clear answer once it completes; null, at once.
  Completer<void>? held;

  /// What a clear does beside being counted: a case that holds Continue
  /// watching's rows empties them, as the real history's clear does
  /// (Ruling 3E-64(c), M7).
  void Function()? onClear;

  @override
  Future<void> remove(String titleUrl) async {
    removed.add(titleUrl);
    await held?.future;
  }

  @override
  Future<void> clear() async {
    clears++;
    onClear?.call();
    await held?.future;
  }
}

/// The bookmarks, faked, which the hero reads over rows: none made from any
/// address, given as it is listened to, in fake time.
final class _Bookmarks extends Fake implements BookmarkStore {
  @override
  Stream<Bookmark?> watchMadeFrom(String address) {
    late final StreamController<Bookmark?> out;
    out = StreamController<Bookmark?>(onListen: () => out.add(null));
    return out.stream;
  }
}

/// Home as a case pumped it, with its fakes.
final class _Home {
  _Home(this.tester, this.navigator, this.history);

  final WidgetTester tester;
  final FakeNavigator navigator;
  final _History history;

  ProviderContainer get _container => ProviderScope.containerOf(
    tester.element(find.byType(NfToastHost)),
    listen: false,
  );

  /// Continue watching, held at what the case gives.
  FixedContinueWatching get rows =>
      _container.read(continueWatchingProvider.notifier)
          as FixedContinueWatching;

  /// The feed, held at what the case gives.
  FixedHomeFeed get feed =>
      _container.read(homeFeedProvider.notifier) as FixedHomeFeed;
}

/// Alpha's home restoring, with no section yet: Home loads.
final _restoring = HomeFeedShown(
  providerId: alphaBase.id,
  name: alphaBase.name,
  provider: alphaBase,
  phase: HomeFeedPhase.restoring,
);

/// Pumps Home as the shell hosts it, laid out like [preset], in [locale],
/// under Reduce Motion when [reduceMotion], Continue watching holding
/// [rows]; with [choice] and [feed] as given, or Alpha chosen and its home
/// shown when neither is; under safe start when [safeStart]; its art fetched
/// through a cache that never answers, its history faked, under a toast
/// host, and under the shell's chrome [insets] when given; then lets the
/// controller's state land.
Future<_Home> _pump(
  WidgetTester tester, {
  required List<ContinueWatchingItem> rows,
  HomeChoiceState? choice,
  HomeFeedState? feed,
  bool safeStart = false,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  bool reduceMotion = false,
  EdgeInsetsDirectional? insets,
}) async {
  final navigator = FakeNavigator();
  final history = _History();
  Widget screen = NfArtworkScope(
    resolver: const PassThroughArtworkUrlResolver(),
    cacheManager: SilentCacheManager(),
    child: const NfToastHost(
      suppressed: AlwaysStoppedAnimation<bool>(false),
      child: HomeScreen(openPicker: _dismissed),
    ),
  );
  // The shell's chrome round Home's page, as the shell keeps it (Task 3F-13c).
  if (insets != null) screen = ShellInsets(insets: insets, child: screen);
  await pumpAppScreen(
    tester,
    screen,
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: [
      ...homeScreenOverrides(
        choice: choice ?? _chosen,
        view: _listed,
        feed: feed ?? (choice == null ? _home : null),
        continueWatching: rows,
        navigator: navigator,
        bookmarks: _Bookmarks(),
        history: history,
        safeStart: safeStart,
      ),
      hostChecksProvider.overrideWithValue(FakeHostChecks()),
    ],
  );
  await _land(tester);
  return _Home(tester, navigator, history);
}

/// None chosen: Home shows Continue watching's rows alone (R3-67).
const _none = HomeShowsNothing();

/// A picker opener whose picker the person dismisses.
Future<ProviderPick?> _dismissed(
  BuildContext context, {
  required HomeChoiceState choice,
}) async => null;

/// Lets the controller's state land after a change, a microtask on, and
/// draws the frame it lands in.
Future<void> _land(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

/// Widens the test's surface to [width] dp, keeping its height, so that a
/// rail builds every card of a case; the test's end puts the preset's back.
Future<void> _widen(WidgetTester tester, double width) async {
  final view = tester.view;
  final ratio = view.devicePixelRatio;
  addTearDown(view.resetPhysicalSize);
  view.physicalSize = Size(width, view.physicalSize.height / ratio) * ratio;
  await tester.pump();
}

/// Continue watching's rail on Home: built, on screen or in the page's
/// cache, unless [onstage], on screen alone.
Finder _rail({bool onstage = false}) => find.byWidgetPredicate(
  (widget) => widget is NfRail && widget.id == 'home-continue',
  description: 'rail home-continue',
  skipOffstage: onstage,
);

/// The provider rail at [index] on Home, built.
Finder _providerRail(int index) => find.byWidgetPredicate(
  (widget) => widget is NfRail && widget.id == 'home-row.$index',
  description: 'rail home-row.$index',
  skipOffstage: false,
);

/// Continue watching's card [i], built.
Finder _card(int i) => find.byWidgetPredicate(
  (widget) => widget is NfWideCard && widget.stopId == 'home-continue.$i',
  description: 'card home-continue.$i',
  skipOffstage: false,
);

/// How far what [finder] finds starts from the start edge of Home's window:
/// from its left in left-to-right, and from its right in right-to-left.
double _fromStart(WidgetTester tester, Finder finder) {
  final home = tester.element(find.byType(HomeScreen));
  final rect = tester.getRect(finder);
  return Directionality.of(home) == TextDirection.ltr
      ? rect.left
      : MediaQuery.sizeOf(home).width - rect.right;
}

/// Continue watching's card [i] as built.
NfWideCard _cardOf(WidgetTester tester, int i) =>
    tester.widget<NfWideCard>(_card(i));

/// The cards Continue watching's rail has built, in their order.
List<NfWideCard> _cards(WidgetTester tester) =>
    tester
        .widgetList<NfWideCard>(
          find.descendant(
            of: _rail(),
            matching: find.byType(NfWideCard, skipOffstage: false),
            skipOffstage: false,
          ),
        )
        .toList()
      ..sort((a, b) => a.order!.compareTo(b.order!));

/// [finder] inside Continue watching's card [i].
Finder _inCard(int i, Finder finder) =>
    find.descendant(of: _card(i), matching: finder);

/// Any card's ⋯ on Home, while it shows.
final Finder _anyMore = find.byIcon(NfIcons.more);

/// The ⋯ of Continue watching's card [i], while it shows.
Finder _more(int i) => _inCard(i, _anyMore);

/// Expects the ⋯ of Continue watching's card [i] beside its title and under its
/// art, its end on the art's (plan 3I, decision 19).
void _expectBesideTitle(WidgetTester tester, int i) {
  final glyph = tester.getRect(_more(i));
  final art = tester.getRect(
    _inCard(i, find.byKey(const ValueKey<String>('nf.art'))),
  );
  final title = tester.getRect(_inCard(i, find.text(_cardOf(tester, i).title)));
  expect(glyph.right, moreOrLessEquals(art.right, epsilon: .01));
  expect(glyph.top, greaterThan(art.bottom));
  expect(glyph.center.dy, moreOrLessEquals(title.center.dy, epsilon: 1));
  expect(title.right, lessThanOrEqualTo(glyph.left - 4));
}

/// The labels of the open menu's rows, in order.
List<String> _menuRows(WidgetTester tester) => [
  for (final row in tester.widgetList<NfMenuRow>(find.byType(NfMenuRow)))
    row.label,
];

/// The row of the open menu that says [label]: what takes its tap.
Finder _menuRow(String label) => find.widgetWithText(NfMenuRow, label);

/// The button of the open alert whose stop is [stopId]: `confirm.cancel` or
/// `confirm.ok`.
Finder _alertButton(String stopId) => find.byWidgetPredicate(
  (widget) => widget is NfButton && widget.stopId == stopId,
  description: 'the alert button $stopId',
);

/// Clear all, off a TV: the header's text button.
Finder get _clearAll => find.byWidgetPredicate(
  (widget) => widget is NfButton && widget.stopId == 'home-continue.action',
  description: 'Clear all',
);

/// Home's page: its vertical scrollable.
Finder get _page => find
    .descendant(
      of: find.byKey(const PageStorageKey<String>('home')),
      matching: find.byType(Scrollable),
    )
    .first;

/// The extent of Continue watching's rail on Home's layout: NfRail.heightOf
/// for a Continue watching rail of two caption lines with its text button, and
/// the row gap above it, which is its own (plan 3I, decision 17).
double _railHeight(WidgetTester tester) => NfRail.heightOf(
  tester.element(find.byType(HomeScreen)),
  art: NfRailArt.continueWatching,
  end: NfRailEndKind.action,
  gap: _gap(tester),
);

/// The row gap above each of Home's rails, a part of the rail.
double _gap(WidgetTester tester) =>
    tester.element(find.byType(HomeScreen)).nf.spacing.rowGap;

/// How much of [finder] shows through every fade above it, on Home.
double _shown(WidgetTester tester, Finder finder) {
  var shown = 1.0;
  for (final fade in tester.widgetList<FadeTransition>(
    find.ancestor(of: finder, matching: find.byType(FadeTransition)),
  )) {
    shown *= fade.opacity.value;
  }
  return shown;
}

/// Right-clicks at [at] with a mouse, and lets the menu it opens open.
Future<void> _rightClick(WidgetTester tester, Offset at) async {
  final mouse = await tester.createGesture(
    kind: PointerDeviceKind.mouse,
    buttons: kSecondaryMouseButton,
  );
  await mouse.down(at);
  await mouse.up();
  await mouse.removePointer();
  await tester.pumpAndSettle();
}

/// The strings of [locale].
AppLocalizations _l10n(Locale locale) => lookupAppLocalizations(locale);

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('a card per row, newest first, at most 20, each a Continue '
      'watching card', (tester) async {
    // 25 rows, newest first, as Continue watching gives them.
    final rows = [for (var at = 25; at >= 1; at--) _item(at)];
    await _pump(tester, rows: rows, preset: FormFactorPreset.desktop);
    final rail = tester.widget<NfRail>(_rail());
    expect(
      [rail.title, rail.art, rail.itemCount, rail.maxItems, rail.captionLines],
      [_english.continueWatching, NfRailArt.continueWatching, 25, 20, 2],
    );
    // Between the hero and the provider rails, at its fixed extent.
    final hero = tester.getRect(find.byType(NfHero));
    final drawn = tester.getRect(_rail());
    expect(drawn.top + _gap(tester), greaterThanOrEqualTo(hero.bottom));
    expect(
      tester.getRect(_providerRail(0)).top,
      greaterThanOrEqualTo(drawn.bottom),
    );
    expect(drawn.height, _railHeight(tester));
    // Each card a Continue watching card of its row, in the rows' order.
    void expectCards() {
      final cards = _cards(tester);
      expect(cards, isNotEmpty);
      for (final card in cards) {
        final i = card.order!;
        expect(
          [card.size, card.title, card.stopId],
          [
            NfWideCardSize.continueWatching,
            rows[i].row.title,
            'home-continue.$i',
          ],
          reason: 'card $i',
        );
      }
    }

    expectCards();
    expect(_cardOf(tester, 0).title, 'Watched 25', reason: 'newest first');
    // Scrolled to its end: its 20th card, and none after it.
    await tester.drag(
      find.descendant(of: _rail(), matching: find.byType(Scrollable)).first,
      const Offset(-20000, 0),
    );
    await tester.pumpAndSettle();
    expectCards();
    expect(_card(19), findsOneWidget);
    expect(_card(20), findsNothing);
    expect(_cardOf(tester, 19).title, 'Watched 6');
    expect(tester.takeException(), isNull);
  });

  testWidgets("its art is the episode's still on a series or anime row, else "
      'the banner, else the poster', (tester) async {
    const still = 'https://img.home.test/still/s.jpg';
    const banner = 'https://img.home.test/banner/b.jpg';
    const poster = 'https://img.home.test/poster/p.jpg';
    final rows = [
      // A series: its episode's still, over its banner and poster.
      _item(
        8,
        type: 'series',
        season: 1,
        episode: 2,
        still: still,
        banner: banner,
        poster: poster,
      ),
      // An anime: its episode's still too.
      _item(7, type: 'anime', season: 1, episode: 3, still: still),
      // A film with a still stored: its banner, as films have no episode.
      _item(6, still: still, banner: banner, poster: poster),
      // A series whose still is blank: its banner.
      _item(5, type: 'series', still: '  ', banner: banner, poster: poster),
      // Neither: its poster.
      _item(4, type: 'series', still: '', banner: ' ', poster: poster),
      _item(3, poster: poster),
      // Nothing at all: the card's placeholder with its title.
      _item(2, poster: ''),
    ];
    await _pump(
      tester,
      rows: rows,
      choice: _none,
      preset: FormFactorPreset.desktop,
    );
    await _widen(tester, 3200);
    final arts = [
      for (var i = 0; i < rows.length; i++)
        _cardOf(tester, i).artwork as NfArtwork,
    ];
    expect(
      [for (final art in arts) (art.url, art.kind)],
      [
        (still, ArtworkKind.still),
        (still, ArtworkKind.still),
        (banner, ArtworkKind.backdrop),
        (banner, ArtworkKind.backdrop),
        (poster, ArtworkKind.poster),
        (poster, ArtworkKind.poster),
        (null, ArtworkKind.poster),
      ],
    );
    // Each falls back to its title, with no header: history keeps none.
    for (final (i, art) in arts.indexed) {
      expect(
        [art.fallbackTitle, art.headers],
        [rows[i].row.title, null],
        reason: 'card $i',
      );
    }
  });

  testWidgets("the bar shows the row's progress when its duration is above 0, "
      'and none at 0', (tester) async {
    final rows = [
      _item(4, position: 15 * _minute, duration: 60 * _minute),
      _item(3, position: 5 * _minute, duration: 0),
      // A live row has no bar, whatever it stored (R3-28).
      _item(2, type: 'livestream', position: 5 * _minute),
      // Past its end, held at a whole bar.
      _item(1, position: 50 * _minute, duration: 45 * _minute),
    ];
    await _pump(
      tester,
      rows: rows,
      choice: _none,
      preset: FormFactorPreset.desktop,
    );
    expect(
      [for (var i = 0; i < rows.length; i++) _cardOf(tester, i).progress],
      [0.25, null, null, 50 / 45],
    );
    // Drawn: a quarter of the track, and no track at a duration of 0.
    final track = tester.getRect(
      _inCard(0, find.byKey(const ValueKey<String>('nf.bar'))),
    );
    final fill = tester.getRect(
      _inCard(0, find.byKey(const ValueKey<String>('nf.barFill'))),
    );
    expect(fill.width, moreOrLessEquals(track.width / 4));
    expect(fill.left, track.left);
    // Past its end, the fill is the whole track: the kit holds it there.
    final wholeTrack = tester.getRect(
      _inCard(3, find.byKey(const ValueKey<String>('nf.bar'))),
    );
    final wholeFill = tester.getRect(
      _inCard(3, find.byKey(const ValueKey<String>('nf.barFill'))),
    );
    expect(wholeFill.width, moreOrLessEquals(wholeTrack.width));
    expect(wholeFill.left, wholeTrack.left);
    for (final i in [1, 2]) {
      expect(
        _inCard(i, find.byKey(const ValueKey<String>('nf.bar'))),
        findsNothing,
        reason: 'card $i',
      );
    }
  });

  // Plan 6E, Ruling 6E-R19: a press goes on from there.
  testWidgets("a card with a newer place on another device has that one's bar, "
      'time left and name', (tester) async {
    final semantics = tester.ensureSemantics();
    final rows = [
      _glassHarbor.withElsewhere(0.8),
      _item(3, position: 0, duration: 0).withElsewhere(0.5),
    ];
    await _pump(
      tester,
      rows: rows,
      choice: _none,
      preset: FormFactorPreset.desktop,
    );
    expect(
      [for (var i = 0; i < 2; i++) _cardOf(tester, i).progress],
      [0.8, 0.5],
    );
    // 9 of its 45 minutes; how long the other one is, nobody here knows.
    expect(
      [for (var i = 0; i < 2; i++) _cardOf(tester, i).subtitle],
      ['S1 E4 · 9 min left · The Lighthouse', null],
    );
    expect(
      find.bySemanticsLabel(
        'Glass Harbor, S1 E4 · The Lighthouse · 9 min left · Orbit',
      ),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets("the provider's tag shows only with a label, and a live row adds "
      'LIVE', (tester) async {
    final rows = [
      _item(4, label: 'Orbit'),
      _item(3),
      _item(2, type: 'livestream', duration: 0, label: 'Lumen'),
      _item(1, type: 'livestream', duration: 0),
    ];
    await _pump(
      tester,
      rows: rows,
      choice: _none,
      preset: FormFactorPreset.desktop,
    );
    List<(String, NfCardBadgeTone)> badgesOf(int i) => [
      for (final badge in _cardOf(tester, i).badges) (badge.label, badge.tone),
    ];
    expect(badgesOf(0), [('Orbit', NfCardBadgeTone.neutral)]);
    expect(badgesOf(1), isEmpty);
    expect(badgesOf(2), [
      ('Lumen', NfCardBadgeTone.neutral),
      ('LIVE', NfCardBadgeTone.live),
    ]);
    expect(badgesOf(3), [('LIVE', NfCardBadgeTone.live)]);
    // A name is drawn in its own letters, and LIVE in capitals.
    expect(_inCard(0, find.text('Orbit')), findsOneWidget);
    expect(_inCard(1, find.byType(NfCardBadge)), findsNothing);
    expect(_inCard(2, find.text('Lumen')), findsOneWidget);
    expect(_inCard(2, find.text('LIVE')), findsOneWidget);
    expect(_inCard(3, find.byType(NfCardBadge)), findsOneWidget);
  });

  testWidgets(
    'the caption reads S1 E4 · N min left · its title when an episode '
    'is stored, else N min left; a live row reads Live channel · its '
    'provider',
    (tester) async {
      final rows = [
        _glassHarbor,
        // No episode title: the episode alone.
        _item(10, type: 'series', season: 2, episode: 1),
        _item(
          9,
          type: 'anime',
          season: 1,
          episode: 12,
          episodeTitle: 'A Quiet Sea',
        ),
        // A film: the time left, a part minute counted whole.
        _item(8),
        _item(7, position: 22 * _minute + _minute ~/ 2),
        // A duration of 0, or none left: nothing to say.
        _item(6, duration: 0),
        _item(5, position: 45 * _minute),
        // An episode with no season stored: its number, with its title when it
        // has one (Ruling 3E-50); a film with an episode stored: the time left.
        _item(4, type: 'series', episode: 3),
        _item(11, type: 'anime', episode: 7, episodeTitle: 'The Pier'),
        _item(3, season: 1, episode: 2, episodeTitle: 'Stray'),
        // Live: the channel, and its provider when it has one.
        _lumen,
        _item(2, type: 'livestream', position: 0, duration: 0),
        // An episode whose length isn't known, and one at its end: no time.
        _item(
          12,
          type: 'series',
          season: 1,
          episode: 5,
          episodeTitle: 'Low Water',
          duration: 0,
        ),
        _item(
          13,
          type: 'series',
          season: 1,
          episode: 6,
          position: 45 * _minute,
        ),
      ];
      await _pump(
        tester,
        rows: rows,
        choice: _none,
        preset: FormFactorPreset.desktop,
      );
      await _widen(tester, 4000);
      expect(
        [for (var i = 0; i < rows.length; i++) _cardOf(tester, i).subtitle],
        [
          'S1 E4 · 23 min left · The Lighthouse',
          'S2 E1 · 23 min left',
          'S1 E12 · 23 min left · A Quiet Sea',
          '23 min left',
          '23 min left',
          null,
          null,
          'E3 · 23 min left',
          'E7 · 23 min left · The Pier',
          '23 min left',
          'Live channel · Lumen',
          'Live channel',
          'S1 E5 · Low Water',
          'S1 E6',
        ],
      );
      // Drawn under the title, and heard with it.
      expect(
        _inCard(0, find.text('S1 E4 · 23 min left · The Lighthouse')),
        findsOneWidget,
      );
      expect(_inCard(0, find.text('Glass Harbor')), findsOneWidget);
    },
  );

  testWidgets("an episode's name gives way first: its number and what is left "
      'stand whole on a phone 320 wide', (tester) async {
    const kept = 'S1 E4 · 23 min left';
    const name = 'The Lighthouse at the End of a Very Long Winter';
    final row = _item(
      4,
      type: 'series',
      season: 1,
      episode: 4,
      episodeTitle: name,
    );
    await _pump(tester, rows: [row], choice: _none);
    tester.view.physicalSize =
        const Size(320, 700) * tester.view.devicePixelRatio;
    await _land(tester);
    final line = tester.renderObject<RenderParagraph>(
      _inCard(0, find.text('$kept · $name')),
    );
    expect(line.didExceedMaxLines, isTrue, reason: 'the name is cut');
    final whole = line.getBoxesForSelection(
      const TextSelection(baseOffset: 0, extentOffset: kept.length),
    );
    expect(whole.last.right, lessThan(line.size.width));
  });

  testWidgets('a card opens its title with auto-play, a live one too', (
    tester,
  ) async {
    final rows = [_nightTide, _lumen, _glassHarbor];
    final home = await _pump(tester, rows: rows, choice: _none);
    await tester.tap(_card(0));
    await tester.pump();
    await tester.tap(_card(1));
    await tester.pump();
    expect(home.navigator.targets, [rows[0].target, rows[1].target]);
    expect(home.navigator.autoPlays, [true, true]);
    // The last one's card is there for its page, with the row's ids.
    expect(takeTitleSeed(tester, HomeScreen, rows[0].target), isNull);
    expect(
      takeTitleSeed(tester, HomeScreen, rows[1].target),
      TitleSeed.ofHistory(rows[1].row, rows[1].target),
    );

    // On a TV, OK on the live card.
    final tv = await _pump(
      tester,
      rows: rows,
      choice: _none,
      preset: FormFactorPreset.tv,
    );
    expectFocus('home-continue.0');
    await press(tester, 'R O');
    expect(tv.navigator.targets, [rows[1].target]);
    expect(tv.navigator.autoPlays, [true]);
  });

  testWidgets("its menu is headed by the title and 'S1 E4 · The Lighthouse · "
      "23 min left · Orbit', each part hidden when absent, with View details "
      'and Remove from history', (tester) async {
    final rows = [
      _glassHarbor,
      // No episode title.
      _item(9, type: 'series', season: 2, episode: 1, label: 'Orbit'),
      // A film with no label: its time left alone.
      _item(8),
      // A film at a duration of 0, with no label: no line at all.
      _item(7, duration: 0),
      // Live, 0/0: its provider alone.
      _lumen,
    ];
    for (final (i, subtitle) in [
      (0, 'S1 E4 · The Lighthouse · 23 min left · Orbit'),
      (1, 'S2 E1 · 23 min left · Orbit'),
      (2, '23 min left'),
      (3, null),
      (4, 'Lumen'),
    ]) {
      final why = 'card $i';
      // Each row on its own, its card the phone's first.
      await _pump(tester, rows: [rows[i]], choice: _none);
      await tester.longPress(_card(0));
      await tester.pumpAndSettle();
      // A sheet on a phone, headed by the title and the line under it.
      final sheet = find.byType(NfSheetSurface);
      expect(sheet, findsOneWidget, reason: why);
      expect(
        find.descendant(of: sheet, matching: find.text(rows[i].row.title)),
        findsOneWidget,
        reason: why,
      );
      if (subtitle != null) {
        expect(
          find.descendant(of: sheet, matching: find.text(subtitle)),
          findsOneWidget,
          reason: why,
        );
      }
      expect(_menuRows(tester), [
        'View details',
        'Remove from history',
      ], reason: why);
      // The sheet holds the title, the line and the rows' labels, no more.
      expect(
        [
          for (final text in tester.widgetList<Text>(
            find.descendant(of: sheet, matching: find.byType(Text)),
          ))
            ?text.data,
        ],
        [rows[i].row.title, ?subtitle, 'View details', 'Remove from history'],
        reason: why,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    // View details opens the title, with no auto-play.
    final home = await _pump(tester, rows: rows, choice: _none);
    await tester.longPress(_card(0));
    await tester.pumpAndSettle();
    await tester.tap(_menuRow('View details'));
    await tester.pumpAndSettle();
    expect(home.navigator.targets, [rows[0].target]);
    expect(home.navigator.autoPlays, [false]);

    // A desktop's popover draws the header too.
    await _pump(
      tester,
      rows: rows,
      choice: _none,
      preset: FormFactorPreset.desktop,
    );
    await _rightClick(tester, tester.getCenter(_card(0)));
    final popover = find.byType(NfPopoverSurface);
    for (final text in [
      'Glass Harbor',
      'S1 E4 · The Lighthouse · 23 min left · Orbit',
    ]) {
      expect(
        find.descendant(of: popover, matching: find.text(text)),
        findsOneWidget,
        reason: text,
      );
    }
    expect(_menuRows(tester), ['View details', 'Remove from history']);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    // In Hindi and Kannada, in their words, the menu's in sentence case's
    // keys (Ruling 3E-43(c)), the time left in theirs too.
    for (final locale in const [Locale('hi'), Locale('kn')]) {
      final words = _l10n(locale);
      await _pump(tester, rows: rows, choice: _none, locale: locale);
      await tester.longPress(_card(0));
      await tester.pumpAndSettle();
      expect(_menuRows(tester), [
        words.viewDetailsAction,
        words.removeFromHistoryAction,
      ], reason: '$locale');
      expect(
        find.text(
          'S1 E4 · The Lighthouse · ${words.homeMinutesLeft(23)} · Orbit',
        ),
        findsOneWidget,
        reason: '$locale',
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
  });

  testWidgets("a pointer's hover and a keyboard's focus show the ⋯ beside the "
      'title, More options, which opens the menu; a right click opens it at '
      'the pointer; a phone shows it always, a TV never', (tester) async {
    final rows = [_glassHarbor, _nightTide, _lowOrbit];
    await _pump(
      tester,
      rows: rows,
      choice: _none,
      preset: FormFactorPreset.desktop,
    );
    expect(_cardOf(tester, 0).moreLabel, 'More options');
    expect(_more(0), findsNothing, reason: 'at rest');
    // A pointer over the card shows its ⋯, which opens its menu under it.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(_card(0)));
    await tester.pump();
    expect(_more(0), findsOneWidget, reason: 'a pointer over the card');
    // Named More options, its tooltip; and beside the title, off the art.
    expect(_inCard(0, find.byMaterialTooltip('More options')), findsOneWidget);
    _expectBesideTitle(tester, 0);
    await mouse.moveTo(tester.getCenter(_more(0)));
    await tester.pump();
    await mouse.down(tester.getCenter(_more(0)));
    await mouse.up();
    await tester.pumpAndSettle();
    expect(find.byType(NfPopoverSurface), findsOneWidget);
    expect(_menuRows(tester), ['View details', 'Remove from history']);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    // The pointer gone, the ⋯ goes.
    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(_more(0), findsNothing, reason: 'the pointer has left');
    await mouse.removePointer();
    await tester.pump();

    // Keyboard focus shows it on the card that has it.
    stopNode('home-continue.0')!.requestFocus();
    await tester.pump();
    await press(tester, 'R');
    expectFocus('home-continue.1');
    expect(_more(1), findsOneWidget, reason: 'keyboard focus');
    expect(_more(0), findsNothing);

    // A right click opens the menu at the pointer.
    final at = tester.getCenter(_card(2));
    await _rightClick(tester, at);
    expect(tester.getTopLeft(find.byType(NfPopoverSurface)), at);
    expect(_menuRows(tester), ['View details', 'Remove from history']);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    // A TV shows none, not for an air mouse over a card, nor for focus.
    await _pump(tester, rows: rows, choice: _none, preset: FormFactorPreset.tv);
    final air = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await air.addPointer(location: tester.getCenter(_card(1)));
    await tester.pump();
    expect(
      FormFactor.of(tester.element(_card(1))).hasPointer,
      isTrue,
      reason: 'the air mouse is connected',
    );
    expect(_anyMore, findsNothing);
    await press(tester, 'R');
    expect(_anyMore, findsNothing);
    await air.removePointer();
    await tester.pump();

    // A phone with no mouse shows it on each card, since nothing else there
    // tells of the menu: a tap on it opens the menu, and so does a long press.
    final home = await _pump(tester, rows: rows, choice: _none);
    expect(FormFactor.of(tester.element(_card(0))).hasPointer, isFalse);
    _expectBesideTitle(tester, 0);
    for (final open in [
      () => tester.tap(_more(0)),
      () => tester.longPress(_card(0)),
    ]) {
      await open();
      await tester.pumpAndSettle();
      expect(find.byType(NfSheetSurface), findsOneWidget);
      expect(_menuRows(tester), ['View details', 'Remove from history']);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    expect(home.navigator.targets, isEmpty, reason: 'neither opens the title');
  });

  testWidgets("Remove from history removes the row's title", (tester) async {
    final rows = [_glassHarbor, _nightTide, _lowOrbit];
    final home = await _pump(tester, rows: rows, choice: _none);
    await tester.longPress(_card(1));
    await tester.pumpAndSettle();
    await tester.tap(_menuRow('Remove from history'));
    await tester.pumpAndSettle();
    expect(home.history.removed, [_nightTide.row.titleUrl]);
    expect(home.history.clears, 0);
    expect(home.navigator.targets, isEmpty);

    // On a desktop the Delete key picks it, wherever focus is in the menu.
    final desk = await _pump(
      tester,
      rows: rows,
      choice: _none,
      preset: FormFactorPreset.desktop,
    );
    await _rightClick(tester, tester.getCenter(_card(2)));
    expect(find.text('Del'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(desk.history.removed, [_lowOrbit.row.titleUrl]);
    expect(find.byType(NfPopoverSurface), findsNothing);
  });

  testWidgets('a removal and a clear say that they worked, in a toast through '
      "Home's screen, once the history has done it (plan 3I, decision 21)", (
    tester,
  ) async {
    const removed = 'Removed Night Tide from history';
    var home = await _pump(tester, rows: [_nightTide], choice: _none);
    Future<void> remove(String action) async {
      await tester.longPress(_card(0));
      await tester.pumpAndSettle();
      await tester.tap(_menuRow(action));
      await tester.pumpAndSettle();
    }

    // The row goes with its last title while the history still works: the
    // toast comes through the screen, and not before it is true.
    var held = home.history.held = Completer<void>();
    await remove('Remove from history');
    expect(home.history.removed, [_nightTide.row.titleUrl]);
    home.rows.give(const []);
    await _land(tester);
    expect(_rail(), findsNothing, reason: 'the row went');
    expect(find.text(removed), findsNothing, reason: 'not done yet');
    held.complete();
    await tester.pumpAndSettle();
    expect(find.text(removed), findsOneWidget);
    expect(find.byIcon(NfIcons.check), findsOneWidget);
    // It goes after its time, and no second one follows.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 10));
    expect(find.text(removed), findsNothing, reason: 'once');

    // Clear all, and Cancel, which says nothing.
    const cleared = 'Watch history cleared';
    home = await _pump(tester, rows: _golden, choice: _none);
    Future<void> clear(String button) async {
      await tester.tap(_clearAll);
      await tester.pumpAndSettle();
      await tester.tap(_alertButton(button));
      await tester.pumpAndSettle();
    }

    await clear('confirm.cancel');
    expect(find.text(cleared), findsNothing);
    held = home.history.held = Completer<void>();
    await clear('confirm.ok');
    expect(find.text(cleared), findsNothing, reason: 'not done yet');
    held.complete();
    await tester.pumpAndSettle();
    expect(find.text(cleared), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    // In Hindi and Kannada.
    for (final (locale, action, words) in const [
      (
        Locale('hi'),
        'हिस्ट्री से हटाएं',
        'हिस्ट्री से Night Tide हटा दिया गया',
      ),
      (
        Locale('kn'),
        'ಇತಿಹಾಸದಿಂದ ತೆಗೆದುಹಾಕಿ',
        'ಇತಿಹಾಸದಿಂದ Night Tide ಅನ್ನು ತೆಗೆದುಹಾಕಲಾಗಿದೆ',
      ),
    ]) {
      await _pump(tester, rows: [_nightTide], choice: _none, locale: locale);
      await remove(action);
      expect(find.text(words), findsOneWidget, reason: '$locale');
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    }

    // Home gone before the history answers: nothing is said, nothing throws.
    home = await _pump(tester, rows: [_nightTide], choice: _none);
    held = home.history.held = Completer<void>();
    await remove('Remove from history');
    await tester.pumpWidget(const SizedBox());
    held.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Clear all asks Clear watch history?, Cancel focused and Clear '
      'All in danger, and clears the history once confirmed; Cancel and Back '
      'clear nothing', (tester) async {
    final home = await _pump(tester, rows: _golden, choice: _none);
    Future<void> openAlert() async {
      await tester.tap(_clearAll);
      await tester.pumpAndSettle();
    }

    await openAlert();
    expect(find.text('Clear watch history?'), findsOneWidget);
    expect(
      find.text(
        "This removes everything you've watched from History and Continue "
        'watching. '
        'Bookmarks and downloads stay.',
      ),
      findsOneWidget,
    );
    expect(focusedStopId(), 'confirm.cancel');
    final confirm = tester.widget<NfButton>(_alertButton('confirm.ok'));
    expect(
      [confirm.label, confirm.danger, confirm.style],
      [_english.clearAll, true, NfButtonStyle.text],
    );
    expect(
      tester.widget<NfButton>(_alertButton('confirm.cancel')).label,
      'Cancel',
    );
    // Cancel clears nothing.
    await tester.tap(_alertButton('confirm.cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Clear watch history?'), findsNothing);
    expect(home.history.clears, 0);
    // Nor does Back.
    await openAlert();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Clear watch history?'), findsNothing);
    expect(home.history.clears, 0);
    // Clear All clears the history, once.
    await openAlert();
    await tester.tap(_alertButton('confirm.ok'));
    await tester.pumpAndSettle();
    expect(home.history.clears, 1);
    expect(home.history.removed, isEmpty);

    // With a keyboard, Enter on the alert picks Cancel, which has focus.
    final desk = await _pump(
      tester,
      rows: _golden,
      choice: _none,
      preset: FormFactorPreset.desktop,
    );
    await openAlert();
    expect(focusedStopId(), 'confirm.cancel');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Clear watch history?'), findsNothing);
    expect(desk.history.clears, 0);
  });

  testWidgets("Clear all is the header's text button off a TV and the row's "
      'end tile on a TV; on a TV, Clear all empties the rows and focus lands '
      'on what the page shows after them (Ruling 3E-64(c), M7)', (
    tester,
  ) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
    ]) {
      final why = preset.name;
      await _pump(tester, rows: _golden, choice: _none, preset: preset);
      final button = tester.widget<NfButton>(_clearAll);
      expect(
        [button.label, button.style],
        [_english.clearAll, NfButtonStyle.text],
        reason: why,
      );
      // In the rail's header, at its end, and nowhere else.
      final header = tester.getRect(_clearAll);
      expect(
        header.bottom,
        lessThanOrEqualTo(tester.getRect(_card(0)).top),
        reason: why,
      );
      expect(
        findStop('home-continue.viewAll', skipOffstage: false),
        findsNothing,
      );
      expect(findStop('home-continue.end', skipOffstage: false), findsNothing);
      // It has no page of its own: its heading has no arrow and is no button.
      final title = find.descendant(
        of: _rail(),
        matching: find.text(_english.continueWatching),
      );
      expect(title, findsOneWidget, reason: why);
      expect(
        find.descendant(
          of: _rail(),
          matching: find.byKey(const ValueKey<String>('nf.arrow')),
        ),
        findsNothing,
        reason: why,
      );
      expect(
        tester.getSemantics(title),
        isSemantics(
          label: _english.continueWatching,
          isHeader: true,
          isButton: false,
          hasTapAction: false,
        ),
        reason: why,
      );
    }

    // On a TV, the row's end tile after its last card, which Right stays on
    // and OK opens; Back is Cancel, and Clear All, focused, clears. The
    // history's clear empties Continue watching's rows, as the real one
    // does, so the row goes from under its focused end tile: focus lands on
    // what the page holds after it, None's Explore titles (Ruling 3E-64(c),
    // M7; the final review's probes A to C).
    final home = await _pump(
      tester,
      rows: _golden.sublist(0, 3),
      choice: _none,
      preset: FormFactorPreset.tv,
    );
    home.history.onClear = () => home.rows.give(const []);
    expect(_clearAll, findsNothing);
    final tile = findStop('home-continue.end', skipOffstage: false);
    expect(tile, findsOneWidget);
    expect(
      tester.getRect(tile).left,
      greaterThan(tester.getRect(_card(2)).right),
    );
    expectFocus('home-continue.0');
    await press(tester, 'R R R');
    expectFocus('home-continue.end');
    await press(tester, 'R');
    expectFocus('home-continue.end');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(find.text('Clear watch history?'), findsOneWidget);
    expectFocus('confirm.cancel');
    await press(tester, 'B');
    await tester.pumpAndSettle();
    expect(find.text('Clear watch history?'), findsNothing);
    expect(home.history.clears, 0);
    expectFocus('home-continue.end');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    await press(tester, 'R');
    expectFocus('confirm.ok');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(home.history.clears, 1);
    expect(_rail(), findsNothing, reason: 'the rows went with the history');
    expect(find.text('Nothing on Home'), findsOneWidget);
    expectFocus('home-explore-titles');

    // With a provider's rows under it, the same Clear All lands on the first
    // provider row's first card, the page's next row.
    final rows = await _pump(
      tester,
      rows: _golden.sublist(0, 3),
      preset: FormFactorPreset.tv,
    );
    rows.history.onClear = () => rows.rows.give(const []);
    expectFocus('home-hero.art');
    await press(tester, 'D');
    expectFocus('home-continue.0');
    await press(tester, 'R R R');
    expectFocus('home-continue.end');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    await press(tester, 'R');
    expectFocus('confirm.ok');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(rows.history.clears, 1);
    expect(_rail(), findsNothing, reason: 'the rows went with the history');
    expectFocus('home-row.0.0');

    // Over the real app on a TV, its rail and its Back: Home's first focus
    // is Continue watching's first card, as None with rows names it; the
    // end tile's alert takes Back as Cancel; Clear All clears, and empties
    // the rows: focus lands on None's Explore titles. Its rows carry no art:
    // the router has no NfArtworkScope (Ruling 3B-33, M3).
    final history = _History();
    final app = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.tv,
      overrides: [
        for (final override in homeScreenOverrides(
          choice: _none,
          view: _listed,
          continueWatching: [
            for (var at = 3; at >= 1; at--) _item(at, poster: ''),
          ],
          history: history,
        ))
          // The harness gives the app's own navigator.
          if (override.origin != appNavigatorProvider) override,
        hostChecksProvider.overrideWithValue(FakeHostChecks()),
      ],
    );
    await _land(tester);
    final routed = app.container.read(
      continueWatchingProvider.notifier,
    ) as FixedContinueWatching;
    history.onClear = () => routed.give(const []);
    expectFocus('home-continue.0');
    await press(tester, 'R R R');
    expectFocus('home-continue.end');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(find.text('Clear watch history?'), findsOneWidget);
    expectFocus('confirm.cancel');
    await press(tester, 'B');
    await tester.pumpAndSettle();
    expect(find.text('Clear watch history?'), findsNothing);
    expect(history.clears, 0);
    expectFocus('home-continue.end');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    await press(tester, 'R');
    expectFocus('confirm.ok');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(history.clears, 1);
    expect(_rail(), findsNothing, reason: 'the rows went with the history');
    expectFocus('home-explore-titles');
  });

  testWidgets("Continue watching's rail stays above a state: None with rows "
      "shows the rows alone, and a failure's state sits under them", (
    tester,
  ) async {
    final rows = [_glassHarbor, _nightTide];
    // None with rows: the rows alone, under the header.
    await _pump(tester, rows: rows, choice: _none);
    expect(_rail(), findsOneWidget);
    expect(find.byType(NfEmptyState), findsNothing);
    expect(find.text('Nothing on Home'), findsNothing);
    expect(
      tester.getRect(_rail()).top,
      greaterThanOrEqualTo(tester.getRect(find.byType(NfPickerPill)).bottom),
    );
    expect(tester.getSize(_rail()).height, _railHeight(tester));

    // A failure with nothing shown: its state under the rows.
    final failed = HomeFeedShown(
      providerId: alphaBase.id,
      name: alphaBase.name,
      provider: alphaBase,
      phase: HomeFeedPhase.failed,
      failure: FailureReason.offline,
    );
    // Under safe start too, the off state under them (Ruling 3E-35); and a
    // provider no longer there.
    final cases = [
      ('failed', _chosen, failed as HomeFeedState, false, "You're offline"),
      (
        'off',
        _chosen,
        _home,
        true,
        _l10n(const Locale('en')).extensionsOffThisLaunch,
      ),
      (
        'unavailable',
        _chosen,
        HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha'),
        false,
        "Alpha isn't available",
      ),
    ];
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      for (final (name, choice, feed, safeStart, line) in cases) {
        final why = '${preset.name} $name';
        await _pump(
          tester,
          rows: rows,
          choice: choice,
          feed: feed,
          safeStart: safeStart,
          preset: preset,
        );
        expect(_rail(), findsOneWidget, reason: why);
        final state = tester.getRect(find.byType(NfEmptyState));
        expect(find.text(line), findsOneWidget, reason: why);
        expect(
          state.top,
          greaterThanOrEqualTo(tester.getRect(_rail()).bottom),
          reason: '$why: the state under the rows',
        );
        expect(tester.takeException(), isNull, reason: why);
      }
    }

    // While Home loads, no rail: the skeleton alone, its rows given or not.
    await _pump(
      tester,
      rows: rows,
      choice: _chosen,
      feed: HomeFeedShown(
        providerId: alphaBase.id,
        name: alphaBase.name,
        provider: alphaBase,
        phase: HomeFeedPhase.restoring,
      ),
    );
    expect(
      find.byKey(const ValueKey<String>('home.skeleton.row.0')),
      findsOneWidget,
    );
    expect(_rail(), findsNothing);
  });

  testWidgets('a state under the rows keeps its distance to them in a low '
      'window, and is in the middle of the room left in a high one', (
    tester,
  ) async {
    final rows = [_glassHarbor, _nightTide];
    for (final (preset, height) in [
      // As high as a laptop's window that isn't the whole screen.
      (FormFactorPreset.desktop, 688.0),
      (FormFactorPreset.desktop, 1400.0),
      (FormFactorPreset.phonePortrait, 640.0),
      (FormFactorPreset.tv, 540.0),
    ]) {
      final why = '${preset.name} $height';
      await _pump(
        tester,
        rows: rows,
        choice: _chosen,
        feed: HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha'),
        preset: preset,
      );
      final ratio = tester.view.devicePixelRatio;
      tester.view.physicalSize = Size(
        tester.view.physicalSize.width,
        height * ratio,
      );
      await tester.pumpAndSettle();
      final rail = tester.getRect(_rail());
      final state = tester.getRect(find.byType(NfEmptyState));
      expect(state.top - rail.bottom, greaterThanOrEqualTo(24), reason: why);
      if (height == 1400) {
        expect(
          state.top - rail.bottom,
          moreOrLessEquals(height - state.bottom, epsilon: 48),
          reason: '$why: in the middle',
        );
      }
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  testWidgets('a row added at the front while Home shows comes first, every '
      'card showing its own row', (tester) async {
    final first = [_item(3), _item(2), _item(1)];
    final home = await _pump(
      tester,
      rows: first,
      preset: FormFactorPreset.tabletPortrait,
    );
    final element = tester.element(_rail());
    expect(
      [for (final card in _cards(tester)) card.title],
      ['Watched 3', 'Watched 2', 'Watched 1'],
    );
    // A title played while Home shows: Continue watching gives it first, and
    // every row after it moves up one place.
    final second = [_item(4), ...first];
    home.rows.give(second);
    await _land(tester);
    expect(tester.element(_rail()), same(element));
    final cards = _cards(tester);
    expect(cards, hasLength(4));
    for (final card in cards) {
      final i = card.order!;
      final row = second[i].row;
      expect(
        [card.title, (card.artwork as NfArtwork).url, card.stopId],
        [row.title, row.posterUrl, 'home-continue.$i'],
        reason: 'card $i',
      );
    }
    // Each card opens its own row's title.
    await tester.tap(_card(0));
    await tester.pump();
    expect(home.navigator.targets, [second[0].target]);
    expect(tester.takeException(), isNull);
  });

  // Ruling 3E-64(a), the final review's I1: a TV's place on Continue watching
  // is its title, not its slot. The cards' stops are by index and the rows
  // newest first, so a title played moves to the front and every card before
  // its old place moves on one: as the rows change under a focused card,
  // focus follows its title to its new place (Ruling 3E-4's place rule, by
  // the row's history key); with the title gone, the card now at its place,
  // else the first.
  testWidgets("TV: as Continue watching's rows change under a focused card, "
      'focus follows its title to its new place; with the title gone, the '
      'card now at its place, else the first (Ruling 3E-64(a))', (
    tester,
  ) async {
    final home = await _pump(
      tester,
      rows: [_item(3), _item(2), _item(1)],
      choice: _none,
      preset: FormFactorPreset.tv,
    );
    Future<void> give(List<ContinueWatchingItem> rows) async {
      home.rows.give(rows);
      await _land(tester);
      await tester.pumpAndSettle();
    }

    // None with rows: first focus on the first card.
    expectFocus('home-continue.0');
    await press(tester, 'RR');
    expectFocus('home-continue.2');
    expect(_cardOf(tester, 2).title, 'Watched 1');
    // Watched 1 played again: the newest row, at the front.
    await give([_item(1), _item(3), _item(2)]);
    expectFocus('home-continue.0');
    expect(_cardOf(tester, 0).title, 'Watched 1');
    // A title played elsewhere comes first: Watched 1 is the second card.
    await give([_item(4), _item(1), _item(3), _item(2)]);
    expectFocus('home-continue.1');
    expect(_cardOf(tester, 1).title, 'Watched 1');
    // Watched 1 finished, gone from the rows: the card now at its place.
    await give([_item(4), _item(3), _item(2)]);
    expectFocus('home-continue.1');
    expect(_cardOf(tester, 1).title, 'Watched 3');
    // The last card's title gone: no card at its place, so the first card.
    await press(tester, 'R');
    expectFocus('home-continue.2');
    expect(_cardOf(tester, 2).title, 'Watched 2');
    await give([_item(4), _item(3)]);
    expectFocus('home-continue.0');
    // From where focus now is, a later reorder follows the title again.
    await press(tester, 'R');
    expectFocus('home-continue.1');
    await give([_item(3), _item(4)]);
    expectFocus('home-continue.0');
    expect(_cardOf(tester, 0).title, 'Watched 3');
    expect(tester.takeException(), isNull);
  });

  test("continuePlaceOf finds a title's card by its history key, else the "
      'card now at its place, else the first; continueCardOf reads a card '
      "stop's index (Ruling 3E-64(a))", () {
    final rows = [_item(4), _item(1), _item(3)];
    String key(int at) => _item(at).row.titleUrl;
    // By the title, wherever it is now, whatever its old place.
    expect(continuePlaceOf(rows, title: key(1), index: 2), 1);
    expect(continuePlaceOf(rows, title: key(3), index: 0), 2);
    expect(continuePlaceOf(rows, title: key(4), index: 9), 0);
    // The title gone, or not known: the card now at its place, else the first.
    expect(continuePlaceOf(rows, title: key(2), index: 2), 2);
    expect(continuePlaceOf(rows, title: null, index: 1), 1);
    expect(continuePlaceOf(rows, title: key(2), index: 3), 0);
    // Only the cards the row shows count: a title past them is gone.
    final many = [for (var at = 25; at >= 1; at--) _item(at)];
    expect(continuePlaceOf(many, title: key(1), index: 4), 4);
    expect(continuePlaceOf(many, title: key(6), index: 4), 19);
    expect(continuePlaceOf(many, title: key(2), index: 20), 0);
    // A card's stop gives its index; any other stop, or none, gives null.
    expect(continueCardOf('home-continue.12'), 12);
    for (final other in [
      'home-continue.end',
      'home-continue.action',
      'home-continue',
      'home-row.0.1',
      null,
    ]) {
      expect(continueCardOf(other), isNull, reason: '$other');
    }
  });

  // Ruling 3E-64(a): off a TV focus doesn't show, so nothing moves as the
  // rows change: the row keeps its offset, clamped, as the rails keep theirs.
  testWidgets("touch: as Continue watching's rows change under a card with "
      'focus, nothing moves: focus stays where it was, and the row keeps its '
      'offset (Ruling 3E-64(a))', (tester) async {
    final rows = [for (var at = 8; at >= 1; at--) _item(at)];
    final home = await _pump(tester, rows: rows, choice: _none);
    final row = find
        .descendant(of: _rail(), matching: find.byType(Scrollable))
        .first;
    await tester.drag(row, const Offset(-300, 0));
    await tester.pumpAndSettle();
    final scroll = tester.state<ScrollableState>(row).position;
    final offset = scroll.pixels;
    expect(offset, greaterThan(0));
    // A card on screen holds focus, as a menu closed over it gives it back,
    // but focus doesn't show: the last input was touch.
    stopNode('home-continue.3')!.requestFocus();
    await tester.pump();
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);
    expect(focusedStopId(), 'home-continue.3');
    expect(_cardOf(tester, 3).title, 'Watched 5');
    // Watched 5 played again: it comes first, the cards before it move on.
    home.rows.give([rows[3], ...rows.take(3), ...rows.skip(4)]);
    await _land(tester);
    await tester.pumpAndSettle();
    expect(scroll.pixels, offset, reason: 'the row keeps its offset');
    expect(focusedStopId(), 'home-continue.3', reason: 'nothing moved focus');
    expect(tester.takeException(), isNull);
  });

  // Ruling 3E-64(a), at a tab return: Home's screen is built anew, and the
  // rows it shows first may already be changed, as a title played from Search
  // changes them. The card focused last is remembered by its title in Home's
  // page storage, and the route's memory of it is pointed at the title's new
  // place before Home's first focus decides: so the shell's entry, and an
  // entry from the rail after the Back ladder parked there, both land on it.
  testWidgets("TV over the real router: Continue watching's rows changed "
      'while Home was hidden, as a title played from Search changes them; '
      'back on Home, by the tab, or by the Back ladder and then the rail, '
      "focus is on the card focused last, at its title's new place (Ruling "
      '3E-64(a))', (tester) async {
    List<ContinueWatchingItem> rows(List<int> played) => [
      for (final at in played) _item(at, poster: ''),
    ];
    final app = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.tv,
      overrides: [
        for (final override in homeScreenOverrides(
          choice: _chosen,
          view: _listed,
          feed: rowsFeed(sections: 2, items: 6, posters: false),
          continueWatching: rows([3, 2, 1]),
        ))
          // The harness gives the app's own navigator.
          if (override.origin != appNavigatorProvider) override,
        hostChecksProvider.overrideWithValue(FakeHostChecks()),
      ],
    );
    await _land(tester);
    await tester.pumpAndSettle();
    final continueWatching = app.container.read(
      continueWatchingProvider.notifier,
    ) as FixedContinueWatching;
    final navigator = app.container.read(appNavigatorProvider);
    expectFocus('home-hero.art');
    await press(tester, 'D');
    expectFocus('home-continue.0');
    await press(tester, 'RR');
    expectFocus('home-continue.2');
    expect(_cardOf(tester, 2).title, 'Watched 1');

    // Search, where a title is played: the newest row. Then Home, by the tab.
    navigator.goTab(AppDestination.search);
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsNothing, reason: 'Home is hidden');
    continueWatching.give(rows([9, 3, 2, 1]));
    await tester.pump();
    navigator.goTab(AppDestination.home);
    await tester.pumpAndSettle();
    await _land(tester);
    await tester.pumpAndSettle();
    expectFocus('home-continue.3');
    expect(_cardOf(tester, 3).title, 'Watched 1');

    // Search again, another title played there; Back to the rail, and Back
    // again to Home, which the ladder parks on its rail item; then Right
    // enters Home by the route's memory.
    navigator.goTab(AppDestination.search);
    await tester.pumpAndSettle();
    continueWatching.give(rows([10, 9, 3, 2, 1]));
    await tester.pump();
    await press(tester, 'B');
    expectFocus('rail.search');
    await press(tester, 'B');
    await tester.pumpAndSettle();
    await _land(tester);
    await tester.pumpAndSettle();
    expectFocus('rail.home');
    await press(tester, 'R');
    await tester.pumpAndSettle();
    expectFocus('home-continue.4');
    expect(_cardOf(tester, 4).title, 'Watched 1');
    expect(tester.takeException(), isNull);
  });

  // Task 3E-9a's review fixes (Ruling 3E-50): M3, M4 and M5.
  testWidgets("a card's screen-reader name is heard whole: an episode row's, "
      "a film row's and a live row's, each named (Ruling 3E-50)", (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await _pump(
        tester,
        rows: [_glassHarbor, _nightTide, _lumen],
        choice: _none,
        preset: FormFactorPreset.desktop,
      );
      // A non-live card's name: its title, then its menu's header line.
      const episode =
          'Glass Harbor, S1 E4 · The Lighthouse · 23 min left · Orbit';
      const film = 'Night Tide, 29 min left · Nimbus';
      expect(
        [for (var i = 0; i < 3; i++) _cardOf(tester, i).semanticLabel],
        [episode, film, null],
      );
      expect(find.bySemanticsLabel(episode), findsOneWidget);
      expect(find.bySemanticsLabel(film), findsOneWidget);
      // A live row as it was: the kit's own, its title and its caption.
      expect(
        find.bySemanticsLabel('Lumen 24\nLive channel · Lumen'),
        findsOneWidget,
      );
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('an episode stored with no season reads E3, with its title '
      "when it has one, on its card and in its menu's header, in en, hi and "
      'kn (Ruling 3E-50)', (tester) async {
    final rows = [
      _item(4, type: 'series', episode: 3, label: 'Orbit'),
      _item(3, type: 'anime', episode: 7, episodeTitle: 'The Pier'),
    ];
    for (final locale in const [Locale('en'), Locale('hi'), Locale('kn')]) {
      final l10n = _l10n(locale);
      final left = l10n.homeMinutesLeft(23);
      // The key's own text in every locale: hi and kn read it as en does.
      expect(l10n.playerEpisodeNumber(3), 'E3', reason: locale.languageCode);
      for (final (i, caption, header) in [
        (0, 'E3 · $left', 'E3 · $left · Orbit'),
        (1, 'E7 · $left · The Pier', 'E7 · The Pier · $left'),
      ]) {
        final why = '${locale.languageCode} card $i';
        await _pump(tester, rows: [rows[i]], choice: _none, locale: locale);
        expect(_cardOf(tester, 0).subtitle, caption, reason: why);
        await tester.longPress(_card(0));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(NfSheetSurface),
            matching: find.text(header),
          ),
          findsOneWidget,
          reason: why,
        );
      }
    }
  });

  testWidgets('Continue watching fades in once as Home first shows its rows, '
      "with the rails' reveal, at once under Reduce Motion; a row removed "
      'afterwards fades nothing (Ruling 3E-50)', (tester) async {
    for (final reduceMotion in [false, true]) {
      final why = reduceMotion ? 'reduced' : 'not reduced';
      // Home loads: the view gives Continue watching no rows meanwhile, and
      // the skeleton has no row for it.
      final home = await _pump(
        tester,
        rows: [_glassHarbor, _nightTide],
        feed: _restoring,
        reduceMotion: reduceMotion,
      );
      expect(_rail(), findsNothing, reason: why);
      expect(
        find.byKey(const ValueKey<String>('home.skeleton.row.0')),
        findsOneWidget,
        reason: why,
      );
      home.feed.emit(_home);
      await _land(tester);
      expect(_rail(), findsOneWidget, reason: why);
      if (reduceMotion) {
        expect(_shown(tester, _rail()), 1.0, reason: why);
        expect(tester.hasRunningAnimations, isFalse, reason: why);
      } else {
        // On the landing frame, with the hero and the rails.
        final rail = _shown(tester, _providerRail(0));
        expect(rail, lessThan(1.0), reason: why);
        expect(_shown(tester, _rail()), rail, reason: why);
        expect(_shown(tester, find.byType(NfHero)), rail, reason: why);
        await tester.pump(const Duration(milliseconds: 160));
        expect(_shown(tester, _rail()), 1.0, reason: why);
        expect(_shown(tester, _providerRail(0)), 1.0, reason: why);
      }
      await tester.pumpAndSettle();
      // A row removed: Continue watching changes at once.
      home.rows.give([_nightTide]);
      await _land(tester);
      expect(_cards(tester), hasLength(1), reason: why);
      expect(_shown(tester, _rail()), 1.0, reason: why);
      expect(tester.hasRunningAnimations, isFalse, reason: why);
    }
  });

  testWidgets('right to left, the cards and badges mirror', (tester) async {
    final rows = [_glassHarbor, _nightTide, _lumen];
    for (final rtl in [false, true]) {
      final why = rtl ? 'rtl' : 'ltr';
      await _pump(
        tester,
        rows: rows,
        choice: _none,
        locale: rtl ? const Locale('ar') : const Locale('en'),
      );
      final width = tester.getSize(find.byType(HomeScreen)).width;
      final tokens = tester.element(find.byType(HomeScreen)).nf;
      final gutter = tokens.spacing.gutter;
      final inset = tokens.sizes.cardBarInset;
      final first = tester.getRect(_card(0));
      final second = tester.getRect(_card(1));
      final art = tester.getRect(
        _inCard(0, find.byKey(const ValueKey<String>('nf.art'))),
      );
      final badges = tester.getRect(
        _inCard(0, find.byKey(const ValueKey<String>('nf.badges'))),
      );
      final track = tester.getRect(
        _inCard(0, find.byKey(const ValueKey<String>('nf.bar'))),
      );
      final fill = tester.getRect(
        _inCard(0, find.byKey(const ValueKey<String>('nf.barFill'))),
      );
      final title = tester.getRect(
        find.descendant(of: _rail(), matching: find.byType(Text)).first,
      );
      final clear = tester.getRect(_clearAll);
      if (rtl) {
        // From the right: the first card on the gutter, the next to its
        // left; the badges at the art's top right, the bar filling from the
        // right; the title at the right and Clear all at the left.
        expect(first.right, moreOrLessEquals(width - gutter), reason: why);
        expect(second.right, lessThan(first.left), reason: why);
        expect(badges.right, moreOrLessEquals(art.right - inset), reason: why);
        expect(fill.right, moreOrLessEquals(track.right), reason: why);
        expect(title.right, greaterThan(clear.right), reason: why);
      } else {
        expect(first.left, moreOrLessEquals(gutter), reason: why);
        expect(second.left, greaterThan(first.right), reason: why);
        expect(badges.left, moreOrLessEquals(art.left + inset), reason: why);
        expect(fill.left, moreOrLessEquals(track.left), reason: why);
        expect(title.left, lessThan(clear.left), reason: why);
      }
      expect(badges.top, moreOrLessEquals(art.top + inset), reason: why);
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  testWidgets("on a TV inside the shell's chrome, each row's first card and "
      "title sit on the page's line, as the skeleton's row does, in both "
      'directions', (tester) async {
    // Continue watching's row on a TV inside the shell's chrome, which keeps
    // the rail's room at the page's start: its first card and its title
    // start where the skeleton's rows do, past that room and the gutter, and
    // its view runs the page's width (Task 3F-13c, Ruling 3F-79).
    const chrome = EdgeInsetsDirectional.only(start: 40);
    for (final locale in [const Locale('en'), const Locale('ar')]) {
      final why = locale.languageCode;
      // Home loads: the skeleton's rows, none of them Continue watching's.
      final home = await _pump(
        tester,
        rows: [_glassHarbor, _nightTide, _lumen],
        feed: _restoring,
        preset: FormFactorPreset.tv,
        locale: locale,
        insets: chrome,
      );
      final gutter = tester.element(find.byType(HomeScreen)).nf.spacing.gutter;
      final line = chrome.start + gutter;
      // The skeleton's row 0: its title's bar, the first of its shapes with
      // no height of its own, and its first card's box.
      final shapes = find
          .descendant(
            of: find.byKey(
              const ValueKey<String>('home.skeleton.row.0'),
              skipOffstage: false,
            ),
            matching: find.byType(NfSkeleton, skipOffstage: false),
            skipOffstage: false,
          )
          .evaluate();
      Finder shape({required bool box}) {
        final found = shapes.firstWhere(
          (element) => ((element.widget as NfSkeleton).height != null) == box,
        );
        return find.byElementPredicate(
          (element) => element == found,
          skipOffstage: false,
        );
      }

      expect(
        [
          _fromStart(tester, shape(box: false)),
          _fromStart(tester, shape(box: true)),
        ],
        [line, line],
        reason: "$why: the skeleton's row",
      );
      // The rows land, Continue watching's among them.
      home.feed.emit(_home);
      await _land(tester);
      await tester.pumpAndSettle();
      final width = tester.getSize(find.byType(HomeScreen)).width;
      final view = tester.getRect(
        find
            .descendant(
              of: _rail(),
              matching: find.byType(Scrollable, skipOffstage: false),
              skipOffstage: false,
            )
            .first,
      );
      final title = find
          .descendant(
            of: _rail(),
            matching: find.byType(Text, skipOffstage: false),
            skipOffstage: false,
          )
          .first;
      expect(
        [
          _fromStart(tester, _card(0)),
          _fromStart(tester, title),
          view.left,
          view.right,
        ],
        [line, line, 0, width],
        reason: '$why: Continue watching',
      );
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  testWidgets('under Reduce Motion nothing moves', (tester) async {
    final rows = [for (var at = 12; at >= 1; at--) _item(at, label: 'Orbit')];
    // Home's rows land with Continue watching among them: it shows at once.
    final home = await _pump(
      tester,
      rows: const [],
      preset: FormFactorPreset.desktop,
      reduceMotion: true,
    );
    home.rows.give(rows);
    await _land(tester);
    expect(_shown(tester, _rail()), 1.0);
    expect(tester.hasRunningAnimations, isFalse);
    // A pointer over a card grows nothing: its art's box keeps its size and
    // place, its scale held at once, every scale in the card at 1; and its
    // ⋯ shows at once. The kit's state layer fades, which moves nothing.
    final art = _inCard(0, find.byKey(const ValueKey<String>('nf.art')));
    final resting = tester.getRect(art);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(_card(0)));
    await tester.pump();
    expect(_more(0), findsOneWidget);
    final scale = tester.widget<AnimatedScale>(
      find.ancestor(of: art, matching: find.byType(AnimatedScale)).first,
    );
    expect([scale.scale, scale.duration], [1.0, Duration.zero]);
    expect(
      {
        for (final scale in tester.widgetList<AnimatedScale>(
          _inCard(0, find.byType(AnimatedScale)),
        ))
          scale.scale,
      },
      {1.0},
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(art), resting);
    // The row's arrow jumps a page in one frame, with no scroll animation.
    final scroll = tester.state<ScrollableState>(
      find.descendant(of: _rail(), matching: find.byType(Scrollable)).first,
    );
    await tester.tap(
      find.descendant(
        of: _rail(),
        matching: find.byKey(const ValueKey<String>('nf.arrowEnd')),
      ),
    );
    await tester.pump();
    final paged = scroll.position.pixels;
    expect(paged, greaterThan(0));
    await tester.pumpAndSettle();
    expect(scroll.position.pixels, paged, reason: 'there in one frame');
    await mouse.removePointer();
    await tester.pumpAndSettle();
    // The menu and the alert open at their size and place from their first
    // frame: a fade, no growth.
    Future<Rect> openedAt(Future<void> Function() open, Finder surface) async {
      await open();
      await tester.pumpAndSettle();
      final settled = tester.getRect(surface);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await open();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      final first = tester.getRect(surface);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(first, settled, reason: '$surface');
      return first;
    }

    // A card the paged row shows.
    final at = tester.getCenter(
      find
          .descendant(of: _rail(), matching: find.byType(NfWideCard))
          .hitTestable()
          .first,
    );
    await openedAt(() async {
      final click = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await click.down(at);
      await click.up();
      await click.removePointer();
    }, find.byType(NfPopoverSurface));
    await openedAt(() => tester.tap(_clearAll), find.byType(NfDialogSurface));
    expect(home.history.clears, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('at 200 % text nothing overflows', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final rows = [
      _glassHarbor,
      _item(
        9,
        title: 'A title far longer than any card of Continue watching holds',
        type: 'series',
        season: 12,
        episode: 104,
        episodeTitle: 'An episode title as long as a sentence can be',
        label: 'A provider with a long name',
      ),
      _lumen,
      _nightTide,
    ];
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      for (final choice in [null, _none]) {
        final why = '${preset.name} ${choice == null ? 'rows' : 'none'}';
        await _pump(tester, rows: rows, choice: choice, preset: preset);
        expect(tester.takeException(), isNull, reason: why);
        await tester.dragUntilVisible(
          _rail(onstage: true),
          _page,
          const Offset(0, -120),
        );
        await tester.pump();
        expect(
          tester.getSize(_rail()).height,
          _railHeight(tester),
          reason: why,
        );
        expect(tester.takeException(), isNull, reason: why);
      }
    }
  });

  testWidgets("the goldens hold the header, the hero and Continue watching "
      "whole on a phone, a desktop and a TV, a TV's once its first focus's "
      'ring has drawn', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      final why = preset.name;
      await _pump(tester, rows: _golden, preset: preset);
      await _showContinue(tester);
      final surface = tester.view.physicalSize / tester.view.devicePixelRatio;
      final hero = tester.getRect(find.byType(NfHero));
      final rail = tester.getRect(_rail());
      expect(hero.top, greaterThanOrEqualTo(0), reason: why);
      // The row's box holds the gap above its heading, which off a TV lies over
      // the hero's foot (plan 3I, decision 17).
      expect(
        rail.top + _gap(tester),
        greaterThanOrEqualTo(hero.bottom),
        reason: why,
      );
      expect(
        rail.bottom,
        lessThanOrEqualTo(surface.height),
        reason: '$why: Continue watching whole',
      );
      if (preset.isTv) {
        expectFocus('home-hero.art');
        expect(tester.hasRunningAnimations, isFalse, reason: '$why: drawn');
      }
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  // -- Goldens -----------------------------------------------------------------

  // Home with Alpha's rows: the header, the hero, Continue watching and the
  // provider rails, Continue watching's four cards a series' episode from
  // Orbit, a live channel from Lumen, a film from Nimbus and one with no
  // label, their art loading, as the cache never answers. The surface is
  // grown to hold Continue watching whole where the preset's window doesn't.
  // Right to left is Arabic, as the app gets its direction from its locale
  // (1E Ruling 30).
  for (final (dir, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      testWidgets('golden: home continue, ${preset.name}, $dir', (
        tester,
      ) async {
        await _pump(tester, rows: _golden, preset: preset, locale: locale);
        await _showContinue(tester);
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(HomeScreen),
          matchesGoldenFile('goldens/home_continue_${preset.name}_$dir.png'),
        );
      }, skip: skipGoldens);
    }
  }
  // Large text (rule 7C-R5): "Continue watching" whole beside "Clear all", drawn
  // smaller where it has to be.
  for (final (dir, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
    testWidgets('golden: home continue, phonePortrait, $dir, 200 % text', (
      tester,
    ) async {
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      await _pump(tester, rows: _golden, locale: locale);
      await _showContinue(tester);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(HomeScreen),
        matchesGoldenFile(
          'goldens/home_continue_phonePortrait_${dir}_large.png',
        ),
      );
    }, skip: skipGoldens);
  }
  // The menu of Glass Harbor's card: on a phone the sheet with its header,
  // and on a desktop the popover at the pointer, with its header.
  testWidgets('golden: home continue menu, phonePortrait, ltr', (tester) async {
    await _pump(tester, rows: _golden);
    await _showContinue(tester);
    await tester.longPress(_card(0));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/home_continue_menu_phonePortrait_ltr.png'),
    );
  }, skip: skipGoldens);
  testWidgets('golden: home continue menu, desktop, ltr', (tester) async {
    await _pump(tester, rows: _golden, preset: FormFactorPreset.desktop);
    await _showContinue(tester);
    await _rightClick(tester, tester.getCenter(_card(0)));
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/home_continue_menu_desktop_ltr.png'),
    );
  }, skip: skipGoldens);
}

/// Grows the test's surface, keeping its width, until Continue watching's
/// rail shows whole under the hero, as the goldens promise, where the
/// preset's window holds its top alone; then lets a TV's first focus draw
/// its ring on the hero's art. The test's end puts the preset's back.
Future<void> _showContinue(WidgetTester tester) async {
  final view = tester.view;
  final ratio = view.devicePixelRatio;
  final size = view.physicalSize / ratio;
  final foot = tester.getRect(_rail()).bottom;
  final gap = tester.element(find.byType(HomeScreen)).nf.spacing.s24;
  if (foot + gap > size.height) {
    addTearDown(view.resetPhysicalSize);
    view.physicalSize = Size(size.width, foot + gap) * ratio;
  }
  await tester.pumpAndSettle();
}
