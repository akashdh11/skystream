// Plan 3G (Tasks 3G-12a and 3G-12b, with Task 3G-13's check section;
// Rulings 3G-15, 3G-16, 3G-62, 3G-63, 3G-64, 3G-81, 3G-84 and 3G-89; R3-3
// and rule 5): Search's results under the bar, in one scroll view keyed
// `search-sections`.
//
// - **The order:** the status line, the chips band (`search-chips`), then the
//   standing sections: searching, with results, or cut short with hits. The
//   list is keyed anew by the query's generation and its scope, so a new
//   query or a new scope starts at the top, its rails at their start.
// - **The chips:** one a section in scope, in source order, each the kit's
//   status chip: "…" while it searches, the count with results, "· none",
//   "failed · Retry", "N · Retry" when cut short with hits, and "failed" with
//   no Retry when its provider is away (Ruling 3G-62), where a cut-short one
//   with hits reads its count. Each is heard through its own label. A chip
//   with a Retry is a stop, `search-chips.<id>`, whose tap or OK runs its
//   section again; off a TV so is one whose section stands with titles, which
//   leads there (`search_chip_jump_test`).
// - **Where focus goes** (Rulings 3G-63 and 3G-64): after a chip's Retry, to
//   the next chip that is a stop, else the previous, else the first card of
//   the first standing section with hits, else the field; from a section
//   whose focused card goes, as it runs again or its entry comes back failed,
//   to the first card of the next standing section with hits, else the
//   previous one's, else the field. A searching section is no target: it has
//   no stop. Focus hidden, as after a touch, or outside the screen, as under a
//   page, is left where it is, and the list with it.
// - **A section** (Task 3G-12b; Rulings 3G-16 and 3G-64): its header the
//   provider's name on one line, its system's tag and "N results"; a way to
//   the section's grid on every section with more hits than are in sight, the
//   heading itself off a TV and the row's end tile on a TV; each card's caption its
//   type and year, never a progress bar; a card's menu Home's, its add under
//   the screen's scope, its failure a toast through the screen; while it
//   searches, the header over still skeleton posters. No section has a line
//   or a Retry of its own: its chip carries both.
// - **The status:** "N providers · M answered", one line, its extent fixed
//   (`search_status_test` has the rest of it).
// - **The anchor** (R3-3): none, a failure or a cut-short section with no hits
//   collapses to its chip, and the list holds what is in view: a section
//   above it collapsing or coming back moves nothing, at the list's end too,
//   with a check row standing as without one. The anchor is the focused
//   section; else, while the view's top lies above the sections, none, so a
//   check row or a section coming back at the front shows and the rest move
//   down; else the first section whose bottom lies below the view's top
//   (Ruling 3G-89). Its edge is the first section's top. Focus on a chip is
//   no section's.
// - **Fixed extents** (rule 5): every standing section is one extent, a
//   poster rail's whose heading opens it (`NfRail.heightOf`); the band is
//   drawn at its extent, and the first section starts under the status and the
//   band, which keep their extents as answers land, and under the check
//   section, drawn at its extent, while a row stands (Ruling 3G-84). A
//   collapse lands in the frame that tells it, under Reduce Motion too.
// - **The pills** (HOME-28, HOME-29): over the real router, the bottom pill
//   shrinks as the results scroll, and a phone's landscape top pill hides. The
//   field and the results take its room then, and nothing is laid out for it.
//
// The screen is hosted as the shell hosts it (pumpAppScreen), under a toast
// host, over a SearchSources whose answers the test gives, the test's views
// and a real LaneScheduler (test/support/search_fakes.dart), a history that
// holds nothing and writes nothing, 3A's TMDB client over a scripted network
// with no key, so typing asks TMDB nothing, and bookmarks and a bookmark
// toggle faked as Home's rail tests fake them. Where a check row stands, the
// host checks are the case's (FakeSearchHostChecks), and its query is
// submitted at a fixed time, so they count for it. The states the fan-out never
// makes, a section cut short with hits among them, are given to the search's
// holder by the case. Right to left is Arabic (1E Ruling 30). The goldens
// skip off Linux (skipGoldens); the Ubuntu VM draws them, and none is
// committed. Every provider, title, bookmark and address is made up.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        FocusStop,
        NfArtwork,
        NfBottomPill,
        NfContext,
        NfMenuRow,
        NfPosterCard,
        NfRail,
        NfRailArt,
        NfRailEndKind,
        NfSkeleton,
        NfStatusChip,
        NfStatusChipKind,
        NfToastHost,
        NfTopPill,
        TvTextEntry,
        TvTextEntryScope;
import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, ProviderTitle, SearchSectionGrid;
import 'package:sky_data/sky_data.dart' show Bookmark, BookmarkStore;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallScope,
        ExtensionCancelled,
        ExtensionNeedsPerson,
        ExtensionTimedOut,
        LaneLimits;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        expectFocus,
        findStop,
        focusedStopId,
        press,
        skipGoldens;
import 'package:skystream/common/browse/bookmark_toggle.dart';
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/listing_address.dart';
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/data/data_providers.dart'
    show bookmarkStoreProvider;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState, hostChecksProvider;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSection, SearchSectionStatus;
import 'package:skystream/common/extensions/search_sources.dart' show SearchHit;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/shell_insets.dart' show ShellInsets;
import 'package:skystream/common/search/search_checks.dart' show SearchCheck;
import 'package:skystream/common/search/search_history.dart';
import 'package:skystream/common/search/search_results.dart';
import 'package:skystream/common/search/search_section_grid_source.dart'
    show browseItemOfHit;
import 'package:skystream/common/search/search_summary.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/presentation/search_checks_view.dart'
    show SearchChecksSize, SearchChecksView;
import 'package:skystream/features/search/presentation/search_chips.dart'
    show SearchChipsBand, searchChipSectionOf;
import 'package:skystream/features/search/presentation/search_one_view.dart'
    show SearchOneView;
import 'package:skystream/features/search/presentation/search_results_view.dart'
    show SearchResultsView;
import 'package:skystream/features/search/presentation/search_section_view.dart';
import 'package:skystream/features/search/presentation/search_status.dart';
import 'package:skystream/features/search/search.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import '../../support/drawn_order.dart';
import '../../support/pump_router_app.dart';
import '../../support/search_fakes.dart';
import '../../support/title_seed_of.dart' show takeTitleSeed;
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/held_search.dart';

final _l10n = AppLocalizationsEn();

/// Lanes wide enough that every search of a test runs at once.
const _wide = LaneLimits(js: 16, cloudstream: 16, http: 16);

/// The search history, holding nothing and writing nothing: the results'
/// tests open no database.
final class _NoHistory extends SearchHistory {
  @override
  Stream<List<String>> build() => Stream.value(const []);

  @override
  Future<void> add(String query) async {}

  @override
  Future<void> remove(String query) async {}

  @override
  Future<void> clear() async {}
}

/// [_NoHistory] as the search history.
final _noHistory = searchHistoryProvider.overrideWith(_NoHistory.new);

/// The bookmarks, faked as Home's rail tests fake them, so that their state
/// streams in fake time: each address's newest bookmark made from it, which
/// [watchMadeFrom] gives as it is listened to and then as [give] changes it.
/// Every address watched is noted in [watched].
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

/// [BookmarkToggle], faked as Home's rail tests fake it: it notes each add
/// and remove, and answers each add with [answer], or, while [pending] is
/// set, when the case completes it.
final class _Toggle implements BookmarkToggle {
  final adds = <_Add>[];
  final removes = <Bookmark>[];
  bool answer = true;
  Completer<bool>? pending;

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
  Future<void> remove(Bookmark bookmark) async => removes.add(bookmark);
}

/// A TV's text entry that answers [value].
class _Entry implements TvTextEntry {
  _Entry(this.value);

  final String value;

  @override
  Future<String?> edit(
    BuildContext context, {
    required String initial,
    String? hint,
    String? title,
    String? submitLabel,
    bool obscure = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
  }) async => value;
}

/// A hit of [entry] titled [title], the [index]th of its answer, with [type]
/// and [year] where given (Ruling 3G-36: the fakes' hits carry neither).
SearchHit _hit(
  SearchableProvider entry,
  String title, {
  int index = 0,
  MultimediaContentType? type,
  int? year,
}) => SearchHit(
  title: title,
  target: ProviderTitle(
    entry.plugin,
    'https://site.test/${entry.plugin.id}/$index',
    provider: entry.provider,
    name: title,
  ),
  type: type,
  year: year,
);

/// The results' one scroll view.
final Finder _list = find.byKey(const ValueKey<String>('search-sections'));

/// The scrollable of the results.
Finder _listScroll() =>
    find.descendant(of: _list, matching: find.byType(Scrollable)).first;

/// The results' scroll state.
ScrollableState _listState(WidgetTester tester) =>
    tester.state<ScrollableState>(_listScroll());

/// The results' scroll position.
ScrollPosition _position(WidgetTester tester) => _listState(tester).position;

/// The chips band: its focus group, a row.
Finder _band({bool skipOffstage = true}) => find.byWidgetPredicate(
  (widget) =>
      widget is FocusGroup &&
      widget.id == 'search-chips' &&
      widget.kind == FocusGroupKind.row,
  description: 'the chips band',
  skipOffstage: skipOffstage,
);

/// The chip of [entry], by its label, its provider's name.
Finder _chip(SearchableProvider entry) => find.byWidgetPredicate(
  (widget) => widget is NfStatusChip && widget.label == entry.name,
  description: 'the chip of ${entry.name}',
  skipOffstage: false,
);

/// The chip of [entry].
NfStatusChip _chipOf(WidgetTester tester, SearchableProvider entry) =>
    tester.widget<NfStatusChip>(_chip(entry));

/// The chips' labels, in their order on the band.
List<String> _chipLabels(WidgetTester tester) => [
  for (final chip in tester.widgetList<NfStatusChip>(
    find.descendant(
      of: _band(skipOffstage: false),
      matching: find.byType(NfStatusChip, skipOffstage: false),
    ),
  ))
    chip.label,
];

/// What [entry]'s chip reads and does: its kind, its value, and whether it can
/// be pressed.
(NfStatusChipKind, String?, bool) _read(
  WidgetTester tester,
  SearchableProvider entry,
) {
  final chip = _chipOf(tester, entry);
  return (chip.kind, chip.value, chip.onPressed != null);
}

/// The stop of [entry]'s chip.
Finder _chipStop(SearchableProvider entry) =>
    findStop('search-chips.${entry.id}');

/// The section of [entry].
Finder _section(SearchableProvider entry, {bool skipOffstage = true}) =>
    find.byWidgetPredicate(
      (widget) =>
          widget is SearchSectionView && widget.section.provider.id == entry.id,
      skipOffstage: skipOffstage,
    );

/// The card titled [title].
Finder _card(String title) => find.widgetWithText(NfPosterCard, title);

/// The rail of [entry]'s section, which a section with hits draws.
Finder _rail(SearchableProvider entry) =>
    find.descendant(of: _section(entry), matching: find.byType(NfRail));

/// The ids of the stops [entry]'s section has built, in the tree's order.
List<String> _stopsIn(WidgetTester tester, SearchableProvider entry) => [
  for (final stop in tester.widgetList<FocusStop>(
    find.descendant(
      of: _section(entry, skipOffstage: false),
      matching: find.byType(FocusStop, skipOffstage: false),
    ),
  ))
    stop.id,
];

/// What [entry]'s section draws with [text], on screen.
Finder _inSection(SearchableProvider entry, String text) =>
    find.descendant(of: _section(entry), matching: find.text(text));

/// The arrow behind the heading of [entry]'s section, on screen.
Finder _arrow(SearchableProvider entry) => find.descendant(
  of: _section(entry),
  matching: find.byKey(const ValueKey<String>('nf.arrow')),
);

/// The menu's row that says [label].
Finder _menuRow(String label) => find.widgetWithText(NfMenuRow, label);

/// The field's text.
final Finder _field = find.byType(EditableText);

/// The sections' ids as the list lays them out, top to bottom: those built.
List<String> _order(WidgetTester tester) {
  final sections = tester
      .widgetList<SearchSectionView>(
        find.byType(SearchSectionView, skipOffstage: false),
      )
      .toList();
  sections.sort(
    (a, b) => tester
        .getRect(find.byWidget(a, skipOffstage: false))
        .top
        .compareTo(tester.getRect(find.byWidget(b, skipOffstage: false)).top),
  );
  return [for (final section in sections) section.section.provider.id];
}

/// The search screen's controller.
SearchScreenController _controller(WidgetTester tester) =>
    ProviderScope.containerOf(
      tester.element(find.byType(SearchScreen)),
      listen: false,
    ).read(searchScreenControllerProvider.notifier);

/// Pumps the search screen as the shell hosts it, under a toast host, over
/// [sources], the views of [views] and wide lanes, with TMDB's client of no
/// key, the app's navigator [navigator], the bookmarks [bookmarks] and the
/// bookmark toggle [toggle] (fresh fakes where not given) and [overrides],
/// and a TV's text [entry] when one is given, then lets the first view
/// arrive.
Future<void> _pump(
  WidgetTester tester, {
  required FakeSearchSources sources,
  required Stream<SearchableProviders> views,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  bool reduceMotion = false,
  TvTextEntry? entry,
  FakeNavigator? navigator,
  _Bookmarks? bookmarks,
  _Toggle? toggle,
  List<Override> overrides = const [],
}) async {
  await pumpAppScreen(
    tester,
    NfToastHost(
      suppressed: const AlwaysStoppedAnimation<bool>(false),
      child: entry == null
          ? const SearchScreen()
          : TvTextEntryScope(entry: entry, child: const SearchScreen()),
    ),
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: [
      ...searchOverrides(sources: sources, views: views, limits: _wide),
      appNavigatorProvider.overrideWithValue(navigator ?? FakeNavigator()),
      bookmarkStoreProvider.overrideWithValue(bookmarks ?? _Bookmarks()),
      bookmarkToggleProvider.overrideWithValue(toggle ?? _Toggle()),
      _noHistory,
      KeylessTmdb().override,
      ...overrides,
    ],
  );
  await tester.pump();
}

/// Types [query] in the field and submits it with the keyboard's action, as
/// a phone, a tablet or a desktop does.
Future<void> _type(WidgetTester tester, String query) async {
  await tester.enterText(_field, query);
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pump();
}

/// The view of a broadcast stream the test gives, closed after the test.
StreamController<SearchableProviders> _views() {
  final views = StreamController<SearchableProviders>.broadcast();
  // Not awaited (Ruling 2J-50, C3): a paused subscription takes the close
  // only once resumed, and an awaited close would hang a failed run.
  addTearDown(() => unawaited(views.close()));
  return views;
}

/// Gives [view] and draws it.
Future<void> _give(
  WidgetTester tester,
  StreamController<SearchableProviders> views,
  SearchableProviders view,
) async {
  views.add(view);
  await tester.pump();
  await tester.pump();
}

/// Lets a change land: its frame, focus moved after the frame
/// (`afterFrameFocus`), and a reveal's glide.
Future<void> _land(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

/// Focuses the stop [stop] through the focus engine, as a key would.
Future<void> _focus(WidgetTester tester, String stop) async {
  final screen = tester.element(find.byType(SearchScreen));
  expect(
    FocusEngine.of(screen).focusStop(FocusMemory.routeKeyOf(screen), stop),
    isTrue,
    reason: stop,
  );
  await _land(tester);
  expectFocus(stop);
}

/// [count] titles of [entry], each holding the query.
List<String> _titles(SearchableProvider entry, [int count = 3]) => [
  for (var index = 0; index < count; index++) 'Dune ${entry.name} $index',
];

/// A timeout of [entry]'s search.
ExtensionTimedOut _timeout(SearchableProvider entry) =>
    ExtensionTimedOut(entry.plugin, const Duration(seconds: 30));

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('one scroll view keyed search-sections holds the status line, '
      'the chips band and the standing sections, in that order', (
    tester,
  ) async {
    final sources = FakeSearchSources();
    final r = skyEntry('com.r', name: 'Rho');
    final n = skyEntry('com.n', name: 'Nu');
    final f = skyEntry('com.f', name: 'Phi');
    final s = skyEntry('com.s', name: 'Sigma');
    final t = skyEntry('com.t', name: 'Tau');
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([r, n, f, s, t])),
    );
    await _type(tester, 'dune');
    sources.searchOf(r).answer(_titles(r));
    sources.searchOf(n).answer(const []);
    sources.searchOf(f).fail(_timeout(f));
    await tester.pump();

    expect(_list, findsOneWidget);
    expect(tester.widget(_list), isA<CustomScrollView>());
    final band = find.descendant(of: _list, matching: _band());
    final status = find.descendant(
      of: _list,
      matching: find.text('5 providers · 2 answered · 1 failed'),
    );
    expect(band, findsOneWidget, reason: 'the band is in the list');
    expect(status, findsOneWidget, reason: 'so is the status');
    expect(_chipLabels(tester), [
      'Rho',
      'Nu',
      'Phi',
      'Sigma',
      'Tau',
    ], reason: 'a chip a section in scope');
    expect(_order(tester), [
      r.id,
      s.id,
      t.id,
    ], reason: 'the standing sections alone: none and the failure collapsed');
    final top = tester.getRect(_list).top;
    // What scrolls ends at the bar's foot, 12 over the first line.
    expect(tester.getRect(status).top, top + 12, reason: 'the status first');
    expect(
      tester.getRect(band).top,
      greaterThanOrEqualTo(tester.getRect(status).bottom),
      reason: 'the band under it, on an upright phone',
    );
    expect(
      tester.getRect(_section(r)).top,
      greaterThanOrEqualTo(tester.getRect(band).bottom),
      reason: 'the sections under the band',
    );

    // One scroll view: the status, the band and the sections move as one.
    final bandAt = tester.getRect(band);
    final statusAt = tester.getRect(status);
    final rAt = tester.getRect(_section(r));
    _position(tester).jumpTo(40);
    await tester.pump();
    expect(tester.getRect(band), bandAt.shift(const Offset(0, -40)));
    expect(tester.getRect(status), statusAt.shift(const Offset(0, -40)));
    expect(tester.getRect(_section(r)), rAt.shift(const Offset(0, -40)));
    expect(
      find.descendant(
        of: find.byType(SearchScreen),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      ),
      findsOneWidget,
      reason: 'one vertical scroll view',
    );
  });

  testWidgets('a new query keys the list anew, at its top; one provider '
      'chosen takes it away, and with all again it stands where it stood', (
    tester,
  ) async {
    final sources = FakeSearchSources();
    final entries = [
      for (final name in ['a', 'b', 'c', 'd', 'e'])
        skyEntry('com.$name', name: name.toUpperCase()),
    ];
    final c = entries[2];
    await _pump(tester, sources: sources, views: Stream.value(viewOf(entries)));

    Future<void> answer() async {
      for (final entry in entries) {
        final search = sources.searchOf(entry);
        if (!search.answered) search.answer(_titles(entry, 10));
      }
      await tester.pump();
    }

    ScrollPosition railOf(SearchableProvider entry) => tester
        .state<ScrollableState>(
          find
              .descendant(
                of: _section(entry, skipOffstage: false),
                matching: find.byType(Scrollable, skipOffstage: false),
              )
              .first,
        )
        .position;

    await _type(tester, 'dune');
    await answer();
    var list = _listState(tester);
    list.position.jumpTo(600);
    await tester.pump();
    expect(_position(tester).pixels, 600);

    // Enter searches again: a new query, a new list at its top.
    await tester.showKeyboard(_field);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(_listState(tester), isNot(same(list)), reason: 'a new list');
    expect(_position(tester).pixels, 0);
    await answer();

    // c alone: its titles are a grid of their own (plan 3I, Task 3I-7c).
    list = _listState(tester);
    list.position.jumpTo(300);
    railOf(c).jumpTo(300);
    await tester.pumpAndSettle();
    expect(railOf(c).pixels, 300);
    _controller(tester).chooseProvider(c);
    await tester.pump();
    await tester.pump();
    expect(_list, findsNothing, reason: 'only c: no list of sections');
    expect(find.byType(SearchOneView), findsOneWidget);

    // All again: a list made anew at the place it had, c's rail too.
    _controller(tester).chooseProvider(null);
    await tester.pump();
    await tester.pump();
    expect(_listState(tester), isNot(same(list)), reason: 'all: made anew');
    expect(_position(tester).pixels, 300);
    expect(railOf(c).pixels, 300);
  });

  testWidgets('a chip a section in scope, in source order: … while searching, '
      'the count with results, · none, failed · Retry, N · Retry when cut '
      'short with hits, and failed with no Retry when its provider is away', (
    tester,
  ) async {
    final views = _views();
    final searching = skyEntry('com.searching', name: 'Searching');
    final results = skyEntry('com.results', name: 'Results');
    final none = skyEntry('com.none', name: 'None');
    final failed = skyEntry('com.failed', name: 'Failed');
    final cut = skyEntry('com.cut', name: 'Cut');
    final cutEmpty = skyEntry('com.cutempty', name: 'Cut empty');
    final gone = skyEntry('com.gone', name: 'Gone');
    final broken = skyEntry(
      'com.broken',
      name: 'Broken',
      state: SearchableState.failed,
    );
    final cutGone = skyEntry('com.cutgone', name: 'Cut gone');
    final loading = skyEntry(
      'com.loading',
      name: 'Loading',
      state: SearchableState.pending,
    );
    await _pump(
      tester,
      sources: FakeSearchSources(),
      views: views.stream,
      overrides: [heldSearch],
    );
    // Gone and Cut gone have left the view; Broken failed to load; Loading
    // loads again.
    await _give(
      tester,
      views,
      viewOf([
        searching,
        results,
        none,
        failed,
        cut,
        cutEmpty,
        broken,
        loading,
      ]),
    );
    final sections = [
      heldSection(searching, SearchSectionStatus.searching),
      heldSection(results, SearchSectionStatus.results, hits: 3),
      heldSection(none, SearchSectionStatus.none),
      heldSection(
        failed,
        SearchSectionStatus.failed,
        failure: FailureReason.timeout,
      ),
      heldSection(cut, SearchSectionStatus.cutShort, hits: 2),
      heldSection(cutEmpty, SearchSectionStatus.cutShort),
      heldSection(
        gone,
        SearchSectionStatus.failed,
        failure: FailureReason.other,
      ),
      heldSection(broken, SearchSectionStatus.failed),
      heldSection(cutGone, SearchSectionStatus.cutShort, hits: 1),
      heldSection(loading, SearchSectionStatus.cutShort),
    ];
    await holdSearch(tester, heldQuery(sections));

    expect(_chipLabels(tester), [
      'Searching',
      'Results',
      'None',
      'Failed',
      'Cut',
      'Cut empty',
      'Gone',
      'Broken',
      'Cut gone',
      'Loading',
    ], reason: 'in source order');
    // On the band too, start to end.
    final lefts = [
      for (final entry in [searching, results, none, failed, cut])
        tester.getRect(_chip(entry)).left,
    ];
    expect([...lefts]..sort(), lefts);

    expect(_read(tester, searching), (NfStatusChipKind.pending, '…', false));
    expect(_read(tester, results), (NfStatusChipKind.answered, '3', true));
    expect(_read(tester, none), (NfStatusChipKind.empty, '· none', false));
    expect(_read(tester, failed), (
      NfStatusChipKind.failed,
      'failed · Retry',
      true,
    ));
    expect(_read(tester, cut), (NfStatusChipKind.failed, '2 · Retry', true));
    expect(_read(tester, cutEmpty), (
      NfStatusChipKind.failed,
      'failed · Retry',
      true,
    ), reason: 'cut short with no hits reads as failed');
    for (final away in [gone, broken, loading]) {
      expect(_read(tester, away), (
        NfStatusChipKind.failed,
        'failed',
        false,
      ), reason: '${away.name}: away, so no Retry');
    }
    expect(_read(tester, cutGone), (
      NfStatusChipKind.answered,
      '1',
      true,
    ), reason: 'cut short with hits and away: its hits stand, its count read');
    for (final entry in [failed, cut, cutEmpty, results, cutGone]) {
      expect(_chipStop(entry), findsOneWidget, reason: entry.name);
    }
  });

  // Ruling 3G-121 (part 1b's re-review, I1): the list keeps the band's widget
  // while its chips are the same, and makes a new one when they change, in
  // one query, its list kept: a band kept past its chips would show the old.
  testWidgets('in one query the band builds again as its chips change: a '
      'section joins, a new order, and one leaves (Ruling 3G-121)', (
    tester,
  ) async {
    final views = _views();
    final h = skyEntry('com.h', name: 'Eta');
    final c = skyEntry('com.c', name: 'Gamma');
    final s = skyEntry('com.s', name: 'Sigma');
    await _pump(
      tester,
      sources: FakeSearchSources(),
      views: views.stream,
      overrides: [heldSearch],
    );
    await _give(tester, views, viewOf([h, c, s]));
    SearchSection done(SearchableProvider entry) =>
        heldSection(entry, SearchSectionStatus.results, hits: 2);
    await holdSearch(tester, heldQuery([done(h), done(c)]));
    expect(_chipLabels(tester), [h.name, c.name], reason: 'at first');
    final list = tester.state(find.byType(SearchResultsView));
    await holdSearch(tester, heldQuery([done(h), done(c), done(s)]));
    expect(_chipLabels(tester), [
      h.name,
      c.name,
      s.name,
    ], reason: 'a section joins');
    await holdSearch(tester, heldQuery([done(s), done(h), done(c)]));
    expect(_chipLabels(tester), [
      s.name,
      h.name,
      c.name,
    ], reason: 'a new order');
    await holdSearch(tester, heldQuery([done(s), done(h)]));
    expect(_chipLabels(tester), [s.name, h.name], reason: 'a section leaves');
    expect(
      tester.state(find.byType(SearchResultsView)),
      same(list),
      reason: 'one list throughout, never keyed anew',
    );
  });

  testWidgets('each chip is heard through its label', (tester) async {
    final semantics = tester.ensureSemantics();
    // Disposed in a finally block, not with addTearDown: the framework's
    // end-of-test check runs before the tear-downs (1E Ruling 26).
    try {
      final views = _views();
      final searching = skyEntry('com.searching', name: 'Searching');
      final results = skyEntry('com.results', name: 'Results');
      final one = skyEntry('com.one', name: 'One');
      final none = skyEntry('com.none', name: 'None');
      final failed = skyEntry('com.failed', name: 'Failed');
      final cut = skyEntry('com.cut', name: 'Cut');
      final cutOne = skyEntry('com.cutone', name: 'Cut one');
      final cutEmpty = skyEntry('com.cutempty', name: 'Cut empty');
      final gone = skyEntry('com.gone', name: 'Gone');
      final cutGone = skyEntry('com.cutgone', name: 'Cut gone');
      await _pump(
        tester,
        sources: FakeSearchSources(),
        views: views.stream,
        overrides: [heldSearch],
      );
      await _give(
        tester,
        views,
        viewOf([searching, results, one, none, failed, cut, cutOne, cutEmpty]),
      );
      await holdSearch(
        tester,
        heldQuery([
          heldSection(searching, SearchSectionStatus.searching),
          heldSection(results, SearchSectionStatus.results, hits: 3),
          heldSection(one, SearchSectionStatus.results, hits: 1),
          heldSection(none, SearchSectionStatus.none),
          heldSection(
            failed,
            SearchSectionStatus.failed,
            failure: FailureReason.offline,
          ),
          heldSection(cut, SearchSectionStatus.cutShort, hits: 2),
          heldSection(cutOne, SearchSectionStatus.cutShort, hits: 1),
          heldSection(cutEmpty, SearchSectionStatus.cutShort),
          heldSection(
            gone,
            SearchSectionStatus.failed,
            failure: FailureReason.other,
          ),
          heldSection(cutGone, SearchSectionStatus.cutShort, hits: 2),
        ]),
      );
      for (final (entry, label) in [
        (searching, 'Searching, searching'),
        (none, 'None, nothing found'),
        (gone, "Gone, couldn't search"),
      ]) {
        expect(
          tester.getSemantics(_chip(entry)),
          isSemantics(label: label, isButton: false),
          reason: entry.name,
        );
      }
      for (final (entry, label) in [
        (results, 'Results, 3 results'),
        (one, 'One, 1 result'),
        (cutGone, 'Cut gone, 2 results'),
        (failed, "Failed, couldn't search. Retry"),
        (cut, 'Cut, 2 results so far. Retry'),
        (cutOne, 'Cut one, 1 result so far. Retry'),
        (cutEmpty, "Cut empty, couldn't search. Retry"),
      ]) {
        expect(
          tester.getSemantics(_chipStop(entry)),
          isSemantics(label: label, isButton: true, hasTapAction: true),
          reason: entry.name,
        );
      }
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('a failed chip is a stop whose tap retries; an answered one is '
      'too, but not on a TV; every other chip is no stop', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      final sources = FakeSearchSources();
      final s = skyEntry('com.s', name: 'Sigma');
      final r = skyEntry('com.r', name: 'Rho');
      final n = skyEntry('com.n', name: 'Nu');
      final f = skyEntry('com.f', name: 'Phi');
      final b = skyEntry('com.b', name: 'Beta', state: SearchableState.failed);
      await _pump(
        tester,
        sources: sources,
        views: Stream.value(viewOf([s, r, n, f, b])),
        preset: preset,
      );
      _controller(tester).submit('dune');
      await tester.pump();
      sources.searchOf(r).answer(_titles(r));
      sources.searchOf(n).answer(const []);
      sources.searchOf(f).fail(_timeout(f));
      await tester.pump();

      expect(_chipStop(f), findsOneWidget);
      expect(
        _chipStop(r),
        preset == FormFactorPreset.tv ? findsNothing : findsOneWidget,
      );
      for (final entry in [s, n, b]) {
        expect(_chipStop(entry), findsNothing, reason: entry.name);
      }
      expect(_section(f), findsNothing, reason: 'the failure collapsed');

      await tester.tap(_chipStop(f));
      await tester.pump();
      expect(sources.asked.where((id) => id == f.id), hasLength(2));
      expect(sources.searches.last.query, 'dune');
      expect(_read(tester, f), (NfStatusChipKind.pending, '…', false));
      expect(_chipStop(f), findsNothing, reason: 'pending is no stop');
      expect(
        _section(f, skipOffstage: false),
        findsOneWidget,
        reason: 'it stands again, searching',
      );
    }
  });

  test("a chip's stop names its section, cut at the band's prefix, never at "
      'its last dot', () {
    // A provider's id holds dots at run time (Ruling 3G-35).
    expect(
      searchChipSectionOf('search-chips.skystream:com.r'),
      'skystream:com.r',
    );
    expect(
      searchChipSectionOf('search-skystream:com.r.0'),
      isNull,
      reason: "a section's card is no chip",
    );
  });

  testWidgets("after a chip's Retry focus goes to the next chip that is a "
      'stop, else the previous, else the first section, else the field', (
    tester,
  ) async {
    var sources = FakeSearchSources();
    final f1 = skyEntry('com.f1', name: 'F1');
    final f2 = skyEntry('com.f2', name: 'F2');
    final f3 = skyEntry('com.f3', name: 'F3');
    final a = skyEntry('com.a', name: 'Alpha');
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([f1, f2, f3, a])),
      preset: FormFactorPreset.tv,
      entry: _Entry('dune'),
    );
    expectFocus('search-field');
    await press(tester, 'O');
    await tester.pump();
    for (final entry in [f1, f2, f3]) {
      sources.searchOf(entry).fail(_timeout(entry));
    }
    sources.searchOf(a).answer(_titles(a));
    await tester.pump();

    // Down from the provider pill, past the field's ×, which its text shows:
    // the band, its first stop. Since plan 3T the field's Down enters the
    // letter grid, and a pill's is the results' entry (Ruling 3T-8).
    await press(tester, 'RR');
    expectFocus('search-provider');
    await press(tester, 'D');
    expectFocus('search-chips.${f1.id}');
    await press(tester, 'R');
    expectFocus('search-chips.${f2.id}');
    // The next chip that is a stop.
    await press(tester, 'O');
    await _land(tester);
    expect(sources.asked.where((id) => id == f2.id), hasLength(2));
    expectFocus('search-chips.${f3.id}');
    // No stop after it: the previous one.
    await press(tester, 'O');
    await _land(tester);
    expectFocus('search-chips.${f1.id}');
    // None left: the first card of the first standing section with hits,
    // past the searching ones above it.
    await press(tester, 'O');
    await _land(tester);
    expectFocus('search-${a.id}.0');

    // A query whose sections all failed: no section stands with hits, and
    // the last Retry leaves focus on the field.
    sources = FakeSearchSources();
    final g1 = skyEntry('com.g1', name: 'G1');
    final g2 = skyEntry('com.g2', name: 'G2');
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([g1, g2])),
      preset: FormFactorPreset.tv,
      entry: _Entry('dune'),
    );
    await press(tester, 'O');
    await tester.pump();
    for (final entry in [g1, g2]) {
      sources.searchOf(entry).fail(_timeout(entry));
    }
    await tester.pump();
    // From the provider pill too, the field's Down being the grid's (Ruling
    // 3T-8).
    await press(tester, 'RR');
    expectFocus('search-provider');
    await press(tester, 'D');
    expectFocus('search-chips.${g1.id}');
    await press(tester, 'O');
    await _land(tester);
    expectFocus('search-chips.${g2.id}');
    await press(tester, 'O');
    await _land(tester);
    expectFocus('search-field');
  });

  testWidgets('the status reads N providers · M answered, then those that '
      'failed, or all answered', (tester) async {
    final sources = FakeSearchSources();
    final a = skyEntry('com.a', name: 'Alpha');
    final b = skyEntry('com.b', name: 'Beta');
    final c = skyEntry('com.c', name: 'Gamma');
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([a, b, c])),
    );
    await _type(tester, 'dune');
    expect(find.text('3 providers · 0 answered'), findsOneWidget);
    sources.searchOf(a).answer(_titles(a));
    await tester.pump();
    expect(find.text('3 providers · 1 answered'), findsOneWidget);
    sources.searchOf(b).answer(const []);
    await tester.pump();
    expect(
      find.text('3 providers · 2 answered'),
      findsOneWidget,
      reason: 'none is an answer',
    );
    sources.searchOf(c).fail(_timeout(c));
    await tester.pump();
    expect(
      find.text('3 providers · 2 answered · 1 failed'),
      findsOneWidget,
      reason: 'a failure is not',
    );

    // English, Hindi and Kannada, as written, for two providers and, by the
    // plural's own form, for one.
    for (final (locale, many, one) in [
      ('en', '2 providers · 1 answered', '1 provider · answered'),
      ('hi', '2 प्रदाता · 1 ने जवाब दिया', '1 प्रदाता · जवाब दिया'),
      ('kn', '2 ಪ್ರೊವೈಡರ್‌ಗಳು · 1 ಉತ್ತರಿಸಿದೆ', '1 ಪ್ರೊವೈಡರ್ · ಉತ್ತರಿಸಿದೆ'),
    ]) {
      final sources = FakeSearchSources();
      await _pump(
        tester,
        sources: sources,
        views: Stream.value(viewOf([a, b])),
        locale: Locale(locale),
      );
      _controller(tester).submit('dune');
      await tester.pump();
      sources.searchOf(a).answer(_titles(a));
      await tester.pump();
      expect(find.text(many), findsOneWidget, reason: locale);

      final alone = FakeSearchSources();
      await _pump(
        tester,
        sources: alone,
        views: Stream.value(viewOf([a])),
        locale: Locale(locale),
      );
      _controller(tester).submit('dune');
      await tester.pump();
      alone.searchOf(a).answer(_titles(a));
      await tester.pump();
      expect(find.text(one), findsOneWidget, reason: locale);
    }
  });

  testWidgets('a section answering none or failing leaves the list, and what '
      'is in view stays put', (tester) async {
    final sources = FakeSearchSources();
    final entries = [
      for (final name in ['a', 'b', 'c', 'd', 'e', 'f', 'g'])
        skyEntry('com.$name', name: name.toUpperCase()),
    ];
    final [a, b, c, d, e, ...] = entries;
    await _pump(tester, sources: sources, views: Stream.value(viewOf(entries)));
    await _type(tester, 'dune');
    sources.searchOf(a).answer(_titles(a));
    sources.searchOf(b).answer(_titles(b));
    await tester.pump();
    // Scrolled 40 dp into b, the first section on screen.
    final lead = tester.getRect(_section(a)).top - tester.getRect(_list).top;
    final extent =
        tester.getRect(_section(b)).top - tester.getRect(_section(a)).top;
    _position(tester).jumpTo(lead + extent + 40);
    await tester.pump();
    final pixels = _position(tester).pixels;
    final bAt = tester.getRect(_section(b));
    final cAt = tester.getRect(_section(c));
    expect(cAt.top, lessThan(tester.getRect(_list).bottom), reason: 'in view');

    // c, in view, answers none: it leaves, and the rest move up into its
    // place; b, the first on screen, stays where it is.
    sources.searchOf(c).answer(const []);
    await tester.pump();
    expect(_section(c, skipOffstage: false), findsNothing);
    expect(tester.getRect(_section(b)), bAt);
    expect(tester.getRect(_section(d)).top, cAt.top);
    expect(_position(tester).pixels, pixels);

    // d, now where c was, fails: the same.
    sources.searchOf(d).fail(_timeout(d));
    await tester.pump();
    expect(_section(d, skipOffstage: false), findsNothing);
    expect(tester.getRect(_section(b)), bAt);
    expect(tester.getRect(_section(e)).top, cAt.top);
    expect(_position(tester).pixels, pixels);
  });

  testWidgets(
    'an answered section above the view that ends without titles, and '
    'one that lands again, move nothing in view',
    (tester) async {
      // The fan-out ends no section that had titles without any today: the
      // holder's states are the case's.
      final entries = [
        for (final name in ['a', 'b', 'c', 'd', 'e', 'f', 'g'])
          skyEntry('com.$name', name: name.toUpperCase()),
      ];
      final [a, b, _, d, e, ...] = entries;
      await _pump(
        tester,
        sources: FakeSearchSources(),
        views: Stream.value(viewOf(entries)),
        overrides: [heldSearch],
      );
      await holdSearch(tester, heldQuery(landedSections(entries)));
      final lead = tester.getRect(_section(a)).top - tester.getRect(_list).top;
      final extent =
          tester.getRect(_section(b)).top - tester.getRect(_section(a)).top;
      // d is the first section on screen, 40 dp into it; a, b and c are above
      // the view.
      _position(tester).jumpTo(lead + 3 * extent + 40);
      await tester.pump();
      final pixels = _position(tester).pixels;
      final dAt = tester.getRect(_section(d));
      final eAt = tester.getRect(_section(e));

      Future<void> expectStill(
        Map<SearchableProvider, SearchSection> changed,
        double moved,
        String when,
      ) async {
        await holdSearch(
          tester,
          heldQuery(landedSections(entries, changed: changed)),
        );
        expect(tester.getRect(_section(d)), dAt, reason: when);
        expect(tester.getRect(_section(e)), eAt, reason: when);
        expect(_position(tester).pixels, closeTo(pixels + moved, 0.01));
      }

      final failed = heldSection(
        a,
        SearchSectionStatus.failed,
        failure: FailureReason.timeout,
      );
      final none = heldSection(b, SearchSectionStatus.none);
      await expectStill({a: failed}, -extent, 'a went above');
      await expectStill({a: failed, b: none}, -2 * extent, 'b went above');
      // Asked again, a searches below the sections that answered, and lands
      // under them.
      await expectStill(
        {a: heldSection(a, SearchSectionStatus.searching), b: none},
        -2 * extent,
        'a runs again',
      );
      await expectStill(
        {
          a: heldSection(a, SearchSectionStatus.results, hits: 3, landed: 8),
          b: none,
        },
        -2 * extent,
        'a lands again',
      );
      _position(tester).jumpTo(_position(tester).maxScrollExtent);
      await tester.pump();
      expect(_order(tester).last, a.id);
    },
  );

  testWidgets('the section that is read leaves its place to the next that '
      'landed, not to the next provider', (tester) async {
    final entries = [
      for (final name in ['a', 'b', 'c', 'd', 'e', 'f', 'g'])
        skyEntry('com.$name', name: name.toUpperCase()),
    ];
    final [a, b, c, d, e, f, g] = entries;
    final landed = [e, c, a, d, g, b, f];
    SearchResultsState query({SearchableProvider? without}) => heldQuery([
      for (final entry in entries)
        entry == without
            ? heldSection(entry, SearchSectionStatus.none)
            : heldSection(
                entry,
                SearchSectionStatus.results,
                hits: 3,
                landed: landed.indexOf(entry) + 1,
              ),
    ]);
    await _pump(
      tester,
      sources: FakeSearchSources(),
      views: Stream.value(viewOf(entries)),
      overrides: [heldSearch],
    );
    await holdSearch(tester, query());
    final lead = tester.getRect(_section(e)).top - tester.getRect(_list).top;
    final extent =
        tester.getRect(_section(c)).top - tester.getRect(_section(e)).top;
    _position(tester).jumpTo(lead + extent + 40);
    await tester.pump();
    final pixels = _position(tester).pixels;
    final cAt = tester.getRect(_section(c));

    await holdSearch(tester, query(without: c));
    expect(tester.getRect(_section(a)), cAt);
    expect(_position(tester).pixels, pixels);
  });

  testWidgets('answers come in under those that came before: the first shows '
      'over the sections that search, and nobody\'s place moves', (
    tester,
  ) async {
    final sources = FakeSearchSources();
    final entries = [
      for (final name in ['a', 'b', 'c', 'd', 'e', 'f', 'g'])
        skyEntry('com.$name', name: name.toUpperCase()),
    ];
    final [a, b, c, d, e, f, g] = entries;
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf(entries)),
      preset: FormFactorPreset.tabletPortrait,
    );
    await _type(tester, 'dune');
    expect(_order(tester).take(3), [a.id, b.id, c.id], reason: 'all search');
    final firstAt = tester.getRect(_section(a)).top;

    // e, from under the others, to the top.
    sources.searchOf(e).answer(_titles(e));
    await tester.pump();
    expect(_order(tester).take(3), [e.id, a.id, b.id]);
    expect(tester.getRect(_section(e)).top, firstAt);
    expect(_position(tester).pixels, 0);
    // c under it, then two at once, in the order they came.
    sources.searchOf(c).answer(_titles(c));
    await tester.pump();
    expect(_order(tester).take(3), [e.id, c.id, a.id]);
    sources.searchOf(g).answer(_titles(g));
    sources.searchOf(b).answer(_titles(b));
    await tester.pump();
    expect(_order(tester).take(4), [e.id, c.id, g.id, b.id]);

    // Read from 40 dp into c on: a and d come in below, and f ends with
    // nothing, and nothing in view moves.
    final extent =
        tester.getRect(_section(c)).top - tester.getRect(_section(e)).top;
    _position(tester).jumpTo(firstAt - tester.getRect(_list).top + extent + 40);
    await tester.pump();
    final pixels = _position(tester).pixels;
    final cAt = tester.getRect(_section(c));
    for (final (entry, titles) in [(a, 3), (f, 0), (d, 3)]) {
      sources.searchOf(entry).answer(_titles(entry, titles));
      await tester.pump();
      expect(tester.getRect(_section(c)), cAt, reason: entry.id);
      expect(_position(tester).pixels, pixels, reason: entry.id);
    }
    // The chips keep the providers' own order.
    expect(_chipLabels(tester).take(3), ['A', 'B', 'C']);
  });

  testWidgets('with only sections that search in view, one that answers comes '
      'in where it lands, and the offset stays', (tester) async {
    final sources = FakeSearchSources();
    final entries = [
      for (final name in ['a', 'b', 'c', 'd', 'e', 'f', 'g'])
        skyEntry('com.$name', name: name.toUpperCase()),
    ];
    final [a, b, c, d, _, _, g] = entries;
    await _pump(tester, sources: sources, views: Stream.value(viewOf(entries)));
    await _type(tester, 'dune');
    sources.searchOf(a).answer(_titles(a));
    await tester.pump();
    final lead = tester.getRect(_section(a)).top - tester.getRect(_list).top;
    final extent =
        tester.getRect(_section(b)).top - tester.getRect(_section(a)).top;
    // 40 dp into b, the first that searches.
    _position(tester).jumpTo(lead + extent + 40);
    await tester.pump();
    final pixels = _position(tester).pixels;
    final bAt = tester.getRect(_section(b));
    sources.searchOf(g).answer(_titles(g));
    await tester.pump();
    expect(_position(tester).pixels, pixels);
    expect(tester.getRect(_section(g)), bAt, reason: 'g, where b was');
    expect(tester.getRect(_section(b)).top, bAt.top + extent);

    // g is what is read now: what lands from here on comes in under it, and
    // one that searches and ends moves it not.
    sources.searchOf(d).answer(_titles(d));
    sources.searchOf(b).answer(const []);
    await tester.pump();
    expect(tester.getRect(_section(g)), bAt);
    expect(_position(tester).pixels, pixels);
    expect(_section(c, skipOffstage: false), findsOneWidget);
  });

  testWidgets("the anchor is the first section whose bottom lies below the "
      "view's top", (tester) async {
    // Ruling 3G-15, where 2J took the section under the view's top: with the
    // view's top in c's gap, c's rail above it, the anchor is d, so c's
    // collapse moves nothing in view. The holder's states are the case's.
    final entries = [
      for (final name in ['a', 'b', 'c', 'd', 'e', 'f', 'g'])
        skyEntry('com.$name', name: name.toUpperCase()),
    ];
    final [a, b, c, d, ...] = entries;
    await _pump(
      tester,
      sources: FakeSearchSources(),
      views: Stream.value(viewOf(entries)),
      overrides: [heldSearch],
    );
    await holdSearch(tester, heldQuery(landedSections(entries)));
    await tester.pump();
    final lead =
        tester.getRect(_section(a, skipOffstage: false)).top -
        tester.getRect(_list).top;
    final extent =
        tester.getRect(_section(b, skipOffstage: false)).top -
        tester.getRect(_section(a, skipOffstage: false)).top;
    final height = tester.getSize(_section(a, skipOffstage: false)).height;
    final gap = extent - height;
    expect(gap, greaterThan(0), reason: 'the sections have a gap');
    // The view's top halfway down c's gap: c's rail ends above it, and d,
    // the first whose bottom lies below it, starts just under it.
    _position(tester).jumpTo(lead + 2 * extent + height + gap / 2);
    await tester.pump();
    final pixels = _position(tester).pixels;
    final dAt = tester.getRect(_section(d));
    expect(
      dAt.top - tester.getRect(_list).top,
      closeTo(gap / 2, 0.01),
      reason: "d starts just under the view's top",
    );

    await holdSearch(
      tester,
      heldQuery(
        landedSections(
          entries,
          changed: {c: heldSection(c, SearchSectionStatus.none)},
        ),
      ),
    );
    expect(_section(c, skipOffstage: false), findsNothing, reason: 'c is gone');
    expect(
      tester.getRect(_section(d, skipOffstage: false)),
      dAt,
      reason: 'd stays put',
    );
    expect(_position(tester).pixels, closeTo(pixels - extent, 0.01));
  });

  testWidgets("at the list's end, a section above the view collapsing moves "
      'nothing in view', (tester) async {
    // The furthest offset the anchor allows is counted from every extent
    // above the sections: the band and the summary. The holder's states are the
    // case's.
    final entries = [
      for (final name in ['a', 'b', 'c', 'd', 'e', 'f', 'g'])
        skyEntry('com.$name', name: name.toUpperCase()),
    ];
    final [a, b, ..., f, g] = entries;
    await _pump(
      tester,
      sources: FakeSearchSources(),
      views: Stream.value(viewOf(entries)),
      overrides: [heldSearch],
    );
    await holdSearch(tester, heldQuery(landedSections(entries)));
    final extent =
        tester.getRect(_section(b, skipOffstage: false)).top -
        tester.getRect(_section(a, skipOffstage: false)).top;
    final position = _position(tester);
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    final pixels = position.pixels;
    final fAt = tester.getRect(_section(f));
    final gAt = tester.getRect(_section(g));

    await holdSearch(
      tester,
      heldQuery(
        landedSections(
          entries,
          changed: {a: heldSection(a, SearchSectionStatus.none)},
        ),
      ),
    );
    expect(_section(a, skipOffstage: false), findsNothing, reason: 'a is gone');
    expect(
      tester.getRect(_section(f, skipOffstage: false)),
      fAt,
      reason: 'f stays put',
    );
    expect(
      tester.getRect(_section(g, skipOffstage: false)),
      gAt,
      reason: 'g stays put',
    );
    expect(position.pixels, closeTo(pixels - extent, 0.01));
    expect(
      position.pixels,
      closeTo(position.maxScrollExtent, 0.01),
      reason: 'still at its end',
    );
  });

  testWidgets("at the list's end with the check section standing, a section "
      'above the view collapsing moves nothing in view', (tester) async {
    // The case above with Task 3G-13's check section drawn above the
    // sections (Ruling 3G-84): the furthest offset the anchor allows counts
    // it too, so the list is still at its end and nothing in view moved.
    final entries = [
      for (final name in ['a', 'b', 'c', 'd', 'e', 'f', 'g'])
        skyEntry('com.$name', name: name.toUpperCase()),
    ];
    final [a, b, ..., f, g] = entries;
    final y = skyEntry('com.y', name: 'Ypsilon');
    await _pump(
      tester,
      sources: FakeSearchSources(),
      views: Stream.value(viewOf([...entries, y])),
      overrides: [heldSearch],
    );
    SearchResultsState query(SearchSection? changed) => heldQuery(
      [
        ...landedSections(entries, changed: {a: ?changed}),
        heldSection(
          y,
          SearchSectionStatus.failed,
          failure: FailureReason.needsCheck,
        ),
      ],
      checks: [
        SearchCheck(
          host: 'one.site.test',
          state: HostCheckState.needsPerson,
          sectionIds: {y.id},
        ),
      ],
    );
    await holdSearch(tester, query(null));
    expect(
      findCheckSection(skipOffstage: false),
      findsOneWidget,
      reason: 'a row',
    );
    expect(
      tester.getSize(findCheckSection(skipOffstage: false)).height,
      greaterThan(0),
    );
    final extent =
        tester.getRect(_section(b, skipOffstage: false)).top -
        tester.getRect(_section(a, skipOffstage: false)).top;
    final position = _position(tester);
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    expect(position.pixels, position.maxScrollExtent, reason: 'at its end');
    final pixels = position.pixels;
    final fAt = tester.getRect(_section(f));
    final gAt = tester.getRect(_section(g));

    await holdSearch(tester, query(heldSection(a, SearchSectionStatus.none)));
    expect(_section(a, skipOffstage: false), findsNothing, reason: 'a is gone');
    expect(
      tester.getRect(_section(f, skipOffstage: false)),
      fAt,
      reason: 'f stays put',
    );
    expect(
      tester.getRect(_section(g, skipOffstage: false)),
      gAt,
      reason: 'g stays put',
    );
    expect(position.pixels, closeTo(pixels - extent, 0.01));
    expect(
      position.pixels,
      closeTo(position.maxScrollExtent, 0.01),
      reason: 'still at its end',
    );
    expect(
      findCheckSection(skipOffstage: false),
      findsOneWidget,
      reason: 'it stands',
    );
  });

  // The second look at 3I-6: the wheel leaves focus where it is, on a card
  // that is soon out of view.
  testWidgets('as the sections below end with nothing, the focused one stays '
      'where it is while most of it is in view, and comes back into view once '
      'it was scrolled away', (tester) async {
    for (final (part, stays) in [(0.25, true), (0.75, false), (1.1, false)]) {
      final when = '$part of the section scrolled past';
      final sources = FakeSearchSources();
      final entries = [
        for (final name in ['a', 'b', 'c', 'd', 'e', 'f', 'g'])
          skyEntry('com.$name', name: name.toUpperCase()),
      ];
      final a = entries.first;
      await _pump(
        tester,
        sources: sources,
        views: Stream.value(viewOf(entries)),
        preset: FormFactorPreset.desktop,
      );
      await _type(tester, 'dune');
      sources.searchOf(a).answer(_titles(a));
      await tester.pump();
      await _focus(tester, _stopsIn(tester, a).first);
      final lead = tester.getRect(_section(a)).top - tester.getRect(_list).top;
      final position = _position(tester);
      expect(position.pixels, 0, reason: when);
      final height = tester.getSize(_section(a)).height;
      position.jumpTo(lead + part * height);
      await tester.pump();
      final aAt = tester.getRect(_section(a, skipOffstage: false));

      for (final entry in entries.skip(1)) {
        sources.searchOf(entry).answer(const []);
      }
      await tester.pump();
      await tester.pump();
      expect(_order(tester), [a.id], reason: when);
      final now = tester.getRect(_section(a));
      if (stays) {
        expect(now, aAt, reason: when);
      } else {
        expect(
          now.top,
          greaterThanOrEqualTo(tester.getRect(_list).top),
          reason: '$when: whole in view',
        );
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    "a section that a chip's Retry brings back shows under those that "
    'answered, and nothing else moves',
    (tester) async {
      final sources = FakeSearchSources();
      final a = skyEntry('com.a', name: 'Alpha');
      final b = skyEntry('com.b', name: 'Beta');
      final c = skyEntry('com.c', name: 'Gamma');
      await _pump(
        tester,
        sources: sources,
        views: Stream.value(viewOf([a, b, c])),
        preset: FormFactorPreset.tabletPortrait,
      );
      await _type(tester, 'dune');
      sources.searchOf(a).fail(_timeout(a));
      sources.searchOf(b).answer(_titles(b));
      sources.searchOf(c).answer(_titles(c));
      await tester.pump();
      expect(_position(tester).pixels, 0);
      Map<String, Rect> places() => {
        'the band': tester.getRect(_band()),
        'the status': tester.getRect(find.byType(SearchStatusLine)),
        'b': tester.getRect(_section(b)),
        'c': tester.getRect(_section(c)),
      };
      final before = places();
      final extent = before['c']!.top - before['b']!.top;

      await tester.tap(_chipStop(a));
      await tester.pump();
      await tester.pump();
      expect(_position(tester).pixels, 0);
      expect(places(), before);
      final aAt = tester.getRect(_section(a, skipOffstage: false));
      expect(aAt.top, before['c']!.top + extent, reason: 'under c');
      sources.searchOf(a).answer(_titles(a));
      await tester.pump();
      expect(tester.getRect(_section(a, skipOffstage: false)), aAt);
    },
  );

  testWidgets('a chip holding focus away from the top keeps the sections in '
      'view still when a section above collapses', (tester) async {
    // Ruling 3G-89 (Ruling 3G-81 before it): focus on a chip is no
    // section's. Past the sections' top, as when a wheel or a scrollbar moved
    // the list with focus left on a chip, the anchor is the first section
    // whose bottom lies below the view's top. The holder's states are the
    // case's.
    final x = skyEntry('com.x', name: 'Xi');
    final entries = [
      for (final name in ['a', 'b', 'c', 'd', 'e', 'f', 'g'])
        skyEntry('com.$name', name: name.toUpperCase()),
    ];
    final [a, b, _, d, e, ...] = entries;
    await _pump(
      tester,
      sources: FakeSearchSources(),
      views: Stream.value(viewOf([x, ...entries])),
      preset: FormFactorPreset.desktop,
      overrides: [heldSearch],
    );
    SearchResultsState query([SearchSection? changed]) => heldQuery([
      heldSection(
        x,
        SearchSectionStatus.failed,
        failure: FailureReason.timeout,
      ),
      ...landedSections(entries, changed: {a: ?changed}),
    ]);
    await holdSearch(tester, query());
    await _focus(tester, 'search-chips.${x.id}');
    final lead =
        tester.getRect(_section(a, skipOffstage: false)).top -
        tester.getRect(_list).top +
        _position(tester).pixels;
    final extent =
        tester.getRect(_section(b, skipOffstage: false)).top -
        tester.getRect(_section(a, skipOffstage: false)).top;
    // d first on screen, 40 dp into it, the band far above the view; focus
    // stays on the chip, as a wheel leaves it.
    _position(tester).jumpTo(lead + 3 * extent + 40);
    await tester.pump();
    expectFocus('search-chips.${x.id}');
    expect(_band(), findsNothing, reason: 'the band is out of view');
    final pixels = _position(tester).pixels;
    final dAt = tester.getRect(_section(d));
    final eAt = tester.getRect(_section(e));

    await holdSearch(tester, query(heldSection(a, SearchSectionStatus.none)));
    expect(_section(a, skipOffstage: false), findsNothing, reason: 'a is gone');
    expect(
      tester.getRect(_section(d, skipOffstage: false)),
      dAt,
      reason: 'd stays put',
    );
    expect(
      tester.getRect(_section(e, skipOffstage: false)),
      eAt,
      reason: 'e stays put',
    );
    expect(_position(tester).pixels, closeTo(pixels - extent, 0.01));
    expectFocus('search-chips.${x.id}');
  });

  testWidgets("a chip's Retry with the band in view keeps the band and the "
      'offset', (tester) async {
    // Ruling 3G-89 (Ruling 3G-81 before it): with the view's top in the band,
    // above the sections, there is no anchor, so the band stays where the
    // person is, and the section its Retry brings back comes in under those
    // that answered.
    final sources = FakeSearchSources();
    final x = skyEntry('com.x', name: 'Xi');
    final y = skyEntry('com.y', name: 'Psi');
    final entries = [
      for (final name in ['a', 'b', 'c', 'd'])
        skyEntry('com.$name', name: name.toUpperCase()),
    ];
    final [a, b, ...] = entries;
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([x, ...entries, y])),
      preset: FormFactorPreset.desktop,
    );
    await _type(tester, 'dune');
    sources.searchOf(x).fail(_timeout(x));
    sources.searchOf(y).fail(_timeout(y));
    for (final entry in entries) {
      sources.searchOf(entry).answer(_titles(entry));
    }
    await tester.pump();
    await _focus(tester, 'search-chips.${x.id}');
    final extent =
        tester.getRect(_section(b, skipOffstage: false)).top -
        tester.getRect(_section(a, skipOffstage: false)).top;
    // 20 dp down: the band's top above the view, the rest of it in view.
    _position(tester).jumpTo(20);
    await tester.pump();
    final bandAt = tester.getRect(_band());
    final top = tester.getRect(_list).top;
    expect(bandAt.top, lessThan(top), reason: "the band's top above the view");
    expect(bandAt.bottom, greaterThan(top), reason: 'the rest in view');
    final aAt = tester.getRect(_section(a));

    _controller(tester).retry(x.id);
    await tester.pump();
    expect(_position(tester).pixels, 20, reason: 'nothing corrected');
    expect(tester.getRect(_band()), bandAt, reason: 'the band stays');
    expect(tester.getRect(_section(a)), aAt);
    _position(tester).jumpTo(_position(tester).maxScrollExtent);
    await tester.pump();
    expect(
      tester.getRect(_section(x)).top -
          tester.getRect(_section(entries.last)).top,
      closeTo(extent, 0.01),
      reason: 'x, under the last that answered',
    );
  });

  testWidgets("the anchor's edge is the first section's top", (tester) async {
    // Ruling 3G-89, in place of the band's bottom (3G-12a re-review N1): 1 dp
    // above the first section's top there is no anchor, so the check section
    // coming shows, and the offset stays; 1 dp below it, the first section
    // keeps its place. The check section coming moves the sections' top: the
    // edge is the one the list had before the change.
    for (final delta in [-1.0, 1.0]) {
      final when = "1 dp ${delta < 0 ? 'above' : 'below'} the sections' top";
      final sources = FakeSearchSources();
      final checks = FakeSearchHostChecks();
      final x = skyEntry('com.x', name: 'Xi');
      final y = skyEntry('com.y', name: 'Ypsilon');
      final entries = [
        for (final name in ['a', 'b', 'c', 'd'])
          skyEntry('com.$name', name: name.toUpperCase()),
      ];
      final a = entries.first;
      await _pump(
        tester,
        sources: sources,
        views: Stream.value(viewOf([x, ...entries, y])),
        preset: FormFactorPreset.desktop,
        overrides: [hostChecksProvider.overrideWithValue(checks)],
      );
      await submitCheckQuery(tester);
      sources.searchOf(x).fail(_timeout(x));
      for (final entry in entries) {
        sources.searchOf(entry).answer(_titles(entry));
      }
      await tester.pump();

      /// Sets the view's top [delta] from the first section's top, and gives
      /// the offset and where a is.
      Future<(double, Rect)> nearTheTop() async {
        final position = _position(tester);
        final leading =
            tester.getRect(_section(a, skipOffstage: false)).top -
            tester.getRect(_list).top +
            position.pixels;
        position.jumpTo(leading + delta);
        await tester.pump();
        expect(position.pixels, leading + delta, reason: when);
        return (position.pixels, tester.getRect(_section(a)));
      }

      // y, under the rest, fails for a check: the check section comes above
      // the sections.
      var (pixels, aAt) = await nearTheTop();
      checks
        ..put(hostCheckOf('one.site.test', [y]))
        ..emit();
      sources.searchOf(y).fail(ExtensionNeedsPerson(y.plugin, 'one.site.test'));
      await tester.pump();
      await tester.pump();
      expect(findCheckSection(skipOffstage: false), findsOneWidget);
      final rows = tester
          .getSize(find.byType(SearchChecksView, skipOffstage: false))
          .height;
      expect(rows, greaterThan(0), reason: when);
      if (delta < 0) {
        expect(_position(tester).pixels, pixels, reason: '$when: the offset');
        expect(
          find.text('1 site needs you'),
          findsOneWidget,
          reason: '$when: the check section shows',
        );
        expect(
          tester.getRect(_section(a)).top,
          closeTo(aAt.top + rows, 0.01),
          reason: '$when: the sections move down',
        );
      } else {
        expect(
          _position(tester).pixels,
          closeTo(pixels + rows, 0.01),
          reason: '$when: the offset follows a',
        );
        expect(tester.getRect(_section(a)), aAt, reason: '$when: a stays put');
      }

      // x's chip's Retry brings x back under the rest: nothing moves.
      (pixels, aAt) = await nearTheTop();
      _controller(tester).retry(x.id);
      await tester.pump();
      expect(_position(tester).pixels, pixels, reason: '$when: the offset');
      expect(tester.getRect(_section(a)), aAt, reason: '$when: a stays put');
    }
  });

  testWidgets('a section whose focused card goes moves focus to the next '
      'section with hits, else the previous, else the field', (tester) async {
    // Ruling 3G-64(6): a section's cards go only as it runs again, its chip
    // pending, or as its entry comes back failed, its chip away. Neither chip
    // is a stop then, so focus goes on to another section's cards, on a TV
    // too. The fan-out ends no section cut short with hits today, and keeps
    // an asked section's hits as its entry goes and comes back: the holder's
    // states are the case's.
    final views = _views();
    final h = skyEntry('com.h', name: 'Eta');
    final c = skyEntry('com.c', name: 'Gamma');
    final s = skyEntry('com.s', name: 'Sigma');
    final k = skyEntry('com.k', name: 'Kappa');
    // c's entry, back after it left the view, failed to load.
    final broken = skyEntry(
      'com.c',
      name: 'Gamma',
      state: SearchableState.failed,
    );
    await _pump(
      tester,
      sources: FakeSearchSources(),
      views: views.stream,
      preset: FormFactorPreset.tv,
      overrides: [heldSearch],
    );
    double inList(Finder finder) =>
        tester.getRect(finder).top + _position(tester).pixels;

    /// c, cut short with two hits, between [before] and [after], with the
    /// card [card] of it focused; then c runs again (the controller's
    /// `retry`, as a host's check clearing does): searching, its cards gone.
    Future<void> runAgain(
      List<SearchSection> before,
      List<SearchSection> after, {
      required int card,
    }) async {
      await _give(tester, views, viewOf([h, c, s, k]));
      await holdSearch(
        tester,
        heldQuery([
          ...before,
          heldSection(c, SearchSectionStatus.cutShort, hits: 2, landed: 2),
          ...after,
        ]),
      );
      await _land(tester);
      await _focus(tester, 'search-${c.id}.$card');
      // It keeps its place as it does (plan 3I, decision 6).
      await holdSearch(
        tester,
        heldQuery([
          ...before,
          heldSection(c, SearchSectionStatus.searching, landed: 2),
          ...after,
        ]),
      );
      await _land(tester);
      expect(_read(tester, c), (NfStatusChipKind.pending, '…', false));
    }

    /// c, cut short with two hits, between [before] and [after], with its
    /// first card focused; then its entry leaves the view, and comes back
    /// failed: c, following it again, fails and collapses, its chip away.
    /// Gives where c stood in the list.
    Future<double> backFailed(
      List<SearchSection> before,
      List<SearchSection> after,
    ) async {
      await _give(tester, views, viewOf([h, c, s, k]));
      await holdSearch(
        tester,
        heldQuery([
          ...before,
          heldSection(c, SearchSectionStatus.cutShort, hits: 2, landed: 2),
          ...after,
        ]),
      );
      await _land(tester);
      await _focus(tester, 'search-${c.id}.0');
      final at = inList(_section(c));
      // Gone: its section stands with its cards, and focus stays.
      await _give(tester, views, viewOf([h, s, k]));
      await _land(tester);
      expectFocus('search-${c.id}.0');
      expect(_read(tester, c), (NfStatusChipKind.answered, '2', false));
      await _give(tester, views, viewOf([h, broken, s, k]));
      await holdSearch(
        tester,
        heldQuery([
          ...before,
          heldSection(
            broken,
            SearchSectionStatus.failed,
            failure: FailureReason.other,
          ),
          ...after,
        ]),
      );
      await _land(tester);
      expect(_section(c, skipOffstage: false), findsNothing);
      expect(_read(tester, c), (NfStatusChipKind.failed, 'failed', false));
      return at;
    }

    // Run again: the first card of the next section with hits, which stands
    // before the one that searches.
    await runAgain(
      [heldSection(h, SearchSectionStatus.results, hits: 2, landed: 1)],
      [
        heldSection(s, SearchSectionStatus.searching),
        heldSection(k, SearchSectionStatus.results, hits: 1, landed: 3),
      ],
      card: 1,
    );
    expectFocus('search-${k.id}.0');

    // Back failed: the same, revealed, and k moves up into c's place.
    final cAt = await backFailed(
      [heldSection(h, SearchSectionStatus.results, hits: 2, landed: 1)],
      [
        heldSection(s, SearchSectionStatus.searching),
        heldSection(k, SearchSectionStatus.results, hits: 1, landed: 3),
      ],
    );
    expectFocus('search-${k.id}.0');
    expect(inList(_section(k)), cAt);
    final card = tester.getRect(_card('Dune Kappa 0'));
    final list = tester.getRect(_list);
    expect(card.top, greaterThanOrEqualTo(list.top), reason: 'in view');
    expect(card.bottom, lessThanOrEqualTo(list.bottom), reason: 'in view');

    // None after it with hits: the previous one's, on either path.
    final previous = [
      heldSection(h, SearchSectionStatus.results, hits: 2, landed: 1),
    ];
    final searchingAfter = [
      heldSection(s, SearchSectionStatus.searching),
      heldSection(k, SearchSectionStatus.searching),
    ];
    await runAgain(previous, searchingAfter, card: 0);
    expectFocus('search-${h.id}.0');
    await backFailed(previous, searchingAfter);
    expectFocus('search-${h.id}.0');

    // None on either side: the field, on either path.
    final none = [heldSection(s, SearchSectionStatus.searching)];
    await runAgain(const [], none, card: 1);
    expectFocus('search-field');
    await backFailed(const [], none);
    expectFocus('search-field');
  });

  testWidgets('a section that runs again under focus, its skeleton showing, '
      'hands focus to the next standing section with hits, else the '
      'previous, else the field', (tester) async {
    // Ruling 3G-63: a searching section is no target. The fan-out ends no
    // section cut short with hits today: the holder's states are the case's.
    // Its first card holds focus as it runs again (Task 3G-12b: a section
    // cut short with hits draws its cards, and has no Retry of its own), and it
    // keeps its place as it does (plan 3I, decision 6).
    final views = _views();
    final h = skyEntry('com.h', name: 'Eta');
    final c = skyEntry('com.c', name: 'Gamma');
    final k = skyEntry('com.k', name: 'Kappa');
    final d = skyEntry('com.d', name: 'Delta');
    await _pump(
      tester,
      sources: FakeSearchSources(),
      views: views.stream,
      preset: FormFactorPreset.tv,
      overrides: [heldSearch],
    );
    await _give(tester, views, viewOf([h, c, k, d]));
    await holdSearch(
      tester,
      heldQuery([
        heldSection(h, SearchSectionStatus.results, hits: 2, landed: 1),
        heldSection(c, SearchSectionStatus.cutShort, hits: 2, landed: 2),
        heldSection(k, SearchSectionStatus.results, hits: 1, landed: 3),
      ]),
    );
    await _focus(tester, 'search-${c.id}.0');
    await holdSearch(
      tester,
      heldQuery([
        heldSection(h, SearchSectionStatus.results, hits: 2, landed: 1),
        heldSection(c, SearchSectionStatus.searching, landed: 2),
        heldSection(k, SearchSectionStatus.results, hits: 1, landed: 3),
      ]),
    );
    await _land(tester);
    expectFocus('search-${k.id}.0');

    await holdSearch(
      tester,
      heldQuery([
        heldSection(h, SearchSectionStatus.results, hits: 2, landed: 1),
        heldSection(c, SearchSectionStatus.cutShort, hits: 2, landed: 2),
        heldSection(k, SearchSectionStatus.searching),
      ]),
    );
    await _focus(tester, 'search-${c.id}.0');
    await holdSearch(
      tester,
      heldQuery([
        heldSection(h, SearchSectionStatus.results, hits: 2, landed: 1),
        heldSection(c, SearchSectionStatus.searching, landed: 2),
        heldSection(k, SearchSectionStatus.searching),
      ]),
    );
    await _land(tester);
    expectFocus('search-${h.id}.0');

    await holdSearch(
      tester,
      heldQuery([
        heldSection(c, SearchSectionStatus.cutShort, hits: 2, landed: 2),
        heldSection(d, SearchSectionStatus.searching),
      ]),
    );
    await _focus(tester, 'search-${c.id}.0');
    await holdSearch(
      tester,
      heldQuery([
        heldSection(c, SearchSectionStatus.searching, landed: 2),
        heldSection(d, SearchSectionStatus.searching),
      ]),
    );
    await _land(tester);
    expectFocus('search-field');

    // The next section remembering its third card, or the previous its
    // second, as a person left them: still its first card (Ruling 3G-63),
    // not the card the kit's recovery enters it on. The list reads the
    // section off the focused card's id, cut at its last dot: a provider's
    // id holds dots (Ruling 3G-64(5)).
    for (final (remembered, after, expected) in [
      (
        'search-${k.id}.2',
        heldSection(k, SearchSectionStatus.results, hits: 3, landed: 3),
        'search-${k.id}.0',
      ),
      (
        'search-${h.id}.1',
        heldSection(k, SearchSectionStatus.searching),
        'search-${h.id}.0',
      ),
    ]) {
      await holdSearch(
        tester,
        heldQuery([
          heldSection(h, SearchSectionStatus.results, hits: 2, landed: 1),
          heldSection(c, SearchSectionStatus.cutShort, hits: 2, landed: 2),
          after,
        ]),
      );
      await _focus(tester, remembered);
      await _focus(tester, 'search-${c.id}.0');
      await holdSearch(
        tester,
        heldQuery([
          heldSection(h, SearchSectionStatus.results, hits: 2, landed: 1),
          heldSection(c, SearchSectionStatus.searching, landed: 2),
          after,
        ]),
      );
      await _land(tester);
      expectFocus(expected);
    }
  });

  testWidgets('a section whose focused card goes while focus is hidden, as '
      'after a touch, or as a page opens over the screen, moves neither focus '
      'nor the list', (tester) async {
    // Ruling 3G-63: the list does as the kit's recovery does, which leaves
    // hidden focus be, and focus outside the screen. Search's screen tests
    // pinned it through 2J's line, gone (Task 3G-12b), as its section
    // answered; the holder's states are the case's. Were the list to move
    // focus, it would put it on k's first card.
    final h = skyEntry('com.h', name: 'Eta');
    final c = skyEntry('com.c', name: 'Gamma');
    final k = skyEntry('com.k', name: 'Kappa');

    /// h with hits, c cut short with hits, and k with hits; c running again
    /// in its place when [searching] (plan 3I, decision 6).
    SearchResultsState sections({bool searching = false}) => heldQuery([
      heldSection(h, SearchSectionStatus.results, hits: 2, landed: 1),
      searching
          ? heldSection(c, SearchSectionStatus.searching, landed: 2)
          : heldSection(c, SearchSectionStatus.cutShort, hits: 2, landed: 2),
      heldSection(k, SearchSectionStatus.results, hits: 1, landed: 3),
    ]);

    // A phone: focus on h's first card, then on c's, hidden as a touch
    // leaves it; Flutter's own landing goes back to h's card. k reaches past
    // the view's end: a move would bring it whole into view.
    final views = _views();
    await _pump(
      tester,
      sources: FakeSearchSources(),
      views: views.stream,
      overrides: [heldSearch],
    );
    await _give(tester, views, viewOf([h, c, k]));
    await holdSearch(tester, sections());
    await _focus(tester, 'search-${h.id}.0');
    await _focus(tester, 'search-${c.id}.0');
    expect(
      tester.getRect(_section(k, skipOffstage: false)).bottom,
      greaterThan(tester.getRect(_list).bottom),
      reason: 'k is not whole in view',
    );
    final pixels = _position(tester).pixels;
    await holdSearch(tester, sections(searching: true));
    await _land(tester);
    expect(_card('Dune Gamma 0'), findsNothing, reason: "c's cards went");
    expect(focusedStopId(), isNot('search-${k.id}.0'));
    expect(_position(tester).pixels, pixels, reason: 'the list did not move');

    // A TV: focus on c's first card, k's built just below it, and a page
    // opens over the screen as c runs again. In the frame c's card goes, the
    // list asks to move focus once the kit's recovery has acted
    // (`_moveFocus`); the page opens before that ask runs and takes focus at
    // its first build, so the ask finds focus outside the screen (3G-12b
    // review M3).
    final tvViews = _views();
    await _pump(
      tester,
      sources: FakeSearchSources(),
      views: tvViews.stream,
      preset: FormFactorPreset.tv,
      overrides: [heldSearch],
    );
    await _give(tester, tvViews, viewOf([h, c, k]));
    await holdSearch(tester, sections());
    await _focus(tester, 'search-${c.id}.0');
    expect(findStop('search-${k.id}.0'), findsOneWidget, reason: 'built');
    final position = _position(tester);
    final tvPixels = position.pixels;
    final page = FocusNode(debugLabel: 'page');
    addTearDown(page.dispose);
    final screen = tester.element(find.byType(SearchScreen));
    ProviderScope.containerOf(
      screen,
      listen: false,
    ).read(heldSearchState.notifier).give(sections(searching: true));
    await tester.pump();
    unawaited(
      Navigator.of(screen).push(
        PageRouteBuilder<void>(
          pageBuilder: (context, _, _) => Focus(
            focusNode: page,
            autofocus: true,
            child: const ColoredBox(color: Color(0xFF000000)),
          ),
        ),
      ),
    );
    await tester.pump();
    await _land(tester);
    expect(page.hasPrimaryFocus, isTrue, reason: 'focus is on the page');
    expect(position.pixels, tvPixels, reason: 'the list did not move');
  });

  testWidgets('every standing section is one extent, searching or answered, '
      'at 1× and 2× text', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      for (final scale in [1.0, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final sources = FakeSearchSources();
        final results = skyEntry('com.results', name: 'Results');
        final searching = skyEntry('com.searching', name: 'Searching');
        final waiting = skyEntry(
          'com.waiting',
          name: 'Waiting',
          state: SearchableState.pending,
        );
        final more = skyEntry('com.more', name: 'More');
        await _pump(
          tester,
          sources: sources,
          views: Stream.value(viewOf([results, searching, waiting, more])),
          preset: preset,
        );
        _controller(tester).submit('dune');
        await tester.pump();
        sources.searchOf(results).answer(_titles(results));
        sources.searchOf(more).answer(_titles(more, 1));
        await tester.pump();
        expect(tester.takeException(), isNull);
        final heights = <String, double>{};
        final tops = <double>[];
        // Down the list: those that have answered stand first (plan 3I,
        // decision 6).
        for (final entry in [results, more, searching, waiting]) {
          await tester.scrollUntilVisible(
            _section(entry),
            100,
            scrollable: _listScroll(),
          );
          // Laid out where its last jump left the list.
          await tester.pump();
          final section = _section(entry);
          heights[entry.name] = tester.getSize(section).height;
          // Its top in the list's content, wherever the list stands.
          tops.add(
            tester.getRect(section).top -
                tester.getRect(_list).top +
                _position(tester).pixels,
          );
        }
        final when = '${preset.name} at $scale×';
        expect(heights.values.toSet(), hasLength(1), reason: '$when: $heights');
        final steps = {
          for (var index = 1; index < tops.length; index++)
            tops[index] - tops[index - 1],
        };
        expect(steps, hasLength(1), reason: '$when: one step, $steps');
        // A poster rail's, with two caption lines and a heading that opens it
        // (Ruling 3G-16), and the gap between rails: a part of it above the
        // section, its own, off a TV (plan 3I, decision 17), the rest after it.
        final context = tester.element(_section(waiting));
        final own = preset.isTv ? 0.0 : 16.0;
        expect(
          heights.values.first,
          NfRail.heightOf(
            context,
            art: NfRailArt.poster,
            captionLines: 2,
            end: NfRailEndKind.page,
            gap: own,
          ),
          reason: when,
        );
        expect(
          steps.single,
          heights.values.first + context.nf.spacing.rowGap - own,
          reason: when,
        );
      }
    }
  });

  testWidgets('the room the list keeps for a section is what the section takes, '
      'its names of two lines at 100 % and at 200 % text', (tester) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // Each name takes both of its lines.
    const long = 'The Long Quiet Road Back to the Lighthouse in Winter';
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      for (final scale in [1.0, 2.0]) {
        final why = '${preset.name} at ${(scale * 100).round()} %';
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        final views = _views();
        final a = skyEntry('com.a', name: 'Alpha');
        await _pump(
          tester,
          sources: FakeSearchSources(),
          views: views.stream,
          preset: preset,
          overrides: [heldSearch],
        );
        await _give(tester, views, viewOf([a]));
        await holdSearch(
          tester,
          heldQuery([
            SearchSection(
              provider: a,
              status: SearchSectionStatus.results,
              hits: [
                for (var i = 0; i < 12; i++)
                  _hit(
                    a,
                    '$long $i',
                    index: i,
                    type: MultimediaContentType.movie,
                    year: 2025,
                  ),
              ],
            ),
          ]),
        );
        await tester.scrollUntilVisible(
          _section(a),
          100,
          scrollable: _listScroll(),
        );
        await tester.pumpAndSettle();
        final section = tester.getRect(_section(a));
        final context = tester.element(_section(a));
        final nf = context.nf;
        final scaler = MediaQuery.textScalerOf(context);
        // The heading stands under the section's own room, and the caption of a
        // card whose name has two lines, with the ring's room under it, ends
        // the section. Neither is squeezed, and next to no room is left over:
        // large text draws a long caption smaller, in the place of its line.
        final line = scaledLineHeight(scaler, nf.typography.titleM);
        final heading = tester.getRect(_inSection(a, a.name));
        expect(heading.height, line, reason: why);
        expect(
          heading.center.dy,
          moreOrLessEquals(
            section.top +
                searchSectionGapOf(context) +
                math.max(line, nf.sizes.railHeading) / 2,
          ),
          reason: why,
        );
        final name = tester.getRect(
          find.descendant(of: _card('$long 0'), matching: find.text('$long 0')),
        );
        expect(
          name.height,
          (preset.isTv ? 1 : 2) * scaledLineHeight(scaler, nf.typography.label),
          reason: why,
        );
        final caption = tester.getRect(
          find.descendant(
            of: _card('$long 0'),
            matching: find.text('Movie · 2025'),
          ),
        );
        expect(caption.top, greaterThanOrEqualTo(name.bottom), reason: why);
        final spare =
            section.bottom -
            (caption.bottom + nf.sizes.ringGap + nf.sizes.ringWidth);
        expect(spare, inInclusiveRange(-0.01, 4), reason: why);
        expect(tester.takeException(), isNull, reason: why);
      }
    }
  });

  testWidgets('the chips band and the status keep their extents as answers '
      'land', (tester) async {
    // At 2× the status is longer than a phone's line, in Kannada the most: its
    // place has the lines of the longest it can say from the start, and none of
    // it is cut (plan 7C).
    for (final (scale, locale) in [
      (1.0, null),
      (2.0, null),
      (2.0, const Locale('hi')),
      (2.0, const Locale('kn')),
    ]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final sources = FakeSearchSources();
      final entries = [
        for (var index = 0; index < 12; index++)
          skyEntry('com.p$index', name: 'Provider $index'),
      ];
      await _pump(
        tester,
        sources: sources,
        views: Stream.value(viewOf(entries)),
        locale: locale,
      );
      _controller(tester).submit('dune');
      await tester.pump();
      String statusOf(int answered, [int failed = 0]) => searchStatusOf(
        lookupAppLocalizations(locale ?? const Locale('en')),
        SearchSummary(providers: 12, answered: answered, failed: failed),
        TextDirection.ltr,
      );
      final when = '$scale× ${locale ?? 'en'}';
      final band = tester.getRect(_band());
      final first = tester.getRect(_section(entries.first)).top;
      final status = find.text(statusOf(0));
      expect(status, findsOneWidget, reason: when);
      final context = tester.element(status);
      final line = scaledLineHeight(
        MediaQuery.textScalerOf(context),
        context.nf.typography.caption,
      );
      final place = find.byType(SearchStatusLine);
      final statusAt = tester.getRect(place);
      if (scale == 1) expect(statusAt.height, line, reason: when);
      void expectWhole(Finder status, String when) {
        final words = tester.renderObject<RenderParagraph>(
          find.descendant(of: status, matching: find.byType(RichText)),
        );
        expect(words.didExceedMaxLines, isFalse, reason: when);
        expect(words.size.height % line, 0, reason: when);
        expect(
          words.size.height,
          lessThanOrEqualTo(statusAt.height),
          reason: when,
        );
      }

      expectWhole(status, when);

      var answered = 0;
      var failed = 0;
      for (final (index, entry) in entries.indexed) {
        switch (index % 3) {
          case 0:
            sources.searchOf(entry).answer(_titles(entry));
            answered++;
          case 1:
            sources.searchOf(entry).answer(const []);
            answered++;
          default:
            sources.searchOf(entry).fail(_timeout(entry));
            failed++;
        }
        await tester.pump();
        expect(tester.getRect(_band()), band, reason: '$when, $index');
        final now = find.text(statusOf(answered, failed));
        expect(now, findsOneWidget, reason: '$when, $index');
        expectWhole(now, '$when, $index');
        expect(tester.getRect(place), statusAt, reason: '$when, $index');
        expect(
          tester.getRect(_section(entries.first)).top,
          first,
          reason: '$when, $index: the sections start where they did',
        );
      }
    }
  });

  testWidgets('the band is drawn at its extent, and the first section starts '
      'under the status and the band', (tester) async {
    // What the anchor counts above the sections is what is drawn: the
    // padding, the status, on the band's line on a desktop and over it
    // elsewhere, the band at its extent whatever its chips say, and Task
    // 3G-13's check section (Ruling 3G-84), which adds nothing while no site's
    // row stands, and is drawn at its extent while one does, closed and open
    // (plan 3I, decision 13).
    for (final (preset, band, shared) in [
      (FormFactorPreset.phonePortrait, 48.0, false),
      (FormFactorPreset.desktop, 42.0, true),
      (FormFactorPreset.tv, 38.0, false),
    ]) {
      final sources = FakeSearchSources();
      final checks = FakeSearchHostChecks();
      final x = skyEntry('com.x', name: 'Xi');
      final a = skyEntry('com.a', name: 'Alpha');
      final b = skyEntry('com.b', name: 'Beta');
      final y = skyEntry('com.y', name: 'Ypsilon');
      await _pump(
        tester,
        sources: sources,
        views: Stream.value(viewOf([x, a, b, y])),
        preset: preset,
        overrides: [hostChecksProvider.overrideWithValue(checks)],
      );
      await submitCheckQuery(tester);
      final when = preset.name;
      final context = tester.element(_band());
      final extent = SearchChipsBand.extentOf(context);
      // A chip's box in its tap target on a phone; elsewhere its pill with
      // the focus ring's room round it.
      expect(extent, band, reason: when);
      expect(
        tester.getSize(_band()).height,
        extent,
        reason: '$when: its chips pending',
      );

      sources.searchOf(x).fail(_timeout(x));
      sources.searchOf(a).answer(_titles(a));
      await tester.pump();
      expect(_chipStop(x), findsOneWidget, reason: '$when: a failed chip');
      expect(
        tester.getSize(_band()).height,
        extent,
        reason: '$when: with one failed',
      );
      final padding = tester
          .widget<SearchResultsView>(find.byType(SearchResultsView))
          .padding;
      final tokens = context.nf;
      final line = shared
          ? 0.0
          : scaledLineHeight(
                  MediaQuery.textScalerOf(context),
                  tokens.typography.caption,
                ) +
                tokens.spacing.s4;
      // The room above a section's heading is its own, off a TV (plan 3I,
      // decision 17).
      final head =
          line + extent + tokens.spacing.s16 - searchSectionGapOf(context);
      double inList(Finder finder) =>
          tester.getRect(finder).top -
          tester.getRect(_list).top +
          _position(tester).pixels;
      expect(inList(_band()), padding.top + line, reason: when);
      // No row stands: the check section isn't drawn, and adds nothing.
      expect(findCheckSection(), findsNothing, reason: '$when: no row');
      final view = find.byType(SearchChecksView, skipOffstage: false);
      final width = tester.widget<SearchChecksView>(view).width;
      expect(tester.getSize(view), Size(width, 0), reason: when);

      /// How high the check section counts itself, as the state stands.
      double counted() => SearchChecksView.extentOf(
        context,
        SearchChecksSize(
          ProviderScope.containerOf(
            context,
            listen: false,
          ).read(searchScreenControllerProvider),
        ),
        width: width,
      );
      expect(counted(), 0, reason: when);
      expect(
        inList(_section(a)),
        padding.top + head,
        reason: '$when: a, the first standing section',
      );

      // y fails for a check: the check section is drawn at its extent between
      // the band and the sections, closed, then open.
      checks
        ..put(hostCheckOf('one.site.test', [y]))
        ..emit();
      sources.searchOf(y).fail(ExtensionNeedsPerson(y.plugin, 'one.site.test'));
      await tester.pump();
      await tester.pump();
      var last = 0.0;
      for (final open in [false, true]) {
        _controller(tester).setChecksOpen(open: open);
        await tester.pump();
        await tester.pump();
        final checked = counted();
        expect(checked, greaterThan(last), reason: '$when, open: $open');
        last = checked;
        expect(_position(tester).pixels, 0, reason: '$when: at the top');
        expect(
          inList(_section(a)),
          closeTo(padding.top + head + checked, 0.01),
          reason: '$when, open: $open: a, under the check section',
        );
        expect(
          tester.getSize(view).height,
          closeTo(checked, 0.01),
          reason: '$when, open: $open: the check section at its extent',
        );
        // Its room above it is its own too, as a section's is.
        expect(
          inList(findCheckSection()),
          closeTo(padding.top + head + searchSectionGapOf(context), 0.01),
          reason: '$when, open: $open: under the band',
        );
      }
      expect(
        tester.getSize(_band()).height,
        extent,
        reason: '$when: with the check section standing',
      );
    }
  });

  testWidgets("a section's header shows its provider's name on one line, its "
      "system's tag and N results; Nuvio's own section has no tag", (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    // Disposed in a finally block, not with addTearDown: the framework's
    // end-of-test check runs before the tear-downs (1E Ruling 26).
    try {
      final views = _views();
      final sky = skyEntry('com.r', name: 'Rho');
      final cs = csEntry('Nimbus', provider: 'Big Catalog');
      final addon = addonEntry('addon.test');
      final one = skyEntry('com.one', name: 'Uno');
      final cut = skyEntry('com.cut', name: 'Cut');
      final full = skyEntry('com.full', name: 'Full');
      final long = skyEntry(
        'com.long',
        name: 'A provider whose name runs far past one line of a phone',
      );
      await _pump(
        tester,
        sources: FakeSearchSources(),
        views: views.stream,
        overrides: [heldSearch],
      );
      await _give(
        tester,
        views,
        viewOf([sky, cs, addon, nuvioEntry, one, cut, full, long]),
      );
      await holdSearch(
        tester,
        heldQuery([
          heldSection(sky, SearchSectionStatus.results, hits: 3),
          heldSection(cs, SearchSectionStatus.results, hits: 2),
          heldSection(addon, SearchSectionStatus.results, hits: 4),
          heldSection(nuvioEntry, SearchSectionStatus.results, hits: 5),
          heldSection(one, SearchSectionStatus.results, hits: 1),
          heldSection(cut, SearchSectionStatus.cutShort, hits: 2),
          heldSection(full, SearchSectionStatus.results, hits: 20),
          heldSection(long, SearchSectionStatus.results, hits: 2),
        ]),
      );
      // A phone has two cards of a row in sight whole: a section with more has a
      // page, which its heading opens.
      for (final (entry, tag, drawn, note, opens) in [
        (sky, 'SkyStream', 'SKYSTREAM', '3 results', true),
        (cs, 'CloudStream', 'CLOUDSTREAM', '2 results', false),
        (addon, 'Stremio', 'STREMIO', '4 results', true),
        (nuvioEntry, null, null, '5 results', true),
        (one, 'SkyStream', 'SKYSTREAM', '1 result', false),
        (cut, 'SkyStream', 'SKYSTREAM', '2 results', false),
        (full, 'SkyStream', 'SKYSTREAM', '20 results', true),
        (long, 'SkyStream', 'SKYSTREAM', '2 results', false),
      ]) {
        await tester.scrollUntilVisible(
          _section(entry),
          100,
          scrollable: _listScroll(),
        );
        await tester.pump();
        final why = entry.name;
        final rail = tester.widget<NfRail>(_rail(entry));
        expect(
          (rail.tag, rail.title, rail.note),
          (tag, entry.name, note),
          reason: why,
        );
        // Drawn: the name, the tag in capitals and the note.
        if (drawn != null) {
          expect(_inSection(entry, drawn), findsOneWidget, reason: why);
        } else {
          expect(_inSection(entry, 'NUVIO'), findsNothing, reason: why);
        }
        expect(_inSection(entry, note), findsOneWidget, reason: why);
        // Heard as one heading: the name, the tag as written, the note, and
        // last, where it is a button too, the page it opens.
        expect(_arrow(entry), opens ? findsOneWidget : findsNothing);
        expect(
          tester.getSemantics(_inSection(entry, entry.name)),
          isSemantics(
            label: [
              entry.name,
              ?tag,
              note,
              if (opens) _l10n.viewAll,
            ].join(', '),
            isHeader: true,
            isButton: opens,
            hasTapAction: opens,
          ),
          reason: why,
        );
        // The name on one line, cut with an ellipsis where it is too long.
        final name = _inSection(entry, entry.name);
        expect(tester.widget<Text>(name).maxLines, 1, reason: why);
        expect(
          tester.widget<Text>(name).overflow,
          TextOverflow.ellipsis,
          reason: why,
        );
        if (entry == long) {
          expect(
            tester.renderObject<RenderParagraph>(name).didExceedMaxLines,
            isTrue,
            reason: why,
          );
        }
      }
      expect(nuvioEntry.name, 'Nuvio');

      // Hindi and Kannada, as written.
      for (final (locale, three, single) in [
        ('hi', '3 परिणाम', '1 परिणाम'),
        ('kn', '3 ಫಲಿತಾಂಶಗಳು', '1 ಫಲಿತಾಂಶ'),
      ]) {
        final views = _views();
        await _pump(
          tester,
          sources: FakeSearchSources(),
          views: views.stream,
          locale: Locale(locale),
          overrides: [heldSearch],
        );
        await _give(tester, views, viewOf([sky, one]));
        await holdSearch(
          tester,
          heldQuery([
            heldSection(sky, SearchSectionStatus.results, hits: 3),
            heldSection(one, SearchSectionStatus.results, hits: 1),
          ]),
        );
        expect(tester.widget<NfRail>(_rail(sky)).note, three, reason: locale);
        expect(tester.widget<NfRail>(_rail(one)).note, single, reason: locale);
      }
    } finally {
      semantics.dispose();
    }
  });

  testWidgets("the heading of every section with more results than its row has "
      "in sight opens the section's grid; on a TV the row's end tile does", (
    tester,
  ) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      final tv = preset == FormFactorPreset.tv;
      final navigator = FakeNavigator();
      final views = _views();
      final r = skyEntry('com.r', name: 'Rho');
      final c = skyEntry('com.c', name: 'Cut');
      // Cut short with hits, its provider gone from the view.
      final g = skyEntry('com.g', name: 'Cut gone');
      final o = skyEntry('com.o', name: 'One');
      final s = skyEntry('com.s', name: 'Sigma');
      await _pump(
        tester,
        sources: FakeSearchSources(),
        views: views.stream,
        preset: preset,
        navigator: navigator,
        overrides: [heldSearch],
      );
      await _give(tester, views, viewOf([r, c, o, s]));
      await holdSearch(
        tester,
        heldQuery([
          heldSection(r, SearchSectionStatus.results, hits: 14),
          heldSection(c, SearchSectionStatus.cutShort, hits: 13),
          heldSection(g, SearchSectionStatus.cutShort, hits: 12),
          heldSection(o, SearchSectionStatus.results, hits: 1),
          heldSection(s, SearchSectionStatus.searching),
        ]),
      );
      // A TV's tile is built only near its row's view.
      Future<void> toRowEnd(SearchableProvider entry) async {
        final row = find.descendant(
          of: _rail(entry),
          matching: find.byType(Scrollable),
        );
        final position = tester.state<ScrollableState>(row.first).position;
        position.jumpTo(position.maxScrollExtent);
        await tester.pump();
      }

      for (final entry in [r, c, g, o, s]) {
        await tester.scrollUntilVisible(
          _section(entry),
          100,
          scrollable: _listScroll(),
        );
        await tester.pump();
        final why = '${preset.name}, ${entry.name}';
        final viewAll = findStop('search-${entry.id}.viewAll');
        if (tv && entry != s) await toRowEnd(entry);
        final end = findStop('search-${entry.id}.end');
        if (entry == o || entry == s) {
          // Its one title is in sight; or it searches.
          expect(viewAll, findsNothing, reason: why);
          expect(_arrow(entry), findsNothing, reason: why);
          expect(end, findsNothing, reason: why);
          continue;
        }
        expect(viewAll, tv ? findsNothing : findsOneWidget, reason: why);
        expect(_arrow(entry), tv ? findsNothing : findsOneWidget, reason: why);
        expect(end, tv ? findsOneWidget : findsNothing, reason: why);
        expect(tester.widget<NfRail>(_rail(entry)).end?.label, _l10n.viewAll);
      }

      // Each opens its own section's grid, of the query.
      for (final entry in [c, g, r]) {
        final stop = 'search-${entry.id}.${tv ? 'end' : 'viewAll'}';
        _position(tester).jumpTo(0);
        await tester.pump();
        await tester.scrollUntilVisible(
          tv ? _section(entry) : findStop(stop),
          100,
          scrollable: _listScroll(),
        );
        await tester.pump();
        if (tv) {
          await toRowEnd(entry);
          await _focus(tester, stop);
          await press(tester, 'O');
        } else {
          await tester.tap(_inSection(entry, entry.name));
        }
        await tester.pump();
      }
      expect(navigator.grids, [
        SearchSectionGrid('dune', c.id, name: 'Cut'),
        SearchSectionGrid('dune', g.id, name: 'Cut gone'),
        SearchSectionGrid('dune', r.id, name: 'Rho'),
      ], reason: preset.name);
    }
  });

  testWidgets(
    'a section of 45 titles says so, its row ends after 20, and a way '
    'to the rest stands',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ]) {
        final views = _views();
        final r = skyEntry('com.r', name: 'Rho');
        await _pump(
          tester,
          sources: FakeSearchSources(),
          views: views.stream,
          preset: preset,
          overrides: [heldSearch],
        );
        await _give(tester, views, viewOf([r]));
        await holdSearch(
          tester,
          heldQuery([heldSection(r, SearchSectionStatus.results, hits: 45)]),
        );
        expect(find.text('45 results'), findsWidgets, reason: preset.name);
        final row = tester.state<ScrollableState>(
          find
              .descendant(of: _rail(r), matching: find.byType(Scrollable))
              .first,
        );
        while (row.position.pixels < row.position.maxScrollExtent) {
          row.position.jumpTo(row.position.maxScrollExtent);
          await tester.pump();
        }
        expect(findStop('search-${r.id}.19'), findsOneWidget);
        expect(
          findStop('search-${r.id}.20', skipOffstage: false),
          findsNothing,
        );
        final way = preset == FormFactorPreset.tv ? 'end' : 'viewAll';
        expect(findStop('search-${r.id}.$way'), findsOneWidget);
      }
    },
  );

  testWidgets("a card's caption reads Series · 2025, Series alone, 2025 alone, "
      'or nothing; a livestream reads Live; no card draws progress', (
    tester,
  ) async {
    final e = skyEntry('com.e', name: 'Epsilon');
    final z = skyEntry('com.z', name: 'Zeta');
    final cases = [
      (
        _hit(e, 'Arrakis', type: MultimediaContentType.series, year: 2025),
        'Series · 2025',
      ),
      (
        _hit(e, 'Caladan', index: 1, type: MultimediaContentType.series),
        'Series',
      ),
      (_hit(e, 'Giedi Prime', index: 2, year: 2025), '2025'),
      (_hit(e, 'Ix', index: 3), null),
      (
        _hit(e, 'Kaitain', index: 4, type: MultimediaContentType.livestream),
        'Live',
      ),
      (
        _hit(z, 'Corrin', type: MultimediaContentType.livestream, year: 2024),
        'Live · 2024',
      ),
      (
        _hit(
          z,
          'Salusa',
          index: 1,
          type: MultimediaContentType.movie,
          year: 1984,
        ),
        'Movie · 1984',
      ),
      (
        _hit(z, 'Tleilax', index: 2, type: MultimediaContentType.anime),
        'Anime',
      ),
      (
        _hit(
          z,
          'Ecaz',
          index: 3,
          type: MultimediaContentType.other,
          year: 2021,
        ),
        '2021',
      ),
      (_hit(z, 'Chusuk', index: 4, type: MultimediaContentType.other), null),
    ];
    final hits = [for (final (hit, _) in cases) hit];

    /// The screen in [locale] on a desktop, whose rows show every card, with
    /// e's hits answered and z's cut short.
    Future<void> show({Locale? locale}) async {
      final views = _views();
      await _pump(
        tester,
        sources: FakeSearchSources(),
        views: views.stream,
        preset: FormFactorPreset.desktop,
        locale: locale,
        overrides: [heldSearch],
      );
      await _give(tester, views, viewOf([e, z]));
      await holdSearch(
        tester,
        heldQuery([
          SearchSection(
            provider: e,
            status: SearchSectionStatus.results,
            hits: hits.sublist(0, 5),
          ),
          SearchSection(
            provider: z,
            status: SearchSectionStatus.cutShort,
            hits: hits.sublist(5),
          ),
        ]),
      );
    }

    await show();
    for (final (hit, caption) in cases) {
      await tester.scrollUntilVisible(
        _card(hit.title),
        100,
        scrollable: _listScroll(),
      );
      await tester.pump();
      final card = _card(hit.title);
      expect(tester.widget<NfPosterCard>(card).subtitle, caption);
      if (caption != null) {
        expect(
          find.descendant(of: card, matching: find.text(caption)),
          findsOneWidget,
          reason: hit.title,
        );
      }
    }
    // No card draws progress.
    final cards = tester.widgetList<NfPosterCard>(
      find.byType(NfPosterCard, skipOffstage: false),
    );
    expect(cards, hasLength(cases.length));
    expect([for (final card in cards) card.progress], everyElement(isNull));

    // What the cards read (searchCaptionOf): in every locale the year in its
    // digits as written, never grouped, alone or after the type's word.
    final en = lookupAppLocalizations(const Locale('en'));
    for (final (hit, caption) in cases) {
      expect(searchCaptionOf(hit, en), caption, reason: hit.title);
    }
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      final why = locale.toLanguageTag();
      expect(searchCaptionOf(hits[2], l10n), '2025', reason: why);
      expect(
        searchCaptionOf(hits[0], l10n),
        l10n.searchHitCaption(l10n.series, '2025'),
        reason: why,
      );
      expect(searchCaptionOf(hits[0], l10n), endsWith('2025'), reason: why);
      expect(searchCaptionOf(hits[3], l10n), isNull, reason: why);
    }

    // Hindi and Kannada: the type in the locale's word, the year as written,
    // never grouped.
    for (final (locale, both, live) in [
      ('hi', 'सीरीज · 2025', 'लाइव'),
      ('kn', 'ಸರಣಿಗಳು · 2025', 'ಲೈವ್'),
    ]) {
      await show(locale: Locale(locale));
      expect(
        tester.widget<NfPosterCard>(_card('Arrakis')).subtitle,
        both,
        reason: locale,
      );
      expect(
        tester.widget<NfPosterCard>(_card('Kaitain')).subtitle,
        live,
        reason: locale,
      );
    }
  });

  testWidgets("a card's tap opens its target, and its menu offers View details "
      'and Add to bookmarks, or Remove from bookmarks when bookmarked, through '
      'showCardActions', (tester) async {
    final navigator = FakeNavigator();
    final bookmarks = _Bookmarks();
    final toggle = _Toggle();
    final sources = FakeSearchSources();
    final r = skyEntry('com.r', name: 'Rho');
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([r])),
      navigator: navigator,
      bookmarks: bookmarks,
      toggle: toggle,
    );
    _controller(tester).submit('dune');
    await tester.pump();
    sources.searchOf(r).answer(_titles(r));
    await tester.pump();
    final section = ProviderScope.containerOf(
      tester.element(find.byType(SearchScreen)),
      listen: false,
    ).read(searchScreenControllerProvider).sectionOf(r.id)!;
    final hit = section.hits[1];
    final address = listingAddressOf(hit.target)!;
    final card = _card(hit.title);
    // A tap opens its target, with no auto-play.
    await tester.tap(card);
    await tester.pump();
    expect(navigator.targets, [hit.target]);
    expect(navigator.autoPlays, [false]);
    expect(
      takeTitleSeed(tester, SearchScreen, hit.target),
      TitleSeed(browseItemOfHit(hit)),
      reason: 'the page starts with the card',
    );

    // A long press opens its menu, the state read from the address the card
    // lists its title by: View details, then Add to bookmarks.
    final watched = bookmarks.watched.length;
    await tester.longPress(card);
    await tester.pumpAndSettle();
    expect(bookmarks.watched.sublist(watched), [address]);
    expect(_menuRow('View details'), findsOneWidget);
    expect(_menuRow('Add to bookmarks'), findsOneWidget);
    expect(_menuRow('Remove from bookmarks'), findsNothing);
    expect(
      tester.getRect(_menuRow('View details')).top,
      lessThan(tester.getRect(_menuRow('Add to bookmarks')).top),
      reason: 'View details first',
    );
    // The add: the hit's item, made from its address, its load under a scope
    // of its own, which the screen cancels as it goes (rule 11).
    toggle.pending = Completer<bool>();
    await tester.tap(_menuRow('Add to bookmarks'));
    await tester.pumpAndSettle();
    expect(toggle.adds, hasLength(1));
    expect(toggle.adds.single.item, browseItemOfHit(hit));
    expect(toggle.adds.single.madeFrom, address);
    expect(toggle.adds.single.scope.isCancelled, isFalse);
    toggle.pending!.complete(true);
    toggle.pending = null;
    await tester.pumpAndSettle();
    expect(find.text("Couldn't add to bookmarks"), findsNothing);

    // Bookmarked from that address: Remove from bookmarks, which removes it.
    final mark = _bookmark(hit.target.toString(), madeFrom: address);
    bookmarks.give(address, mark);
    await tester.longPress(card);
    await tester.pumpAndSettle();
    expect(_menuRow('Remove from bookmarks'), findsOneWidget);
    expect(_menuRow('Add to bookmarks'), findsNothing);
    await tester.tap(_menuRow('Remove from bookmarks'));
    await tester.pumpAndSettle();
    expect(toggle.removes, [mark]);

    // Another card reads its own address: not bookmarked, so Add; and View
    // details opens its title.
    final other = section.hits[0];
    await tester.longPress(_card(other.title));
    await tester.pumpAndSettle();
    expect(bookmarks.watched.last, listingAddressOf(other.target));
    expect(_menuRow('Add to bookmarks'), findsOneWidget);
    expect(_menuRow('Remove from bookmarks'), findsNothing);
    await tester.tap(_menuRow('View details'));
    await tester.pumpAndSettle();
    expect(navigator.targets, [hit.target, other.target]);
    expect(navigator.autoPlays, [false, false]);
    expect(
      takeTitleSeed(tester, SearchScreen, other.target),
      TitleSeed(browseItemOfHit(other)),
    );

    // An add still running when the screen goes is cancelled with it.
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

  testWidgets("a card's failed add says so in a toast, once, with its section "
      'on screen or after the list has let it go (Ruling 3E-46)', (
    tester,
  ) async {
    final toggle = _Toggle();
    final sources = FakeSearchSources();
    final entries = [
      for (var index = 0; index < 12; index++)
        skyEntry('com.p$index', name: 'Provider $index'),
    ];
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf(entries)),
      toggle: toggle,
    );
    _controller(tester).submit('dune');
    await tester.pump();
    for (final entry in entries) {
      sources.searchOf(entry).answer(_titles(entry));
    }
    await tester.pump();
    const failed = "Couldn't add to bookmarks";
    final first = entries.first;
    Future<void> addFromFirst() async {
      await tester.longPress(_card('Dune ${first.name} 1'));
      await tester.pumpAndSettle();
      await tester.tap(_menuRow('Add to bookmarks'));
      await tester.pumpAndSettle();
    }

    // The section on screen: the add fails, and the toast says so once.
    toggle.pending = Completer<bool>();
    await addFromFirst();
    toggle.pending!.complete(false);
    await tester.pumpAndSettle();
    expect(find.text(failed), findsOneWidget);
    // The toast goes after its 6 s.
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.text(failed), findsNothing);

    // The list scrolled so far while the add runs that it lets the section
    // go: the failure still says so, once, through the screen.
    toggle.pending = Completer<bool>();
    await addFromFirst();
    _position(tester).jumpTo(_position(tester).maxScrollExtent);
    await tester.pumpAndSettle();
    expect(
      _section(first, skipOffstage: false),
      findsNothing,
      reason: 'the list let the section go',
    );
    expect(toggle.adds.last.scope.isCancelled, isFalse);
    toggle.pending!.complete(false);
    await tester.pumpAndSettle();
    expect(find.text(failed), findsOneWidget);
    expect(toggle.adds, hasLength(2));
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
  });

  testWidgets('a Search screen gone mid-add, its toast host staying, toasts '
      'nothing, its add cancelled with it', (tester) async {
    // 3G-12b review M1: the toast host outlives the screen here, as the
    // app's does, so a toast through anything but the mounted screen shows.
    final toggle = _Toggle();
    final sources = FakeSearchSources();
    final r = skyEntry('com.r', name: 'Rho');
    final show = ValueNotifier<bool>(true);
    addTearDown(show.dispose);
    await pumpAppScreen(
      tester,
      NfToastHost(
        suppressed: const AlwaysStoppedAnimation<bool>(false),
        child: ValueListenableBuilder<bool>(
          valueListenable: show,
          builder: (_, on, _) =>
              on ? const SearchScreen() : const SizedBox.shrink(),
        ),
      ),
      overrides: [
        ...searchOverrides(
          sources: sources,
          views: Stream.value(viewOf([r])),
          limits: _wide,
        ),
        appNavigatorProvider.overrideWithValue(FakeNavigator()),
        bookmarkStoreProvider.overrideWithValue(_Bookmarks()),
        bookmarkToggleProvider.overrideWithValue(toggle),
        _noHistory,
        KeylessTmdb().override,
      ],
    );
    await tester.pump();
    _controller(tester).submit('dune');
    await tester.pump();
    sources.searchOf(r).answer(_titles(r));
    await tester.pump();
    toggle.pending = Completer<bool>();
    await tester.longPress(_card('Dune ${r.name} 1'));
    await tester.pumpAndSettle();
    await tester.tap(_menuRow('Add to bookmarks'));
    await tester.pumpAndSettle();
    final running = toggle.adds.single.scope;
    expect(running.isCancelled, isFalse);

    show.value = false;
    await tester.pump();
    expect(find.byType(SearchScreen), findsNothing);
    expect(find.byType(NfToastHost), findsOneWidget);
    expect(running.isCancelled, isTrue, reason: 'cancelled with the screen');
    toggle.pending!.complete(false);
    await tester.pumpAndSettle();
    expect(
      find.text("Couldn't add to bookmarks"),
      findsNothing,
      reason: 'a gone screen toasts nothing',
    );
  });

  testWidgets("a searching section draws a still skeleton row at the section's "
      'extent', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      for (final scale in [1.0, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final when = '${preset.name} at $scale×';
        final sources = FakeSearchSources();
        final a = skyEntry('com.a', name: 'Alpha');
        final s = skyEntry('com.s', name: 'Sigma');
        await _pump(
          tester,
          sources: sources,
          views: Stream.value(viewOf([a, s])),
          preset: preset,
        );
        _controller(tester).submit('dune');
        await tester.pump();
        // More than are in sight, for the heading to open the section's grid.
        sources.searchOf(a).answer(_titles(a, 12));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull, reason: when);
        await tester.scrollUntilVisible(
          _section(s),
          100,
          scrollable: _listScroll(),
        );
        await tester.pump();

        // The section's extent, a rail's whose heading opens it, as the
        // answered section's.
        final context = tester.element(_section(s));
        final tokens = context.nf;
        final height = NfRail.heightOf(
          context,
          art: NfRailArt.poster,
          captionLines: 2,
          end: NfRailEndKind.page,
          gap: searchSectionGapOf(context),
        );
        final section = tester.getRect(_section(s));
        final answered = tester.getRect(_section(a));
        expect(section.height, height, reason: when);
        expect(answered.height, height, reason: when);

        // The header: the tag and the name, no note and no way to a grid.
        expect(_inSection(s, 'SKYSTREAM'), findsOneWidget, reason: when);
        expect(_inSection(s, s.name), findsOneWidget, reason: when);
        expect(
          find.descendant(
            of: _section(s),
            matching: find.textContaining('result'),
          ),
          findsNothing,
          reason: when,
        );
        expect(_stopsIn(tester, s), isEmpty, reason: '$when: no stop');
        // Nor its arrow, a stop or not (3G-12b review M2): off a TV the
        // answered section's heading has it.
        if (preset != FormFactorPreset.tv) {
          expect(_arrow(a), findsOneWidget, reason: when);
        }
        expect(_arrow(s), findsNothing, reason: when);
        expect(_inSection(s, _l10n.viewAll), findsNothing, reason: when);
        expect(
          find.descendant(of: _section(s), matching: find.byType(NfRail)),
          findsNothing,
          reason: when,
        );
        // Its title where the answered header's is.
        expect(
          tester.getRect(_inSection(s, s.name)).top - section.top,
          tester.getRect(_inSection(a, a.name)).top - answered.top,
          reason: when,
        );

        // Still skeleton posters, at the card's size and gap, where the
        // answered section's cards are.
        final boxes = find.descendant(
          of: _section(s),
          matching: find.byType(NfSkeleton),
        );
        expect(boxes, findsAtLeastNWidgets(2), reason: when);
        final first = tester.getRect(boxes.at(0));
        final second = tester.getRect(boxes.at(1));
        final art = tester.getRect(
          find.descendant(
            of: _card('Dune Alpha 0'),
            matching: find.byType(NfArtwork),
          ),
        );
        expect(first.size, tokens.sizes.poster, reason: when);
        expect(second.size, tokens.sizes.poster, reason: when);
        expect(
          second.left - first.right,
          tokens.sizes.railGapPoster,
          reason: when,
        );
        expect(first.left, art.left, reason: when);
        expect(first.top - section.top, art.top - answered.top, reason: when);
        // Nothing moves, and nothing asks for a frame.
        expect(tester.hasRunningAnimations, isFalse, reason: when);
        await tester.pump(const Duration(seconds: 1));
        expect(tester.binding.hasScheduledFrame, isFalse, reason: when);
      }
    }

    // Right to left, in Arabic, on a phone (3G-12b review M4): the posters
    // start at the right, where the answered section's cards do.
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    final sources = FakeSearchSources();
    final a = skyEntry('com.a', name: 'Alpha');
    final s = skyEntry('com.s', name: 'Sigma');
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([a, s])),
      locale: const Locale('ar'),
    );
    _controller(tester).submit('dune');
    await tester.pump();
    sources.searchOf(a).answer(_titles(a));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    // The count's figure stands before its word, as the word is read.
    final (figure, word) = countParts(
      lookupAppLocalizations(const Locale('ar')).searchSectionResults(3),
    );
    expect(
      fromTheRight(
        tester.renderObject<RenderParagraph>(
          find.descendant(
            of: _section(a),
            matching: find.textContaining(word, findRichText: true),
          ),
        ),
        [figure, word],
      ),
      figureAndWord((figure, word)),
    );
    await tester.scrollUntilVisible(
      _section(s),
      100,
      scrollable: _listScroll(),
    );
    await tester.pump();
    final first = tester.getRect(
      find.descendant(of: _section(s), matching: find.byType(NfSkeleton)).first,
    );
    final art = tester.getRect(
      find.descendant(
        of: _card('Dune Alpha 0'),
        matching: find.byType(NfArtwork),
      ),
    );
    expect(first.right, art.right, reason: 'right to left');
    expect(
      first.top - tester.getRect(_section(s)).top,
      art.top - tester.getRect(_section(a)).top,
      reason: 'right to left',
    );
  });

  testWidgets('no section has a line or a Retry stop: no search-<id>.line or '
      '.retry is built', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      final views = _views();
      final searching = skyEntry('com.searching', name: 'Searching');
      final waiting = skyEntry(
        'com.waiting',
        name: 'Waiting',
        state: SearchableState.pending,
      );
      final results = skyEntry('com.results', name: 'Results');
      final cut = skyEntry('com.cut', name: 'Cut');
      final cutGone = skyEntry('com.cutgone', name: 'Cut gone');
      final failed = skyEntry('com.failed', name: 'Failed');
      final none = skyEntry('com.none', name: 'None');
      final cutEmpty = skyEntry('com.cutempty', name: 'Cut empty');
      await _pump(
        tester,
        sources: FakeSearchSources(),
        views: views.stream,
        preset: preset,
        overrides: [heldSearch],
      );
      await _give(
        tester,
        views,
        viewOf([searching, waiting, results, cut, failed, none, cutEmpty]),
      );
      await holdSearch(
        tester,
        heldQuery([
          heldSection(searching, SearchSectionStatus.searching),
          heldSection(waiting, SearchSectionStatus.searching),
          heldSection(results, SearchSectionStatus.results, hits: 2),
          heldSection(cut, SearchSectionStatus.cutShort, hits: 2),
          heldSection(cutGone, SearchSectionStatus.cutShort, hits: 1),
          heldSection(
            failed,
            SearchSectionStatus.failed,
            failure: FailureReason.timeout,
          ),
          heldSection(none, SearchSectionStatus.none),
          heldSection(cutEmpty, SearchSectionStatus.cutShort),
        ]),
      );
      // Only a chip carries a Retry.
      for (final entry in [cut, failed, cutEmpty]) {
        expect(_chipStop(entry), findsOneWidget, reason: entry.name);
      }
      // Down the list: the sections with titles come first, each with all of them
      // in sight, and so with no page to open.
      for (final (entry, stops) in [
        (results, ['0', '1']),
        (cut, ['0', '1']),
        (cutGone, ['0']),
        (searching, const <String>[]),
        (waiting, const <String>[]),
      ]) {
        await tester.scrollUntilVisible(
          _section(entry),
          100,
          scrollable: _listScroll(),
        );
        await tester.pump();
        expect(_stopsIn(tester, entry).toSet(), {
          for (final stop in stops) 'search-${entry.id}.$stop',
        }, reason: '${preset.name}, ${entry.name}');
      }
      // Nowhere a line or a Retry of a section: their chips carry them.
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is FocusStop &&
              (widget.id.endsWith('.line') || widget.id.endsWith('.retry')),
          skipOffstage: false,
        ),
        findsNothing,
        reason: preset.name,
      );
      for (final entry in [failed, none, cutEmpty]) {
        expect(_section(entry, skipOffstage: false), findsNothing);
      }
    }
  });

  testWidgets('the pill shrinks as the results scroll and hides in a phone\'s '
      'landscape', (tester) async {
    // HOME-28 and HOME-29 on Search's tab (R3-65), as on Home
    // (home_rails_test.dart's model), over the real router.
    Future<void> search(FormFactorPreset preset) async {
      final sources = FakeSearchSources();
      final entries = [
        for (final name in ['a', 'b', 'c', 'd', 'e'])
          skyEntry('com.$name', name: name.toUpperCase()),
      ];
      await pumpRouterApp(
        tester,
        preset: preset,
        location: '/search',
        overrides: [
          ...searchOverrides(
            sources: sources,
            views: Stream.value(viewOf(entries)),
            limits: _wide,
          ),
          _noHistory,
          KeylessTmdb().override,
        ],
      );
      await _type(tester, 'dune');
      for (final entry in entries) {
        sources.searchOf(entry).answer(_titles(entry));
      }
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    // The phone's bottom pill (HOME-28).
    await search(FormFactorPreset.phonePortrait);
    NfBottomPill bottom() => tester.widget(find.byType(NfBottomPill));
    expect(bottom().compact, isFalse);
    await tester.drag(_list, const Offset(0, -240));
    await tester.pump();
    expect(bottom().compact, isTrue);
    await tester.drag(_list, const Offset(0, 60));
    await tester.pump();
    expect(bottom().compact, isFalse);

    // The landscape top pill (HOME-29).
    await search(FormFactorPreset.phoneLandscape);
    NfTopPill top() => tester.widget(find.byType(NfTopPill));
    expect(top().hidden, isFalse);
    await tester.drag(_list, const Offset(0, -240));
    await tester.pump();
    expect(top().hidden, isTrue);
    await tester.drag(_list, const Offset(0, 60));
    await tester.pump();
    expect(top().hidden, isFalse);
    await tester.pumpAndSettle();
  });

  testWidgets('on a phone held sideways the field and the results take the '
      'pill\'s room while it is away, and the last card is still reached', (
    tester,
  ) async {
    Future<void> search(FormFactorPreset preset) async {
      final sources = FakeSearchSources();
      final entries = [
        for (final name in ['a', 'b', 'c', 'd', 'e'])
          skyEntry('com.$name', name: name.toUpperCase()),
      ];
      await pumpRouterApp(
        tester,
        preset: preset,
        location: '/search',
        overrides: [
          ...searchOverrides(
            sources: sources,
            views: Stream.value(viewOf(entries)),
            limits: _wide,
          ),
          _noHistory,
          KeylessTmdb().override,
        ],
      );
      await _type(tester, 'dune');
      for (final entry in entries) {
        sources.searchOf(entry).answer(_titles(entry));
      }
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    double top() => tester.getTopLeft(_field).dy;
    double listHeight() => tester.getSize(_list).height;

    await search(FormFactorPreset.phoneLandscape);
    final shown = top();
    final height = listHeight();
    // The pill's room: from the view's top padding to the pill's foot.
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final foot = ShellInsets.of(tester.element(find.byType(SearchScreen))).top;
    final room = foot - tester.view.padding.top / tester.view.devicePixelRatio;
    expect(room, greaterThan(0));
    expect(shown, greaterThan(foot));

    await tester.drag(_list, const Offset(0, -240));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // On its way with the pill, and nothing laid out for it.
    expect(top(), inExclusiveRange(shown - room, shown));
    expect(listHeight(), height);
    await tester.pumpAndSettle();
    expect(top(), moreOrLessEquals(shown - room, epsilon: .5));
    expect(listHeight(), height);

    // It comes back with the pill.
    await tester.drag(_list, const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(top(), moreOrLessEquals(shown, epsilon: .5));

    // At its end the last card is whole in the window, were the pill there too:
    // the part of the list that lies under the window's edge then holds none.
    final position = _position(tester);
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    final lowest = tester
        .widgetList(find.byType(NfPosterCard))
        .map((card) => tester.getBottomLeft(find.byWidget(card)).dy)
        .reduce(math.max);
    expect(lowest + (shown - top()), lessThanOrEqualTo(screen.height));

    // Held upright the field stays where it is.
    await search(FormFactorPreset.phonePortrait);
    final upright = top();
    await tester.drag(_list, const Offset(0, -240));
    await tester.pumpAndSettle();
    expect(top(), upright);
  });

  testWidgets('right to left the chips and the sections mirror; under Reduce '
      'Motion a collapse is at once', (tester) async {
    final a = skyEntry('com.a', name: 'Alpha');
    final b = skyEntry('com.b', name: 'Beta');
    final c = skyEntry('com.c', name: 'Gamma');
    final d = skyEntry('com.d', name: 'Delta');

    var sources = FakeSearchSources();
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([a, b, c])),
      locale: const Locale('ar'),
    );
    await _type(tester, 'dune');
    sources.searchOf(a).answer(['Dune', 'Dune: Part Two']);
    await tester.pump();
    expect(
      Directionality.of(tester.element(find.byType(SearchScreen))),
      TextDirection.rtl,
    );
    final screen = tester.getRect(find.byType(SearchScreen));
    final chipA = tester.getRect(_chip(a));
    final chipB = tester.getRect(_chip(b));
    expect(chipA.left, greaterThan(chipB.right), reason: 'a first, at right');
    expect(
      screen.right - chipA.right,
      lessThan(chipA.left - screen.left),
      reason: 'the band starts at the right',
    );
    expect(
      tester.getRect(_card('Dune')).left,
      greaterThan(tester.getRect(_card('Dune: Part Two')).left),
      reason: 'a rail runs from the right',
    );

    // Under Reduce Motion, and off it: a section that answers none is gone
    // in the frame that tells it, the next in its place, and nothing runs.
    for (final reduceMotion in [true, false]) {
      sources = FakeSearchSources();
      await _pump(
        tester,
        sources: sources,
        views: Stream.value(viewOf([a, b, c, d])),
        reduceMotion: reduceMotion,
      );
      await _type(tester, 'dune');
      sources.searchOf(a).answer(_titles(a));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final bAt = tester.getRect(_section(b));
      sources.searchOf(b).answer(const []);
      // The frame that tells it: the first whose chip reads none. The answer
      // reaches the screen through the search's holder and its controller.
      for (
        var frame = 0;
        frame < 3 && _read(tester, b).$1 != NfStatusChipKind.empty;
        frame++
      ) {
        await tester.pump();
      }
      final when = 'Reduce Motion $reduceMotion';
      expect(_read(tester, b).$1, NfStatusChipKind.empty, reason: when);
      expect(_section(b, skipOffstage: false), findsNothing, reason: when);
      expect(tester.getRect(_section(c)).top, bAt.top, reason: when);
      expect(tester.hasRunningAnimations, isFalse, reason: when);
    }
  });

  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.tabletPortrait,
    FormFactorPreset.desktop,
  ]) {
    for (final (dir, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
      testWidgets('golden: search results, ${preset.name}, $dir', (
        tester,
      ) async {
        await _pumpGolden(tester, preset: preset, locale: locale);
        await expectLater(
          find.byType(SearchScreen),
          matchesGoldenFile('goldens/search_results_${preset.name}_$dir.png'),
        );
      }, skip: skipGoldens);
    }
  }

  testWidgets('golden: search results searching, phonePortrait, ltr', (
    tester,
  ) async {
    await _pumpGolden(
      tester,
      preset: FormFactorPreset.phonePortrait,
      answer: false,
    );
    await expectLater(
      find.byType(SearchScreen),
      matchesGoldenFile(
        'goldens/search_results_searching_phonePortrait_ltr.png',
      ),
    );
  }, skip: skipGoldens);

  testWidgets('golden: search results, phonePortrait, ltr, reduce motion', (
    tester,
  ) async {
    await _pumpGolden(
      tester,
      preset: FormFactorPreset.phonePortrait,
      reduceMotion: true,
    );
    await expectLater(
      find.byType(SearchScreen),
      matchesGoldenFile(
        'goldens/search_results_phonePortrait_ltr_reduce_motion.png',
      ),
    );
  }, skip: skipGoldens);

  // The TV section golden's state, which a Mac cannot compare: the field
  // shows the query, written in as a person's is (Ruling 3T-13(i)), over the
  // section held for it.
  testWidgets("on a TV the section golden's field shows its query", (
    tester,
  ) async {
    final template = await _pumpSection(tester, preset: FormFactorPreset.tv);
    expect(find.text('dune'), findsOneWidget, reason: 'the field');
    expect(findStop('search-${template.id}.2'), findsOneWidget);
    expect(findStop('search-${template.id}.end'), findsNothing);
  });

  // A section on a TV: its tag, its name and its count, its cards captioned, all
  // in sight and so with no end tile; a searching section under it. The field shows
  // the query (Ruling 3T-13(i)).
  testWidgets('golden: search section, tv, ltr', (tester) async {
    final template = await _pumpSection(tester, preset: FormFactorPreset.tv);
    expect(findStop('search-${template.id}.end'), findsNothing);
    expect(find.text('dune'), findsOneWidget, reason: 'the field');
    await expectLater(
      find.byType(SearchScreen),
      matchesGoldenFile('goldens/search_section_tv_ltr.png'),
    );
  }, skip: skipGoldens);

  // A card's menu on a phone: its sheet, View details and Add to bookmarks.
  testWidgets('golden: search section menu, phonePortrait, ltr', (
    tester,
  ) async {
    await _pumpSection(tester, preset: FormFactorPreset.phonePortrait);
    await tester.longPress(_card('Dune: Part Two'));
    await tester.pumpAndSettle();
    expect(_menuRow('View details'), findsOneWidget);
    expect(_menuRow('Add to bookmarks'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/search_section_menu_phonePortrait_ltr.png'),
    );
  }, skip: skipGoldens);
}

/// The section goldens' screen on [preset]: Template's section answered with
/// three captioned titles, and Big Catalog's searching under it, as the
/// screen draws it at rest. Gives Template's entry.
///
/// On a TV the query is first written into the field as a person's is, by OK
/// on the field and its entry's "dune" (Ruling 3T-13(i)), so the field shows
/// the query its held sections are for. The holder's build is the case's
/// ([heldSearch]), so the submit runs nothing, and the sections held are drawn.
Future<SearchableProvider> _pumpSection(
  WidgetTester tester, {
  required FormFactorPreset preset,
}) async {
  final tv = preset == FormFactorPreset.tv;
  final views = _views();
  final template = skyEntry('com.template', name: 'Template');
  final searching = csEntry('Searching', provider: 'Big Catalog');
  await _pump(
    tester,
    sources: FakeSearchSources(),
    views: views.stream,
    preset: preset,
    entry: tv ? _Entry('dune') : null,
    overrides: [heldSearch],
  );
  await _give(tester, views, viewOf([template, searching]));
  if (tv) {
    expectFocus('search-field');
    await press(tester, 'O');
    await tester.pump();
  }
  await holdSearch(
    tester,
    heldQuery([
      SearchSection(
        provider: template,
        status: SearchSectionStatus.results,
        hits: [
          _hit(template, 'Dune', type: MultimediaContentType.movie, year: 2021),
          _hit(
            template,
            'Dune: Part Two',
            index: 1,
            type: MultimediaContentType.movie,
            year: 2024,
          ),
          _hit(
            template,
            'Dune: Prophecy',
            index: 2,
            type: MultimediaContentType.series,
            year: 2024,
          ),
        ],
      ),
      heldSection(searching, SearchSectionStatus.searching),
    ]),
  );
  await tester.pump(const Duration(milliseconds: 500));
  expect(tester.takeException(), isNull);
  return template;
}

/// The goldens' screen on [preset]: a query over five providers, one with
/// results, one searching, one failed, one cut short and one that found none,
/// each answered unless [answer] is false, as the screen draws it at rest.
Future<void> _pumpGolden(
  WidgetTester tester, {
  required FormFactorPreset preset,
  Locale? locale,
  bool reduceMotion = false,
  bool answer = true,
}) async {
  final sources = FakeSearchSources();
  final results = skyEntry('com.results', name: 'Template');
  final searching = csEntry('Searching', provider: 'Big Catalog');
  final failed = skyEntry('com.failed', name: 'Slow Site');
  final cut = skyEntry('com.cut', name: 'Short One');
  final none = addonEntry('none.test');
  await _pump(
    tester,
    sources: sources,
    views: Stream.value(viewOf([results, searching, failed, cut, none])),
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
  );
  await _type(tester, 'dune');
  if (answer) {
    sources.searchOf(results).answer([
      'Dune',
      'Dune: Part Two',
      'Dune Drifter',
      'Dunes of Mars',
    ]);
    sources.searchOf(failed).fail(_timeout(failed));
    sources.searchOf(cut).fail(ExtensionCancelled(cut.plugin));
    sources.stremio.single.batch(none.plugin, const []);
  }
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  expect(tester.takeException(), isNull);
}
