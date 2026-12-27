// Plan 3G (Task 3G-15a and its fix rounds 1 and 2; Rulings 3G-19, 3G-45,
// 3G-48, 3G-67, 3G-101 and 3G-105; the carries from Task 3G-7's review and
// Task 3G-11's N1): Search's keep-state return, through the shell's tabs.
//
// - **The return:** a tab to Home and back builds Search again from the
//   results its holder kept, with no request: no call reaches the sources,
//   and no TMDB request is sent, from the leave to the frame after the
//   return, nor past a suggestion's wait, read through a keyed TMDB, which
//   would send one. The list comes back at its offset in its first frame,
//   each rail at its own, from the place the list kept as it left
//   (`search-place`), and at its end when the sections now end above that
//   offset; a new query or a scope change starts it at its top, its rails at
//   their start. On a TV focus comes back to the remembered card; when that
//   card went, the card at its place, else its section's first. A scope
//   change, narrowed or widened, keeps the rails' remembered cards. A list made
//   at its kept offset under a page pushed over Search, and built again
//   there by a change of the text's scale, throws nothing, and comes back at
//   that offset at the pop.
// - **The fan-out across a switch:** nothing waiting starts while Search is
//   away, and the return resumes it, no call lost or doubled; two quick
//   submits keep only the second's sections; a locale changed while away
//   draws the new language at the return.
// - **The route note:** a page pushed over Search and popped builds the
//   screen, the list and the sections 0 times: the note alone hears it.
// - **The drop:** a critical warning while Search is away drops the results;
//   the return draws the still searching line, never the idle body or the
//   panel, then runs the field's query again once through `restore`, with no
//   history and no TMDB request, its list at its top and, on a TV, its rails
//   entered on their first card. Under a covering page the warning asks
//   nothing until the pop, then once, a covered rebuild of the screen
//   included (3G-7's P10 and P1), and so does a return under a page pushed
//   over Search after a warning while away. On a TV the pop's run enters
//   its rails on their first card too (Ruling 3G-101), and so it does when
//   the query ran again there through `restore` and a second tab return came
//   before the pop (Ruling 3G-105).
// - **The panel:** a tab return opens neither the panel nor the keyboard, on
//   a phone, a tablet, a desktop and a TV (Task 3G-14's carry); off a TV the
//   person's own tap in the field still opens both.
//
// Every case runs the app's real router (pumpRouterApp) over the shell's
// tabs, with the real Search screen, over fake sources the case answers
// (searchOverrides), a recording history, TMDB's client with no key
// (KeylessTmdb) or a made-up key (KeyedTmdb), its requests read, and the
// real controller, which notes each restore and submit before it does it.
// The critical warning is the memory pressure bus's, as Home's return cases
// send it. Every query, title, package, host and key is made up.

import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show showDialog;
import 'package:nightfall/nightfall.dart'
    show FocusEngine, FocusMemory, InitialFocus, NfMenuRow, NfPosterCard;
import 'package:sky_core/sky_core.dart'
    show AppDestination, DeviceFacts, MemoryPressureLevel;
import 'package:sky_extensions/sky_extensions.dart'
    show ExtensionNeedsPerson, ExtensionTimedOut, LaneLimits;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        ScriptedAdapter,
        expectFocus,
        findStop,
        focusedStopId,
        press;
import 'package:skystream/common/browse/grid_sources.dart'
    show gridSourceProvider;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState, hostChecksProvider;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSectionStatus;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProvider, SearchableProviders, searchableProvidersProvider;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/metadata/search_suggestions.dart'
    show kSearchSuggestionDelay;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/root_navigator_key.dart'
    show rootNavigatorKey;
import 'package:skystream/common/search/search_history.dart';
import 'package:skystream/common/search/search_choice.dart';
import 'package:skystream/common/search/search_summary.dart';
import 'package:skystream/common/widgets/plain_message.dart';
import 'package:skystream/common/widgets/route_note.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/browse/browse.dart' show GridPage;
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/application/search_view_state.dart';
import 'package:skystream/features/search/presentation/search_panel.dart'
    show SearchPanel;
import 'package:skystream/features/search/presentation/search_one_view.dart'
    show SearchOneView;
import 'package:skystream/features/search/presentation/search_results_view.dart'
    show SearchResultsView;
import 'package:skystream/features/search/presentation/search_section_view.dart'
    show SearchSectionView, searchSectionGroup;
import 'package:skystream/features/search/presentation/search_status.dart'
    show searchStatusOf;
import 'package:skystream/features/search/search.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/grid_fakes.dart' show FakeGridSource;
import '../../support/pump_router_app.dart';
import '../../support/search_fakes.dart';
import '../home/support/home_screen_fakes.dart'
    show homePhoneFacts, tvLowFacts, tvMidFacts;
import 'support/held_search.dart';

/// Lanes wide enough that every search of a case runs at once.
const _wide = LaneLimits(js: 16, cloudstream: 16, http: 16);

/// The app's English strings, which every case but the locale's shows.
final _en = lookupAppLocalizations(const Locale('en'));

/// Ten made-up SkyStream providers, one section each, named for trees, A to
/// J: the return's place cases (Ruling 3G-122), as the final review's probe
/// had them.
final _ten = [
  for (final name in [
    'ash',
    'bay',
    'cork',
    'date',
    'elder',
    'fig',
    'gum',
    'hazel',
    'ilex',
    'juniper',
  ])
    skyEntry('com.$name', name: name),
];

/// Six made-up SkyStream providers, one section each.
final _six = [
  for (final name in ['alder', 'birch', 'cedar', 'dogwood', 'elm', 'fir'])
    skyEntry('com.$name', name: name),
];

/// The search history as a recording, in memory: [entries] are its recents,
/// newest first, and [added] each query added, trimmed, in order.
final class _Log {
  _Log([List<String> entries = const []]) : entries = [...entries];

  final List<String> entries;
  final added = <String>[];
}

/// The search history over a [_Log]: it adds as the store does, and notes
/// each add.
final class _History extends SearchHistory {
  _History(this._log);

  final _Log _log;

  @override
  Stream<List<String>> build() => Stream.value(List.unmodifiable(_log.entries));

  @override
  Future<void> add(String query) async {
    final trimmed = query.trim();
    _log.added.add(trimmed);
    if (trimmed.isEmpty) return;
    _log.entries
      ..removeWhere((entry) => entry.toLowerCase() == trimmed.toLowerCase())
      ..insert(0, trimmed);
    state = AsyncData(List.unmodifiable(_log.entries));
  }

  @override
  Future<void> remove(String query) async {}

  @override
  Future<void> clear() async {}
}

/// What the search's controller was told, in order, by every build of it:
/// each restore's query and each submit's text.
final class _Told {
  final restores = <String>[];
  final submits = <String>[];
}

/// The real controller, which notes each restore and submit in [_told]
/// before it does it.
final class _Spy extends SearchScreenController {
  _Spy(this._told);

  final _Told _told;

  @override
  bool restore(String query) {
    _told.restores.add(query);
    return super.restore(query);
  }

  @override
  void submit(String text) {
    _told.submits.add(text);
    super.submit(text);
  }
}

/// The real controller but for [restore], which it notes as [_Spy] does and
/// answers [ran] with, doing nothing else: the screen's forget at the return
/// then follows that answer, never the view's query (3G-15a's re-review 2).
final class _Answering extends _Spy {
  _Answering(super._told, {required this.ran});

  /// What [restore] answers.
  final bool ran;

  @override
  bool restore(String query) {
    _told.restores.add(query);
    return ran;
  }
}

/// The calls a case's sources and TMDB were asked, as counts: each
/// provider's searches, the Stremio searches, Nuvio's TMDB searches, and the
/// requests TMDB's client sent, a keyed client's among them when the case
/// gives one.
typedef _Calls = ({int searches, int stremio, int tmdb, int requests});

/// The app on its real router at Search, with what a case reads and answers.
final class _Rig {
  _Rig._(this.tester, this.app, this.sources, this.log, this.told, this.tmdb);

  final WidgetTester tester;
  final RouterHarness app;
  final FakeSearchSources sources;
  final _Log log;
  final _Told told;

  /// TMDB's network, which notes every request its client sent: a keyed
  /// client's, when the case gives one, else a client with no key's.
  final ScriptedAdapter tmdb;

  /// The Stremio searches answered and closed.
  final _closed = <FakeStremioSearch>{};

  ProviderContainer get container => app.container;

  /// The calls asked so far.
  _Calls get calls => (
    searches: sources.searches.length,
    stremio: sources.stremio.length,
    tmdb: sources.tmdb.length,
    requests: tmdb.calls.length,
  );

  /// Submits [query] as the field does off a TV: typed, then the keyboard's
  /// search key.
  Future<void> submit(String query) async {
    await tester.enterText(_field, query);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
  }

  /// Submits [query] as a TV does, focus on the field: its text set as an
  /// entry sets it, then OK on the field, which opens the system entry's
  /// panel with that text, and the keyboard's search action there, which
  /// confirms it. The panel goes, focus comes back to the field, and the
  /// field submits the text. 3G's helper pressed on past the field's × to
  /// the search button, which a TV's bar no longer has (plan 3T, Ruling
  /// 3T-7).
  Future<void> submitOnTv(String query) async {
    expectFocus('search-field');
    _editable(tester).controller.text = query;
    await tester.pump();
    await press(tester, 'O');
    expectFocus('ime.field');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    // The panel's exit: `NfMotion.exit`, 120 ms at most.
    await tester.pump(const Duration(milliseconds: 150));
    expect(findStop('ime.field', skipOffstage: false), findsNothing);
    expectFocus('search-field');
  }

  /// Answers every search of [query] still unanswered, each with [count]
  /// titles named for the query, their place and the provider; each Stremio
  /// search with a catalog for each of its add-ons, then closes it; Nuvio's
  /// TMDB searches as the providers'. Then lets the answers land.
  Future<void> answer(String query, {int count = 10}) async {
    for (final search in sources.searches) {
      if (search.answered || search.query != query) continue;
      search.answer([
        for (var n = 0; n < count; n++) '$query $n ${search.provider.name}',
      ]);
    }
    for (final search in sources.stremio) {
      if (search.query != query || !_closed.add(search)) continue;
      for (final addon in search.addons) {
        search.batch(addon, [for (var n = 0; n < count; n++) '$query $n x']);
      }
      unawaited(search.close());
    }
    for (final search in sources.tmdb) {
      if (search.answered || search.query != query) continue;
      search.answer([for (var n = 0; n < count; n++) '$query $n tmdb']);
    }
    await tester.pump();
    await tester.pump();
  }

  /// Goes to the tab [destination], as the app's navigator does, and lets it
  /// settle.
  Future<void> goTab(AppDestination destination) async {
    container.read(appNavigatorProvider).goTab(destination);
    await tester.pumpAndSettle();
  }

  /// Goes back to Search's tab, frame by frame, until a frame has drawn the
  /// screen, then draws one frame more: the frame after the return. What
  /// each frame drew is in [notes].
  Future<void> comeBack(_FrameNotes notes) async {
    container.read(appNavigatorProvider).goTab(AppDestination.search);
    for (var frame = 0; frame < 6 && notes.shown.isEmpty; frame++) {
      await tester.pump();
    }
    expect(notes.shown, isNotEmpty, reason: 'Search shows again');
    await tester.pump();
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

/// Pumps the app on its real router at Search, laid out like [preset] and in
/// [locale] when one is given, over fake sources, a view of [providers], or
/// the [views] a case gives, the history's recording with [recents], TMDB's
/// client with no key, or the [keyed] one a case gives, so a suggestion's
/// request would be sent and counted, lanes of [limits], a device of
/// [facts], a phone's unless the case gives a TV's, the host checks [checks]
/// where the case gives them, and the real
/// controller, spied, or the [controller] a case makes. A section's View all
/// opens a grid whose pages wait. With [held] the results are those the case
/// gives ([_hold]).
Future<_Rig> _start(
  WidgetTester tester, {
  required List<SearchableProvider> providers,
  Stream<SearchableProviders>? views,
  List<String> recents = const [],
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  LaneLimits limits = _wide,
  DeviceFacts facts = homePhoneFacts,
  FakeSearchHostChecks? checks,
  ValueListenable<Locale>? locale,
  KeyedTmdb? keyed,
  _Spy Function(_Told told)? controller,
  bool held = false,
}) async {
  final sources = FakeSearchSources();
  final log = _Log(recents);
  final told = _Told();
  final keyless = KeylessTmdb();
  final app = await pumpRouterApp(
    tester,
    preset: preset,
    location: '/search',
    locale: locale,
    overrides: [
      ...searchOverrides(
        sources: sources,
        views: views ?? Stream.value(viewOf(providers)),
        limits: limits,
        facts: facts,
      ),
      if (checks != null) hostChecksProvider.overrideWithValue(checks),
      searchHistoryProvider.overrideWith(() => _History(log)),
      if (keyed == null) keyless.override else keyed.override,
      searchScreenControllerProvider.overrideWith(
        () => controller?.call(told) ?? _Spy(told),
      ),
      gridSourceProvider.overrideWith((ref, target) => FakeGridSource()),
      if (held) heldSearch,
    ],
  );
  return _Rig._(
    tester,
    app,
    sources,
    log,
    told,
    keyed?.adapter ?? keyless.adapter,
  );
}

/// The bar's field: its editable text.
final Finder _field = find.descendant(
  of: findStop('search-field'),
  matching: find.byType(EditableText),
);

EditableText _editable(WidgetTester tester) =>
    tester.widget<EditableText>(_field);

/// The card titled [title].
Finder _card(String title) => find.widgetWithText(NfPosterCard, title);

/// The recents the panel shows, top to bottom: the labels of its rows whose
/// stops start `search-panel.recent.`.
List<String> _recents(WidgetTester tester) => [
  for (final row in tester.widgetList<NfMenuRow>(
    find.descendant(
      of: find.byType(SearchPanel),
      matching: find.byType(NfMenuRow),
    ),
  ))
    if (row.stopId?.startsWith('search-panel.recent.') ?? false) row.label,
];

/// [entry]'s section, built onstage or off.
Finder _section(SearchableProvider entry) => find.byWidgetPredicate(
  (widget) =>
      widget is SearchSectionView && widget.section.provider.id == entry.id,
  skipOffstage: false,
);

/// The scrollables in [entry]'s section, its rail's first, built onstage or
/// off: none while the section is not built, or searches.
Finder _rail(SearchableProvider entry) => find.descendant(
  of: _section(entry),
  matching: find.byType(Scrollable, skipOffstage: false),
  skipOffstage: false,
);

/// The scroll position of [entry]'s rail, built onstage or off.
ScrollPosition _railOf(WidgetTester tester, SearchableProvider entry) =>
    tester.state<ScrollableState>(_rail(entry).first).position;

/// The scroll position of the results' list, built onstage or off, or null
/// while there is none.
ScrollPosition? _listOf(WidgetTester tester) =>
    _positionIn(tester, 'search-sections');

/// The scroll position of the one chosen provider's grid, or null while there
/// is none.
ScrollPosition? _oneOf(WidgetTester tester) =>
    _positionIn(tester, 'search-one-results');

/// The scroll position of the results keyed [key], built onstage or off, or
/// null while there are none.
ScrollPosition? _positionIn(WidgetTester tester, String key) {
  final list = find.descendant(
    of: find.byKey(ValueKey<String>(key), skipOffstage: false),
    matching: find.byType(Scrollable, skipOffstage: false),
    skipOffstage: false,
  );
  if (list.evaluate().isEmpty) return null;
  return tester.state<ScrollableState>(list.first).position;
}

/// The view state as it stands, read while Search shows: read while it is
/// away, it would build the controller.
SearchViewState _state(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(SearchScreen)),
  listen: false,
).read(searchScreenControllerProvider);

/// Narrows the query to [entry]'s section alone, or widens it to every
/// provider for null, as the picker does: the controller's scope.
void _narrow(_Rig rig, SearchableProvider? entry) => rig.container
    .read(searchScreenControllerProvider.notifier)
    .chooseProvider(entry);

/// Puts focus on the bar's field, wherever it was, as a person moving up to
/// it would.
Future<void> _toField(WidgetTester tester) async {
  final field = tester.element(_field);
  FocusEngine.of(field)
      .focusStop(FocusMemory.routeKeyOf(field), 'search-field');
  await tester.pumpAndSettle();
  expectFocus('search-field');
}

/// Puts focus on the stop [stop] of Search's route, as a move that lands on
/// it does.
Future<void> _focusOn(WidgetTester tester, String stop) async {
  final field = tester.element(_field);
  expect(
    FocusEngine.of(field).focusStop(FocusMemory.routeKeyOf(field), stop),
    isTrue,
    reason: stop,
  );
  await tester.pumpAndSettle();
  expectFocus(stop);
}

/// Puts focus on the bar's one pill, with providers of one sort alone: the
/// provider pill. Down from a pill is the results' entry, as Down from the
/// field was before plan 3T: the letter grid now lies under a TV's field
/// (Ruling 3T-2), and the field's Down enters it (Ruling 3T-8).
Future<void> _toPill(WidgetTester tester) =>
    _focusOn(tester, 'search-provider');

/// The label the bar's pill at the stop [stop] draws, or null while it draws
/// none.
String? _labelOf(String stop) {
  final labels = find
      .descendant(of: findStop(stop), matching: find.byType(Text))
      .evaluate();
  return labels.isEmpty ? null : (labels.single.widget as Text).data;
}

/// The stop the screen's InitialFocus names: on a TV the stop the route's
/// entry lands on (Ruling 3T-8), as the screen decided it at its build.
String _initialStop(WidgetTester tester) => tester
    .widget<InitialFocus>(
      find
          .descendant(
            of: find.byType(SearchScreen),
            matching: find.byType(InitialFocus),
          )
          .first,
    )
    .stopId;

/// Whether [text] shows on Search's screen.
bool _shows(String text) => find
    .descendant(of: find.byType(SearchScreen), matching: find.text(text))
    .evaluate()
    .isNotEmpty;

/// What a frame drew of Search, read once it was done: whether it drew the
/// screen, its results, the list's offset, the still searching line, the
/// idle body's title, the panel, the field's text, the provider pill's label,
/// null while it isn't drawn, and the offsets of the rails
/// a case watches, by their provider's id, null for one not built.
typedef _Drawn = ({
  bool screen,
  bool results,
  double? list,
  bool loading,
  bool idle,
  bool panel,
  String? field,
  String? provider,
  Map<String, double?> rails,
});

_Drawn _drawnNow(WidgetTester tester, List<SearchableProvider> rails) {
  final field = _field.evaluate();
  return (
    screen: find.byType(SearchScreen).evaluate().isNotEmpty,
    results:
        find.byType(SearchResultsView).evaluate().isNotEmpty ||
        find.byType(SearchOneView).evaluate().isNotEmpty,
    list: (_listOf(tester) ?? _oneOf(tester))?.pixels,
    loading: _shows(_en.loading) || _shows(_en.searchOneSearching),
    idle: _shows(_en.searchIdleTitle),
    panel: find.byType(SearchPanel).evaluate().isNotEmpty,
    field: field.isEmpty
        ? null
        : (field.first.widget as EditableText).controller.text,
    provider: _labelOf('search-provider'),
    rails: {
      for (final entry in rails)
        entry.id: _rail(entry).evaluate().isEmpty
            ? null
            : _railOf(tester, entry).pixels,
    },
  );
}

/// What each frame draws, from the next frame on, noted once it is done and
/// before any look a widget asks for after it, until the case ends or
/// [stop] is called.
final class _FrameNotes {
  _FrameNotes(this.tester, {this.rails = const []}) {
    addTearDown(stop);
    _next();
  }

  final WidgetTester tester;

  /// The providers whose rails' offsets are noted.
  final List<SearchableProvider> rails;

  final drawn = <_Drawn>[];
  var _noting = true;

  void stop() => _noting = false;

  void _next() => tester.binding.addPostFrameCallback((_) {
    if (!_noting) return;
    drawn.add(_drawnNow(tester, rails));
    _next();
  });

  /// The frames that drew the screen.
  List<_Drawn> get shown => [
    for (final frame in drawn)
      if (frame.screen) frame,
  ];
}

/// The builds of Search's screen, its list, its sections and its route
/// note, as the framework builds each element (`debugOnRebuildDirtyWidget`),
/// counted from the probe's making to the case's end: the probe is the
/// test's, and lib has none (Ruling 3E-58).
final class _Builds {
  _Builds() {
    final before = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = (element, builtOnce) {
      before?.call(element, builtOnce);
      switch (element.widget) {
        case SearchScreen():
          screen++;
        case SearchResultsView():
          list++;
        case SearchSectionView():
          sections++;
        case RouteNote()
            when element.findAncestorWidgetOfExactType<SearchScreen>() != null:
          note++;
      }
    };
    addTearDown(() => debugOnRebuildDirtyWidget = before);
  }

  int screen = 0;
  int list = 0;
  int sections = 0;
  int note = 0;

  /// The counts so far.
  ({int screen, int list, int sections, int note}) get counts =>
      (screen: screen, list: list, sections: sections, note: note);
}

/// A device a case runs on: its form factor, and its facts, which a TV's
/// class is read from (`DeviceFacts.isTvLow`, lever 1).
typedef _Device = ({FormFactorPreset preset, DeviceFacts facts});

/// The devices a case runs on, one run each: each named by its form factor,
/// a TV by its class.
final class _Devices extends ValueVariant<_Device> {
  _Devices(super.values);

  @override
  String describeValue(_Device value) => switch (value) {
    (preset: FormFactorPreset.tv, facts: tvLowFacts) => 'TV-low',
    (preset: FormFactorPreset.tv, facts: _) => 'a 4 GB TV',
    (:final preset, facts: _) => preset.name,
  };
}

/// A TV of each class (Ruling 3G-20): TV-low, whose list builds nothing past
/// its view (lever 1), and a 4 GB TV, which keeps a section past each edge.
/// Every TV case runs on both.
final _tvs = _Devices({
  (preset: FormFactorPreset.tv, facts: tvLowFacts),
  (preset: FormFactorPreset.tv, facts: tvMidFacts),
});

/// The devices the panel's case runs on: a phone, a tablet, a desktop, and a
/// TV of each class.
final _panelPresets = _Devices({
  (preset: FormFactorPreset.phonePortrait, facts: homePhoneFacts),
  (preset: FormFactorPreset.tabletPortrait, facts: homePhoneFacts),
  (preset: FormFactorPreset.desktop, facts: homePhoneFacts),
  (preset: FormFactorPreset.tv, facts: tvLowFacts),
  (preset: FormFactorPreset.tv, facts: tvMidFacts),
});

/// The list's offset as each frame of the return painted it, from the next
/// frame on, read once the frame is laid out and painted: a persistent frame
/// callback registered after the renderer's. A frame with no list notes
/// nothing. It stops at [stop], and at the case's end.
final class _Painted {
  _Painted(WidgetTester tester) {
    addTearDown(stop);
    tester.binding.addPersistentFrameCallback((_) {
      if (!_noting) return;
      final list = _listOf(tester);
      if (list != null && list.hasPixels) offsets.add(list.pixels);
    });
  }

  /// The offsets painted, a frame each.
  final offsets = <double>[];

  var _noting = true;

  /// Stops noting.
  void stop() => _noting = false;
}

/// The slot of [entry]'s section in the list, built onstage or off: the
/// section with the gap after it, whatever the section shows.
Finder _slotOf(SearchableProvider entry) => find.byWidgetPredicate(
  (widget) => widget is Padding && widget.key == ValueKey<String>(entry.id),
  description: 'the slot of ${entry.name}',
  skipOffstage: false,
);

/// The top of [entry]'s section on the screen: its slot's.
double _topOf(WidgetTester tester, SearchableProvider entry) =>
    tester.getRect(_slotOf(entry)).top;

/// The top of the results' list's view on the screen.
double _viewTop(WidgetTester tester) =>
    tester.getRect(find.byKey(const ValueKey<String>('search-sections'))).top;

/// Answers each search of [entries] with ten titles, `nimbus <n> <name>`.
void _answerEach(_Rig rig, Iterable<SearchableProvider> entries) {
  for (final entry in entries) {
    rig.sources.searchOf(entry).answer([
      for (var n = 0; n < 10; n++) 'nimbus $n ${entry.name}',
    ]);
  }
}

/// Gives [rig]'s holder a query's sections for [entries], with ten titles each,
/// landed in their order, but for those whose places [again] has, which run
/// again where they stand, those whose places [few] has, which found two, and
/// those whose places [none] has, which found nothing and show in their chips
/// alone.
///
/// Only one that landed can stand above another that did and have no titles
/// (plan 3I, decision 6): an add-on's whose search was cut short and runs
/// again.
void _hold(
  _Rig rig,
  List<SearchableProvider> entries, {
  Set<int> again = const {},
  Set<int> few = const {},
  Set<int> none = const {},
}) => rig.container
    .read(heldSearchState.notifier)
    .give(
      heldQuery(
        landedSections(
          entries,
          again: again,
          changed: {
            for (final place in few)
              entries[place]: heldSection(
                entries[place],
                SearchSectionStatus.results,
                hits: 2,
                landed: place + 1,
              ),
            for (final place in none)
              entries[place]: heldSection(
                entries[place],
                SearchSectionStatus.none,
              ),
          },
          hits: 10,
        ),
      ),
    );

/// Presses [keys] one at a time as a remote does, each let settle, so a
/// reveal that glides lands before the next.
Future<void> _settledPresses(WidgetTester tester, String keys) async {
  for (final move in keys.split('')) {
    await press(tester, move);
    await tester.pumpAndSettle();
  }
}

/// Goes to Home and back, [away] done while Search is away: the sections of
/// [collapse] answer none there, and collapse to their chips. Then lets the
/// return settle. Gives the list's offset as each frame of the return painted
/// it ([_Painted]).
Future<List<double>> _awayAndBack(
  _Rig rig, {
  List<SearchableProvider> collapse = const [],
  void Function()? away,
}) async {
  final tester = rig.tester;
  await rig.goTab(AppDestination.home);
  for (final entry in collapse) {
    rig.sources.searchOf(entry).answer(const []);
  }
  away?.call();
  await tester.pump();
  final painted = _Painted(tester);
  rig.container.read(appNavigatorProvider).goTab(AppDestination.search);
  await tester.pumpAndSettle();
  painted.stop();
  return painted.offsets;
}

void main() {
  testWidgets('a tab to Home and back rebuilds Search from the kept sections '
      'with no request', (tester) async {
    final a = skyEntry('com.alder', name: 'Alder');
    final b = skyEntry('com.birch', name: 'Birch');
    final x = addonEntry('cedar.example');
    // A keyed TMDB, so a suggestion's request at the return would be sent,
    // and counted.
    final keyed = KeyedTmdb();
    final rig = await _start(
      tester,
      providers: [a, b, x, nuvioEntry],
      keyed: keyed,
    );
    await rig.submit('nimbus');
    // The two plugins answer first, so their sections are the first shown
    // (plan 3I, decision 6).
    _answerEach(rig, [a, b]);
    await tester.pump();
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    // The typed text's suggestion is asked, past its wait, before the leave.
    await tester.pump(kSearchSuggestionDelay * 2);
    expect(keyed.asked, ['nimbus'], reason: "the typed text's suggestion");
    expect(_card('nimbus 0 Alder'), findsOneWidget);
    expect(_card('nimbus 0 Birch'), findsOneWidget);
    expect(rig.calls.stremio, 1, reason: "the add-on's search");
    expect(rig.calls.tmdb, 1, reason: "Nuvio's section, through TMDB");
    final generation = _state(tester).generation;
    final asked = rig.calls;

    await rig.goTab(AppDestination.home);
    expect(find.byType(SearchScreen, skipOffstage: false), findsNothing);
    expect(rig.calls, asked);
    final notes = _FrameNotes(tester);
    await rig.comeBack(notes);
    final first = notes.shown.first;
    expect(first.results, isTrue, reason: 'its first frame draws the results');
    expect(first.loading, isFalse);
    expect(first.idle, isFalse);
    expect(first.field, 'nimbus');
    expect(
      rig.calls,
      asked,
      reason: 'no request from the leave to the frame after the return',
    );
    await tester.pumpAndSettle();
    expect(rig.calls, asked, reason: 'nor after it');
    // Past the wait a suggestion's request would be sent after.
    await tester.pump(kSearchSuggestionDelay * 2);
    expect(rig.calls, asked, reason: 'nor once a suggestion would be asked');
    expect(keyed.asked, ['nimbus'], reason: 'no TMDB request at the return');
    expect(_state(tester).generation, generation, reason: 'no new run');
    expect(_card('nimbus 0 Alder'), findsOneWidget);
    expect(_card('nimbus 0 Birch'), findsOneWidget);
    expect(rig.log.added, ['nimbus'], reason: 'the submit alone wrote it');
    expect(rig.told.submits, ['nimbus']);
  });

  testWidgets('the list comes back at its offset, each rail at its own', (
    tester,
  ) async {
    final rig = await _start(tester, providers: _six);
    await rig.submit('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    _listOf(tester)!.jumpTo(640);
    await tester.pump();
    // Rails in view at that offset: two scrolled, one left at its start.
    final watched = [_six[1], _six[2], _six[3]];
    _railOf(tester, _six[2]).jumpTo(150);
    _railOf(tester, _six[3]).jumpTo(300);
    await tester.pumpAndSettle();
    final kept = {
      for (final entry in watched) entry.id: _railOf(tester, entry).pixels,
    };
    expect(kept, {_six[1].id: 0, _six[2].id: 150, _six[3].id: 300});
    final asked = rig.calls;

    await rig.goTab(AppDestination.home);
    final notes = _FrameNotes(tester, rails: watched);
    await rig.comeBack(notes);
    final first = notes.shown.first;
    expect(first.list, 640, reason: 'the first frame draws the kept offset');
    expect(first.rails, kept, reason: 'and each rail at its own');
    await tester.pumpAndSettle();
    for (final (frame, drawn) in notes.shown.indexed) {
      expect(drawn.list, 640, reason: 'frame $frame');
      expect(drawn.rails, kept, reason: 'frame $frame');
    }
    expect(_listOf(tester)!.pixels, 640);
    expect(rig.calls, asked, reason: 'nothing asked');

    // A second visit keeps what the first came back with.
    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expect(_listOf(tester)!.pixels, 640);
    for (final entry in watched) {
      expect(_railOf(tester, entry).pixels, kept[entry.id]);
    }
  });

  testWidgets('a list kept past where its sections now end comes back at '
      'their end, drawn nowhere else', (tester) async {
    final rig = await _start(tester, providers: _six);
    await rig.submit('nimbus');
    // The last two still search as Search goes.
    for (final entry in _six.take(4)) {
      rig.sources.searchOf(entry).answer([
        for (var n = 0; n < 10; n++) 'nimbus $n ${entry.name}',
      ]);
    }
    await tester.pumpAndSettle();
    final list = _listOf(tester)!;
    list.jumpTo(list.maxScrollExtent);
    await tester.pumpAndSettle();
    final kept = _listOf(tester)!.pixels;
    expect(kept, greaterThan(0));

    await rig.goTab(AppDestination.home);
    // Away, both answer none, and collapse to their chips: the sections now
    // end above the kept offset.
    rig.sources.searchOf(_six[4]).answer(const []);
    rig.sources.searchOf(_six[5]).answer(const []);
    await tester.pump();
    final notes = _FrameNotes(tester);
    await rig.comeBack(notes);
    await tester.pumpAndSettle();
    final end = _listOf(tester)!.maxScrollExtent;
    expect(end, lessThan(kept), reason: 'the sections end higher now');
    for (final (frame, drawn) in notes.shown.indexed) {
      expect(drawn.list, end, reason: 'frame $frame draws the end');
    }
    expect(_listOf(tester)!.pixels, end);
  });

  testWidgets('a new query starts the list at its top; one provider chosen '
      'shows its titles from the top, and with all again the list and its '
      'rails stand where they stood', (tester) async {
    final rig = await _start(tester, providers: _six);
    await rig.submit('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    _listOf(tester)!.jumpTo(640);
    await tester.pump();
    _railOf(tester, _six[2]).jumpTo(150);
    await tester.pumpAndSettle();
    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expect(_listOf(tester)!.pixels, 640, reason: 'the return kept it');
    expect(_railOf(tester, _six[2]).pixels, 150);

    // A new query: its list at its top, its rails at their start.
    await rig.submit('quartz');
    await rig.answer('quartz');
    await tester.pumpAndSettle();
    expect(_card('quartz 0 alder'), findsOneWidget);
    expect(_listOf(tester)!.pixels, 0, reason: 'a new query');
    for (final entry in _six) {
      if (_rail(entry).evaluate().isEmpty) continue;
      expect(_railOf(tester, entry).pixels, 0, reason: entry.name);
    }

    // One provider, and all again.
    _listOf(tester)!.jumpTo(320);
    await tester.pump();
    final scrolled = _six.firstWhere(
      (entry) => _section(entry).evaluate().isNotEmpty,
    );
    _railOf(tester, scrolled).jumpTo(150);
    await tester.pumpAndSettle();
    final controller = rig.container.read(
      searchScreenControllerProvider.notifier,
    );
    controller.chooseProvider(scrolled);
    await tester.pumpAndSettle();
    expect(_listOf(tester), isNull, reason: 'one: no list of sections');
    expect(_oneOf(tester)!.pixels, 0, reason: 'one');
    controller.chooseProvider(null);
    await tester.pumpAndSettle();
    expect(_listOf(tester)!.pixels, 320, reason: 'all');
    expect(_railOf(tester, scrolled).pixels, 150, reason: 'all');
  });

  testWidgets("one provider's titles come back at their own offset, the "
      'sections of all at theirs', (tester) async {
    final rig = await _start(tester, providers: _six);
    await rig.submit('nimbus');
    await rig.answer('nimbus', count: 20);
    await tester.pumpAndSettle();
    _listOf(tester)!.jumpTo(640);
    await tester.pumpAndSettle();
    _narrow(rig, _six[2]);
    await tester.pumpAndSettle();
    _oneOf(tester)!.jumpTo(400);
    await tester.pumpAndSettle();
    final asked = rig.calls;

    await rig.goTab(AppDestination.home);
    final notes = _FrameNotes(tester);
    await rig.comeBack(notes);
    await tester.pumpAndSettle();
    notes.stop();
    for (final (frame, drawn) in notes.shown.indexed) {
      expect(drawn.results, isTrue, reason: 'frame $frame');
      expect(drawn.list, 400, reason: 'frame $frame');
    }
    expect(_oneOf(tester)!.pixels, 400);

    _narrow(rig, null);
    await tester.pumpAndSettle();
    expect(_listOf(tester)!.pixels, 640, reason: 'the sections, after it');
    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expect(_listOf(tester)!.pixels, 640);
    expect(rig.calls, asked, reason: 'nothing asked');
  });

  testWidgets("on a TV focus comes back to the card of one provider's titles "
      'it was left on; if the card went, to the last', (tester) async {
    final rig = await _start(
      tester,
      providers: _six,
      preset: FormFactorPreset.tv,
      facts: _tvs.currentValue!.facts,
    );
    await rig.submitOnTv('nimbus');
    await rig.answer('nimbus', count: 20);
    await tester.pumpAndSettle();
    _narrow(rig, _six[2]);
    await tester.pumpAndSettle();
    await _toPill(tester);
    await _settledPresses(tester, 'DDDDR');
    const card = 'search-one.13';
    expectFocus(card);
    final offset = _oneOf(tester)!.pixels;
    expect(offset, greaterThan(0), reason: 'row 4 lies below the top');
    final asked = rig.calls;

    await rig.goTab(AppDestination.home);
    final notes = _FrameNotes(tester);
    await rig.comeBack(notes);
    await tester.pumpAndSettle();
    notes.stop();
    expectFocus(card);
    for (final (frame, drawn) in notes.shown.indexed) {
      expect(drawn.list, offset, reason: 'frame $frame');
    }
    expect(rig.calls, asked, reason: 'nothing asked');

    // The memory names a card past the ones there are now.
    final field = tester.element(_field);
    FocusMemory.of(field)
        .replaceStop(FocusMemory.routeKeyOf(field), card, 'search-one.35');
    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expectFocus('search-one.19');
  }, variant: _tvs);

  testWidgets('on a TV focus comes back to the remembered card; if the card '
      "went, the card now at its place, else its section's first", (
    tester,
  ) async {
    final rig = await _start(
      tester,
      providers: _six,
      preset: FormFactorPreset.tv,
      facts: _tvs.currentValue!.facts,
    );
    await rig.submitOnTv('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    final above = 'search-${_six[2].id}';
    final card = 'search-${_six[3].id}';
    // The rail above is left on its sixth card, the route's memory of it.
    // Into the results from the bar's pill (Rulings 3T-2 and 3T-8).
    await _toPill(tester);
    await press(tester, 'DDD');
    expectFocus('$above.0');
    await press(tester, 'RRRRR');
    expectFocus('$above.5');
    await press(tester, 'D');
    expectFocus('$card.0');
    await press(tester, 'RRR');
    await tester.pumpAndSettle();
    expectFocus('$card.3');
    final offset = _listOf(tester)!.pixels;
    expect(offset, greaterThan(0), reason: "the section lies below the top");
    final rail = _railOf(tester, _six[3]).pixels;
    final routeKey = FocusMemory.routeKeyOf(tester.element(_field));
    final memory = FocusMemory.of(tester.element(_field));
    final asked = rig.calls;

    await rig.goTab(AppDestination.home);
    final notes = _FrameNotes(tester, rails: [_six[3]]);
    await rig.comeBack(notes);
    await tester.pumpAndSettle();
    expectFocus('$card.3');
    expect(notes.shown.first.list, offset, reason: 'built at its offset');
    expect(notes.shown.first.rails[_six[3].id], rail);
    for (final (frame, drawn) in notes.shown.indexed) {
      expect(drawn.list, offset, reason: 'frame $frame');
    }
    expect(rig.calls, asked, reason: 'nothing asked');
    notes.stop();
    // The route's memory held: the rail above is entered on its card.
    await press(tester, 'U');
    expectFocus('$above.5');
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expectFocus('$card.3');

    // The card went: the section holds fewer cards than its place now, as
    // the memory says while Search is away. Its section's first takes focus.
    await rig.goTab(AppDestination.home);
    memory.replaceStop(routeKey, '$card.3', '$card.15');
    await rig.goTab(AppDestination.search);
    expectFocus('$card.0');
    expect(_listOf(tester)!.pixels, offset);
  }, variant: _tvs);

  testWidgets('on a TV the return after a drop enters the new run fresh: its '
      'rails on their first card', (tester) async {
    final a = skyEntry('com.alder', name: 'Alder');
    final b = skyEntry('com.birch', name: 'Birch');
    final rig = await _start(
      tester,
      providers: [a, b],
      preset: FormFactorPreset.tv,
      facts: _tvs.currentValue!.facts,
    );
    await rig.submitOnTv('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    // Into the results from the bar's pill, here and after the return
    // (Rulings 3T-2 and 3T-8).
    await _toPill(tester);
    await press(tester, 'D');
    await press(tester, 'RRR');
    await tester.pumpAndSettle();
    expectFocus('search-${a.id}.3');

    await rig.goTab(AppDestination.home);
    rig.warn();
    await tester.pump();
    await rig.goTab(AppDestination.search);
    expect(rig.told.restores, ['nimbus']);
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    expectFocus('search-field');
    await _toPill(tester);
    await press(tester, 'D');
    expectFocus('search-${a.id}.0');
  }, variant: _tvs);

  // 3G-15a's re-review 2, one source: the return's forget follows restore's
  // own answer, never the view's query. The two agree in every state the app
  // reaches, so a controller answering otherwise is what tells them apart.
  testWidgets("on a TV the return forgets the route's focus memory on "
      "restore's own answer, not the view's query", (tester) async {
    final a = skyEntry('com.alder', name: 'Alder');
    final b = skyEntry('com.birch', name: 'Birch');
    final rig = await _start(
      tester,
      providers: [a, b],
      preset: FormFactorPreset.tv,
      facts: _tvs.currentValue!.facts,
      controller: (told) => _Answering(told, ran: true),
    );
    await rig.submitOnTv('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    // The first rail is left on its fourth card, the route's memory of it,
    // and focus goes on to the second. Into the results from the bar's pill
    // (Rulings 3T-2 and 3T-8).
    await _toPill(tester);
    await press(tester, 'D');
    await press(tester, 'RRR');
    expectFocus('search-${a.id}.3');
    await press(tester, 'D');
    await tester.pumpAndSettle();
    final routeKey = FocusMemory.routeKeyOf(tester.element(_field));
    final memory = FocusMemory.of(tester.element(_field));
    final first = searchSectionGroup(a.id);
    expect(memory.lastStop(routeKey, first), 'search-${a.id}.3');

    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expect(rig.told.restores, ['nimbus'], reason: 'the handover, once');
    expect(_state(tester).query, 'nimbus', reason: 'the view holds a query');
    expect(
      memory.lastStop(routeKey, first),
      isNull,
      reason: 'restore answered that it ran: the memory is forgotten',
    );
  }, variant: _tvs);

  testWidgets("on a TV, a drop under a covering page enters the pop's run "
      'fresh: its rails on their first card', (tester) async {
    final a = skyEntry('com.alder', name: 'Alder');
    final b = skyEntry('com.birch', name: 'Birch');
    final rig = await _start(
      tester,
      providers: [a, b],
      preset: FormFactorPreset.tv,
      facts: _tvs.currentValue!.facts,
    );
    await rig.submitOnTv('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    // Into the results from the bar's pill (Rulings 3T-2 and 3T-8).
    await _toPill(tester);
    await press(tester, 'D');
    await press(tester, 'RRR');
    await tester.pumpAndSettle();
    expectFocus('search-${a.id}.3');
    // A title over the shell, from the card: the route's memory names it.
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(rig.app.location, '/title');
    final asked = rig.calls;

    rig.warn();
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(rig.app.location, '/search');
    expect(
      rig.calls.searches,
      asked.searches + 2,
      reason: "the controller's owed run, at the pop",
    );
    expect(rig.told.restores, isEmpty, reason: 'the screen stayed built');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    // Wherever the old card's going left focus, the rail is entered from the
    // bar above it, from its pill (Rulings 3T-2 and 3T-8).
    await _toPill(tester);
    await press(tester, 'D');
    expectFocus('search-${a.id}.0');
  }, variant: _tvs);

  testWidgets('on a TV, a query run again under a covering page, then a '
      "second tab return before the pop, enters the pop's run fresh", (
    tester,
  ) async {
    final a = skyEntry('com.alder', name: 'Alder');
    final b = skyEntry('com.birch', name: 'Birch');
    final rig = await _start(
      tester,
      providers: [a, b],
      preset: FormFactorPreset.tv,
      facts: _tvs.currentValue!.facts,
    );
    await rig.submitOnTv('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    // Into the results from the bar's pill, here and after each pop
    // (Rulings 3T-2 and 3T-8).
    await _toPill(tester);
    await press(tester, 'D');
    expectFocus('search-${a.id}.0');

    // From card 3, the section's View all, a grid pushed in Search's tab;
    // away, a critical warning; [returns] returns under the grid, where the
    // kept query runs again through restore, paused; then the pop.
    Future<void> round(int returns) async {
      await press(tester, 'RRR');
      await tester.pumpAndSettle();
      expectFocus('search-${a.id}.3');
      unawaited(
        rig.container
            .read(searchScreenControllerProvider.notifier)
            .viewAll(a.id),
      );
      await tester.pumpAndSettle();
      expect(find.byType(GridPage), findsOneWidget);
      final restores = rig.told.restores.length;

      await rig.goTab(AppDestination.home);
      rig.warn();
      await tester.pump();
      for (var n = 0; n < returns; n++) {
        if (n > 0) await rig.goTab(AppDestination.home);
        await rig.goTab(AppDestination.search);
        expect(find.byType(GridPage), findsOneWidget, reason: 'return $n');
      }
      expect(
        rig.told.restores.skip(restores),
        List.filled(returns, 'nimbus'),
        reason: 'handed at each return',
      );
      final asked = rig.calls.searches;
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(GridPage), findsNothing);
      expect(
        rig.calls.searches,
        asked + 2,
        reason: 'the kept query, once, at the pop',
      );
      await rig.answer('nimbus');
      await tester.pumpAndSettle();
      // Wherever the old card's going left focus, the rail is entered from
      // the bar above it: on its first card, the old run's card forgotten.
      await _toPill(tester);
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expectFocus('search-${a.id}.0');
    }

    // One return: the screen that handed restore the query builds its run at
    // the pop.
    await round(1);
    // Two: that screen goes unbuilt, and the next finds the run held.
    await round(2);
    expect(rig.log.added, ['nimbus'], reason: 'no history added');
  }, variant: _tvs);

  testWidgets("on a TV, a scope change keeps the rails' remembered cards", (
    tester,
  ) async {
    final a = skyEntry('com.alder', name: 'Alder');
    final b = skyEntry('com.birch', name: 'Birch');
    final rig = await _start(
      tester,
      providers: [a, b],
      preset: FormFactorPreset.tv,
      facts: _tvs.currentValue!.facts,
    );
    await rig.submitOnTv('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    // Into the results from the bar's pill, each time: since plan 3T the
    // letter grid lies under the field (Ruling 3T-2), whose Down enters it
    // (Ruling 3T-8).
    await _toPill(tester);
    await press(tester, 'D');
    await press(tester, 'RRR');
    await tester.pumpAndSettle();
    expectFocus('search-${a.id}.3');
    final generation = _state(tester).generation;
    await _toField(tester);

    // Narrowed to the first provider: the same run, whose titles stand as a
    // grid with a memory of its own (plan 3I, Task 3I-7c).
    rig.container
        .read(searchScreenControllerProvider.notifier)
        .chooseProvider(a);
    await tester.pumpAndSettle();
    expect(_state(tester).choice, onlyOf(a));
    expect(_state(tester).generation, generation, reason: 'the same run');
    await _toPill(tester);
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expectFocus('search-one.0');

    // Widened to All again: still the same run, and the same memory.
    await _toField(tester);
    rig.container
        .read(searchScreenControllerProvider.notifier)
        .chooseProvider(null);
    await tester.pumpAndSettle();
    expect(_state(tester).choice, const SearchChoice());
    expect(_state(tester).generation, generation, reason: 'the same run');
    await _toPill(tester);
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expectFocus('search-${a.id}.3');
  }, variant: _tvs);

  // A retry runs a section again in the same run: the route's focus memory
  // holds (3G-15a's second re-review). Only the chip's own move, which hands
  // focus to the first card of the first section with hits (Ruling 3G-63),
  // moves what that rail remembers.
  testWidgets("on a TV, a retry keeps the rails' remembered cards", (
    tester,
  ) async {
    final a = skyEntry('com.alder', name: 'Alder');
    final b = skyEntry('com.birch', name: 'Birch');
    final c = skyEntry('com.cedar', name: 'Cedar');
    final rig = await _start(
      tester,
      providers: [a, b, c],
      preset: FormFactorPreset.tv,
      facts: _tvs.currentValue!.facts,
    );
    await rig.submitOnTv('nimbus');
    rig.sources
        .searchOf(b)
        .fail(ExtensionTimedOut(b.plugin, const Duration(seconds: 30)));
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    // Down from the bar's pill goes to b's chip, its Retry, then on to a's
    // rail: the field's Down enters the letter grid (Ruling 3T-8). Each rail
    // is left on a card of its own: a's fourth, c's third.
    await _toPill(tester);
    await _settledPresses(tester, 'D');
    expectFocus('search-chips.${b.id}');
    await _settledPresses(tester, 'DRRR');
    expectFocus('search-${a.id}.3');
    await _settledPresses(tester, 'DRR');
    expectFocus('search-${c.id}.2');
    final generation = _state(tester).generation;
    final asked = rig.sources.searches.length;

    // Up enters a's rail on its card, and goes on to b's chip. Its Retry
    // runs b again, below c's section (plan 3I, decision 6), and hands focus
    // to a's first card.
    await _settledPresses(tester, 'U');
    expectFocus('search-${a.id}.3');
    await _settledPresses(tester, 'U');
    expectFocus('search-chips.${b.id}');
    await _settledPresses(tester, 'O');
    expect(rig.sources.searches.length, asked + 1, reason: "b's retry");
    expectFocus('search-${a.id}.0');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    expect(_state(tester).generation, generation, reason: 'the same run');

    // Down into c's rail, on its card, and on into b's, answered now.
    await _settledPresses(tester, 'D');
    expectFocus('search-${c.id}.2');
    await _settledPresses(tester, 'D');
    expectFocus('search-${b.id}.0');
  }, variant: _tvs);

  // Ruling 3G-122 (the final review's lens B, I3 and its question 6): the
  // list keeps its place by a section, its anchor. As it leaves, the anchor
  // is the section that holds focus; else, on a TV, the section of the card
  // or the View all tile the route remembers (Ruling 3G-131); else none
  // while the view's top lies above the sections, else the first section
  // whose bottom lies below it. At the return the kept offset moves by the
  // anchor's top now less its top as kept, in the list's first build, so the
  // first frame paints it there; on a TV, where that would draw the
  // remembered stop's slot clipped, the list starts where the tab's entry
  // will reveal it instead (Ruling 3G-130).
  for (final collapsed in [1, 2]) {
    testWidgets('on a TV, $collapsed above the card left collapsing while away '
        '(N$collapsed): the first frame paints the list with the card\'s '
        'section where it was left, built, and focus lands on the card', (
      tester,
    ) async {
      final eight = _ten.take(8).toList();
      final [..., cork, _, elder, fig, _, _] = eight;
      final rig = await _start(
        tester,
        providers: eight,
        preset: FormFactorPreset.tv,
        facts: _tvs.currentValue!.facts,
        held: true,
      );
      // The first two run again above the six that have answered.
      _hold(rig, eight, again: {0, 1});
      await tester.pumpAndSettle();
      // Down from the bar's pill enters the first section with hits, then
      // down to elder's, and its fourth card. Since plan 3T the letter grid
      // lies under the bar (Ruling 3T-2): the field's Down enters it, and a
      // pill's is the results' entry on each TV class (Ruling 3T-8).
      await _toPill(tester);
      await _settledPresses(tester, 'D');
      expectFocus('search-${cork.id}.0');
      await _settledPresses(tester, 'DDRRR');
      expectFocus('search-${elder.id}.3');
      final offset = _listOf(tester)!.pixels;
      final top = _topOf(tester, elder);
      final extent = _topOf(tester, fig) - top;
      expect(offset, greaterThan(collapsed * extent));

      final painted = await _awayAndBack(
        rig,
        away: () => _hold(
          rig,
          eight,
          again: {if (collapsed == 1) 1},
          none: {0, if (collapsed == 2) 1},
        ),
      );
      final resolved = offset - collapsed * extent;
      expect(painted, isNotEmpty);
      expect(painted.first, resolved, reason: 'the first frame');
      expect(painted, everyElement(resolved), reason: '$painted');
      expect(_topOf(tester, elder), top, reason: 'where it was left');
      expectFocus('search-${elder.id}.3');
    }, variant: _tvs);
  }

  testWidgets(
    'on a TV, four above the card left collapsing while away (C4c): the list '
    "starts at its top, the card's section there built, and focus lands on "
    'the card',
    (tester) async {
      final [..., elder, fig, _, _, _, _] = _ten;
      final rig = await _start(
        tester,
        providers: _ten,
        preset: FormFactorPreset.tv,
        facts: _tvs.currentValue!.facts,
        held: true,
      );
      // The first four run again above the six that have answered. Into the
      // results from the bar's pill, as the field's Down enters the letter grid
      // (Ruling 3T-8).
      _hold(rig, _ten, again: {0, 1, 2, 3});
      await tester.pumpAndSettle();
      await _toPill(tester);
      await _settledPresses(tester, 'D');
      expectFocus('search-${elder.id}.0');
      await _settledPresses(tester, 'RRR');
      expectFocus('search-${elder.id}.3');
      final offset = _listOf(tester)!.pixels;
      final extent = _topOf(tester, fig) - _topOf(tester, elder);
      // Elder's top on the view's top, U3's keyline (Ruling 3T-13(e)), four
      // slots down: the four collapsing leave it first, its slot whole in the
      // view from the list's start, which its entry keeps. 3G's centred slot
      // lay less than four slots down, where the top bounded the place.
      expect(_topOf(tester, elder), _viewTop(tester), reason: 'the keyline');
      expect(offset, greaterThanOrEqualTo(4 * extent));

      final painted = await _awayAndBack(
        rig,
        away: () => _hold(rig, _ten, none: {0, 1, 2, 3}),
      );
      expect(painted, isNotEmpty);
      expect(painted, everyElement(0), reason: '$painted');
      expectFocus('search-${elder.id}.3');
    },
    variant: _tvs,
  );

  testWidgets(
    'on a TV, a place kept past where the sections now end, as two below the '
    'card left collapse while away (C4): the list starts at their end, and '
    'focus lands on the card',
    (tester) async {
      final six = _ten.take(6).toList();
      final [ash, ..., date, elder, fig] = six;
      final rig = await _start(
        tester,
        providers: six,
        preset: FormFactorPreset.tv,
        facts: _tvs.currentValue!.facts,
      );
      await rig.submitOnTv('nimbus');
      // The last two search on below the four that answer.
      _answerEach(rig, six.take(4));
      await tester.pumpAndSettle();
      // Into the results from the bar's pill (Rulings 3T-2 and 3T-8).
      await _toPill(tester);
      await _settledPresses(tester, 'D');
      expectFocus('search-${ash.id}.0');
      await _settledPresses(tester, 'DDDRRR');
      expectFocus('search-${date.id}.3');
      final offset = _listOf(tester)!.pixels;

      final painted = await _awayAndBack(rig, collapse: [elder, fig]);
      final end = _listOf(tester)!.maxScrollExtent;
      expect(end, lessThan(offset), reason: 'the place kept lies past it');
      expect(painted, isNotEmpty);
      expect(painted, everyElement(end), reason: '$painted');
      expectFocus('search-${date.id}.3');
    },
    variant: _tvs,
  );

  testWidgets(
    "on a TV, a section between the first on screen and the card left's "
    'collapsing while away: every frame of the return paints the list where '
    "the tab's entry reveals the card, its slot's top on the view's top, and "
    'the entry lands on the card the column remembers (Rulings 3G-130, 3T-8, '
    '3T-10 and 3T-13(e))',
    (tester) async {
      final eight = _ten.take(8).toList();
      final [_, bay, cork, date, elder, ...] = eight;
      final rig = await _start(
        tester,
        providers: eight,
        preset: FormFactorPreset.tv,
        facts: _tvs.currentValue!.facts,
        held: true,
      );
      // Cork's section runs again among seven that have answered.
      _hold(rig, eight, again: {2});
      await tester.pumpAndSettle();
      // Down past cork's, which has no stop, to date's fourth card, from the
      // bar's pill (Rulings 3T-2 and 3T-8). Then out by the D-pad: back along
      // the rail to its first card, to the grid key at its height, and start
      // along the grid to the rail (Ruling 3T-8). Back would clear the search
      // here, a query held and focus in Search's content (Ruling 3T-10), where
      // 3G's Esc took focus to the rail. The column remembers date's first
      // card.
      await _toPill(tester);
      await _settledPresses(tester, 'DDD');
      expectFocus('search-${date.id}.0');
      await _settledPresses(tester, 'RRR');
      expectFocus('search-${date.id}.3');
      await _settledPresses(tester, 'LLL');
      expectFocus('search-${date.id}.0');
      await _settledPresses(tester, 'L');
      expect(focusedStopId(), startsWith('search-grid.'));
      await _settledPresses(tester, 'LLLLLL');
      expectFocus('rail.search');
      // A TV's reveal puts the card's slot's top on the view's top, U3's
      // keyline (Ruling 3T-13(e)), where 3G's centred it: cork's lies above
      // the view, which TV-low has not built. The list moved, so bay's
      // section ends just under the view's top and cork's lies between it
      // and date's, which shows its top.
      final list = _listOf(tester)!;
      expect(_topOf(tester, date), _viewTop(tester), reason: 'the keyline');
      final slot = _topOf(tester, elder) - _topOf(tester, date);
      list.jumpTo(list.pixels - slot - 74);
      await tester.pumpAndSettle();
      final view = tester.getRect(
        find.byKey(const ValueKey<String>('search-sections')),
      );
      expect(tester.getRect(_section(bay)).bottom, greaterThan(view.top));
      expect(_topOf(tester, cork), greaterThan(view.top));
      expect(_topOf(tester, date), lessThan(view.bottom));
      final offset = list.pixels;
      final top = _topOf(tester, date);
      final extent = top - _topOf(tester, cork);

      // As the list leaves, focus is on the rail, in no section: the anchor
      // is the card the results column remembers (Rulings 3G-122 and 3T-8).
      // Kept where it was left, its slot would be clipped: two slots overfill
      // a TV's view, so with cork's section between the first on screen and
      // date's, date's shows its top alone. So the list starts where the
      // tab's entry will reveal the card, its slot's top on the view's top,
      // as the engine pins a section's band on U3's keyline (Rulings 3G-130
      // and 3T-13(e)): the entry, which takes focus from the rail onto the
      // card, moves nothing. The first on screen, bay's, would keep the
      // offset, and its section where it was left, a slot higher. The entry
      // lands on the card the column remembers, date's first, where 3G's
      // landed on its fourth, left by Esc (Rulings 3T-8 and 3T-10).
      final painted = await _awayAndBack(
        rig,
        away: () => _hold(rig, eight, none: {2}),
      );
      // Date's top in the list, a slot higher with cork's collapsed.
      final keyline = offset + top - view.top - extent;
      expect(painted, isNotEmpty);
      expect(painted.first, keyline, reason: 'the first frame: $painted');
      expect(painted, everyElement(keyline), reason: '$painted');
      expectFocus('search-${date.id}.0');
      expect(_topOf(tester, date), view.top, reason: 'the keyline');
    },
    variant: _tvs,
  );

  testWidgets(
    'on a TV, a section above the one left from its View all tile collapsing '
    "while away: the first frame paints the tile's section where the tab's "
    "entry reveals it, its top on the view's top, which the first on screen "
    "would not give, and focus lands on the section's first card, which the "
    'column remembers (Rulings 3G-131, 3T-8, 3T-10 and 3T-13(e))',
    (tester) async {
      final eight = _ten.take(8).toList();
      final [_, _, cork, date, elder, ...] = eight;
      final rig = await _start(
        tester,
        providers: eight,
        preset: FormFactorPreset.tv,
        facts: _tvs.currentValue!.facts,
        held: true,
      );
      // Cork's section runs again among seven that have answered.
      _hold(rig, eight, again: {2});
      await tester.pumpAndSettle();
      // Down past cork's, which has no stop, to date's first card, from the
      // bar's pill (Rulings 3T-2 and 3T-8), then right past its ten cards to
      // its View all tile. Then out by the D-pad: back along the rail to its
      // first card, to the grid key at its height, and start along the grid
      // to the rail (Ruling 3T-8). Back would clear the search here, a query
      // held and focus in Search's content (Ruling 3T-10), where 3G's Esc
      // took focus to the rail with the route's memory on the tile. The tile's
      // own return is Task 3T-7's tile case.
      await _toPill(tester);
      await _settledPresses(tester, 'DDD');
      expectFocus('search-${date.id}.0');
      await _settledPresses(tester, 'R' * 10);
      expectFocus('search-${date.id}.end');
      await _settledPresses(tester, 'L' * 10);
      expectFocus('search-${date.id}.0');
      await _settledPresses(tester, 'L');
      expect(focusedStopId(), startsWith('search-grid.'));
      await _settledPresses(tester, 'LLLLLL');
      expectFocus('rail.search');
      // A TV's reveal puts date's top on the view's top, U3's keyline (Ruling
      // 3T-13(e)), which leaves cork's wholly above the view. 3G's centred
      // date's slot, so cork's, above it, was first on screen: the list is
      // put there.
      final view = tester.getRect(
        find.byKey(const ValueKey<String>('search-sections')),
      );
      expect(_topOf(tester, date), view.top, reason: 'the keyline');
      final list = _listOf(tester)!;
      final extent = _topOf(tester, elder) - _topOf(tester, date);
      list.jumpTo(list.pixels - (view.height - extent) / 2);
      await tester.pumpAndSettle();
      expect(_topOf(tester, cork), lessThan(view.top));
      expect(tester.getRect(_section(cork)).bottom, greaterThan(view.top));
      final offset = list.pixels;
      final top = _topOf(tester, date);
      expect(top, greaterThanOrEqualTo(view.top), reason: 'all in view');
      expect(top + extent, lessThanOrEqualTo(view.bottom));

      // As the list leaves, focus is on the rail: the anchor is the section
      // of the card the results column remembers, the tile's (Rulings 3G-131
      // and 3T-8). Cork's, first on screen, would keep the offset, and as it
      // collapses draw date's section a slot higher. The list starts where
      // the tab's entry will reveal the tile's section, its top on the view's
      // top (Rulings 3G-130 and 3T-13(e)), so the entry moves nothing. It
      // lands on the section's first card, which the column remembers, where
      // 3G's landed on the tile, left by Esc (Rulings 3T-8 and 3T-10).
      final painted = await _awayAndBack(
        rig,
        away: () => _hold(rig, eight, none: {2}),
      );
      // Date's top in the list, a slot higher with cork's collapsed.
      final keyline = offset + top - view.top - extent;
      expect(painted, isNotEmpty);
      expect(painted.first, keyline, reason: 'the first frame');
      expect(painted, everyElement(keyline), reason: '$painted');
      expect(_topOf(tester, date), view.top, reason: 'the keyline');
      expectFocus('search-${date.id}.0');
    },
    variant: _tvs,
  );

  // Plan 3T (Ruling 3T-8's return, Rulings 3T-13(g) and 3T-14): on a TV a
  // tab return lands, while results are held, on the card or the View all
  // tile the results column remembers (`search-column`'s memory), whatever
  // stop the route was left from, as the D-pad's only way out to the rail
  // passes the grid or the band; else on the key or pill it was left from;
  // else on the field. The list's kept place reads the same memory.
  testWidgets('on a TV a return left through the grid with results held lands '
      'on the card the column remembers, the last it focused', (tester) async {
    final rig = await _start(
      tester,
      providers: _six,
      preset: FormFactorPreset.tv,
      facts: _tvs.currentValue!.facts,
    );
    await rig.submitOnTv('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    final second = 'search-${_six[1].id}';
    // Into the second section from the pill, along to its third card.
    await _toPill(tester);
    await _settledPresses(tester, 'DD');
    expectFocus('$second.0');
    await _settledPresses(tester, 'RR');
    expectFocus('$second.2');
    // Out through the grid: back along the rail to the grid key at its
    // height, then along the key's row and on to the rail. The column last
    // focused the section's first card; the route, a key.
    await _settledPresses(tester, 'LLL');
    expect(focusedStopId(), startsWith('search-grid.'));
    await _settledPresses(tester, 'LLLLLL');
    expectFocus('rail.search');
    final memory = FocusMemory.of(tester.element(_field));
    final routeKey = FocusMemory.routeKeyOf(tester.element(_field));
    expect(memory.lastFocused(routeKey), startsWith('search-grid.'));
    expect(memory.lastStop(routeKey, 'search-column'), '$second.0');

    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expectFocus('$second.0');
  }, variant: _tvs);

  testWidgets('on a TV a panel line focused while the panel is over held '
      "results doesn't become the column's memory: with the text back to the "
      'query, a return left through the grid lands on the card focused '
      'before', (tester) async {
    // Ruling 3T-8: the panel lies in the results column's place, over the
    // results, but outside `search-column`, so the column's memory, which a
    // return reads, stays the results' while the grid's typing shows it
    // (Ruling 3T-9).
    final rig = await _start(
      tester,
      providers: _six,
      preset: FormFactorPreset.tv,
      facts: _tvs.currentValue!.facts,
    );
    await rig.submitOnTv('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    final second = 'search-${_six[1].id}';
    final memory = FocusMemory.of(tester.element(_field));
    final routeKey = FocusMemory.routeKeyOf(tester.element(_field));
    // The second section's first card, then out to the grid at its height.
    await _toPill(tester);
    await _settledPresses(tester, 'DD');
    expectFocus('$second.0');
    await _settledPresses(tester, 'L');
    expect(focusedStopId(), startsWith('search-grid.'));
    expect(memory.lastStop(routeKey, 'search-column'), '$second.0');

    // Backspace: "nimbu", which the query's recent matches, so the panel
    // shows over the results. End from the grid's end-most key lands on a
    // line of it; then its first line.
    await _focusOn(tester, 'search-grid.backspace');
    await _settledPresses(tester, 'O');
    expect(_editable(tester).controller.text, 'nimbu');
    expect(_recents(tester), ['nimbus']);
    await _focusOn(tester, 'search-grid.x');
    await _settledPresses(tester, 'R');
    expect(focusedStopId(), startsWith('search-panel.'));
    await _focusOn(tester, 'search-panel.recent.0');
    expect(memory.lastStop(routeKey, 'search-column'), '$second.0');

    // Back to the grid at the line's height, then s: the query again, and
    // the results show.
    await _settledPresses(tester, 'L');
    expect(focusedStopId(), startsWith('search-grid.'));
    await _focusOn(tester, 'search-grid.s');
    await _settledPresses(tester, 'O');
    expect(_editable(tester).controller.text, 'nimbus');
    expect(find.byType(SearchPanel), findsNothing);
    // Out through the grid to the rail, from its start-most key.
    await _focusOn(tester, 'search-grid.a');
    await _settledPresses(tester, 'L');
    expectFocus('rail.search');
    expect(memory.lastFocused(routeKey), startsWith('search-grid.'));
    expect(memory.lastStop(routeKey, 'search-column'), '$second.0');

    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expectFocus('$second.0');
  }, variant: _tvs);

  testWidgets("on a TV a return left from the first section's View all tile, "
      'by Up to the pills and start through the band to the rail, lands on '
      'the tile', (tester) async {
    final rig = await _start(
      tester,
      providers: _six,
      preset: FormFactorPreset.tv,
      facts: _tvs.currentValue!.facts,
    );
    await rig.submitOnTv('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    final first = 'search-${_six[0].id}';
    await _toPill(tester);
    await _settledPresses(tester, 'D');
    expectFocus('$first.0');
    await _settledPresses(tester, 'R' * 10);
    expectFocus('$first.end');
    // Up to the pills (Ruling 3T-8), then start: the field's ×, the field,
    // the rail.
    await _settledPresses(tester, 'U');
    expectFocus('search-provider');
    await _settledPresses(tester, 'L');
    expectFocus('search-field.clear');
    await _settledPresses(tester, 'L');
    expectFocus('search-field');
    await _settledPresses(tester, 'L');
    expectFocus('rail.search');

    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expectFocus('$first.end');
  }, variant: _tvs);

  testWidgets('on a TV a return to a View all tile that has gone, as all the '
      "titles of its section are in sight now, lands on the section's first "
      'card', (tester) async {
    final rig = await _start(
      tester,
      providers: _six,
      preset: FormFactorPreset.tv,
      facts: _tvs.currentValue!.facts,
      held: true,
    );
    _hold(rig, _six);
    await tester.pumpAndSettle();
    final first = 'search-${_six[0].id}';
    await _toPill(tester);
    await _settledPresses(tester, 'D');
    await _settledPresses(tester, 'R' * 10);
    expectFocus('$first.end');
    await _settledPresses(tester, 'ULLL');
    expectFocus('rail.search');

    await _awayAndBack(rig, away: () => _hold(rig, _six, few: {0}));
    expect(findStop('$first.1'), findsOneWidget);
    expect(findStop('$first.end'), findsNothing);
    expectFocus('$first.0');
  }, variant: _tvs);

  testWidgets("on a TV the list's kept place on a return is the remembered "
      "card's section, read from the column's memory", (tester) async {
    final rig = await _start(
      tester,
      providers: _six,
      preset: FormFactorPreset.tv,
      facts: _tvs.currentValue!.facts,
    );
    await rig.submitOnTv('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    final third = _six[2];
    // Into the third section, then out through the grid to the rail: the
    // column remembers its first card, and the route's last stop is a key.
    await _toPill(tester);
    await _settledPresses(tester, 'DDD');
    expectFocus('search-${third.id}.0');
    await _settledPresses(tester, 'L');
    expect(focusedStopId(), startsWith('search-grid.'));
    await _settledPresses(tester, 'LLLLLL');
    expectFocus('rail.search');
    // The list put back at its top while focus is on the rail: no section
    // lies at the view's top there, so only the column's memory names the
    // card's section as the place's anchor.
    _listOf(tester)!.jumpTo(0);
    await tester.pumpAndSettle();

    final painted = await _awayAndBack(rig);
    // The section's top on the column's top (Ruling 3T-13(e)), from the
    // return's first frame: the entry moves nothing.
    final keyline = _listOf(tester)!.pixels;
    expect(keyline, greaterThan(0));
    expect(_topOf(tester, third), _viewTop(tester));
    expect(painted, isNotEmpty);
    expect(painted, everyElement(keyline), reason: '$painted');
    expectFocus('search-${third.id}.0');
  }, variant: _tvs);

  testWidgets('on a TV with no results held a return lands on the key or pill '
      'it left', (tester) async {
    final rig = await _start(
      tester,
      providers: _six,
      preset: FormFactorPreset.tv,
      facts: _tvs.currentValue!.facts,
    );
    // Before a query: a key, left by a switch of tabs.
    expectFocus('search-field');
    await _settledPresses(tester, 'D');
    expectFocus('search-grid.a');
    await _settledPresses(tester, 'RRD');
    expectFocus('search-grid.i');
    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expectFocus('search-grid.i');
    // A pill.
    await _focusOn(tester, 'search-provider');
    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expectFocus('search-provider');
    // A query that found nothing holds no results either.
    rig.container
        .read(searchScreenControllerProvider.notifier)
        .submit('nimbus');
    await tester.pump();
    await rig.answer('nimbus', count: 0);
    await tester.pumpAndSettle();
    await _focusOn(tester, 'search-grid.submit');
    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expectFocus('search-grid.submit');
  }, variant: _tvs);

  testWidgets('on a TV a return left on a panel line or the field, with no '
      'results held, lands on the field', (tester) async {
    final rig = await _start(
      tester,
      providers: _six,
      recents: ['zephyr', 'aurora'],
      preset: FormFactorPreset.tv,
      facts: _tvs.currentValue!.facts,
    );
    // A panel line, from the grid's end (Ruling 3T-8).
    await _settledPresses(tester, 'D');
    await _settledPresses(tester, 'RRRRRR');
    expectFocus('search-panel.recent.0');
    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expectFocus('search-field');
    // The field.
    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expectFocus('search-field');
  }, variant: _tvs);

  testWidgets('on a TV a covered return whose sections changed lands on the '
      'remembered card with one jump', (tester) async {
    // Ruling 3T-13(g) (Ruling 3G-132): a return under a page pushed over
    // Search, whose sections change before the pop, is not re-resolved at
    // the list's first layout. The list shows the change's shift, and the
    // entry reveals the tile, one jump to its section on the keyline.
    final cedar = _six[2];
    final rig = await _start(
      tester,
      providers: _six,
      preset: FormFactorPreset.tv,
      facts: _tvs.currentValue!.facts,
      held: true,
    );
    // Birch found nothing, so its section stands not, and the rest have
    // answered.
    _hold(rig, _six, none: {1});
    await tester.pumpAndSettle();
    // Into cedar's section, second now, past alder's, and on to its View all
    // tile, whose OK opens its grid over Search.
    await _toPill(tester);
    await _settledPresses(tester, 'DD');
    expectFocus('search-${cedar.id}.0');
    await _settledPresses(tester, 'R' * 10);
    final tile = 'search-${cedar.id}.end';
    expectFocus(tile);
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(find.byType(GridPage), findsOneWidget);

    // A tab to Home and back under the page; then birch's section stands again
    // in its place, above cedar's, before the pop.
    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expect(find.byType(GridPage), findsOneWidget);
    _hold(rig, _six, again: {1});
    await tester.pump();
    final painted = _Painted(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    painted.stop();
    expect(find.byType(GridPage), findsNothing);
    expectFocus(tile);
    expect(_topOf(tester, cedar), _viewTop(tester));
    final offsets = painted.offsets;
    expect(offsets, isNotEmpty);
    expect(offsets.last, _listOf(tester)!.pixels);
    expect(
      [
        for (var i = 1; i < offsets.length; i++)
          if (offsets[i] != offsets[i - 1]) offsets[i],
      ],
      hasLength(1),
      reason: 'one jump: $offsets',
    );
  }, variant: _tvs);

  // Plan 3T (Task 3T-8b; Ruling 3T-10's rung 2, the carry from Task 3T-4's
  // review): a clear by Back writes '' as the kept query (`search-query`), so
  // a tab return finds no query to hand `restore`. Without the write, the
  // return would run the cleared query again over the holder the clear
  // emptied.
  testWidgets('a tab return after a Back clear runs nothing: the field is '
      'empty, no section shows, and no source is asked', (tester) async {
    final rig = await _start(
      tester,
      providers: _six,
      preset: FormFactorPreset.tv,
      facts: _tvs.currentValue!.facts,
    );
    await rig.submitOnTv('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    // On the first section's first card, Back clears the search, and focus
    // moves to the field.
    await _toPill(tester);
    await _settledPresses(tester, 'D');
    expectFocus('search-${_six[0].id}.0');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expectFocus('search-field');
    expect(_editable(tester).controller.text, isEmpty);
    expect(_state(tester).query, isEmpty);
    final calls = rig.calls;

    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    // Past a run's start and a suggestion's wait.
    await tester.pump(kSearchSuggestionDelay);
    await tester.pumpAndSettle();
    expect(_editable(tester).controller.text, isEmpty, reason: 'the field');
    expect(rig.told.restores, isEmpty, reason: 'no query to restore');
    expect(_state(tester).query, isEmpty);
    expect(
      find.byType(SearchSectionView, skipOffstage: false),
      findsNothing,
      reason: 'no section',
    );
    expect(rig.calls, calls, reason: 'no source asked');
    expect(rig.log.added, ['nimbus'], reason: "the submit's alone");
    expectFocus('search-field');
  }, variant: _tvs);

  // Plan 3T (Task 3T-7's review, Minors 3 and 4; Ruling 3T-42): what a TV's
  // return keeps of the route it was left on (Ruling 3T-8's return).
  testWidgets('a return left on the provider pill, whose chosen provider left '
      'the providers while away, lands on the pill, which reads All '
      'providers', (tester) async {
    // The pill is there while there is anything to search (plan 3I, decision
    // 5), so the return lands on it as on any stop focused last. Its provider
    // left the view while away, so the holder took All (Ruling 3G-46). The
    // column remembers nothing, as focus never went into the results.
    final entries = _six.take(3).toList();
    final scoped = entries[1];
    final others = [entries[0], entries[2]];
    final views = StreamController<SearchableProviders>();
    addTearDown(views.close);
    views.add(viewOf(entries));
    final rig = await _start(
      tester,
      providers: entries,
      views: views.stream,
      preset: FormFactorPreset.tv,
      facts: _tvs.currentValue!.facts,
    );
    await rig.submitOnTv('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    _narrow(rig, scoped);
    await tester.pumpAndSettle();
    expect(_state(tester).choice, onlyOf(scoped));
    await _focusOn(tester, 'search-provider');
    final memory = FocusMemory.of(tester.element(_field));
    final routeKey = FocusMemory.routeKeyOf(tester.element(_field));
    expect(memory.lastFocused(routeKey), 'search-provider');
    expect(memory.lastStop(routeKey, 'search-column'), isNull);

    await rig.goTab(AppDestination.home);
    // Home's own listens keep the view current on a device; this one stands
    // in for them, as this Home is a fresh install's.
    final home = rig.container.listen(searchableProvidersProvider, (_, _) {});
    addTearDown(home.close);
    views.add(viewOf(others));
    await tester.pump();
    await rig.goTab(AppDestination.search);
    expect(_state(tester).choice, const SearchChoice());
    expect(_initialStop(tester), 'search-provider');
    expectFocus('search-provider');
    expect(_labelOf('search-provider'), 'All providers');
  }, variant: _tvs);

  testWidgets('a return left from a chip past the first by goTab lands on the '
      'field, and Down from a pill then lands on that chip', (tester) async {
    // The return's landing on the field gives each group that kept the chip
    // its memory back (`_landOn`), so the chips' group, which a press enters
    // by its memory, is entered on it. A Back clear forgets the route's
    // memory, and moves focus on a chip to the field (Ruling 3T-10), so Back
    // never leaves a chip, a check row or a pill as the route's last stop.
    final [alder, birch, ...] = _six;
    final rig = await _start(
      tester,
      providers: _six,
      preset: FormFactorPreset.tv,
      facts: _tvs.currentValue!.facts,
    );
    await rig.submitOnTv('nimbus');
    // Alder's and birch's sections time out, so two chips stand, offering
    // Retry, and the rest answer.
    for (final entry in [alder, birch]) {
      rig.sources
          .searchOf(entry)
          .fail(ExtensionTimedOut(entry.plugin, const Duration(seconds: 30)));
    }
    _answerEach(rig, _six.skip(2));
    await tester.pumpAndSettle();
    // Down from the pill enters the first chip; along to the second.
    await _toPill(tester);
    await _settledPresses(tester, 'D');
    expectFocus('search-chips.${alder.id}');
    await _settledPresses(tester, 'R');
    expectFocus('search-chips.${birch.id}');

    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expectFocus('search-field');
    await _toPill(tester);
    await _settledPresses(tester, 'D');
    expectFocus('search-chips.${birch.id}');
  }, variant: _tvs);

  testWidgets(
    'off a TV, two above the section first on screen collapsing while away: '
    'the first frame paints that section at its top as left',
    (tester) async {
      final eight = _ten.take(8).toList();
      final [ash, bay, ..., elder, _, _, _] = eight;
      final rig = await _start(tester, providers: eight, held: true);
      _hold(rig, eight, again: {0, 1});
      await tester.pumpAndSettle();
      // The list moved so elder's section is first on screen, its top 30 dp
      // above the view's.
      final extent = _topOf(tester, bay) - _topOf(tester, ash);
      final list = _listOf(tester)!;
      list.jumpTo(
        list.pixels + _topOf(tester, ash) - _viewTop(tester) + 4 * extent + 30,
      );
      await tester.pumpAndSettle();
      expect(_topOf(tester, elder), _viewTop(tester) - 30);
      final offset = list.pixels;

      final painted = await _awayAndBack(
        rig,
        away: () => _hold(rig, eight, none: {0, 1}),
      );
      expect(painted, isNotEmpty);
      expect(painted, everyElement(offset - 2 * extent), reason: '$painted');
      expect(_topOf(tester, elder), _viewTop(tester) - 30);
    },
  );

  testWidgets(
    'off a TV, the section first on screen collapsing while away, with one '
    'above it: the section that moves up into its place takes its top',
    (tester) async {
      final eight = _ten.take(8).toList();
      final [ash, bay, ..., elder, fig, _, _] = eight;
      final rig = await _start(tester, providers: eight, held: true);
      // Ash's and elder's sections run again among six that have answered.
      _hold(rig, eight, again: {0, 4});
      await tester.pumpAndSettle();
      final extent = _topOf(tester, bay) - _topOf(tester, ash);
      final list = _listOf(tester)!;
      list.jumpTo(
        list.pixels + _topOf(tester, ash) - _viewTop(tester) + 4 * extent + 30,
      );
      await tester.pumpAndSettle();
      expect(_topOf(tester, elder), _viewTop(tester) - 30);
      final offset = list.pixels;

      final painted = await _awayAndBack(
        rig,
        away: () => _hold(rig, eight, none: {0, 4}),
      );
      expect(painted, isNotEmpty);
      expect(painted, everyElement(offset - extent), reason: '$painted');
      expect(_topOf(tester, fig), _viewTop(tester) - 30);
    },
  );

  testWidgets(
    'off a TV, a list left with the chips band in view keeps its offset as '
    'kept, though the check section came above the sections while away',
    (tester) async {
      const host = 'one.site.test';
      final six = _ten.take(6).toList();
      final [ash, bay, ...] = six;
      final checks = FakeSearchHostChecks();
      final rig = await _start(tester, providers: six, checks: checks);
      await submitCheckQuery(tester);
      // Ash's section searches on below five that answer.
      for (final entry in six.skip(1)) {
        rig.sources.searchOf(entry).answer([
          for (var n = 0; n < 10; n++) 'dune $n ${entry.name}',
        ]);
      }
      await tester.pumpAndSettle();
      _listOf(tester)!.jumpTo(10);
      await tester.pumpAndSettle();
      expect(_topOf(tester, bay), greaterThan(_viewTop(tester)));
      expect(findCheckSection(skipOffstage: false), findsNothing);

      // Away, ash's search wants the person: its section goes, and the check
      // section comes above the sections.
      final painted = await _awayAndBack(
        rig,
        away: () {
          checks.put(hostCheckOf(host, [ash]));
          rig.sources
              .searchOf(ash)
              .fail(ExtensionNeedsPerson(ash.plugin, host));
        },
      );
      expect(findCheckSection(skipOffstage: false), findsOne);
      expect(painted, isNotEmpty);
      expect(painted, everyElement(10), reason: '$painted');
    },
  );

  testWidgets('the check section opened is open on the return, its sites as '
      'they stand then, and followed again', (tester) async {
    // Plan 3I, decision 13: whether it is open belongs to the query, and a tab
    // switch leaves it, where the next search closes it. The listen to the
    // checks ends as Search is left, and comes back with it.
    const host = 'one.site.test';
    final six = _ten.take(6).toList();
    final ash = six.first;
    final checks = FakeSearchHostChecks()..put(hostCheckOf(host, [ash]));
    final rig = await _start(tester, providers: six, checks: checks);
    await submitCheckQuery(tester);
    rig.sources.searchOf(ash).answer(const []);
    for (final entry in six.skip(1)) {
      rig.sources.searchOf(entry).answer(['dune ${entry.name}']);
    }
    await tester.pumpAndSettle();
    await tester.tap(findStop('search-checks.sites'));
    await tester.pumpAndSettle();
    expect(find.text('Needs a quick check from you'), findsOne);
    expect(checks.listening, 1);

    // Away, the site clears: heard by nobody, and read on the return, when
    // ash is asked again.
    final asked = rig.sources.asked.length;
    await rig.goTab(AppDestination.home);
    expect(checks.listening, 0, reason: 'the listen ends with the leave');
    checks
      ..put(hostCheckOf(host, [ash], state: HostCheckState.cleared))
      ..emit();
    await tester.pumpAndSettle();
    expect(rig.sources.asked, hasLength(asked), reason: 'nothing asked away');
    await rig.goTab(AppDestination.search);
    expect(checks.listening, 1);
    expect(rig.sources.asked.skip(asked), [ash.id]);
    expect(find.text('Cleared · searching again…'), findsOne);
    rig.sources.searchOf(ash).answer(['dune ${ash.name}']);
    await tester.pumpAndSettle();
    expect(find.text('Cleared'), findsOne);

    // The next search starts with it closed.
    await submitCheckQuery(tester);
    await tester.pumpAndSettle();
    expect(findCheckSection(), findsOne);
    expect(find.text('Cleared'), findsNothing);
  });

  // The review of 3I-6: a check opens over whatever page the person is on.
  for (final (left, leave) in <(String, Future<void> Function(_Rig rig))>[
    ('for another tab', (rig) => rig.goTab(AppDestination.home)),
    (
      'for a title over it',
      (rig) async {
        // Clear of the navigation pill.
        await rig.tester.ensureVisible(_card('dune bay'));
        await rig.tester.pumpAndSettle();
        await rig.tester.tap(_card('dune bay'));
        await rig.tester.pumpAndSettle();
        expect(rig.app.location, '/title');
      },
    ),
  ]) {
    testWidgets('Verify all goes on from site to site while Search shows, and '
        'shows no more of them once it was left $left', (tester) async {
      const hosts = ['one.site.test', 'two.site.test', 'three.site.test'];
      final six = _ten.take(6).toList();
      final ash = six.first;
      final checks = FakeSearchHostChecks();
      for (final host in hosts) {
        checks.put(hostCheckOf(host, [ash]));
      }
      final rig = await _start(tester, providers: six, checks: checks);
      await submitCheckQuery(tester);
      rig.sources.searchOf(ash).answer(const []);
      for (final entry in six.skip(1)) {
        rig.sources.searchOf(entry).answer(['dune ${entry.name}']);
      }
      await tester.pumpAndSettle();
      expect(find.text('Verify all'), findsOne);

      await tester.tap(findStop('search-checks.verify'));
      await tester.pumpAndSettle();
      expect(checks.verifyCalls, hosts.take(1));
      checks.answer(hosts[0], cleared: false);
      await tester.pumpAndSettle();
      expect(checks.verifyCalls, hosts.take(2));

      // Left while the second site's page still loads.
      await leave(rig);
      checks.answer(hosts[1], cleared: false);
      await tester.pumpAndSettle();
      expect(checks.verifyCalls, hosts.take(2));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Verify all goes on to the next site once the page of the one '
      'before has closed over Search', (tester) async {
    // A check shows its page on the root navigator, takes it away, and answers
    // at once: the shell learns only from the next frame that Search shows
    // again.
    const hosts = ['one.site.test', 'two.site.test'];
    final six = _ten.take(6).toList();
    final ash = six.first;
    final checks = FakeSearchHostChecks();
    for (final host in hosts) {
      checks.put(hostCheckOf(host, [ash]));
    }
    final rig = await _start(tester, providers: six, checks: checks);
    await submitCheckQuery(tester);
    rig.sources.searchOf(ash).answer(const []);
    for (final entry in six.skip(1)) {
      rig.sources.searchOf(entry).answer(['dune ${entry.name}']);
    }
    await tester.pumpAndSettle();
    await tester.tap(findStop('search-checks.verify'));
    await tester.pumpAndSettle();
    expect(checks.verifyCalls, hosts.take(1));

    final navigator = rootNavigatorKey.currentState!;
    const page = ValueKey<String>('page of the check');
    unawaited(
      showDialog<void>(
        context: navigator.context,
        builder: (_) => const SizedBox.square(key: page, dimension: 40),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(page), findsOne);
    navigator.pop();
    checks.answer(hosts[0], cleared: false);
    await tester.pumpAndSettle();
    expect(find.byKey(page), findsNothing);
    expect(checks.verifyCalls, hosts);
  });

  // Ruling 3G-133 (part 1c's re-review, plant B5): with the band in view the
  // list keeps no anchor, so its offset as kept stands, whatever grew above
  // the sections while away. An anchor, the first section on screen, would
  // move the list by what grew.
  testWidgets(
    'off a TV, a list left with the chips band in view keeps its offset as '
    'kept, though a text scale set while away grew what lies above the '
    'sections',
    (tester) async {
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final six = _ten.take(6).toList();
      final ash = six.first;
      final rig = await _start(tester, providers: six);
      await rig.submit('dune');
      for (final entry in six) {
        rig.sources.searchOf(entry).answer([
          for (var n = 0; n < 10; n++) 'dune $n ${entry.name}',
        ]);
      }
      await tester.pumpAndSettle();
      _listOf(tester)!.jumpTo(10);
      await tester.pumpAndSettle();
      expect(_topOf(tester, ash), greaterThan(_viewTop(tester)));
      // The top of ash's section, the first, in the list.
      double leading() =>
          _topOf(tester, ash) - _viewTop(tester) + _listOf(tester)!.pixels;
      final before = leading();

      final painted = await _awayAndBack(
        rig,
        away: () => tester.platformDispatcher.textScaleFactorTestValue = 1.5,
      );
      expect(
        leading(),
        greaterThan(before),
        reason: 'the scale grew what lies above the sections',
      );
      expect(painted, isNotEmpty);
      expect(painted, everyElement(10), reason: '$painted');
    },
  );

  testWidgets('a tab switch mid-search pauses the fan-out: nothing waiting '
      'starts while away, and the return resumes it, no call lost or '
      'doubled', (tester) async {
    final entries = _six.take(4).toList();
    final [a, b, c, d] = entries;
    final rig = await _start(
      tester,
      providers: entries,
      limits: const LaneLimits(js: 2, cloudstream: 1, http: 4),
    );
    await rig.submit('nimbus');
    expect(rig.sources.asked, [a.id, b.id], reason: 'two js lanes');

    await rig.goTab(AppDestination.home);
    rig.sources.searchOf(a).answer(['nimbus 0 alder']);
    await tester.pumpAndSettle();
    expect(rig.sources.asked, [
      a.id,
      b.id,
    ], reason: 'a lane freed while away starts nothing waiting');

    await rig.goTab(AppDestination.search);
    expect(rig.sources.asked, [a.id, b.id, c.id], reason: 'the return resumes');
    expect(_card('nimbus 0 alder'), findsOneWidget, reason: 'answered away');
    rig.sources.searchOf(b).answer(['nimbus 0 birch']);
    await tester.pumpAndSettle();
    expect(rig.sources.asked, [a.id, b.id, c.id, d.id]);
    rig.sources.searchOf(c).answer(['nimbus 0 cedar']);
    rig.sources.searchOf(d).answer(['nimbus 0 dogwood']);
    await tester.pumpAndSettle();
    expect(rig.sources.asked, [
      a.id,
      b.id,
      c.id,
      d.id,
    ], reason: 'each asked once');
    expect(
      [
        for (final section in _state(tester).sections)
          section.hits.single.title,
      ],
      [
        'nimbus 0 alder',
        'nimbus 0 birch',
        'nimbus 0 cedar',
        'nimbus 0 dogwood',
      ],
      reason: 'each answer landed once',
    );
    expect(rig.log.added, ['nimbus']);
  });

  testWidgets('the sections keep the order they answered in over a tab switch, '
      'and those that answer while away join at its end, the list where it was '
      'left', (tester) async {
    // Plan 3I, decision 6.
    final [alder, birch, cedar, dogwood, elm, fir] = _six;
    final rig = await _start(tester, providers: _six);
    await rig.submit('nimbus');
    _answerEach(rig, [dogwood]);
    await tester.pump();
    _answerEach(rig, [birch]);
    await tester.pumpAndSettle();
    List<String> shown() => [
      for (final section in _state(tester).shown) section.provider.id,
    ];
    expect(shown(), [
      for (final entry in [dogwood, birch, alder, cedar, elm, fir]) entry.id,
    ]);
    final list = _listOf(tester)!;
    list.jumpTo(list.pixels + _topOf(tester, birch) - _viewTop(tester) + 30);
    await tester.pumpAndSettle();
    final offset = list.pixels;

    // elm, then alder, answer while away.
    final painted = await _awayAndBack(
      rig,
      away: () {
        _answerEach(rig, [elm]);
        _answerEach(rig, [alder]);
      },
    );
    expect(shown(), [
      for (final entry in [dogwood, birch, elm, alder, cedar, fir]) entry.id,
    ]);
    expect(painted, isNotEmpty);
    expect(painted, everyElement(offset), reason: '$painted');
    expect(_topOf(tester, birch), _viewTop(tester) - 30);
  });

  testWidgets('a page pushed over Search and popped builds the section list '
      '0 times, and the route note alone', (tester) async {
    final a = skyEntry('com.alder', name: 'Alder');
    final b = skyEntry('com.birch', name: 'Birch');
    final rig = await _start(tester, providers: [a, b]);
    await rig.submit('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    expect(_card('nimbus 0 Alder'), findsOneWidget);
    final builds = _Builds();

    // A page in Search's own tab, which changes the status of its route:
    // View all, then Back.
    await tester.tap(findStop('search-${a.id}.viewAll'));
    await tester.pumpAndSettle();
    expect(find.byType(GridPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(GridPage), findsNothing);
    expect(_card('nimbus 0 Alder'), findsOneWidget);
    final inTab = builds.counts;
    expect(inTab.screen, 0, reason: "the screen, under a page in its tab");
    expect(inTab.list, 0, reason: 'the list');
    expect(inTab.sections, 0, reason: 'the sections');
    expect(inTab.note, greaterThan(0), reason: 'the note heard it');

    // A title, over the shell, then Back.
    await tester.tap(_card('nimbus 0 Alder'));
    await tester.pumpAndSettle();
    expect(rig.app.location, '/title');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(rig.app.location, '/search');
    final counts = builds.counts;
    expect(counts.screen, 0, reason: 'the screen, under a title');
    expect(counts.list, 0, reason: 'the list');
    expect(counts.sections, 0, reason: 'the sections');
    expect(tester.takeException(), isNull);
  });

  testWidgets("a critical warning while away drops the results; the return "
      "runs the field's query again once through restore, adds no history, "
      'draws no frame of the idle body, and starts the list at its top', (
    tester,
  ) async {
    // A keyed TMDB: the warning empties its suggestions' memo, so a stray
    // suggestion at the return would always be sent, and counted.
    final keyed = KeyedTmdb();
    final rig = await _start(
      tester,
      providers: _six.take(3).toList(),
      // A recent, so the body before a query would be the panel.
      recents: ['zephyr'],
      keyed: keyed,
    );
    await rig.submit('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    _listOf(tester)!.jumpTo(300);
    await tester.pump();
    _railOf(tester, _six[1]).jumpTo(150);
    await tester.pumpAndSettle();
    // The typed text's suggestion is asked, past its wait, before the leave.
    await tester.pump(kSearchSuggestionDelay * 2);
    expect(keyed.asked, ['nimbus'], reason: "the typed text's suggestion");
    final generation = _state(tester).generation;
    final asked = rig.calls;
    expect(rig.log.added, ['nimbus']);

    await rig.goTab(AppDestination.home);
    rig.warn();
    await tester.pump();
    expect(rig.calls, asked, reason: 'nothing asked while away');
    final notes = _FrameNotes(tester, rails: [_six[1]]);
    await rig.comeBack(notes);
    final first = notes.shown.first;
    expect(first.field, 'nimbus', reason: 'the field keeps the query');
    expect(first.loading, isTrue, reason: 'the still searching line');
    expect(first.results, isFalse, reason: 'the results were dropped');
    expect(rig.told.restores, ['nimbus'], reason: 'restore, once');
    expect(rig.told.submits, ['nimbus'], reason: "the first query's alone");
    expect(rig.calls.searches, asked.searches + 3, reason: 'one run');
    expect(
      rig.sources.searches.skip(asked.searches).map((s) => s.query),
      everyElement('nimbus'),
    );
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    expect(_card('nimbus 0 alder'), findsOneWidget);
    expect(_state(tester).generation, isNot(generation), reason: 'a new run');
    expect(_listOf(tester)!.pixels, 0, reason: 'its list at its top');
    expect(_railOf(tester, _six[1]).pixels, 0, reason: 'its rails at start');
    for (final (frame, drawn) in notes.shown.indexed) {
      expect(drawn.idle, isFalse, reason: 'frame $frame: no idle body');
      expect(drawn.panel, isFalse, reason: 'frame $frame: no panel');
      expect(drawn.field, 'nimbus', reason: 'frame $frame');
    }
    expect(rig.calls.searches, asked.searches + 3, reason: 'once');
    // Past the wait a suggestion's request would be sent after.
    await tester.pump(kSearchSuggestionDelay * 2);
    expect(
      rig.calls.requests,
      asked.requests,
      reason: 'no TMDB request at the return',
    );
    expect(rig.log.added, ['nimbus'], reason: 'no history added');
    expect(rig.told.restores, ['nimbus']);
  });

  testWidgets('after a tab return, restore runs the kept query over a holder '
      'dropped while away once, with no history, and a second return runs '
      'nothing', (tester) async {
    final a = skyEntry('com.alder', name: 'Alder');
    final b = skyEntry('com.birch', name: 'Birch');
    final rig = await _start(tester, providers: [a, b]);
    await rig.submit('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    final asked = rig.sources.searches.length;

    await rig.goTab(AppDestination.home);
    rig.warn();
    await tester.pump();
    await rig.goTab(AppDestination.search);
    expect(rig.told.restores, ['nimbus']);
    expect(rig.sources.asked.skip(asked), [a.id, b.id], reason: 'one run');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    expect(_card('nimbus 0 Alder'), findsOneWidget);

    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expect(rig.told.restores, ['nimbus', 'nimbus'], reason: 'handed again');
    expect(rig.sources.searches, hasLength(asked + 2), reason: 'runs nothing');
    expect(_card('nimbus 0 Alder'), findsOneWidget);
    expect(rig.told.submits, ['nimbus']);
    expect(rig.log.added, ['nimbus']);
  });

  testWidgets('a critical warning under a covering page asks nothing until '
      'the pop, then once', (tester) async {
    final a = skyEntry('com.alder', name: 'Alder');
    final b = skyEntry('com.birch', name: 'Birch');
    final rig = await _start(tester, providers: [a, b]);
    await rig.submit('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    await tester.tap(_card('nimbus 0 Alder'));
    await tester.pumpAndSettle();
    expect(rig.app.location, '/title');
    final asked = rig.calls;

    rig.warn();
    for (var frame = 0; frame < 3; frame++) {
      await tester.pump();
    }
    await tester.pump(const Duration(seconds: 1));
    expect(rig.calls, asked, reason: 'nothing from the warning to the pop');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(rig.app.location, '/search');
    expect(rig.sources.asked.skip(asked.searches), [
      a.id,
      b.id,
    ], reason: "one query's calls after the pop");
    expect(
      rig.sources.searches.skip(asked.searches).map((s) => s.query),
      everyElement('nimbus'),
    );
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    expect(rig.calls.searches, asked.searches + 2, reason: 'once');
    expect(_card('nimbus 0 Alder'), findsOneWidget);
    expect(rig.log.added, ['nimbus'], reason: 'no history added');
    expect(rig.told.restores, isEmpty, reason: 'the screen stayed built');
  });

  // Ruling 3G-118: the scope survives a drop. The run after it asks what the
  // person last chose, never every provider.
  testWidgets('a query narrowed to one provider and dropped while away runs '
      'once at the return, in its scope: Only, with one call', (tester) async {
    final entries = _six.take(3).toList();
    final scoped = entries[1];
    final rig = await _start(tester, providers: entries);
    await rig.submit('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    _narrow(rig, scoped);
    await tester.pumpAndSettle();
    expect(_state(tester).choice, onlyOf(scoped));
    final asked = rig.calls;

    await rig.goTab(AppDestination.home);
    rig.warn();
    await tester.pump();
    expect(rig.calls, asked, reason: 'nothing asked while away');
    await rig.goTab(AppDestination.search);
    expect(rig.told.restores, ['nimbus'], reason: 'restore, once');
    expect(rig.sources.asked.skip(asked.searches), [
      scoped.id,
    ], reason: 'one call, in its scope');
    expect(_state(tester).choice, onlyOf(scoped));
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    expect(_card('nimbus 0 birch'), findsOneWidget);
    expect(_card('nimbus 0 alder'), findsNothing);
    expect(rig.calls.searches, asked.searches + 1, reason: 'once');
    expect(rig.log.added, ['nimbus'], reason: 'no history added');
    expect(rig.told.submits, ['nimbus'], reason: "the first query's alone");
  });

  testWidgets('a query narrowed to one provider and dropped while away shows '
      "its scope from the return's first frame: every frame draws the scoped "
      'pills, never All providers', (tester) async {
    // Ruling 3G-118, amended: while the holder holds no query, the scope the
    // screen shows is the one the next submit runs, the kept one.
    final entries = _six.take(3).toList();
    final scoped = entries[1];
    final rig = await _start(tester, providers: entries);
    await rig.submit('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    _narrow(rig, scoped);
    await tester.pumpAndSettle();
    final asked = rig.calls;

    await rig.goTab(AppDestination.home);
    rig.warn();
    await tester.pump();
    expect(rig.calls, asked, reason: 'nothing asked while away');
    final notes = _FrameNotes(tester);
    await rig.comeBack(notes);
    for (var frame = 0; frame < 3; frame++) {
      await tester.pump();
    }
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    notes.stop();
    expect(rig.told.restores, ['nimbus'], reason: 'restore, once');
    expect(rig.sources.asked.skip(asked.searches), [
      scoped.id,
    ], reason: 'one call, in its scope');
    expect(notes.shown.first.loading, isTrue, reason: "the return's first");
    expect(
      [for (final frame in notes.shown) frame.provider],
      everyElement(_en.searchOnlyProvider(scoped.name)),
      reason: 'every frame from the first, read after paint',
    );
  });

  for (final leftAfterDrop in [false, true]) {
    testWidgets('a query narrowed to one provider whose provider left the view '
        '${leftAfterDrop ? 'after a drop' : 'before a drop'} while away shows '
        "All from the return's first frame, and the run asks every provider "
        'in the view', (tester) async {
      // Ruling 3G-127: the scope shown is the kept one through the check the
      // next submit makes against the view. Before the drop the holder hears
      // the provider go and keeps All (Ruling 3G-46). After it, the holder is
      // gone and the kept scope still names the provider, while the view is
      // current: Home's own listens keep it active on a device
      // (`continue_watching.dart`, `home_providers.dart`), and the listen
      // below stands in for them, as this Home is a fresh install's.
      final entries = _six.take(3).toList();
      final scoped = entries[1];
      final others = [entries[0], entries[2]];
      final views = StreamController<SearchableProviders>();
      addTearDown(views.close);
      views.add(viewOf(entries));
      final rig = await _start(tester, providers: entries, views: views.stream);
      await rig.submit('nimbus');
      await rig.answer('nimbus');
      await tester.pumpAndSettle();
      _narrow(rig, scoped);
      await tester.pumpAndSettle();
      expect(_state(tester).choice, onlyOf(scoped));
      final asked = rig.calls;

      await rig.goTab(AppDestination.home);
      final home = rig.container.listen(searchableProvidersProvider, (_, _) {});
      addTearDown(home.close);
      if (!leftAfterDrop) {
        views.add(viewOf(others));
        await tester.pump();
      }
      rig.warn();
      await tester.pump();
      if (leftAfterDrop) {
        views.add(viewOf(others));
        await tester.pump();
      }
      expect(rig.calls, asked, reason: 'nothing asked while away');
      final notes = _FrameNotes(tester);
      await rig.comeBack(notes);
      for (var frame = 0; frame < 3; frame++) {
        await tester.pump();
      }
      await rig.answer('nimbus');
      await tester.pumpAndSettle();
      notes.stop();
      expect(rig.told.restores, ['nimbus'], reason: 'restore, once');
      expect(rig.sources.asked.skip(asked.searches), [
        for (final entry in others) entry.id,
      ], reason: 'All: every provider in the view, once');
      expect(_state(tester).choice, const SearchChoice());
      expect(notes.shown.first.loading, isTrue, reason: "the return's first");
      expect(
        [for (final frame in notes.shown) frame.provider],
        everyElement(_en.searchScopeAll),
        reason: 'every frame from the first, read after paint',
      );
    });
  }

  testWidgets('a query narrowed to one provider and dropped under a covering '
      'page runs once at the pop, in its scope: Only, with one call', (
    tester,
  ) async {
    final entries = _six.take(3).toList();
    final scoped = entries[1];
    final rig = await _start(tester, providers: entries);
    await rig.submit('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    _narrow(rig, scoped);
    await tester.pumpAndSettle();
    await tester.tap(_card('nimbus 0 birch'));
    await tester.pumpAndSettle();
    expect(rig.app.location, '/title');
    final asked = rig.calls;

    rig.warn();
    for (var frame = 0; frame < 3; frame++) {
      await tester.pump();
    }
    await tester.pump(const Duration(seconds: 1));
    expect(rig.calls, asked, reason: 'nothing from the warning to the pop');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(rig.app.location, '/search');
    expect(rig.sources.asked.skip(asked.searches), [
      scoped.id,
    ], reason: 'one call at the pop, in its scope');
    expect(_state(tester).choice, onlyOf(scoped));
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    expect(_card('nimbus 0 birch'), findsOneWidget);
    expect(_card('nimbus 0 alder'), findsNothing);
    expect(rig.calls.searches, asked.searches + 1, reason: 'once');
    expect(rig.log.added, ['nimbus'], reason: 'no history added');
    expect(rig.told.restores, isEmpty, reason: 'the screen stayed built');
  });

  for (final cameBack in [false, true]) {
    testWidgets('a scoped provider that left the view while away'
        '${cameBack ? ', and came back before the drop,' : ''} runs All at the '
        'return after a drop: every provider in the view, once', (
      tester,
    ) async {
      final entries = _six.take(3).toList();
      final scoped = entries[1];
      final others = [entries[0], entries[2]];
      final views = StreamController<SearchableProviders>();
      addTearDown(views.close);
      views.add(viewOf(entries));
      final rig = await _start(tester, providers: entries, views: views.stream);
      await rig.submit('nimbus');
      await rig.answer('nimbus');
      await tester.pumpAndSettle();
      _narrow(rig, scoped);
      await tester.pumpAndSettle();
      expect(_state(tester).choice, onlyOf(scoped));
      final asked = rig.calls;

      await rig.goTab(AppDestination.home);
      views.add(viewOf(others));
      await tester.pump();
      if (cameBack) {
        views.add(viewOf(entries));
        await tester.pump();
      }
      rig.warn();
      await tester.pump();
      expect(rig.calls, asked, reason: 'nothing asked while away');
      await rig.goTab(AppDestination.search);
      expect(rig.told.restores, ['nimbus'], reason: 'restore, once');
      expect(rig.sources.asked.skip(asked.searches), [
        for (final entry in cameBack ? entries : others) entry.id,
      ], reason: 'All: every provider in the view, once');
      expect(_state(tester).choice, const SearchChoice());
      await rig.answer('nimbus');
      await tester.pumpAndSettle();
      expect(_card('nimbus 0 alder'), findsOneWidget);
      expect(_card('nimbus 0 cedar'), findsOneWidget);
      expect(
        rig.calls.searches,
        asked.searches + (cameBack ? 3 : 2),
        reason: 'once',
      );
      expect(rig.log.added, ['nimbus'], reason: 'no history added');
    });
  }

  testWidgets("P10's path, with restore wired: a tab return, a drop under a "
      'title, a padding change under the page, then back runs the kept query '
      'once, at the pop, with no exception and no idle body', (tester) async {
    addTearDown(tester.view.reset);
    final a = skyEntry('com.alder', name: 'Alder');
    final b = skyEntry('com.birch', name: 'Birch');
    final rig = await _start(tester, providers: [a, b]);
    await rig.submit('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expect(_card('nimbus 0 Alder'), findsOneWidget, reason: 'kept');
    expect(rig.told.restores, ['nimbus']);

    await tester.tap(_card('nimbus 0 Alder'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(rig.app.location, '/title');
    final asked = rig.calls;
    final notes = _FrameNotes(tester);
    rig.warn();
    await tester.pump();
    tester.view.viewPadding = const FakeViewPadding(left: 96, top: 48);
    tester.view.padding = const FakeViewPadding(left: 96, top: 48);
    await tester.pump();
    expect(tester.takeException(), isNull, reason: 'under the page');
    await tester.pump();
    expect(rig.calls, asked, reason: 'nothing under the page');

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(tester.takeException(), isNull, reason: 'at the pop');
    await tester.pump(const Duration(seconds: 1));
    expect(rig.app.location, '/search');
    expect(rig.sources.asked.skip(asked.searches), [
      a.id,
      b.id,
    ], reason: 'the kept query, once, at the pop');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    expect(_card('nimbus 0 Alder'), findsOneWidget);
    expect(rig.calls.searches, asked.searches + 2);
    for (final (frame, drawn) in notes.shown.indexed) {
      expect(drawn.field, 'nimbus', reason: 'frame $frame');
      expect(drawn.idle, isFalse, reason: 'frame $frame: no idle body');
    }
    expect(rig.log.added, ['nimbus']);
    expect(rig.told.restores, ['nimbus'], reason: "the return's alone");
  });

  testWidgets("under a title the screen built again by the page's text "
      'scale and padding runs nothing owed until the pop (P1)', (tester) async {
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final a = skyEntry('com.alder', name: 'Alder');
    final b = skyEntry('com.birch', name: 'Birch');
    final rig = await _start(tester, providers: [a, b]);
    await rig.submit('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    await tester.tap(_card('nimbus 0 Alder'));
    await tester.pumpAndSettle();
    expect(rig.app.location, '/title');
    final asked = rig.calls;
    rig.warn();
    await tester.pump();
    final builds = _Builds();
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    await tester.pump();
    tester.view.viewPadding = const FakeViewPadding(left: 64, top: 32);
    tester.view.padding = const FakeViewPadding(left: 64, top: 32);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(builds.screen, greaterThan(0), reason: 'built again, covered');
    expect(rig.calls, asked, reason: 'its watches, active a moment, run none');
    expect(tester.takeException(), isNull);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(rig.sources.asked.skip(asked.searches), [a.id, b.id]);
    expect(rig.log.added, ['nimbus']);
  });

  testWidgets('a locale changed while away: the return draws the new '
      'language', (tester) async {
    final locale = ValueNotifier(const Locale('en'));
    addTearDown(locale.dispose);
    final a = skyEntry('com.alder', name: 'Alder');
    final b = skyEntry('com.birch', name: 'Birch');
    final rig = await _start(tester, providers: [a, b], locale: locale);
    await rig.submit('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    String status(AppLocalizations l10n) => searchStatusOf(
      l10n,
      const SearchSummary(providers: 2, answered: 2),
      TextDirection.ltr,
    );
    expect(find.text(status(_en)), findsOneWidget);
    final asked = rig.calls;

    await rig.goTab(AppDestination.home);
    locale.value = const Locale('hi');
    await tester.pumpAndSettle();
    await rig.goTab(AppDestination.search);
    final hi = lookupAppLocalizations(const Locale('hi'));
    expect(find.text(status(hi)), findsOneWidget);
    expect(find.text(hi.searchSectionResults(10)), findsNWidgets(2));
    expect(find.text(status(_en)), findsNothing);
    expect(find.text(_en.searchSectionResults(10)), findsNothing);
    expect(_card('nimbus 0 Alder'), findsOneWidget);
    expect(rig.calls, asked, reason: 'nothing asked');
  });

  testWidgets("two quick submits keep only the second's sections", (
    tester,
  ) async {
    final a = skyEntry('com.alder', name: 'Alder');
    final b = skyEntry('com.birch', name: 'Birch');
    final rig = await _start(tester, providers: [a, b]);
    await rig.submit('nimbus');
    await rig.submit('quartz');
    expect(rig.sources.searches.map((s) => s.query), [
      'nimbus',
      'nimbus',
      'quartz',
      'quartz',
    ]);
    // The first query's answers come late, after the second's calls.
    await rig.answer('nimbus');
    await rig.answer('quartz');
    await tester.pumpAndSettle();
    expect(_card('quartz 0 Alder'), findsOneWidget);
    expect(_card('quartz 0 Birch'), findsOneWidget);
    expect(_card('nimbus 0 Alder'), findsNothing);
    expect(_card('nimbus 0 Birch'), findsNothing);
    final asked = rig.calls;

    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expect(_editable(tester).controller.text, 'quartz');
    expect(_card('quartz 0 Alder'), findsOneWidget);
    expect(_card('nimbus 0 Alder'), findsNothing);
    expect(rig.calls, asked);
    expect(rig.log.added, ['nimbus', 'quartz']);
  });

  testWidgets(
    'a tab return to Search opens neither the panel nor the keyboard, '
    'wherever focus lands',
    (tester) async {
      final device = _panelPresets.currentValue!;
      final preset = device.preset;
      final tv = preset == FormFactorPreset.tv;
      final a = skyEntry('com.alder', name: 'Alder');
      final rig = await _start(
        tester,
        providers: [a],
        preset: preset,
        facts: device.facts,
        recents: ['zephyr', 'quartz bay'],
      );
      if (tv) {
        await rig.submitOnTv('nimbus');
      } else {
        await rig.submit('nimbus');
      }
      await rig.answer('nimbus');
      await tester.pumpAndSettle();
      // Focus in the field as Search goes: the field the return may give it
      // back to.
      if (tv) {
        // The submit left it there: since plan 3T a TV submits from the
        // field's entry, which gives focus back to the field, where 3G's
        // submit left it on the search button, two Lefts away (Ruling 3T-7).
        expectFocus('search-field');
      } else {
        await tester.tap(_field);
        await tester.pumpAndSettle();
        expect(_editable(tester).focusNode.hasFocus, isTrue);
        // The panel the tap opened: the recents that match the query.
        expect(_recents(tester), ['nimbus'], reason: 'before the leave');
      }
      await tester.pumpAndSettle();

      await rig.goTab(AppDestination.home);
      expect(tester.testTextInput.isVisible, isFalse);
      final notes = _FrameNotes(tester);
      await rig.comeBack(notes);
      await tester.pumpAndSettle();
      for (final (frame, drawn) in notes.shown.indexed) {
        expect(drawn.panel, isFalse, reason: 'frame $frame: no panel');
        expect(drawn.results, isTrue, reason: 'frame $frame: the results');
      }
      expect(find.byType(SearchPanel), findsNothing);
      expect(tester.testTextInput.isVisible, isFalse, reason: 'no keyboard');
      expect(_card('nimbus 0 Alder'), findsOneWidget);
      if (tv) return;
      // The person's own tap still opens the panel, and the keyboard. The
      // panel is the field's query's, as before the leave (3G's final
      // review, lens A's M1): its recents that match it, not the empty
      // field's.
      await tester.tap(_field);
      await tester.pumpAndSettle();
      expect(find.byType(SearchPanel), findsOneWidget, reason: 'the panel');
      expect(tester.testTextInput.isVisible, isTrue, reason: 'the keyboard');
      expect(_recents(tester), ['nimbus'], reason: "the field's query's");
    },
    variant: _panelPresets,
  );

  testWidgets('a return under a page pushed over Search, its list not laid '
      'out, keeps the place for the pop', (tester) async {
    final rig = await _start(tester, providers: _six);
    await rig.submit('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    _listOf(tester)!.jumpTo(640);
    await tester.pump();
    _railOf(tester, _six[2]).jumpTo(150);
    await tester.pumpAndSettle();
    final opened = _six.firstWhere(
      (entry) =>
          findStop('search-${entry.id}.viewAll')
              .hitTestable()
              .evaluate()
              .isNotEmpty,
    );
    await tester.tap(findStop('search-${opened.id}.viewAll'));
    await tester.pumpAndSettle();
    expect(find.byType(GridPage), findsOneWidget);

    // Away and back under the page: the list is built again under it, and
    // not laid out; away again, then back, and the page pops.
    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expect(find.byType(GridPage), findsOneWidget);
    expect(_listOf(tester)?.hasContentDimensions, isFalse);
    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expect(find.byType(GridPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(GridPage), findsNothing);
    expect(_listOf(tester)!.pixels, 640);
    expect(_railOf(tester, _six[2]).pixels, 150);
  });

  testWidgets('a return under a pushed page at a kept offset survives a '
      'text-scale change under the page', (tester) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final rig = await _start(tester, providers: _six);
    await rig.submit('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    _listOf(tester)!.jumpTo(640);
    await tester.pumpAndSettle();
    final opened = _six.firstWhere(
      (entry) =>
          findStop('search-${entry.id}.viewAll')
              .hitTestable()
              .evaluate()
              .isNotEmpty,
    );
    await tester.tap(findStop('search-${opened.id}.viewAll'));
    await tester.pumpAndSettle();
    expect(find.byType(GridPage), findsOneWidget);
    await rig.goTab(AppDestination.home);
    await rig.goTab(AppDestination.search);
    expect(find.byType(GridPage), findsOneWidget);
    expect(
      _listOf(tester)?.hasContentDimensions,
      isFalse,
      reason: 'made at its kept offset under the page, not laid out',
    );

    // The text's scale changes the sections' extents, so the list is built
    // again under the page, before any layout of it.
    final builds = _Builds();
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    await tester.pump();
    await tester.pump();
    expect(builds.list, greaterThan(0), reason: 'built again under the page');
    expect(tester.takeException(), isNull, reason: 'under the page');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'at the pop');
    expect(find.byType(GridPage), findsNothing);
    expect(
      _listOf(tester)!.pixels,
      640,
      reason: 'its first layout takes the offset as it was kept',
    );
  });

  testWidgets('a critical warning while away, then a return under a page '
      'pushed over Search: nothing is asked until the pop, then the kept '
      'query runs once, with no history and no idle body', (tester) async {
    final entries = _six.take(3).toList();
    final rig = await _start(tester, providers: entries, recents: ['zephyr']);
    await rig.submit('nimbus');
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    _listOf(tester)!.jumpTo(300);
    await tester.pumpAndSettle();
    final generation = _state(tester).generation;
    final opened = entries.firstWhere(
      (entry) =>
          findStop('search-${entry.id}.viewAll')
              .hitTestable()
              .evaluate()
              .isNotEmpty,
    );
    await tester.tap(findStop('search-${opened.id}.viewAll'));
    await tester.pumpAndSettle();
    expect(find.byType(GridPage), findsOneWidget);
    final asked = rig.calls;

    await rig.goTab(AppDestination.home);
    rig.warn();
    await tester.pump();
    await rig.goTab(AppDestination.search);
    expect(find.byType(GridPage), findsOneWidget, reason: 'still over Search');
    for (var frame = 0; frame < 3; frame++) {
      await tester.pump();
    }
    await tester.pump(const Duration(seconds: 1));
    expect(rig.calls, asked, reason: 'nothing asked under the page');
    expect(rig.told.restores, ['nimbus'], reason: 'handed as the screen came');
    // Its text is built at layout, which a covered page doesn't get: the
    // body's message is read instead.
    final body = find.descendant(
      of: find.byType(SearchScreen, skipOffstage: false),
      matching: find.byType(PlainMessage, skipOffstage: false),
      skipOffstage: false,
    );
    expect(
      tester.widget<PlainMessage>(body).title,
      _en.loading,
      reason: 'the still searching line, under the page',
    );

    final notes = _FrameNotes(tester);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(GridPage), findsNothing);
    expect(
      rig.calls.searches,
      asked.searches + entries.length,
      reason: 'the kept query, once, at the pop',
    );
    expect(
      rig.sources.searches.skip(asked.searches).map((s) => s.query),
      everyElement('nimbus'),
    );
    await rig.answer('nimbus');
    await tester.pumpAndSettle();
    expect(_card('nimbus 0 alder'), findsOneWidget);
    expect(_state(tester).generation, isNot(generation), reason: 'a new run');
    expect(_listOf(tester)!.pixels, 0, reason: 'its list at its top');
    expect(rig.calls.searches, asked.searches + entries.length, reason: 'once');
    expect(notes.shown, isNotEmpty);
    for (final (frame, drawn) in notes.shown.indexed) {
      expect(drawn.idle, isFalse, reason: 'frame $frame: no idle body');
      expect(drawn.panel, isFalse, reason: 'frame $frame: no panel');
      expect(drawn.field, 'nimbus', reason: 'frame $frame');
    }
    expect(rig.log.added, ['nimbus'], reason: 'no history added');
    expect(rig.told.restores, ['nimbus'], reason: 'handed once');
    expect(rig.told.submits, ['nimbus'], reason: "the first query's alone");
  });
}
