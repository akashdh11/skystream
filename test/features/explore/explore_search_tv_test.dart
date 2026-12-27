// Explore's search on a TV (plan 3S, Task 3S-12; decisions 26 to 28 and Q6):
// the field over the letter grid, and beside them the lines or four columns of
// posters under their source's name.
//
// - **The focus map:** each of the four presses from every edge, with nothing
//   to show, over the lines, while a page 0 loads, over its cards, its failure
//   and its emptiness, and at a later page's failure.
// - **What lands takes no focus** but what OK on Retry asked for.
// - **A search by the letter grid alone**, and by the system's keyboard.
// - **Back's steps**, and the lines that come and go with the text.
// - **A weak TV** builds no card past the view, a letter builds none of the
//   page's frame, and a page at rest draws no frame.
//
// Each case but the goldens runs the app's real router (pumpRouterApp), the
// page opened by OK on Search in Explore's header, on a TV of 1 GB and one of
// 4 GB, left to right and right to left: "start" and "end" are the page's
// sides, while the letter grid lays itself out left to right in either. The
// history, the suggestions and each query's grid are fakes. Every title and
// word is made up. The goldens skip off Linux (skipGoldens); none is committed.
library;

import 'package:flutter/rendering.dart' show RenderClipRect;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show showDialog;
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        FocusStop,
        NfLetterGrid,
        NfPosterCard,
        NfTextField,
        pickInDirection;
import 'package:sky_core/sky_core.dart'
    show AppDestination, DeviceFacts, ExploreSearchGrid;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        TestStop,
        expectFocus,
        findStop,
        focusedStopId,
        letterGridPath,
        letterGridPresses,
        press,
        skipGoldens;
import 'package:skystream/common/browse/browse_item.dart' show BrowseItem;
import 'package:skystream/common/browse/grid_page_body.dart';
import 'package:skystream/common/browse/grid_source.dart' show GridFetchFailed;
import 'package:skystream/common/browse/grid_sources.dart'
    show gridSourceProvider;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheck, HostCheckState, hostChecksProvider;
import 'package:skystream/common/metadata/explore_feed.dart'
    show exploreFeedProvider;
import 'package:skystream/common/metadata/explore_suggestions.dart'
    show exploreSuggesterProvider;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/common/metadata/search_suggestions.dart'
    show kSearchSuggestionDelay;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/search/search_history.dart';
import 'package:skystream/common/search/search_u3.dart';
import 'package:skystream/features/explore/explore.dart';
import 'package:skystream/features/title/title.dart' show TitleScreen;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../app/support/test_preferences.dart';
import '../../common/home/support/home_fakes.dart' show FakeHostChecks;
import '../../support/app_golden.dart';
import '../../support/fake_connection.dart';
import '../../support/grid_fakes.dart';
import '../../support/pump_router_app.dart';
import '../home/support/home_screen_fakes.dart' show tvLowFacts, tvMidFacts;
import 'support/explore_fakes.dart'
    show FixedExploreFeed, exploreLive, exploreModeFeed, exploreTmdbRow;
import 'support/explore_search_fakes.dart';

final _en = lookupAppLocalizations(const Locale('en'));

/// The words of the page a case runs on, which right to left is in Arabic.
AppLocalizations get _words => lookupAppLocalizations(
  Locale(_tv!.direction == TextDirection.rtl ? 'ar' : 'en'),
);

const String _field = 'search-field';
const String _clear = 'search-field.clear';
const String _retry = 'explore-search-retry';
const String _verify = 'explore-search-verify';
const String _moreRetry = 'explore-search-more-retry';

/// Search in Explore's header, which opens the page.
const String _opener = 'explore-search';

String _key(String key) => 'explore-search-letters.$key';
String _card(int index) => 'explore-search-grid.$index';
String _recent(int index) => 'search-panel.recent.$index';
String _suggestion(int index) => 'search-panel.suggestion.$index';

const _failed = GridFetchFailed(FailureReason.other);

/// The TV a case runs on, and the direction its page reads in.
typedef _Tv = ({DeviceFacts facts, TextDirection direction});

_Tv? _tv;

final class _Tvs extends ValueVariant<_Tv> {
  _Tvs(super.values);

  @override
  Future<_Tv> setUp(_Tv value) async => _tv = await super.setUp(value);

  @override
  String describeValue(_Tv value) =>
      '${identical(value.facts, tvLowFacts) ? 'TV-low' : 'a 4 GB TV'}, '
      '${value.direction.name}';
}

/// A weak TV, in both directions.
final _tvs = _Tvs({
  for (final direction in const [TextDirection.ltr, TextDirection.rtl])
    (facts: tvLowFacts, direction: direction),
});

/// A weak TV, left to right, for what no direction changes.
final _tvLow = _Tvs({(facts: tvLowFacts, direction: TextDirection.ltr)});

final Finder _text = find.descendant(
  of: findStop(_field),
  matching: find.byType(EditableText),
);

final Finder _grid = find.byType(GridPageBody, skipOffstage: false);

final Finder _scrollable = find
    .descendant(
      of: _grid,
      matching: find.byType(Scrollable, skipOffstage: false),
      skipOffstage: false,
    )
    .first;

final class _Rig {
  _Rig(this.tester, this.history, {List<BrowseItem>? suggestions})
    : suggester = FakeSuggester(always: suggestions);

  final WidgetTester tester;
  final HistoryLog history;
  final FakeSuggester suggester;
  late final RouterHarness app;
  final sources = <String, FakeGridSource>{};
  final checks = FakeHostChecks();

  List<Override> get overrides => [
    searchHistoryProvider.overrideWith(() => LoggedHistory(history)),
    exploreSuggesterProvider.overrideWithValue(suggester.call),
    hostChecksProvider.overrideWithValue(checks),
    gridSourceProvider.overrideWith(
      (ref, target) => sources.putIfAbsent(
        (target as ExploreSearchGrid).query,
        () => FakeGridSource(captionLines: 1),
      ),
    ),
  ];

  bool get _ltr => _tv!.direction == TextDirection.ltr;

  /// The press toward the page's start, and the one toward its end.
  String get start => _ltr ? 'L' : 'R';
  String get end => _ltr ? 'R' : 'L';

  TraversalDirection get _startSide =>
      _ltr ? TraversalDirection.left : TraversalDirection.right;

  /// The keys on the page's start side and on its end side, top to bottom.
  List<String> get startKeys => _side(first: _ltr);
  List<String> get endKeys => _side(first: !_ltr);

  static List<String> _side({required bool first}) => [
    for (final row in NfLetterGrid.letterRows)
      first ? row[0] : row[row.length - 1],
    if (first) 'space' else 'keyboard',
    'submit',
  ];

  String get text => tester.widget<EditableText>(_text).controller.text;

  double get offset =>
      tester.state<ScrollableState>(_scrollable).position.pixels;

  /// Frames for what a press or an answer began, with no wait for an end: a
  /// spinner turns for as long as something loads.
  Future<void> settle() async {
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
  }

  /// Presses [keys], and expects focus on [stop] then.
  Future<void> go(String keys, String stop, {String? why}) async {
    await press(tester, keys);
    await settle();
    expect(focusedStopId(), stop, reason: why ?? keys);
  }

  /// Puts focus on [stop], as the focus engine does.
  Future<void> focus(String stop) async {
    final context = tester.element(findStop(stop));
    expect(
      FocusEngine.of(context).focusStop(FocusMemory.routeKeyOf(context), stop),
      isTrue,
      reason: stop,
    );
    await settle();
    expectFocus(stop);
  }

  /// Types [text] with the remote, from the key a, and waits until its
  /// suggestions are asked for.
  Future<void> type(String text) async {
    await focus(_key('a'));
    await press(tester, letterGridPresses(text));
    await tester.pump(kSearchSuggestionDelay);
    await settle();
  }

  /// Empties the field with the grid's Clear.
  Future<void> clear() async {
    await focus(_key('clear'));
    await press(tester, 'O');
    await settle();
    expect(text, isEmpty);
  }

  /// Types [text] and presses the grid's Search.
  Future<void> submit(String text) async {
    await type(text);
    await focus(_key('submit'));
    await press(tester, 'O');
    await settle();
    expectFocus(_key('submit'));
  }

  Future<void> answer(String query, int count, {bool more = false}) async {
    sources[query]!.fetches.last.answer(gridItems(count), more: more);
    await settle();
  }

  Future<void> fail(String query) async {
    sources[query]!.fetches.last.fail(_failed);
    await settle();
  }

  Future<void> goTab(AppDestination tab) async {
    app.container.read(appNavigatorProvider).goTab(tab);
    await settle();
  }

  Rect rectOf(String stop) => tester.getRect(findStop(stop));

  /// The key a press toward the page's start from [stop] lands on: the one the
  /// engine picks at its height.
  String keyBeside(String stop) {
    final keys = [
      for (final row in NfLetterGrid.letterRows) ...row.split(''),
      'space',
      'backspace',
      'clear',
      'keyboard',
      'submit',
    ];
    final picked = pickInDirection(
      rectOf(stop),
      [for (final key in keys) rectOf(_key(key))],
      _startSide,
      textDirection: _tv!.direction,
    );
    return _key(keys[picked!]);
  }

  /// The key under [key], one of the page's end side.
  String below(String key) =>
      _key(endKeys[endKeys.indexWhere((id) => _key(id) == key) + 1]);

  /// Nothing moves on the page, so it asks for no frame.
  void expectRest(String why) =>
      expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
}

/// Opens the page by OK on Search in Explore's header.
Future<_Rig> _open(
  WidgetTester tester, {
  List<String> recents = const [],
  List<BrowseItem>? suggestions,
  String mode = 'tmdb',
}) async {
  final rig = _Rig(tester, HistoryLog(recents), suggestions: suggestions);
  rig.app = await pumpRouterApp(
    tester,
    preset: FormFactorPreset.tv,
    location: '/explore',
    textDirection: _tv!.direction,
    overrides: [
      ...rig.overrides,
      deviceFactsProvider.overrideWithValue(_tv!.facts),
      // Films with a key, so Explore's header has Search. The page itself reads
      // which mode was left from the preferences.
      exploreFeedProvider.overrideWith(
        () => FixedExploreFeed(
          exploreLive(
            tmdb: exploreModeFeed(
              ExploreMode.tmdb,
              rows: {0: exploreTmdbRow(6)},
            ),
          ),
        ),
      ),
      preferencesProvider.overrideWithValue(
        await testPreferences({PrefKeys.exploreMode.name: mode}),
      ),
    ],
  );
  await rig.settle();
  final header = tester.element(findStop(_opener));
  expect(
    FocusEngine.of(header).focusStop(FocusMemory.routeKeyOf(header), _opener),
    isTrue,
  );
  await rig.settle();
  await press(tester, 'O');
  await rig.settle();
  expect(rig.app.location, '/explore/search');
  return rig;
}

/// The stops the page shows, in the order they were built.
List<String> _shown(WidgetTester tester) => [
  for (final stop in tester.widgetList<FocusStop>(
    find.descendant(
      of: find.byType(ExploreSearchPage),
      matching: find.byType(FocusStop),
    ),
  ))
    if (stop.focusNode.canRequestFocus && _isShown(tester, stop.id)) stop.id,
];

/// Whether [stop] is drawn, at least in part: on the screen and, in the
/// results column, inside its clip.
bool _isShown(WidgetTester tester, String stop) {
  final found = findStop(stop);
  if (found.evaluate().isEmpty) return false;
  final rect = tester.getRect(found);
  if (!rect.overlaps(Offset.zero & const Size(960, 540))) return false;
  final clipped = find.ancestor(
    of: found,
    matching: find.byWidgetPredicate(
      (widget) => widget is ClipRect && widget.clipper != null,
    ),
  );
  if (clipped.evaluate().isEmpty) return true;
  final clip = tester.renderObject<RenderClipRect>(clipped.first);
  return rect.overlaps(
    MatrixUtils.transformRect(
      clip.getTransformTo(null),
      clip.clipper!.getClip(clip.size),
    ),
  );
}

/// Presses each arrow from each stop that shows: each lands on a stop that
/// shows, or leaves focus where it is.
Future<void> _everyPress(_Rig rig, String when) async {
  final tester = rig.tester;
  // Of the keys, those at the grid's sides and its action row: what a press
  // does between two others is the kit's to test.
  final edges = {
    for (final key in [...rig.startKeys, ...rig.endKeys, 'backspace', 'clear'])
      _key(key),
  };
  final stops = [
    for (final stop in _shown(tester))
      if (!stop.startsWith(_key('')) || edges.contains(stop)) stop,
  ];
  expect(stops, isNotEmpty, reason: when);
  for (final stop in stops) {
    for (final key in const ['U', 'D', 'L', 'R']) {
      if (findStop(stop).evaluate().isEmpty) continue;
      await rig.focus(stop);
      await press(tester, key);
      await rig.settle();
      final now = focusedStopId();
      expect(now, isNotNull, reason: '$when: $key from $stop');
      expect(
        _isShown(tester, now!),
        isTrue,
        reason: '$when: $key from $stop lands on $now',
      );
    }
  }
}

void main() {
  testWidgets('opens on the field, under no Back, beside the recents, with its '
      "source's name over them", (tester) async {
    for (final (mode, title, service) in [
      ('tmdb', _en.exploreSourceMovies, 'TMDB'),
      ('anime', _en.anime, 'AniList'),
      ('stremio', _en.stremioAddons, null),
    ]) {
      final rig = await _open(tester, recents: ['harbor'], mode: mode);
      expectFocus(_field);
      expect(findStop('explore-search-back'), findsNothing);
      final heading = find.descendant(
        of: find.byType(SearchU3),
        matching: find.text(title),
      );
      final column = tester.getRect(findStop(_recent(0)));
      expect(tester.getRect(heading).bottom, lessThan(column.top));
      if (service != null) expect(find.text(service), findsOneWidget);
      // The field and the keys start on the page's own gutter: it has no rail.
      expect(rig.rectOf(_field).left, 48);
      expect(rig.rectOf(_key('a')).left, 48);
      expect(rig.rectOf(_field).width, kU3ColumnWidth);
      expect(rig.suggester.asks, isEmpty);
      rig.expectRest(mode);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
  }, variant: _tvLow);

  group('the focus map', () {
    testWidgets('with nothing beside the keys: the field and the keys alone', (
      tester,
    ) async {
      final rig = await _open(tester);
      for (final key in ['U', rig.start, rig.end]) {
        await rig.go(key, _field, why: '$key from the field stays');
      }
      await rig.go('D', _key('a'));
      await rig.go('U', _field);
      for (final key in rig.startKeys) {
        await rig.focus(_key(key));
        await rig.go(rig.start, _key(key));
      }
      for (final key in rig.endKeys) {
        await rig.focus(_key(key));
        await rig.go(rig.end, _key(key));
      }
      await rig.go('D', _key('submit'));
      rig.expectRest('nothing to show');
    }, variant: _tvs);

    testWidgets('over the lines: end from the keys and the field goes to the '
        'nearest, start from one to the key at its height', (tester) async {
      final rig = await _open(tester, recents: ['harbor', 'meadow', 'lantern']);
      await rig.go(rig.end, _recent(0), why: 'from the field');
      await rig.go('U', _recent(0), why: 'nothing is over the lines');
      await rig.go(rig.start, rig.keyBeside(_recent(0)));
      await rig.focus(_recent(1));
      await rig.go(rig.end, '${_recent(1)}.remove');
      await rig.go(rig.end, '${_recent(1)}.remove');
      await rig.go(rig.start, _recent(1));
      await rig.go('D', _recent(2));
      await rig.go('D', 'search-panel.clear');
      await rig.go('D', 'search-panel.clear');
      await rig.go(rig.start, rig.keyBeside('search-panel.clear'));
      for (final key in rig.endKeys) {
        await rig.focus(_key(key));
        await press(tester, rig.end);
        await rig.settle();
        expect(focusedStopId(), startsWith('search-panel.'), reason: key);
      }
      await _everyPress(rig, 'the recents');
    }, variant: _tvs);

    testWidgets('while page 0 loads, end stays on its key, and what lands then '
        'takes focus from no key', (tester) async {
      final device = FakeConnection()..use();
      final rig = await _open(tester);
      final landings = <String, Future<void> Function(String query)>{
        'ab': (query) => rig.answer(query, 30),
        'cd': rig.fail,
        'ef': (query) => rig.answer(query, 0),
        'gh': (query) async {
          device.offline = true;
          await rig.fail(query);
        },
      };
      for (final MapEntry(key: query, value: land) in landings.entries) {
        await rig.clear();
        await rig.submit(query);
        await rig.go(rig.end, _key('submit'), why: '$query loads');
        await land(query);
        expectFocus(_key('submit'));
        rig.expectRest(query);
        // And nothing that landed waited for a press to end.
        await rig.go('U', _key('backspace'), why: query);
        await rig.focus(_field);
        await rig.go(rig.end, _clear);
        await rig.go(rig.end, switch (query) {
          'ab' => _card(0),
          'ef' => _clear,
          _ => _retry,
        });
        await press(tester, 'O');
        await rig.settle();
        await tester.pump(const Duration(seconds: 1));
        // OK on the first card opened its title, on × emptied the field.
        if (query == 'ab') await tester.binding.handlePopRoute();
        await rig.settle();
        expect(focusedStopId(), isNotNull, reason: query);
      }
    }, variant: _tvs);

    testWidgets('over the results: four columns under the heading, Up and Down '
        'keep the column, start goes to the key at the height, and end comes '
        'back to the card left', (tester) async {
      final rig = await _open(tester);
      await rig.submit('ab');
      await rig.answer('ab', 30);
      final tops = [
        for (var i = 0; i < 5; i++) rig.rectOf(_card(i)).top.round(),
      ];
      expect(tops.take(4).toSet(), hasLength(1));
      expect(tops[4], greaterThan(tops[0]));
      expect(
        tester.getRect(find.text(_words.exploreSourceMovies)).bottom,
        lessThan(rig.rectOf(_card(0)).top),
      );

      await rig.go(rig.end, _card(0));
      await rig.go('U', _card(0), why: 'nothing is over the heading');
      final beside = rig.keyBeside(_card(0));
      await rig.go(rig.start, beside);
      await rig.go(rig.end, _card(0));
      await rig.focus(_card(1));
      await rig.go('D', _card(5));
      await rig.go('D', _card(9));
      expect(rig.offset, greaterThan(0));
      await rig.go('U', _card(5));
      await rig.go('U', _card(1));
      expect(rig.offset, 0);
      await rig.go(rig.end * 3, _card(3), why: 'the end of the row stays');
      await rig.go('D', _card(7));
      await rig.focus(_key('submit'));
      await rig.go(rig.end, _card(7), why: 'the card left');
      // Down to the last row, of two cards, and no further.
      await rig.go('U${rig.start * 2}', _card(1));
      for (var row = 1; row <= 7; row++) {
        await rig.go('D', _card(row * 4 + 1));
      }
      await rig.go('D', _card(29));
      await rig.go(rig.start, _card(28));
      await rig.go(rig.start, rig.keyBeside(_card(28)));

      // Other words are entered on their first card.
      await rig.submit('b');
      await rig.answer('abb', 30);
      await rig.go(rig.end, _card(0));
    }, variant: _tvs);

    testWidgets('over a failure: Retry is reached and left as a card is, and '
        'OK on it holds focus until something lands', (tester) async {
      final rig = await _open(tester);
      await rig.submit('ab');
      await rig.fail('ab');
      await _everyPress(rig, 'failed');
      await rig.focus(_key('submit'));
      await rig.go(rig.end, _retry);
      for (final key in ['U', 'D', rig.end]) {
        await rig.go(key, _retry, why: '$key from Retry');
      }
      final beside = rig.keyBeside(_retry);
      await rig.go(rig.start, beside);

      await rig.focus(_retry);
      await rig.go('O', beside, why: 'while it asks again');
      await rig.fail('ab');
      expectFocus(_retry);
      await rig.go('O', beside);
      await rig.answer('ab', 30);
      expectFocus(_card(0));

      // A key pressed meanwhile is the person's own.
      await rig.submit('b');
      await rig.fail('abb');
      await rig.focus(_retry);
      await rig.go('O', beside);
      await rig.go('D', rig.below(beside));
      await rig.answer('abb', 30);
      expectFocus(rig.below(beside));

      // Nothing found leaves it on the key.
      await rig.submit('c');
      await rig.fail('abbc');
      await rig.focus(_retry);
      await rig.go('O', beside);
      await rig.answer('abbc', 0);
      expectFocus(beside);
      expect(find.text(_words.exploreSearchNone), findsOneWidget);
    }, variant: _tvs);

    // Plan 3S, Task 3S-16.
    testWidgets("over a site's check: Verify is one press from Retry; passed, "
        'focus is held as by Retry until the titles land, and closed it is on '
        'Verify again', (tester) async {
      final rig = await _open(tester);
      await rig.submit('ab');
      rig.sources['ab']!.fetches.last.fail(
        const GridFetchFailed(FailureReason.needsCheck, host: 'site.test'),
      );
      await rig.settle();
      await _everyPress(rig, 'waits for a check');
      await rig.focus(_key('submit'));
      await rig.go(rig.end, _retry);
      await rig.go(rig.end, _verify);
      await rig.go(rig.start, _retry);
      await rig.go(rig.end, _verify);

      void file(HostCheckState state) {
        final at = DateTime(2026, 12, 23, 9);
        rig.checks.checks
          ..clear()
          ..add(
            HostCheck(host: 'site.test', state: state, since: at, metAt: at),
          );
        rig.checks.emit();
      }

      Future<void> shown({required bool passed}) async {
        rig.checks.verifyAnswer = (_) async {
          await showDialog<void>(
            context: tester.element(_grid),
            builder: (_) =>
                const Center(child: TestStop('check', autofocus: true)),
          );
          // The app's solver looks at the site first.
          await Future<void>.delayed(const Duration(milliseconds: 100));
          if (passed) file(HostCheckState.cleared);
          return passed;
        };
        await rig.go('O', 'check');
        Navigator.of(tester.element(_grid), rootNavigator: true).pop();
        await rig.settle();
      }

      await shown(passed: false);
      expectFocus(_verify);
      expect(rig.sources['ab']!.fetches, hasLength(1));
      await shown(passed: true);
      expect(rig.checks.verifyCalls, ['site.test', 'site.test']);
      expect(rig.sources['ab']!.fetches, hasLength(2));
      expect(focusedStopId(), startsWith(_key('')));
      await rig.answer('ab', 30);
      expectFocus(_card(0));
    }, variant: _tvs);

    testWidgets('over later pages: focus stays on its card while one loads and '
        'as it fails, and Retry under the last row gives it back', (
      tester,
    ) async {
      final rig = await _open(tester);
      await rig.submit('ab');
      await rig.answer('ab', 8, more: true);
      await rig.go(rig.end, _card(0));
      await rig.go('D', _card(4));
      expect(rig.sources['ab']!.fetches, hasLength(2));
      await rig.go('D', _card(4), why: 'the next page loads');
      rig.sources['ab']!.fetches.last.fail(_failed);
      await rig.settle();
      expectFocus(_card(4));
      await rig.go('D', _moreRetry);
      await rig.go('D', _moreRetry);
      // It stands lower than every key, so the nearest one takes focus.
      await press(tester, rig.start);
      await rig.settle();
      expect(focusedStopId(), startsWith(_key('')));
      await rig.focus(_card(4));
      await rig.go('D', _moreRetry);
      await rig.go('O', _card(4), why: 'OK on Retry');
      rig.sources['ab']!.fetches.last.answer(gridItems(8, from: 8));
      await rig.settle();
      expectFocus(_card(4));
      await rig.go('D', _card(8));
    }, variant: _tvs);

    testWidgets('over the lines and over the results, each press from each '
        'stop lands on one that shows', (tester) async {
      final rig = await _open(
        tester,
        recents: ['abbey'],
        suggestions: gridItems(10),
      );
      await rig.type('ab');
      expect(findStop(_suggestion(3)), findsOneWidget);
      await _everyPress(rig, 'typing');
      await rig.focus(_key('submit'));
      await press(tester, 'O');
      await rig.answer('ab', 12);
      await _everyPress(rig, 'the results');
      rig.expectRest('the results');
    }, variant: _tvs);
  });

  group('typing', () {
    testWidgets('brings the lines over the results, which come back at their '
        'place as the text is the query again', (tester) async {
      final rig = await _open(
        tester,
        recents: ['abc'],
        suggestions: gridItems(3),
      );
      await rig.submit('ab');
      await rig.answer('ab', 40);
      await rig.focus(_card(0));
      await rig.go('DD', _card(8));
      final place = rig.offset;
      expect(place, greaterThan(0));

      await rig.type('c');
      expect(rig.text, 'abc');
      expectFocus(_key('c'));
      expect(find.byType(NfPosterCard), findsNothing);
      expect(findStop(_suggestion(2)), findsOneWidget);
      rig.expectRest('the lines');
      await rig.focus(_key('backspace'));
      await rig.go('O', _key('backspace'));
      expect(rig.text, 'ab');
      expect(find.byType(NfPosterCard), findsWidgets);
      expect(rig.offset, place);
      expect(rig.sources['ab']!.fetches, hasLength(1));
      await rig.focus(_key('submit'));
      await rig.go(rig.end, _card(8));
    }, variant: _tvs);

    testWidgets('over the results with no line to show, end stays, and never '
        'goes to a card under it', (tester) async {
      final rig = await _open(tester);
      await rig.submit('ab');
      await rig.answer('ab', 40);
      await rig.type('q');
      expect(find.byType(NfPosterCard), findsNothing);
      for (final key in rig.endKeys) {
        await rig.focus(_key(key));
        await rig.go(rig.end, _key(key));
      }
      await rig.focus(_field);
      await rig.go(rig.end, _clear);
      await rig.go(rig.end, _clear);
    }, variant: _tvs);

    testWidgets(
      'ends with ×, which gives the field focus, and Down from either '
      'goes to the keys',
      (tester) async {
        final rig = await _open(tester, recents: ['harbor']);
        await rig.type('ab');
        await rig.focus(_field);
        await rig.go(rig.end, _clear);
        await rig.go('D', _key('a'));
        await rig.focus(_clear);
        await rig.go('O', _field);
        expect(rig.text, isEmpty);
        expect(findStop(_recent(0)), findsOneWidget);
        await rig.go('D', _key('a'));
      },
      variant: _tvs,
    );

    testWidgets('a letter builds none of the frame, the keys or the results '
        'once the lines show', (tester) async {
      final rig = await _open(tester, recents: ['abc']);
      await rig.submit('ab');
      await rig.answer('ab', 12);
      await rig.type('c');
      const parts = {'ExploreSearchPage', 'SearchU3', 'NfLetterGrid', '_Key'};
      final built = <String>[];
      final kept = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (element, builtOnce) {
        kept?.call(element, builtOnce);
        final name = '${element.widget.runtimeType}';
        if (parts.contains(name)) built.add(name);
      };
      try {
        await press(tester, 'OO');
      } finally {
        debugOnRebuildDirtyWidget = kept;
      }
      expect(rig.text, 'abccc');
      expect(built, isEmpty);
    }, variant: _tvLow);
  });

  group('the lines', () {
    testWidgets('a recent picked is searched for, with focus on the field, and '
        'the results are a press away', (tester) async {
      final rig = await _open(tester, recents: ['harbor', 'meadow']);
      await rig.focus(_recent(1));
      await rig.go('O', _field);
      expect(rig.text, 'meadow');
      await rig.answer('meadow', 8);
      expectFocus(_field);
      await rig.go(rig.end * 2, _card(0));
    }, variant: _tvs);

    testWidgets('taken away one by one or all at once leave focus on what '
        'stands', (tester) async {
      final rig = await _open(tester, recents: ['harbor', 'meadow', 'lantern']);
      await rig.focus('${_recent(2)}.remove');
      await rig.go('O', '${_recent(1)}.remove');
      await rig.focus('search-panel.clear');
      await press(tester, 'O');
      await rig.settle();
      await rig.focus('confirm.ok');
      await rig.go('O', _field);
      await rig.settle();
      expect(rig.history.entries, isEmpty);
      expect(findStop(_recent(0)), findsNothing);
      expectFocus(_field);
    }, variant: _tvLow);
  });

  testWidgets(
    'a search by the remote alone, from Explore to a title and back',
    (tester) async {
      final rig = await _open(tester);
      await press(tester, 'D');
      await press(tester, letterGridPresses('harbor'));
      expect(rig.text, 'harbor');
      await press(tester, '${letterGridPath('r', 'submit')}O');
      await rig.settle();
      expect(rig.history.entries, ['harbor']);
      await rig.answer('harbor', 12);
      await rig.go(rig.end, _card(0));
      await rig.go('D', _card(4));
      await press(tester, 'O');
      await rig.settle();
      expect(find.byType(TitleScreen), findsOneWidget);
      await press(tester, 'B');
      await rig.settle();
      expect(find.byType(TitleScreen), findsNothing);
      expectFocus(_card(4));
    },
    variant: _tvs,
  );

  group("the system's keyboard", () {
    final entry = find.descendant(
      of: findStop('ime.field'),
      matching: find.byType(EditableText),
    );
    Future<void> say(WidgetTester tester, String text) async {
      await tester.enterText(entry, text);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump(const Duration(milliseconds: 200));
    }

    testWidgets('by its key or by OK on the field: Back puts it away and '
        'changes nothing, an answer is searched for, and focus is where it '
        'was', (tester) async {
      for (final from in [_key('keyboard'), _field]) {
        final rig = await _open(tester);
        await rig.type('ab');
        await rig.focus(from);
        await press(tester, 'O');
        await rig.settle();
        expectFocus('ime.field');
        expect(tester.widget<EditableText>(entry).controller.text, 'ab');
        await press(tester, 'B');
        await rig.settle();
        expect(find.byType(NfTextField), findsOneWidget);
        expect(rig.app.location, '/explore/search');
        expect(rig.text, 'ab');
        expect(rig.sources, isEmpty);
        expectFocus(from);

        await press(tester, 'O');
        await rig.settle();
        await say(tester, 'ಹಡಗು');
        await rig.settle();
        expect(rig.text, 'ಹಡಗು');
        expect(rig.history.entries, ['ಹಡಗು']);
        expectFocus(from);
        await rig.answer('ಹಡಗು', 12);
        expectFocus(from);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    }, variant: _tvs);
  });

  group('Back', () {
    testWidgets('goes from the lines to the results they cover, from the '
        'results to Explore, and focus is on its Search again', (tester) async {
      final rig = await _open(
        tester,
        recents: ['abc'],
        suggestions: gridItems(3),
      );
      await rig.submit('ab');
      await rig.answer('ab', 40);
      for (final from in [_key('c'), _suggestion(1)]) {
        await rig.type('c');
        await rig.focus(from);
        await press(tester, 'B');
        await rig.settle();
        expect(rig.app.location, '/explore/search', reason: from);
        expect(rig.text, 'ab', reason: from);
        expect(find.byType(NfPosterCard), findsWidgets, reason: from);
        expectFocus(from == _key('c') ? from : _field);
      }
      await rig.focus(_card(2));
      await press(tester, 'B');
      await rig.settle();
      expect(rig.app.location, '/explore');
      expect(rig.app.exits, 0);
      expectFocus(_opener);
    }, variant: _tvs);

    testWidgets('from the lines before a search goes to Explore at once', (
      tester,
    ) async {
      final rig = await _open(tester, recents: ['harbor']);
      await rig.type('ha');
      await press(tester, 'B');
      await rig.settle();
      expect(rig.app.location, '/explore');
      expectFocus(_opener);
    }, variant: _tvLow);
  });

  testWidgets('back from another tab: the card focused last, at its place, and '
      'nothing asked again', (tester) async {
    final rig = await _open(tester);
    await rig.submit('ab');
    await rig.answer('ab', 40);
    await rig.focus(_card(1));
    await rig.go('DDD', _card(13));
    final place = rig.offset;
    await rig.goTab(AppDestination.library);
    expect(find.byType(ExploreSearchPage), findsNothing);
    await rig.goTab(AppDestination.explore);
    expect(rig.offset, place);
    expectFocus(_card(13));
    expect(rig.sources['ab']!.fetches, hasLength(1));
  }, variant: _tvs);

  testWidgets('a weak TV builds no row past the view, and a stronger one the '
      'next', (tester) async {
    for (final facts in [tvLowFacts, tvMidFacts]) {
      _tv = (facts: facts, direction: TextDirection.ltr);
      final rig = await _open(tester);
      await rig.submit('ab');
      await rig.answer('ab', 40);
      final cards = find.byType(NfPosterCard, skipOffstage: false).evaluate();
      final past = [
        for (final card in cards)
          if (tester
                  .getRect(find.byWidget(card.widget, skipOffstage: false))
                  .top >=
              540)
            card,
      ];
      expect(past, facts == tvLowFacts ? isEmpty : isNotEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
  });

  group('goldens', () {
    // Last in the file: once loaded, the app's fonts stay for its other cases.
    setUpAll(loadAppTestFonts);

    Future<_Rig> page(WidgetTester tester) async {
      _tv = (facts: tvMidFacts, direction: TextDirection.ltr);
      final rig = _Rig(
        tester,
        HistoryLog(['harbor', 'quiet field', 'meadow']),
        suggestions: gridItems(6),
      );
      await pumpAppScreen(
        tester,
        const ExploreSearchPage(),
        preset: FormFactorPreset.tv,
        overrides: [
          ...rig.overrides,
          deviceFactsProvider.overrideWithValue(tvMidFacts),
          preferencesProvider.overrideWithValue(await testPreferences({})),
        ],
      );
      await rig.settle();
      return rig;
    }

    testWidgets('golden: explore search, empty, tv', (tester) async {
      await page(tester);
      await expectLater(
        find.byType(ExploreSearchPage),
        matchesGoldenFile('goldens/explore_search_empty_tv.png'),
      );
    }, skip: skipGoldens);

    testWidgets('golden: explore search, typing, tv', (tester) async {
      final rig = await page(tester);
      await rig.type('ha');
      await expectLater(
        find.byType(ExploreSearchPage),
        matchesGoldenFile('goldens/explore_search_typing_tv.png'),
      );
    }, skip: skipGoldens);

    testWidgets('golden: explore search, results, tv', (tester) async {
      final rig = await page(tester);
      await rig.submit('harbor');
      await rig.answer('harbor', 30);
      await rig.focus(_card(0));
      await expectLater(
        find.byType(ExploreSearchPage),
        matchesGoldenFile('goldens/explore_search_results_tv.png'),
      );
    }, skip: skipGoldens);
  });
}
