// Plan 3T (Task 3T-7; Rulings 3T-5, 3T-8, 3T-13(b), (d), (e) and (f), 3T-14
// and 3T-28): U3's focus order on a TV, TVN-14 and TVN-15.
//
// - **The band:** field, ×, scope, provider; scoped, the dimmed scope pill is
//   skipped; the field takes no Left or Right, and its start enters the rail.
// - **The grid:** Down from the field or its × enters it on `a`, and Up from
//   its top row goes back to the field; its start-most keys go on to the
//   rail; Down from its action row lands on Search, and from there stays.
// - **End's chain** from the grid's end-most keys: the panel's line nearest
//   the key while the panel shows; else the results' entry, a chip's Retry,
//   else the check section's Verify, else the first section with hits on its
//   remembered card, a requested entry that waits for a card brought back
//   counting as moved (Ruling 3T-28); else a message's primary through the
//   column; else focus stays.
// - **The results column** (`search-column`): Down from a pill is the
//   panel's nearest line while it shows, else the results' entry; Up from the
//   first band, the panel's top or a message's primary goes to the pills,
//   never the field; start from a first card, a chip, the check section or a
//   panel line goes to the grid key at its height, never the rail.
// - **First focus** is the field on a fresh entry, and a state that comes
//   late takes nothing; a submit from the grid keeps focus on its key.
// - **The keyline** (Ruling 3T-13(e)): a section entered has its top on the
//   results column's top, within the list's extents, the column staying at
//   its top for the band and the first section while its slot lies whole in
//   the view there; Up into a section out of view, and into the next group,
//   jumps (Ruling 3T-13(f)).
// - **Every stop U3 shows** answers each of the four presses with a stop
//   that is shown, or keeps focus; a line of the panel, a recent's or a
//   suggestion's, keeps start and end between its row and its button.
// - **`typing`'s latch** (Ruling 3T-9): a landing on the grid on the way to
//   a card starts no edit.
//
// Every case runs the app's real router (`pumpRouterApp`) at Search, so the
// shell's TV rail is there to go to, over fake sources the case answers
// (`searchOverrides`), on TV-low and on a TV of 4 GB, in both directions:
// "start" and "end" are the page's sides, while the grid lays itself out
// left to right in either (Ruling 3T-3). Every provider, host, query and
// title is made up.
import 'dart:async' show StreamController, unawaited;

import 'package:flutter/rendering.dart' show RenderClipRect;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusGroup,
        FocusMemory,
        FocusStop,
        NfLetterGrid,
        pickInDirection;
import 'package:sky_core/sky_core.dart' show AppDestination, DeviceFacts;
import 'package:sky_extensions/sky_extensions.dart'
    show
        ExtensionNeedsPerson,
        ExtensionNetworkFailed,
        ExtensionTimedOut,
        LaneLimits;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        expectFocus,
        findStop,
        focusedStopId,
        letterGridPath,
        letterGridPresses,
        press,
        recordOffsets;
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProvider, SearchableProviders, searchableProvidersProvider;
import 'package:skystream/common/metadata/search_suggestions.dart'
    show kSearchSuggestionDelay;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/search/search_history.dart';
import 'package:skystream/common/search/search_u3.dart';
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/presentation/search_bar.dart'
    show SearchQueryBar;
import 'package:skystream/features/search/presentation/search_panel.dart'
    show SearchPanel;
import 'package:skystream/features/search/presentation/search_results_view.dart'
    show SearchResultsView;
import 'package:skystream/features/search/search.dart';
import 'package:skystream/l10n/generated/app_localizations.dart'
    show AppLocalizations, lookupAppLocalizations;

import '../../support/pump_router_app.dart';
import '../../support/search_fakes.dart';
import '../home/support/home_screen_fakes.dart' show tvLowFacts, tvMidFacts;
import 'support/held_search.dart';

/// The TV preset's size, in dp.
const Size _screen = Size(960, 540);

/// The letter grid's group: each key's stop is `search-grid.<key>`.
const String _grid = 'search-grid';

/// The stop of the field, and of its ×.
const String _field = 'search-field';
const String _clear = 'search-field.clear';

/// The pills' stops: the scope pill, and the provider pill while scoped.
const String _scope = 'search-scope';
const String _provider = 'search-provider';

/// Search's item on the shell's TV rail.
const String _rail = 'rail.search';

/// The recents the panel shows before a query, newest first.
const _recents = ['alpha', 'beta', 'gamma'];

/// Lanes wide enough that every section is asked at once.
const _wide = LaneLimits(js: 64, cloudstream: 64, http: 64);

/// A TV a case runs on: its device facts, and the direction the page reads
/// in.
typedef _Tv = ({DeviceFacts facts, TextDirection direction});

/// The TVs a case runs on, each named by its class and its direction. The
/// one a case runs on is [_tv], whichever set of them it runs on.
final class _Tvs extends ValueVariant<_Tv> {
  _Tvs(super.values);

  @override
  Future<_Tv> setUp(_Tv value) async => _tv = await super.setUp(value);

  @override
  String describeValue(_Tv value) =>
      '${identical(value.facts, tvLowFacts) ? 'TV-low' : 'a 4 GB TV'}, '
      '${value.direction.name}';
}

/// TV-low, whose list builds nothing past its view (lever 1), and a TV of
/// 4 GB, which keeps a section past each edge, each in both directions.
final _tvs = _Tvs({
  for (final facts in const [tvLowFacts, tvMidFacts])
    for (final direction in const [TextDirection.ltr, TextDirection.rtl])
      (facts: facts, direction: direction),
});

/// TV-low alone, in both directions.
final _tvLow = _Tvs({
  for (final direction in const [TextDirection.ltr, TextDirection.rtl])
    (facts: tvLowFacts, direction: direction),
});

/// The TV the running case runs on, as its variant sets it up: a value of
/// [_tvs] or of [_tvLow]. A variant's own `currentValue` keeps its last
/// value after its cases, so the cases read this one.
_Tv? _tv;

/// A history that holds [_entries], newest first, and takes nothing.
final class _History extends SearchHistory {
  _History(this._entries);

  final List<String> _entries;

  @override
  Stream<List<String>> build() => Stream.value(List.unmodifiable(_entries));

  @override
  Future<void> add(String query) async {}

  @override
  Future<void> remove(String query) async {}

  @override
  Future<void> clear() async {}
}

/// The app on its real router, with what a case reads and answers.
final class _Rig {
  _Rig._(this.tester, this.app, this.sources, this.direction);

  final WidgetTester tester;
  final RouterHarness app;
  final FakeSearchSources sources;

  /// The direction the page reads in.
  final TextDirection direction;

  bool get _ltr => direction == TextDirection.ltr;

  /// The page's words, which right to left are Arabic.
  AppLocalizations get words =>
      lookupAppLocalizations(Locale(_ltr ? 'en' : 'ar'));

  /// The press toward the page's start: Left left to right, Right right to
  /// left.
  String get start => _ltr ? 'L' : 'R';

  /// The press toward the page's end.
  String get end => _ltr ? 'R' : 'L';

  /// The page's start as a side of the screen, as a press goes.
  TraversalDirection get startSide =>
      _ltr ? TraversalDirection.left : TraversalDirection.right;

  /// The page's end as a side of the screen.
  TraversalDirection get endSide =>
      _ltr ? TraversalDirection.right : TraversalDirection.left;

  ProviderContainer get container => app.container;

  /// The search's controller.
  SearchScreenController get controller =>
      container.read(searchScreenControllerProvider.notifier);

  /// Goes to the tab [destination], as the app's navigator does, and lets it
  /// settle.
  Future<void> goTab(AppDestination destination) async {
    container.read(appNavigatorProvider).goTab(destination);
    await tester.pumpAndSettle();
  }
}

/// [count] SkyStream entries, `com.<prefix><i>` named `<PREFIX><i>`.
List<SearchableProvider> _entries(int count, {String prefix = 's'}) => [
  for (var i = 0; i < count; i++)
    skyEntry('com.$prefix$i', name: '${prefix.toUpperCase()}$i'),
];

/// The made-up host whose check the [index]th needing section waits on.
String _host(int index) => 'h$index.site.test';

/// Pumps the app on its real router at [location], Search's tab unless the
/// case starts elsewhere, laid out as the variant's TV in its direction,
/// over fake sources, the view of [providers] or the [views] a case gives,
/// wide lanes, the host checks [checks], a history of [recents] and TMDB's
/// client [tmdb], else one with no key, and lets it settle.
Future<_Rig> _start(
  WidgetTester tester, {
  List<SearchableProvider> providers = const [],
  Stream<SearchableProviders>? views,
  FakeSearchHostChecks? checks,
  List<String> recents = const [],
  String location = '/search',
  KeyedTmdb? tmdb,
  bool held = false,
}) async {
  final tv = _tv!;
  final sources = FakeSearchSources();
  final app = await pumpRouterApp(
    tester,
    preset: FormFactorPreset.tv,
    textDirection: tv.direction,
    location: location,
    overrides: [
      ...searchOverrides(
        sources: sources,
        views: views ?? Stream.value(viewOf(providers)),
        limits: _wide,
        facts: tv.facts,
      ),
      hostChecksProvider.overrideWithValue(checks ?? FakeSearchHostChecks()),
      searchHistoryProvider.overrideWith(() => _History(recents)),
      tmdb?.override ?? KeylessTmdb().override,
      if (held) heldSearch,
    ],
  );
  await tester.pumpAndSettle();
  return _Rig._(tester, app, sources, tv.direction);
}

/// A broadcast stream of views the case gives, closed after it.
StreamController<SearchableProviders> _views() {
  final views = StreamController<SearchableProviders>.broadcast();
  // Not awaited (Ruling 2J-50, C3): a paused subscription takes the close
  // only once resumed.
  addTearDown(() => unawaited(views.close()));
  return views;
}

/// Ten made-up titles of [entry]'s, or [count].
List<String> _titles(SearchableProvider entry, [int count = 10]) => [
  for (var n = 0; n < count; n++) 'Dune ${entry.name} $n',
];

/// TMDB's client with a made-up key, never printed, whose network answers
/// each request it is sent with the films [titles], whatever the text:
/// [count] answers queued, more than a case sends.
KeyedTmdb _suggesting({
  List<String> titles = const ['Dune Express'],
  int count = 40,
}) {
  final tmdb = KeyedTmdb();
  for (var n = 0; n < count; n++) {
    tmdb.titles(titles);
  }
  return tmdb;
}

/// Waits out the suggestions' 350 ms, and lets their answer land and the
/// screen settle.
Future<void> _settleSuggestions(WidgetTester tester) async {
  await tester.pump(kSearchSuggestionDelay);
  await tester.pump();
  await tester.pumpAndSettle();
}

/// Submits "dune" ([submitCheckQuery]), then answers each of [answer] with
/// [titles] titles, each of [none] with none, fails the [i]th of [needing]
/// for its host's check ([_host]), each of [timedOut] for its time and each
/// of [offline] for the network, and lets it settle. The rest search on.
Future<void> _search(
  _Rig rig, {
  List<SearchableProvider> answer = const [],
  List<SearchableProvider> none = const [],
  List<SearchableProvider> needing = const [],
  List<SearchableProvider> timedOut = const [],
  List<SearchableProvider> offline = const [],
  int titles = 10,
}) async {
  final tester = rig.tester;
  await submitCheckQuery(tester);
  for (final entry in answer) {
    rig.sources.searchOf(entry).answer(_titles(entry, titles));
  }
  for (final entry in none) {
    rig.sources.searchOf(entry).answer(const []);
  }
  for (final (index, entry) in needing.indexed) {
    rig.sources
        .searchOf(entry)
        .fail(ExtensionNeedsPerson(entry.plugin, _host(index)));
  }
  for (final entry in timedOut) {
    rig.sources
        .searchOf(entry)
        .fail(ExtensionTimedOut(entry.plugin, const Duration(seconds: 60)));
  }
  for (final entry in offline) {
    rig.sources
        .searchOf(entry)
        .fail(ExtensionNetworkFailed(entry.plugin, 'made-up cause'));
  }
  await tester.pumpAndSettle();
}

/// Makes the check of the [index]th needing section's host, [entry]'s, one met
/// before every query of the case, which has no row in it.
void _forget(
  FakeSearchHostChecks checks,
  int index,
  SearchableProvider entry,
) => checks.put(hostCheckOf(_host(index), [entry], minutes: -5));

/// The host checks that stand a check row for each of [needing], the [i]th
/// on its own host ([_host]).
FakeSearchHostChecks _checksFor(List<SearchableProvider> needing) {
  final checks = FakeSearchHostChecks();
  for (final (index, entry) in needing.indexed) {
    checks.put(hostCheckOf(_host(index), [entry]));
  }
  return checks;
}

/// The stop of the grid's key [key]: a letter or a digit, or `space`,
/// `backspace`, `clear`, `keyboard` or `submit`.
String _key(String key) => '$_grid.$key';

/// The grid's action row, left to right. Search has the row under it to
/// itself (plan 3I, STV1 and STV2).
const _actions = ['space', 'backspace', 'clear', 'keyboard'];

/// Every key of the grid, by its stop's last part.
final _allKeys = [
  for (final row in NfLetterGrid.letterRows) ...row.split(''),
  ..._actions,
  'submit',
];

/// The grid's keys on the page's [start] side, or its end side, top to
/// bottom: a column of the grid, which lays itself out left to right in
/// either direction (Ruling 3T-3), so the page's start is its left left to
/// right and its right right to left.
List<String> _column(TextDirection direction, {required bool start}) {
  final left = start == (direction == TextDirection.ltr);
  return [
    for (final row in NfLetterGrid.letterRows)
      left ? row[0] : row[row.length - 1],
    left ? _actions.first : _actions.last,
    'submit',
  ];
}

/// The results' scroll view, keyed `search-sections`.
final Finder _sectionsView = find.byKey(
  const ValueKey<String>('search-sections'),
);

/// The results' scroll position.
ScrollPosition _position(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(of: _sectionsView, matching: find.byType(Scrollable))
          .first,
    )
    .position;

/// The results' scroll position, found offstage too: under the panel that
/// lies over held results (Ruling 3T-9).
ScrollPosition _hiddenPosition(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byKey(
              const ValueKey<String>('search-sections'),
              skipOffstage: false,
            ),
            matching: find.byType(Scrollable, skipOffstage: false),
            skipOffstage: false,
          )
          .first,
    )
    .position;

/// The results' view on screen: the results column's body, whose top is
/// U3's keyline (Ruling 3T-13(e)).
Rect _view(WidgetTester tester) => tester.getRect(_sectionsView);

/// The slot of [entry]'s section in the list, built: the section with the
/// gap after it.
Finder _slot(SearchableProvider entry) => find.byWidgetPredicate(
  (widget) => widget is Padding && widget.key == ValueKey<String>(entry.id),
  description: 'the slot of ${entry.name}',
  skipOffstage: false,
);

/// The top of [entry]'s section on screen: its slot's.
double _topOf(WidgetTester tester, SearchableProvider entry) =>
    tester.getRect(_slot(entry)).top;

/// Where [entry]'s section lies in the list: the offset of its slot's top,
/// read from the slot on screen, and the slot's extent.
({double top, double extent}) _placeOf(
  WidgetTester tester,
  SearchableProvider entry,
) {
  final rect = tester.getRect(_slot(entry));
  return (
    top: rect.top - _view(tester).top + _position(tester).pixels,
    extent: rect.height,
  );
}

/// The stop of [entry]'s section's card at [index].
String _card(SearchableProvider entry, int index) =>
    'search-${entry.id}.$index';

/// The stop of [entry]'s chip, a stop while it offers Retry.
String _chip(SearchableProvider entry) => 'search-chips.${entry.id}';

/// The context the cases read the focus engine and the route through: the
/// grid's, so no case makes the screen itself hear its route.
BuildContext _gridContext(WidgetTester tester) =>
    tester.element(find.byType(NfLetterGrid));

/// The key of Search's route, which its focus is remembered by.
Object _routeKey(WidgetTester tester) =>
    FocusMemory.routeKeyOf(_gridContext(tester));

/// The focus engine's memory.
FocusMemory _memory(WidgetTester tester) =>
    FocusMemory.of(_gridContext(tester));

/// Focuses the stop [stop] on Search's route, as the focus engine does, and
/// lets it settle.
Future<void> _focus(WidgetTester tester, String stop) async {
  final context = _gridContext(tester);
  expect(
    FocusEngine.of(context).focusStop(FocusMemory.routeKeyOf(context), stop),
    isTrue,
    reason: stop,
  );
  await tester.pumpAndSettle();
  expectFocus(stop);
}

/// Presses [key], lets it settle and expects focus on [stop].
Future<void> _step(WidgetTester tester, String key, String stop) async {
  await press(tester, key);
  await tester.pumpAndSettle();
  expectFocus(stop);
}

/// The box on screen of the stop [id], built.
Rect _rectOf(WidgetTester tester, String id) =>
    tester.getRect(findStop(id, skipOffstage: false));

/// The index in [boxes] of the one whose centre lies nearest [source]'s.
int _nearestCentre(Rect source, List<Rect> boxes) {
  var best = 0;
  for (var i = 1; i < boxes.length; i++) {
    if ((boxes[i].center - source.center).distance <
        (boxes[best].center - source.center).distance) {
      best = i;
    }
  }
  return best;
}

/// The grid key a press toward the page's start from the stop [stop] lands
/// on (Ruling 3T-5): of the grid's keys, the one that press finds by the
/// engine's own pick, in the stop's band, the page's direction breaking a
/// tie, else the one whose centre lies nearest the stop's.
String _keyAt(WidgetTester tester, _Rig rig, String stop) {
  final keys = [for (final key in _allKeys) _key(key)];
  final boxes = [for (final key in keys) _rectOf(tester, key)];
  final source = _rectOf(tester, stop);
  final picked =
      pickInDirection(
        source,
        boxes,
        rig.startSide,
        textDirection: rig.direction,
      ) ??
      _nearestCentre(source, boxes);
  return keys[picked];
}

/// The panel's lines, top to bottom: each line's group and its box. On a TV
/// the Clear row's line, `search-panel.clear-line`, ends the recents (Ruling
/// 3T-9).
List<({String id, Rect rect})> _lines(WidgetTester tester) => [
  for (final element
      in find
          .byWidgetPredicate(
            (widget) =>
                widget is FocusGroup &&
                (widget.id.startsWith('search-panel.recent-line.') ||
                    widget.id == 'search-panel.clear-line' ||
                    widget.id.startsWith('search-panel.suggestion-line.')),
          )
          .evaluate())
    (
      id: (element.widget as FocusGroup).id,
      rect: tester.getRect(find.byWidget(element.widget)),
    ),
];

/// The stop a line's group [line] is entered on from outside it, nearest
/// the press: `search-panel.recent-line.<i>`'s `search-panel.recent.<i>`,
/// and the Clear row's line's `search-panel.clear` (Ruling 3T-9).
String _lineStop(String line) => line == 'search-panel.clear-line'
    ? 'search-panel.clear'
    : line
          .replaceFirst('recent-line.', 'recent.')
          .replaceFirst('suggestion-line.', 'suggestion.');

/// The panel's line a press [side] from the stop [stop] enters (Ruling
/// 3T-5): the line that lies that way, by the engine's own pick in
/// [direction], else the line whose centre lies nearest the stop's.
String _lineNear(
  WidgetTester tester,
  String stop,
  TraversalDirection side, {
  TextDirection direction = TextDirection.ltr,
}) {
  final lines = _lines(tester);
  final source = _rectOf(tester, stop);
  final boxes = [for (final line in lines) line.rect];
  final picked =
      pickInDirection(source, boxes, side, textDirection: direction) ??
      _nearestCentre(source, boxes);
  return _lineStop(lines[picked].id);
}

/// U3's clip of the results column: the one `ClipRect` in U3 with a
/// clipper of its own.
final Finder _columnClipper = find.descendant(
  of: find.byType(SearchU3),
  matching: find.byWidgetPredicate(
    (widget) => widget is ClipRect && widget.clipper != null,
  ),
);

/// U3's clip of the results column, on screen.
Rect _columnClip(WidgetTester tester) {
  final clip = tester.renderObject<RenderClipRect>(_columnClipper);
  return MatrixUtils.transformRect(
    clip.getTransformTo(null),
    clip.clipper!.getClip(clip.size),
  );
}

/// Whether the stop [id] shows: it is built onstage, and its box lies at
/// least in part on the screen and, for a stop in the results column, in
/// the column's clip. A stop of the shell's rail shows while it is built.
bool _shows(WidgetTester tester, String id) {
  final found = findStop(id);
  if (found.evaluate().isEmpty) return false;
  if (id.startsWith('rail.')) return true;
  final rect = tester.getRect(found);
  if (!rect.overlaps(Offset.zero & _screen)) return false;
  final inColumn = find
      .ancestor(of: found, matching: _columnClipper)
      .evaluate()
      .isNotEmpty;
  return !inColumn || rect.overlaps(_columnClip(tester));
}

/// The stops Search's screen shows, by their ids, in the order they were
/// built: each one built onstage that can take focus and shows ([_shows]).
List<String> _shownStops(WidgetTester tester) => [
  for (final stop in tester.widgetList<FocusStop>(
    find.descendant(
      of: find.byType(SearchScreen),
      matching: find.byType(FocusStop),
    ),
  ))
    if (stop.focusNode.canRequestFocus && _shows(tester, stop.id)) stop.id,
];

/// The field's editable text.
EditableText _editable(WidgetTester tester) => tester.widget<EditableText>(
  find.descendant(of: findStop(_field), matching: find.byType(EditableText)),
);

/// The pills that are stops now, in the band's order.
List<String> _pills(WidgetTester tester) => [
  for (final pill in const [_scope, _provider])
    if (findStop(pill).evaluate().isNotEmpty &&
        tester.widget<FocusStop>(findStop(pill)).focusNode.canRequestFocus)
      pill,
];

/// Presses OK on the grid's key [key], focused first, and lets it settle.
Future<void> _type(WidgetTester tester, String key) async {
  await _focus(tester, _key(key));
  await press(tester, 'O');
  await tester.pumpAndSettle();
}

/// The widgets whose builds a D-pad move must not make (the Global
/// Constraints): the screen's frame, U3, the results' view, a section's slot
/// and its view, the grid, the bar and the panel, by their types' names.
const _frameAndParts = {
  'SearchScreen',
  'SearchU3',
  'SearchResultsView',
  '_SectionSlot',
  'SearchSectionView',
  'NfLetterGrid',
  'SearchQueryBar',
  'SearchPanel',
};

/// How many times each of [_frameAndParts] was built again while [act] ran,
/// by its type's name, as the framework notes each element it builds
/// (`debugOnRebuildDirtyWidget`): each build of an element built before
/// [act], and each but the first of one it mounts. A first build, as of a
/// slot scrolled into view, is no build again. The framework's own
/// `builtOnce` reads true only while it prints its builds, so the elements
/// are told apart here.
Future<Map<String, int>> _rebuilds(Future<void> Function() act) async {
  final counts = <String, int>{};
  final built = <Element>{
    ...find
        .byWidgetPredicate(
          (widget) => _frameAndParts.contains(widget.runtimeType.toString()),
          skipOffstage: false,
        )
        .evaluate(),
  };
  final kept = debugOnRebuildDirtyWidget;
  debugOnRebuildDirtyWidget = (element, builtOnce) {
    kept?.call(element, builtOnce);
    final name = element.widget.runtimeType.toString();
    if (_frameAndParts.contains(name) && !built.add(element)) {
      counts[name] = (counts[name] ?? 0) + 1;
    }
  };
  try {
    await act();
  } finally {
    debugOnRebuildDirtyWidget = kept;
  }
  return counts;
}

/// The step a press of the sweep settles in ([_everyPress]): a whole second,
/// so the kit's focus and reveal motions end within one frame, where
/// `pumpAndSettle`'s own 100 ms steps take several.
const Duration _sweepStep = Duration(seconds: 1);

/// A line of the panel's row and the button at its end, by the stop [id] of
/// either: a recent's row and its ×, `search-panel.recent.<i>` and its
/// `.remove`, or a suggestion's row and its fill arrow, `.fill`. Null for
/// any other stop.
({String row, String button})? _lineOf(String id) {
  final match = RegExp(
    r'^search-panel\.(recent|suggestion)\.(\d+)(\.remove|\.fill)?$',
  ).firstMatch(id);
  if (match == null) return null;
  final row = 'search-panel.${match[1]}.${match[2]}';
  return (row: row, button: match[1] == 'recent' ? '$row.remove' : '$row.fill');
}

/// Whether the stop [id] is the panel's: a line's row or button, or Clear's.
bool _inPanel(String id) => id.startsWith('search-panel.');

/// Each of the four presses from each stop Search's screen shows in the
/// state [when] names ([_shownStops]), or each of those [only] keeps, focus
/// put back on the stop first and the list at its top: each lands on a stop
/// that shows, as [_shows] reads it, or keeps focus. A line of the panel, a
/// row group ([_lineOf]), keeps its two stops together: the press toward
/// the page's start from its button lands on its row, and the press toward
/// the end from its row on its button.
///
/// It settles lighter than a case's own steps: each focus and each press in
/// whole-second steps ([_sweepStep]); the list put back only when a press
/// moved it; and the landing read from the one stop that has focus, against
/// the column's clip read once for the state.
Future<void> _everyPress(
  WidgetTester tester,
  String when, {
  bool Function(String stop)? only,
}) async {
  final stops = [
    for (final stop in _shownStops(tester))
      if (only == null || only(stop)) stop,
  ];
  expect(stops, isNotEmpty, reason: when);
  final clipper = _columnClipper.evaluate().single;
  final clip = _columnClip(tester);
  final list = _sectionsView.evaluate().isEmpty ? null : _position(tester);
  final screen = Offset.zero & _screen;
  final ltr = _tv!.direction == TextDirection.ltr;
  final start = ltr ? 'L' : 'R';
  final end = ltr ? 'R' : 'L';
  for (final stop in stops) {
    final line = _lineOf(stop);
    for (final key in const ['U', 'D', 'L', 'R']) {
      if (list != null && list.pixels != 0) {
        list.jumpTo(0);
        await tester.pumpAndSettle(_sweepStep);
      }
      final found = findStop(stop).evaluate();
      if (found.isEmpty) continue;
      final context = found.first;
      expect(
        FocusEngine.of(context)
            .focusStop(FocusMemory.routeKeyOf(context), stop),
        isTrue,
        reason: '$when: $stop',
      );
      await tester.pumpAndSettle(_sweepStep);
      expectFocus(stop);
      await press(tester, key);
      await tester.pumpAndSettle(_sweepStep);
      final now = focusedStopId();
      expect(now, isNotNull, reason: '$when: $key from $stop');
      if (line != null && stop == line.button && key == start) {
        expect(now, line.row, reason: '$when: $key from $stop');
      } else if (line != null && stop == line.row && key == end) {
        expect(now, line.button, reason: '$when: $key from $stop');
      }
      if (now == stop) continue;
      // As [_shows] reads it: built onstage, on the screen, and in the
      // column's clip while in the column; a rail's stop while built.
      final landed = findStop(now!).evaluate();
      var shows = landed.isNotEmpty;
      if (shows && !now.startsWith('rail.')) {
        final element = landed.first;
        final box = element.renderObject! as RenderBox;
        final rect = MatrixUtils.transformRect(
          box.getTransformTo(null),
          Offset.zero & box.size,
        );
        var inColumn = false;
        element.visitAncestorElements((ancestor) {
          inColumn = identical(ancestor, clipper);
          return !inColumn;
        });
        shows = rect.overlaps(screen) && (!inColumn || rect.overlaps(clip));
      }
      expect(shows, isTrue, reason: '$when: $key from $stop lands on $now');
    }
  }
}

void main() {
  testWidgets('first focus is the field on a fresh entry', (tester) async {
    // A first entry from another tab, with no extension to search: the
    // state's primary, Go to Extensions, is built from the screen's first
    // build, and takes nothing (Rulings 3T-8 and 3T-13(d)).
    final rig = await _start(tester, location: '/home');
    rig.container.listen(searchableProvidersProvider, (_, _) {});
    await tester.pumpAndSettle();
    await rig.goTab(AppDestination.search);
    expect(findStop('search-extensions'), findsOneWidget);
    expectFocus(_field);

    // A cold open at Search, providers listed: the field.
    await _start(tester, providers: _entries(2));
    expectFocus(_field);
  }, variant: _tvs);

  testWidgets('a state that comes late takes nothing: focus stays on the '
      'field', (tester) async {
    final views = _views();
    final rig = await _start(tester, views: views.stream);
    expectFocus(_field);
    // No extension to search, heard after the first focus: its primary
    // comes late.
    views.add(viewOf(const []));
    await tester.pumpAndSettle();
    expect(findStop('search-extensions'), findsOneWidget);
    expectFocus(_field);

    // A query's states, each come late: nothing found, narrowed to one
    // provider, with Search all; then failed, with Retry.
    final [a, b] = _entries(2);
    views.add(viewOf([a, b]));
    await tester.pumpAndSettle();
    await _search(rig, none: [a, b]);
    rig.controller.chooseProvider(a);
    await tester.pumpAndSettle();
    expect(findStop('search-all'), findsOneWidget);
    expectFocus(_field);
    await _search(rig, timedOut: [a]);
    expect(findStop('search-again'), findsOneWidget);
    expectFocus(_field);
  }, variant: _tvs);

  testWidgets("the band's order is field, ×, first pill, provider pill; with "
      'one provider chosen the '
      'dimmed first pill is skipped; the field takes no Left or Right', (
    tester,
  ) async {
    final [a, b] = _entries(2);
    final live = skyEntry('com.live', name: 'Lumen', kinds: liveKinds);
    final rig = await _start(tester, providers: [a, b, live]);
    // Text in the field, typed on the grid, so its × shows.
    await _step(tester, 'D', _key('a'));
    await press(tester, 'O');
    await _step(tester, 'U', _field);
    final controller = _editable(tester).controller;
    expect(controller.text, 'a');
    final caret = controller.selection;

    // Toward the end and back: field, ×, the two pills, the band's end.
    await _step(tester, rig.end, _clear);
    await _step(tester, rig.end, _scope);
    await _step(tester, rig.end, _provider);
    await _step(tester, rig.end, _provider);
    await _step(tester, rig.start, _scope);
    await _step(tester, rig.start, _clear);
    await _step(tester, rig.start, _field);
    // The field took no Left or Right: its caret stayed.
    expect(controller.selection, caret);

    // One chosen: the provider pill follows the ×, the dimmed first pill passed
    // over both ways.
    await _search(rig, answer: [a, b]);
    rig.controller.chooseProvider(a);
    await tester.pumpAndSettle();
    await _focus(tester, _field);
    await _step(tester, rig.end, _clear);
    await _step(tester, rig.end, _provider);
    await _step(tester, rig.end, _provider);
    await _step(tester, rig.start, _clear);
    await _step(tester, rig.start, _field);
    expect(controller.selection, caret);
  }, variant: _tvs);

  testWidgets('start from the field enters the rail', (tester) async {
    final rig = await _start(tester, providers: _entries(2));
    expectFocus(_field);
    await _step(tester, rig.start, _rail);
    // With text, its × beside it, and results under the band: the same.
    await _focus(tester, _key('d'));
    await press(tester, 'O');
    await _search(rig, answer: _entries(2));
    await _focus(tester, _field);
    await _step(tester, rig.start, _rail);
  }, variant: _tvs);

  testWidgets('Down from the field or its × enters the grid on a, and Up from '
      "the grid's top row goes to the field", (tester) async {
    final entries = _entries(3);
    final rig = await _start(tester, providers: entries);
    // With results built under the band: Down still enters the grid, the
    // field's node hearing it first (Ruling 3T-8).
    await _search(rig, answer: entries);
    expectFocus(_field);
    final offset = _position(tester).pixels;
    await _step(tester, 'D', _key('a'));
    expect(_position(tester).pixels, offset, reason: 'the list stays');
    for (final key in NfLetterGrid.letterRows.first.split('')) {
      await _focus(tester, _key(key));
      await _step(tester, 'U', _field);
    }

    // From the ×, which shows with text: through the bar's Focus.
    await _focus(tester, _key('k'));
    await press(tester, 'O');
    await _focus(tester, _field);
    await _step(tester, rig.end, _clear);
    await _step(tester, 'D', _key('a'));
  }, variant: _tvs);

  testWidgets("start from the grid's start-most keys goes on to the rail, Down "
      'from the action row lands on Search, and from Search it stays', (
    tester,
  ) async {
    final rig = await _start(tester, providers: _entries(2));
    for (final key in _column(rig.direction, start: true)) {
      await _focus(tester, _key(key));
      await _step(tester, rig.start, _rail);
    }
    for (final key in _actions) {
      await _focus(tester, _key(key));
      await _step(tester, 'D', _key('submit'));
    }
    await _step(tester, 'D', _key('submit'));
  }, variant: _tvs);

  testWidgets("end from the grid's end-most keys lands on the panel's line "
      'nearest the key while the panel shows', (tester) async {
    final rig = await _start(tester, providers: _entries(2), recents: _recents);
    // The recents' lines and, on a TV, the Clear row's after them (Ruling
    // 3T-9).
    expect(_lines(tester), hasLength(_recents.length + 1), reason: 'it shows');
    for (final key in _column(rig.direction, start: false)) {
      await _focus(tester, _key(key));
      final line = _lineNear(tester, _key(key), rig.endSide);
      await _step(tester, rig.end, line);
    }
  }, variant: _tvs);

  testWidgets('end from the grid with results lands on a chip\'s Retry, else '
      "the check section's Verify, else the first section with hits on its "
      'remembered card', (tester) async {
    final entries = _entries(4);
    final [s0, s1, s2, s3] = entries;
    final checks = _checksFor([s3]);
    final rig = await _start(tester, providers: entries, checks: checks);
    final key = _key(_column(rig.direction, start: false)[2]);

    // A chip's Retry: s1's, timed out, ahead of the check section.
    await _search(rig, answer: [s0, s2], timedOut: [s1], needing: [s3]);
    await _focus(tester, key);
    await _step(tester, rig.end, _chip(s1));

    // The check section, while no chip offers Retry: s3's says "site check".
    // On its Verify, though it was left on its chevron.
    await _search(rig, answer: [s0, s1, s2], needing: [s3]);
    expect(findStop(_chip(s3)), findsNothing, reason: 'no Retry');
    await _focus(tester, key);
    await _step(tester, rig.end, 'search-checks.verify');
    await _step(tester, rig.end, 'search-checks.sites');
    await _focus(tester, key);
    await _step(tester, rig.end, 'search-checks.verify');

    // The first section with hits, on the card it remembers: s0 searches
    // on, so s1's, left on its third card by Up to the pills.
    _forget(checks, 0, s3);
    await _search(rig, answer: [s1, s2, s3]);
    await _focus(tester, key);
    await _step(tester, rig.end, _card(s1, 0));
    await _step(tester, rig.end, _card(s1, 1));
    await _step(tester, rig.end, _card(s1, 2));
    await _step(tester, 'U', _provider);
    await _focus(tester, key);
    await _step(tester, rig.end, _card(s1, 2));
  }, variant: _tvs);

  testWidgets('end from the grid enters a first band that is built and in '
      "view, the section's, the chips' or the check section's, where _enter "
      'would leave the move to a key', (tester) async {
    final [s0, s1, s2] = _entries(3);
    final checks = FakeSearchHostChecks();
    final rig = await _start(tester, providers: [s0, s1, s2], checks: checks);
    // The section's: s0's slot, a little up the view and all of it built,
    // where the entry rule leaves Down to the engine. The action row's end
    // key lies in s1's band, so the column's nearest would be s1's.
    await _search(rig, answer: [s0, s1, s2]);
    _position(tester).jumpTo(_placeOf(tester, s0).top);
    await tester.pumpAndSettle();
    expect(_topOf(tester, s0), _view(tester).top);
    final key = _key(rig._ltr ? _actions.last : _actions.first);
    final band = _rectOf(tester, key);
    expect(
      band.top,
      greaterThan(_rectOf(tester, _card(s0, 0)).bottom),
      reason: "not s0's band",
    );
    expect(
      band.bottom,
      greaterThan(_rectOf(tester, _card(s1, 0)).top),
      reason: "s1's band",
    );
    await _focus(tester, key);
    await _step(tester, rig.end, _card(s0, 0));
    expect(
      _position(tester).pixels,
      0,
      reason:
          'the first section, whole from the start, keeps the column at '
          'its top',
    );

    // The chips': s1's Retry.
    await _search(rig, answer: [s0, s2], timedOut: [s1]);
    await _focus(tester, key);
    await _step(tester, rig.end, _chip(s1));

    // The check section's; and Down from a chip goes on to it.
    checks.put(hostCheckOf(_host(0), [s2]));
    await _search(rig, answer: [s0, s1], needing: [s2]);
    await _focus(tester, key);
    await _step(tester, rig.end, 'search-checks.verify');
    await _search(rig, answer: [s0], timedOut: [s1], needing: [s2]);
    await _focus(tester, key);
    await _step(tester, rig.end, _chip(s1));
    await _step(tester, 'D', 'search-checks.verify');
  }, variant: _tvs);

  testWidgets('end from the grid into a first section whose remembered card '
      "isn't built lands on that card once it is, not on the column's "
      'nearest', (tester) async {
    // Ruling 3T-28 (and Ruling 3T-35, N16): s0 searches on, so s1 is the
    // first section with hits, and s2 holds hits too.
    final [s0, s1, s2] = _entries(3);
    final rig = await _start(tester, providers: [s0, s1, s2]);
    await _search(rig, answer: [s1, s2], titles: 20);
    // s1's rail remembers its sixteenth card, which it hasn't built.
    final card = _card(s1, 15);
    _memory(tester)
        .remember(_routeKey(tester), 'search-${s1.id}', card, order: 15);
    expect(findStop(card, skipOffstage: false), findsNothing);
    // The list with s1's slot on the view's top: the action row's end key
    // then lies in s2's band, not in s1's.
    _position(tester).jumpTo(_placeOf(tester, s1).top);
    await tester.pumpAndSettle();
    expect(_topOf(tester, s1), _view(tester).top);
    final key = _key(rig._ltr ? _actions.last : _actions.first);
    final band = _rectOf(tester, key);
    final s1Cards = _rectOf(tester, _card(s1, 0));
    final s2Cards = _rectOf(tester, _card(s2, 0));
    expect(band.top, greaterThan(s1Cards.bottom), reason: "not s1's band");
    expect(band.bottom, greaterThan(s2Cards.top), reason: "s2's band");

    await _focus(tester, key);
    await press(tester, rig.end);
    await tester.pumpAndSettle();
    expectFocus(card);
  }, variant: _tvs);

  testWidgets('end from the grid with a message lands on its primary through '
      'the column: search-all, search-again or search-extensions', (
    tester,
  ) async {
    final views = _views();
    final rig = await _start(tester, views: views.stream);
    final key = _key(_column(rig.direction, start: false)[1]);

    // No extension to search: Go to Extensions.
    views.add(viewOf(const []));
    await tester.pumpAndSettle();
    await _focus(tester, key);
    await _step(tester, rig.end, 'search-extensions');

    // Nothing found, narrowed to one provider: Search all providers.
    final [a, b] = _entries(2);
    views.add(viewOf([a, b]));
    await tester.pumpAndSettle();
    await _search(rig, none: [a, b]);
    rig.controller.chooseProvider(a);
    await tester.pumpAndSettle();
    await _focus(tester, key);
    await _step(tester, rig.end, 'search-all');

    // Offline, every provider gone from the view, so no chip offers Retry:
    // the state's Retry.
    rig.controller.chooseProvider(null);
    await _search(rig, offline: [a, b]);
    views.add(viewOf(const []));
    await tester.pumpAndSettle();
    expect(findStop(_chip(a)), findsNothing);
    await _focus(tester, key);
    await _step(tester, rig.end, 'search-again');
  }, variant: _tvs);

  testWidgets('end from the grid stays when nothing answers: nothing found '
      'under All, or every section still searching with no chip or check '
      'row', (tester) async {
    final [a, b] = _entries(2);
    final rig = await _start(tester, providers: [a, b]);
    final key = _key(_column(rig.direction, start: false)[3]);

    // Every section still searching.
    await _search(rig);
    await _focus(tester, key);
    await _step(tester, rig.end, key);
    // Nothing waits: a section that answers after takes nothing.
    rig.sources.searchOf(a).answer(_titles(a));
    await tester.pumpAndSettle();
    expect(findStop(_card(a, 0)), findsOneWidget);
    expectFocus(key);

    // Nothing found under All.
    await _search(rig, none: [a, b]);
    await _focus(tester, key);
    await _step(tester, rig.end, key);
  }, variant: _tvs);

  testWidgets("Down from a pill lands on the panel's nearest line while it "
      "shows, else the results' entry, fromBar heard once", (tester) async {
    final [s0, s1, s2, s3] = _entries(4);
    final checks = _checksFor([s3]);
    final rig = await _start(
      tester,
      providers: [s0, s1, s2, s3],
      recents: _recents,
      checks: checks,
    );
    // The panel shows: the line nearest the pill below it.
    for (final pill in _pills(tester)) {
      await _focus(tester, pill);
      final line = _lineNear(
        tester,
        pill,
        TraversalDirection.down,
        direction: rig.direction,
      );
      await _step(tester, 'D', line);
    }
    // One hearer: of the Focus widgets round a pill in Search's screen, the
    // bar's alone hears its keys (Ruling 3T-13(b)).
    final hearers = find
        .ancestor(
          of: findStop(_provider),
          matching: find.byWidgetPredicate(
            (widget) => widget is Focus && widget.onKeyEvent != null,
          ),
        )
        .evaluate()
        .where(
          (element) => find
              .ancestor(
                of: find.byWidget(element.widget),
                matching: find.byType(SearchScreen),
              )
              .evaluate()
              .isNotEmpty,
        )
        .toList();
    expect(hearers, hasLength(1));
    expect(
      find.descendant(
        of: find.byWidget(hearers.single.widget),
        matching: find.byType(SearchQueryBar),
      ),
      findsOneWidget,
      reason: "the bar's",
    );

    // The results' entry: a chip's Retry.
    await _search(rig, answer: [s0, s2], timedOut: [s1], needing: [s3]);
    await _focus(tester, _provider);
    await _step(tester, 'D', _chip(s1));
    // The check section's Verify.
    await _search(rig, answer: [s0, s1, s2], needing: [s3]);
    await _focus(tester, _provider);
    await _step(tester, 'D', 'search-checks.verify');
    // The first section with hits, above three that search (plan 3I, decision
    // 6).
    _forget(checks, 0, s3);
    await _search(rig, answer: [s3]);
    await _focus(tester, _provider);
    await _step(tester, 'D', _card(s3, 0));
  }, variant: _tvs);

  testWidgets('Down from a pill lands on the first section with hits, past '
      'three that run again in their places, below the view: the list jumps '
      'once', (tester) async {
    final entries = _entries(4);
    await _start(tester, providers: entries, held: true);
    await holdSearch(
      tester,
      heldQuery(landedSections(entries, again: {0, 1, 2}, hits: 10)),
    );
    await _focus(tester, _provider);
    final offsets = recordOffsets(_position(tester));
    await _step(tester, 'D', _card(entries[3], 0));
    expect(offsets, hasLength(1), reason: 'one jump: $offsets');
  }, variant: _tvs);

  testWidgets('Up from the first band, the panel\'s top or a message\'s '
      'primary lands on the pills, never the field', (tester) async {
    final [s0, s1, s2, s3] = _entries(4);
    final views = _views();
    final checks = _checksFor([s3]);
    final rig = await _start(
      tester,
      views: views.stream,
      recents: _recents,
      checks: checks,
    );
    views.add(viewOf([s0, s1, s2, s3]));
    await tester.pumpAndSettle();
    // From [from], the bar remembering the field: Up lands on [pill].
    Future<void> up(String from, String pill) async {
      await _focus(tester, _field);
      await _focus(tester, from);
      await _step(tester, 'U', pill);
    }

    // The panel's top: its first line, the heading holding no Clear on a TV
    // (Ruling 3T-9), entered from the grid's top row.
    await _focus(tester, _key(_column(rig.direction, start: false)[0]));
    await _step(tester, rig.end, 'search-panel.recent.0');
    await _step(tester, 'U', _provider);
    await up('search-panel.recent.0', _provider);

    // The first band: a chip's Retry; the check section's line, while no chip
    // offers Retry; the first section.
    await _search(rig, answer: [s0, s2], timedOut: [s1]);
    await up(_chip(s1), _provider);
    await _search(rig, answer: [s0, s1, s2], needing: [s3]);
    await up('search-checks.verify', _provider);
    await up('search-checks.sites', _provider);
    _forget(checks, 0, s3);
    await _search(rig, answer: [s0, s1, s2, s3]);
    await up(_card(s0, 0), _provider);
    await up(_card(s0, 3), _provider);

    // A message's primary: Search all, narrowed, where the scope pill is no
    // stop; Retry, offline with every provider away; Go to Extensions.
    await _search(rig, none: [s0, s1, s2, s3]);
    rig.controller.chooseProvider(s0);
    await tester.pumpAndSettle();
    await up('search-all', _provider);
    rig.controller.chooseProvider(null);
    await _search(rig, offline: [s0, s1, s2, s3]);
    views.add(viewOf(const []));
    await tester.pumpAndSettle();
    await up('search-again', _provider);
  }, variant: _tvs);

  testWidgets('start from a first card, a chip, the check section or a panel '
      'line lands on the grid key at its height, never the rail', (
    tester,
  ) async {
    final [s0, s1, s2, s3, s4] = _entries(5);
    final rig = await _start(
      tester,
      providers: [s0, s1, s2, s3, s4],
      recents: _recents,
      checks: _checksFor([s3, s4]),
    );
    // A panel line, each.
    for (var i = 0; i < _recents.length; i++) {
      final line = 'search-panel.recent.$i';
      await _focus(tester, line);
      await _step(tester, rig.start, _keyAt(tester, rig, line));
    }
    // The results' first stops: a chip's Retry, the check section's Verify,
    // each section's first card, and, once it is open, each site's Verify.
    await _search(rig, answer: [s0, s2], timedOut: [s1], needing: [s3, s4]);
    Future<void> toGrid(String stop) async {
      await _focus(tester, stop);
      await _step(tester, rig.start, _keyAt(tester, rig, stop));
    }

    await toGrid(_chip(s1));
    await toGrid('search-checks.verify');
    await toGrid(_card(s0, 0));
    await toGrid(_card(s2, 0));
    rig.controller.setChecksOpen(open: true);
    await tester.pumpAndSettle();
    await toGrid('search-checks.0');
    await toGrid('search-checks.1');
  }, variant: _tvs);

  testWidgets('a submit from the grid keeps focus on search-grid.submit', (
    tester,
  ) async {
    final [a, b] = _entries(2);
    final rig = await _start(tester, providers: [a, b]);
    await _step(tester, 'D', _key('a'));
    await press(tester, letterGridPresses('dune'));
    await press(tester, '${letterGridPath('e', 'submit')}O');
    await tester.pumpAndSettle();
    expect(_editable(tester).controller.text, 'dune');
    expect(rig.sources.searchOf(a).query, 'dune', reason: 'submitted');
    expectFocus(_key('submit'));
    rig.sources.searchOf(a).answer(_titles(a));
    rig.sources.searchOf(b).answer(_titles(b));
    await tester.pumpAndSettle();
    expect(findStop(_card(a, 0)), findsOneWidget);
    expectFocus(_key('submit'));
  }, variant: _tvs);

  testWidgets('Up into a built section out of view, and into the next group, '
      'jumps on both TV classes', (tester) async {
    // Two sites' rows shown, so the first section is pinned like the rest, and
    // the check section above it lies out of view from there.
    final [s0, s1, s2, s3, h0, h1] = _entries(6);
    final rig = await _start(
      tester,
      providers: [s0, s1, s2, s3, h0, h1],
      checks: _checksFor([h0, h1]),
    );
    await _search(rig, answer: [s0, s1, s2, s3], needing: [h0, h1]);
    rig.controller.setChecksOpen(open: true);
    await tester.pumpAndSettle();
    await _focus(tester, 'search-checks.1');
    await _step(tester, 'D', _card(s0, 0));
    await _step(tester, 'D', _card(s1, 0));
    await _step(tester, 'D', _card(s2, 0));
    final position = _position(tester);
    final tvLow = identical(_tv!.facts, tvLowFacts);
    for (final (entry, stop) in [
      (s1, _card(s1, 0)),
      (s0, _card(s0, 0)),
      (null, 'search-checks.1'),
    ]) {
      // The section above lies out of view: TV-low hasn't built it, and a
      // 4 GB TV holds it in its cache.
      if (entry != null && tvLow) {
        expect(_slot(entry), findsNothing, reason: entry.name);
      } else if (entry != null) {
        expect(
          _topOf(tester, entry) + _placeOf(tester, entry).extent,
          lessThanOrEqualTo(_view(tester).top),
          reason: entry.name,
        );
        expect(findStop(_card(entry, 0), skipOffstage: false), findsOneWidget);
      }
      final offsets = recordOffsets(position);
      await _step(tester, 'U', stop);
      expect(offsets, hasLength(1), reason: 'one jump to $stop: $offsets');
      expect(offsets.single, position.pixels);
    }
  }, variant: _tvs);

  testWidgets(
    'a section entered by Down, by Up\'s jump or by the return has its top '
    "on the results column's top, within the list's extents; the column "
    'stays at its top while focus is in the band or the first section',
    (tester) async {
      // Ruling 3T-13(e).
      final entries = _entries(4);
      final [s0, s1, s2, s3] = entries;
      final rig = await _start(tester, providers: entries);
      await _search(rig, answer: entries);
      final position = _position(tester);
      final top = _view(tester).top;
      expect(
        _placeOf(tester, s0).top + _placeOf(tester, s0).extent,
        lessThanOrEqualTo(position.viewportDimension),
        reason: "the first section's slot lies whole in the view",
      );
      // The first section: the column stays at its top, along its rail too.
      await _focus(tester, _key(_column(rig.direction, start: false)[2]));
      await _step(tester, rig.end, _card(s0, 0));
      expect(position.pixels, 0);
      await _step(tester, rig.end, _card(s0, 1));
      await _step(tester, rig.end, _card(s0, 2));
      expect(position.pixels, 0);
      // Down: each section's top on the column's top.
      await _step(tester, 'D', _card(s1, 0));
      expect(_topOf(tester, s1), top);
      await _step(tester, 'D', _card(s2, 0));
      expect(_topOf(tester, s2), top);
      // The last, within the list's extents: at its end.
      await _step(tester, 'D', _card(s3, 0));
      expect(position.pixels, position.maxScrollExtent);
      expect(_topOf(tester, s3), greaterThan(top));
      // Up's jumps.
      await _step(tester, 'U', _card(s2, 0));
      expect(_topOf(tester, s2), top);
      await _step(tester, 'U', _card(s1, 0));
      expect(_topOf(tester, s1), top);
      await _step(tester, 'U', _card(s0, 2));
      expect(position.pixels, 0);
      // The band: the column stays at its top.
      await _step(tester, 'U', _provider);
      expect(position.pixels, 0);

      // The return: s2's card left, a tab to Home and back. Down from the
      // scope pill enters s0 on its card, then s1 and s2.
      await _step(tester, 'D', _card(s0, 2));
      await _step(tester, 'D', _card(s1, 0));
      await _step(tester, 'D', _card(s2, 0));
      expect(_topOf(tester, s2), top);
      await rig.goTab(AppDestination.home);
      await rig.goTab(AppDestination.search);
      expectFocus(_card(s2, 0));
      expect(_topOf(tester, s2), top);
    },
    variant: _tvs,
  );

  testWidgets(
    "with the check section so tall that the first section's slot doesn't lie "
    "whole in the view from the list's start, the first section entered is "
    "pinned on the results column's top, like the rest",
    (tester) async {
      // Ruling 3T-13(e).
      final [s0, s1, s2, h0, h1] = _entries(5);
      final rig = await _start(
        tester,
        providers: [s0, s1, s2, h0, h1],
        checks: _checksFor([h0, h1]),
      );
      await _search(rig, answer: [s0, s1, s2], needing: [h0, h1]);
      rig.controller.setChecksOpen(open: true);
      await tester.pumpAndSettle();
      final position = _position(tester);
      final place = _placeOf(tester, s0);
      expect(
        place.top + place.extent,
        greaterThan(position.viewportDimension),
        reason: "the first section's slot doesn't lie whole in the view",
      );
      final top = _view(tester).top;
      // By Down from the last site's stop.
      await _focus(tester, 'search-checks.1');
      await _step(tester, 'D', _card(s0, 0));
      expect(_topOf(tester, s0), top);
      expect(position.pixels, place.top);
      // By Up's jump.
      await _step(tester, 'D', _card(s1, 0));
      await _step(tester, 'U', _card(s0, 0));
      expect(_topOf(tester, s0), top);
      expect(position.pixels, place.top);
    },
    variant: _tvs,
  );

  testWidgets('from every stop U3 shows, each of the four presses lands on a '
      'stop that is shown, or stays', (tester) async {
    final [s0, s1, s2, s3] = _entries(4);
    final rig = await _start(
      tester,
      providers: [s0, s1, s2, s3],
      recents: _recents,
      checks: _checksFor([s3]),
    );
    // Each press from each stop shown, focus put back on it first.
    await _everyPress(tester, 'the panel');
    await _search(rig, answer: [s0, s2], timedOut: [s1], needing: [s3]);
    rig.controller.setChecksOpen(open: true);
    await tester.pumpAndSettle();
    await _everyPress(tester, 'results');
    await _search(rig, none: [s0, s1, s2, s3]);
    rig.controller.chooseProvider(s0);
    await tester.pumpAndSettle();
    await _everyPress(tester, 'a message');
  }, variant: _tvs);

  testWidgets('in the states the first sweep lacks, from every stop U3 shows, '
      'each of the four presses lands on a stop that is shown, or stays', (
    tester,
  ) async {
    // Task 3T-7's review, Minor 1 (Ruling 3T-42's carry 1): text in the
    // field, so its × shows, idle with the panel and over held results with
    // the panel (Ruling 3T-9); typed text with no rows; every section
    // searching; a site that needs the person, with nothing found; nothing
    // found under All; failed with chips offering Retry, and offline with
    // none; and no extensions. Task 3T-8a's review, Minor
    // 3: the panel with suggestions too, idle and over held results, their
    // lines and fill arrows after Clear's row, from a TMDB stand-in with a
    // made-up key. Those two are swept on TV-low alone, in both directions:
    // the panel's lines are a TV's whatever its memory, and each sweep costs
    // seconds a variant (Ruling 3T-47).
    final [s0, s1, s2, s3] = _entries(4);
    final tvLow = identical(_tv!.facts, tvLowFacts);
    final views = _views();
    final checks = _checksFor([s3]);
    final rig = await _start(
      tester,
      views: views.stream,
      recents: _recents,
      checks: checks,
      tmdb: _suggesting(titles: const ['Dune Express', 'Dune Messiah']),
    );
    views.add(viewOf([s0, s1, s2, s3]));
    await tester.pumpAndSettle();

    // Idle, the grid's typing holding the panel: "a", which every recent
    // matches.
    await _type(tester, 'a');
    expect(findStop(_clear), findsOneWidget);
    expect(_lines(tester), hasLength(_recents.length + 1));
    await _everyPress(tester, 'idle, the panel, text');
    // Idle, the panel with suggestions: "al", which "alpha" matches, and
    // TMDB's two titles after Clear's row. The panel's stops alone: the
    // state before swept the grid and the band, which the suggestions leave
    // as they were.
    await _type(tester, 'l');
    await _settleSuggestions(tester);
    expect(_lines(tester), hasLength(1 + 1 + 2));
    expect(findStop('search-panel.suggestion.1.fill'), findsOneWidget);
    if (tvLow) {
      await _everyPress(
        tester,
        'idle, the panel with suggestions',
        only: _inPanel,
      );
    }
    // Typed text with no rows: "x", which no recent matches, an edit begun
    // from a blank field.
    await _type(tester, 'clear');
    await _type(tester, 'x');
    expect(findStop(_clear), findsOneWidget);
    expect(_lines(tester), isEmpty);
    await _everyPress(tester, 'typed text with no rows');
    // Every section searching, the field blank: the case submits through the
    // controller, which writes no field.
    await _type(tester, 'clear');
    await _search(rig);
    await _everyPress(tester, 'every section searching');
    // Nothing found while s3's site needs the person: the page waits, with the
    // box and the other chips' Retry, and no stop of its own.
    await _search(rig, timedOut: [s0, s1, s2, s3]);
    expect(find.text(rig.words.searchOneSiteCheck), findsOneWidget);
    expect(findStop('search-again'), findsNothing);
    expect(findStop(_chip(s0)), findsOneWidget);
    expect(findStop(_chip(s3)), findsNothing);
    expect(findStop('search-checks.verify'), findsOneWidget);
    await _everyPress(tester, 'waiting for a site check');
    // Nothing found under All, and no check met.
    _forget(checks, 0, s3);
    await _search(rig, none: [s0, s1, s2, s3]);
    await _everyPress(tester, 'nothing found under All');
    // Failed, every section cut short, the chips offering Retry.
    await _search(rig, timedOut: [s0, s1, s2, s3]);
    expect(findStop('search-again'), findsOneWidget);
    expect(findStop(_chip(s0)), findsOneWidget);
    await _everyPress(tester, 'failed, with chips');
    // Offline, every provider gone from the view, so no chip offers Retry.
    await _search(rig, offline: [s0, s1, s2, s3]);
    views.add(viewOf(const []));
    await tester.pumpAndSettle();
    expect(findStop('search-again'), findsOneWidget);
    expect(findStop(_chip(s0)), findsNothing);
    await _everyPress(tester, 'offline, without chips');
    // Over held results, the grid's typing holding the panel: "a" again, so
    // the field's × shows; the results kept offstage.
    views.add(viewOf([s0, s1, s2, s3]));
    await tester.pumpAndSettle();
    checks.put(hostCheckOf(_host(0), [s3]));
    await _search(rig, answer: [s0, s2], timedOut: [s1], needing: [s3]);
    await _type(tester, 'a');
    expect(findStop(_clear), findsOneWidget);
    expect(_lines(tester), hasLength(_recents.length + 1));
    expect(findStop(_card(s0, 0)), findsNothing, reason: 'offstage');
    expect(findStop(_card(s0, 0), skipOffstage: false), findsOneWidget);
    await _everyPress(tester, 'over held results, the panel, text');
    // Over held results, the panel with suggestions: "al" again, the
    // panel's stops alone.
    await _type(tester, 'l');
    await _settleSuggestions(tester);
    expect(_lines(tester), hasLength(1 + 1 + 2));
    expect(findStop('search-panel.suggestion.1.fill'), findsOneWidget);
    expect(findStop(_card(s0, 0)), findsNothing, reason: 'offstage');
    if (tvLow) {
      await _everyPress(
        tester,
        'over held results, the panel with suggestions',
        only: _inPanel,
      );
    }
    // No extensions.
    await _start(tester);
    expect(findStop('search-extensions'), findsOneWidget);
    await _everyPress(tester, 'no extensions');
  }, variant: _tvs);

  testWidgets('Down from a pill over an empty column lands on search-grid.a, '
      'over the panel shown on held results with no rows too, never on an '
      'offstage card', (tester) async {
    // Ruling 3T-8's "else the engine" (Task 3T-7's review, Minor 2; Ruling
    // 3T-42's carry 2): with nothing in the column to enter, the engine's
    // Down from a pill lands on the grid's first key. Over held results the
    // grid's typing holds the panel with no row while the next suggestions
    // come (Ruling 3T-9); the results under it take no focus.
    final [s0, s1] = _entries(2);
    // Down from each pill that is a stop now.
    Future<void> down(String when) async {
      final pills = _pills(tester);
      expect(pills, isNotEmpty, reason: when);
      for (final pill in pills) {
        await _focus(tester, pill);
        await _step(tester, 'D', _key('a'));
      }
    }

    final rig = await _start(tester, providers: [s0, s1]);
    await down('idle with no rows');
    await _type(tester, 'x');
    await down('typed text with no rows');
    await _type(tester, 'clear');
    await _search(rig);
    await down('every section searching');
    await _search(rig, none: [s0, s1]);
    await down('nothing found under All');

    final held = await _start(tester, providers: [s0, s1], recents: _recents);
    await _search(held, answer: [s0, s1]);
    // "a", which every recent matches, then "ax", which none does: the
    // panel holds for the edit, with no row.
    await _type(tester, 'a');
    expect(_lines(tester), isNotEmpty);
    await _type(tester, 'x');
    expect(_lines(tester), isEmpty);
    expect(findStop(_card(s0, 0)), findsNothing, reason: 'offstage');
    expect(findStop(_card(s0, 0), skipOffstage: false), findsOneWidget);
    await down('the panel over held results with no rows');
  }, variant: _tvs);

  // Ruling 3T-59 (the final review's lens B, Minor 2): over held results the
  // edit's panel holds with no row (Ruling 3T-9), and neither End's chain
  // from the grid nor Down from a pill enters the results under it: the
  // `_typedOver` guards of `_intoColumn` and `_barKey`. With the list walked
  // down to its last section, its first section is not built on TV-low, so
  // an entry would move the hidden list to it; at the list's top, as in the
  // case above, the engine takes the press anyway. Back's rung 1 then ends
  // the edit, and the results show at the place they were left.
  testWidgets('End from the grid over the panel on held results with no row '
      'stays on its key, the hidden results unmoved, and Back shows them at '
      'their place', (tester) async {
    final entries = _entries(8);
    final rig = await _start(tester, providers: entries, recents: _recents);
    await _search(rig, answer: entries);
    await _focus(tester, _card(entries[0], 0));
    for (var i = 1; i < entries.length; i++) {
      await _step(tester, 'D', _card(entries[i], 0));
    }
    final at = _hiddenPosition(tester).pixels;
    expect(at, greaterThan(0), reason: 'the list walked down');
    // "a", which every recent matches, then "ax", which none does: the
    // panel holds for the edit, with no row.
    await _type(tester, 'a');
    expect(_lines(tester), isNotEmpty, reason: 'the edit starts');
    await _type(tester, 'x');
    expect(_lines(tester), isEmpty, reason: 'no row');
    expect(findStop(_card(entries[7], 0)), findsNothing, reason: 'offstage');
    final endKey = _key(_column(rig.direction, start: false).first);
    await _focus(tester, endKey);
    final offsets = recordOffsets(_hiddenPosition(tester));
    await press(tester, rig.end);
    await tester.pumpAndSettle();
    expectFocus(endKey);
    expect(offsets, isEmpty, reason: 'the hidden list moved: $offsets');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(findStop(_card(entries[7], 0)), findsOneWidget, reason: 'shown');
    expect(_position(tester).pixels, at, reason: 'at their place');
  }, variant: _tvLow);

  testWidgets('Down from a pill over the panel on held results with no row '
      'lands on search-grid.a, the hidden results unmoved, and Back shows '
      'them at their place', (tester) async {
    final entries = _entries(8);
    final rig = await _start(tester, providers: entries, recents: _recents);
    await _search(rig, answer: entries);
    await _focus(tester, _card(entries[0], 0));
    for (var i = 1; i < entries.length; i++) {
      await _step(tester, 'D', _card(entries[i], 0));
    }
    final at = _hiddenPosition(tester).pixels;
    expect(at, greaterThan(0), reason: 'the list walked down');
    await _type(tester, 'a');
    await _type(tester, 'x');
    expect(_lines(tester), isEmpty, reason: 'no row');
    await _focus(tester, _provider);
    final offsets = recordOffsets(_hiddenPosition(tester));
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expectFocus(_key('a'));
    expect(offsets, isEmpty, reason: 'the hidden list moved: $offsets');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(findStop(_card(entries[7], 0)), findsOneWidget, reason: 'shown');
    expect(_position(tester).pixels, at, reason: 'at their place');
  }, variant: _tvLow);

  testWidgets('a landing on the grid on the way to a card starts no typing: '
      'Down over three sections that run again passes through search-grid.x '
      'and lands on the next card, the results shown and the frame not built', (
    tester,
  ) async {
    // Ruling 3T-9 (Task 3T-8a's review, Minor 1, its probe G): `typing` starts
    // once the frame is done and focus is still in the keyboard column or the
    // band. Down from the first section's card over three that run again jumps
    // the list and lets the card's section go: Flutter lands focus on the stop
    // focused before the card, the grid's x, until the entry lands on the next
    // section's card. With "dux" typed over "dune"'s results and its
    // suggestions held, a start on that landing would put the panel over the
    // results and take the card from the entry, and build the frame (Ruling
    // 3T-13(a)).
    final entries = _entries(5);
    final rig = await _start(
      tester,
      providers: entries,
      tmdb: _suggesting(),
      held: true,
    );
    await holdSearch(
      tester,
      heldQuery(landedSections(entries, again: {1, 2, 3}, hits: 10)),
    );

    // "dux" on the grid, no recent and its suggestions not come yet: no row.
    await _focus(tester, _key('a'));
    await press(tester, letterGridPresses('dux'));
    final state = rig.container.read(searchScreenControllerProvider);
    expect(state.panel.text, 'dux');
    expect(state.panel.suggestions, isEmpty);
    // Into the results before they come, the grid's x focused before the
    // card.
    await _focus(tester, _card(entries[0], 0));
    // They come with focus on the card: typing waits.
    await _settleSuggestions(tester);
    expect(
      rig.container.read(searchScreenControllerProvider).panel.suggestions,
      ['Dune Express'],
    );
    expectFocus(_card(entries[0], 0));
    expect(find.byType(SearchPanel), findsNothing);

    final landed = <String?>[];
    void note() => landed.add(focusedStopId());
    FocusManager.instance.addListener(note);
    addTearDown(() => FocusManager.instance.removeListener(note));
    final builds = await _rebuilds(() async {
      await press(tester, 'D');
      await tester.pumpAndSettle();
    });
    FocusManager.instance.removeListener(note);
    expect(landed, contains(_key('x')), reason: 'landed on $landed');
    expectFocus(_card(entries[4], 0));
    expect(find.byType(SearchPanel), findsNothing);
    expect(find.byType(SearchResultsView), findsOneWidget);
    expect(builds['SearchScreen'], isNull, reason: '$builds');
    expect(builds['SearchU3'], isNull, reason: '$builds');
  }, variant: _tvs);

  testWidgets("on TV-low a D-pad move along U3's order builds none of the "
      "screen: grid and column, column to pills, pill to panel line, End's "
      'chain and onto the field, over the panel and over results', (
    tester,
  ) async {
    // The Global Constraint, "a D-pad move never rebuilds the screen" (Task
    // 3T-7's review, Minor 5; Ruling 3T-42's carry 3): the screen's frame,
    // U3, the results' view, a section's slot and its view, the grid, the
    // bar and the panel are built not again. The moves onto the field, Up
    // from the grid's top row and start from its ×, cost nothing, as
    // `_setOpen` does nothing on a TV (Ruling 3T-13(a)).
    final entries = _entries(5);
    final rig = await _start(tester, providers: entries, recents: _recents);
    final endKey = _key(_column(rig.direction, start: false)[1]);
    final topKey = _key(NfLetterGrid.letterRows.first[2]);
    // Presses [keys] in turn, each let settle, and gives what they built
    // again.
    Future<Map<String, int>> walk(String from, List<String> keys) async {
      await _focus(tester, from);
      return _rebuilds(() async {
        for (final key in keys) {
          await press(tester, key);
          await tester.pumpAndSettle();
        }
      });
    }

    // Over the panel: End into it and along it, start back to the grid and
    // End again, Up to the pills and Down to its line; then onto the field.
    expect(
      await walk(endKey, [
        rig.end,
        'D',
        'D',
        'U',
        rig.start,
        rig.end,
        'U',
        'U',
        'D',
      ]),
      isEmpty,
      reason: 'over the panel',
    );
    expect(await walk(topKey, ['U']), isEmpty, reason: 'onto the field');
    expectFocus(_field);

    // Over results, "dune" typed and searched on the grid, so the field
    // shows its ×: End's chain into the column, Down and Up through its
    // sections to the pills, Down from a pill, start to the grid and back.
    for (final key in 'dune'.split('')) {
      await _type(tester, key);
    }
    await _type(tester, 'submit');
    for (final entry in entries) {
      rig.sources.searchOf(entry).answer(_titles(entry));
    }
    await tester.pumpAndSettle();
    expect(
      await walk(endKey, [
        rig.end,
        rig.end,
        'D',
        'D',
        'D',
        'D',
        'U',
        'U',
        'U',
        'U',
        'U',
        'D',
        rig.start,
        rig.start,
        rig.end,
        'D',
        rig.start,
        rig.end,
      ]),
      isEmpty,
      reason: 'over results',
    );
    // Onto the field from the grid's top row; End to its ×, start back.
    expect(
      await walk(topKey, ['U', rig.end, rig.start]),
      isEmpty,
      reason: 'onto the field',
    );
    expectFocus(_field);

    // Over the panel on held results, the grid's typing holding it: End into
    // it and along it, start back, Up to the pills and Down to its line.
    await _type(tester, 'clear');
    await _type(tester, 'a');
    expect(_lines(tester), isNotEmpty);
    expect(
      await walk(endKey, [rig.end, 'D', 'U', rig.start, rig.end, 'U', 'D']),
      isEmpty,
      reason: 'over the panel on held results',
    );
  }, variant: _tvLow);
}
