// Search while one provider is chosen (plan 3I, Task 3I-7c, decision 10): its
// titles as one grid.
//
// - **The page:** the status line, a site check's box while one stands, the
//   grid. No heading, no chip, no way to another page. Grey boxes stand where the titles
//   will while it searches, and a search that ended with none shows its state,
//   whose buttons lead to a Retry and to the other providers.
// - **Its place:** each query and each choice starts at its top; what lands or
//   goes above the grid moves nothing in view; and the sections of all
//   providers stand where they stood once all are chosen again, with nothing
//   asked twice. (A switch of tabs is in search_return_test.)
// - **On a TV,** low and of 4 GB: the ways in from the pills and the letters,
//   in the order Retry, box, grid; back to the letter at the card's height; and
//   focus after a stop that goes.
//
// A case either holds the query's state (support/held_search.dart) or runs the
// real controller over sources it answers, on the app's real router. Every
// provider, title and host is made up. The pictures skip off the golden round
// (`skipGoldens`).
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderSliver;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        NfEmptyState,
        NfIcons,
        NfLetterGrid,
        NfPosterCard,
        NfPosterGrid,
        NfRail,
        NfSkeleton,
        NfSectionHeader,
        NfStatusChip,
        pickInDirection;
import 'package:sky_core/sky_core.dart' show AppDestination, DeviceFacts;
import 'package:sky_extensions/sky_extensions.dart'
    show ExtensionNeedsPerson, LaneLimits;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        expectFocus,
        findStop,
        focusedStopId,
        press,
        skipGoldens;
import 'package:skystream/common/browse/grid_skeleton.dart';
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState, hostChecksProvider;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSection, SearchSectionStatus;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/search/search_checks.dart';
import 'package:skystream/common/search/search_choice.dart' show SearchChoice;
import 'package:skystream/common/search/search_history.dart';
import 'package:skystream/common/search/search_results.dart';
import 'package:skystream/common/widgets/site_checks_box.dart'
    show SiteChecksBox;
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/presentation/search_one_view.dart';
import 'package:skystream/features/search/presentation/search_results_view.dart'
    show SearchResultsView;
import 'package:skystream/features/search/presentation/search_states.dart'
    show SearchStateView;
import 'package:skystream/features/search/presentation/search_status.dart'
    show SearchOneLine;
import 'package:skystream/features/search/search.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/fake_connection.dart';
import '../../support/pump_router_app.dart';
import '../../support/search_fakes.dart';
import '../home/support/home_screen_fakes.dart' show tvLowFacts, tvMidFacts;
import 'support/held_screen.dart';
import 'support/held_search.dart';

const _results = SearchSectionStatus.results;
const _searching = SearchSectionStatus.searching;
const _cutShort = SearchSectionStatus.cutShort;
const _failed = SearchSectionStatus.failed;
const _none = SearchSectionStatus.none;

const _retryStop = 'search-one-line.retry';

final _nimbus = skyEntry('com.nimbus', name: 'Nimbus');
final _harbor = skyEntry('com.harbor', name: 'Harbor');
final _both = [_nimbus, _harbor];

/// Nimbus' section, standing at [status] with [hits] titles.
SearchSection _of(
  SearchSectionStatus status, {
  int hits = 0,
  FailureReason? failure,
}) => heldSection(_nimbus, status, hits: hits, failure: failure);

/// The query of Nimbus alone, whose section is [section].
SearchResultsState _one(
  SearchSection section, {
  List<SearchCheck> checks = const [],
  bool checksOpen = false,
}) =>
    heldQuery([section], only: _nimbus, checks: checks, checksOpen: checksOpen);

/// Shows the search screen over [query], Nimbus chosen before it came.
Future<void> _hold(
  WidgetTester tester,
  SearchResultsState query, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Size? size,
  double textScale = 1,
  Locale? locale,
}) async {
  await pumpHeldSearch(
    tester,
    providers: _both,
    query: const SearchResultsState(),
    preset: preset,
    size: size,
    textScale: textScale,
    locale: locale,
  );
  ProviderScope.containerOf(
    tester.element(find.byType(SearchScreen)),
    listen: false,
  ).read(searchLastChoiceProvider.notifier).keep(onlyOf(_nimbus));
  await holdSearch(tester, query);
}

final Finder _view = find.byKey(const ValueKey<String>('search-one-results'));

ScrollPosition _position(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(of: _view, matching: find.byType(Scrollable)).first,
    )
    .position;

/// The card at [index], in view or not.
Finder _card(int index) => findStop('search-one.$index', skipOffstage: false);

/// The cards built, in view or not.
final Finder _cards = find.byType(NfPosterCard, skipOffstage: false);

/// Where the cards built stand, in view or not.
List<Rect> _cardRects() => [
  for (final card in _cards.evaluate().map(
    (element) => element.renderObject! as RenderBox,
  ))
    card.localToGlobal(Offset.zero) & card.size,
];

/// How many cards stand in the grid's first row.
int _columns(WidgetTester tester) {
  final top = tester.getRect(_card(0)).top;
  return _cardRects().where((card) => (card.top - top).abs() < 1).length;
}

/// The words of the status line.
final Finder _line = find.descendant(
  of: find.byType(SearchOneLine),
  matching: find.byType(Text),
);

/// Neither a section's heading, nor a chip, nor a way to another page of them.
void _expectBare() {
  expect(find.byType(SearchResultsView), findsNothing);
  expect(find.byType(NfRail), findsNothing);
  expect(find.byType(NfStatusChip), findsNothing);
  expect(find.byType(NfSectionHeader), findsNothing);
  expect(find.byKey(const ValueKey<String>('nf.viewAll')), findsNothing);
  expect(find.byKey(const ValueKey<String>('nf.arrow')), findsNothing);
  expect(find.byKey(const ValueKey<String>('nf.endTile')), findsNothing);
}

/// A history that holds nothing and takes nothing.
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

/// The real controller, which notes each Retry of a section.
final class _Spy extends SearchScreenController {
  _Spy(this._retries);

  final List<String> _retries;

  @override
  void retry(String sectionId) {
    _retries.add(sectionId);
    super.retry(sectionId);
  }
}

/// The app on its real router at Search, over sources the case answers.
final class _Live {
  _Live._(
    this.tester,
    this.app,
    this.sources,
    this.checks,
    this.retries, {
    required this.held,
  });

  final WidgetTester tester;
  final RouterHarness app;
  final FakeSearchSources sources;
  final FakeSearchHostChecks checks;

  /// The sections whose Retry was pressed.
  final List<String> retries;

  /// Whether the case gives the holder its state ([give]).
  final bool held;

  ProviderContainer get container => app.container;

  SearchScreenController get controller =>
      container.read(searchScreenControllerProvider.notifier);

  static Future<_Live> open(
    WidgetTester tester, {
    List<SearchableProvider>? providers,
    Stream<SearchableProviders>? views,
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    TextDirection direction = TextDirection.ltr,
    DeviceFacts? facts,
    bool held = false,
  }) async {
    final sources = FakeSearchSources();
    final checks = FakeSearchHostChecks();
    final retries = <String>[];
    const wide = LaneLimits(js: 16, cloudstream: 16, http: 16);
    final stream = views ?? Stream.value(viewOf(providers ?? _both));
    final app = await pumpRouterApp(
      tester,
      preset: preset,
      textDirection: direction,
      location: '/search',
      overrides: [
        if (facts == null)
          ...searchOverrides(sources: sources, views: stream, limits: wide)
        else
          ...searchOverrides(
            sources: sources,
            views: stream,
            limits: wide,
            facts: facts,
          ),
        hostChecksProvider.overrideWithValue(checks),
        searchHistoryProvider.overrideWith(_NoHistory.new),
        searchScreenControllerProvider.overrideWith(() => _Spy(retries)),
        KeylessTmdb().override,
        if (held) heldSearch,
      ],
    );
    await tester.pumpAndSettle();
    return _Live._(tester, app, sources, checks, retries, held: held);
  }

  /// Chooses [entry] alone, or every provider for null.
  Future<void> choose(SearchableProvider? entry) async {
    if (held) {
      // The holder made to give a state takes no choice.
      container
          .read(searchLastChoiceProvider.notifier)
          .keep(entry == null ? const SearchChoice() : onlyOf(entry));
    } else {
      controller.chooseProvider(entry);
    }
    await tester.pumpAndSettle();
  }

  /// Submits "dune" and answers [answers], by provider, with as many titles.
  Future<void> search(Map<SearchableProvider, int> answers) async {
    await submitCheckQuery(tester);
    answers.forEach(answer);
    await tester.pumpAndSettle();
  }

  /// Answers the last search asked of [entry] with [count] titles.
  void answer(SearchableProvider entry, int count) => sources
      .searchOf(entry)
      .answer([for (var n = 0; n < count; n++) 'Dune ${entry.name} $n']);

  /// Gives the holder [state], of a rig that holds it.
  Future<void> give(SearchResultsState state) async {
    container.read(heldSearchState.notifier).give(state);
    await tester.pumpAndSettle();
  }

  /// Focuses [stop], as the focus engine does.
  Future<void> focus(String stop) async {
    final at = tester.element(find.byType(SearchScreen));
    expect(
      FocusEngine.of(at).focusStop(FocusMemory.routeKeyOf(at), stop),
      isTrue,
      reason: stop,
    );
    await tester.pumpAndSettle();
    expectFocus(stop);
  }

  /// Presses [keys], settled after each.
  Future<void> walk(String keys) async {
    for (final key in keys.split('')) {
      await press(tester, key);
      await tester.pumpAndSettle();
    }
  }
}

/// A site that waits for a person, in Nimbus' way.
SearchCheck _check(
  String host, [
  HostCheckState state = HostCheckState.needsPerson,
]) => SearchCheck(host: host, state: state, sectionIds: {_nimbus.id});

/// A TV of a class and a reading direction.
typedef _Tv = ({DeviceFacts facts, TextDirection direction});

final _tvs = ValueVariant<_Tv>({
  for (final facts in const [tvLowFacts, tvMidFacts])
    for (final direction in TextDirection.values)
      (facts: facts, direction: direction),
});

/// The app at Search on the case's TV, and the presses to the page's start and
/// end there.
Future<(_Live, String, String)> _tv(
  WidgetTester tester, {
  bool held = false,
  Stream<SearchableProviders>? views,
}) async {
  final (:facts, :direction) = _tvs.currentValue!;
  final live = await _Live.open(
    tester,
    preset: FormFactorPreset.tv,
    facts: facts,
    direction: direction,
    held: held,
    views: views,
  );
  final ltr = direction == TextDirection.ltr;
  return (live, ltr ? 'L' : 'R', ltr ? 'R' : 'L');
}

/// A key of the letter grid beside the results: the grid lays itself out left
/// to right in either direction.
String get _endKey => _tvs.currentValue!.direction == TextDirection.ltr
    ? 'search-grid.f'
    : 'search-grid.a';

void main() {
  group('The page:', () {
    testWidgets('while it searches the grey boxes stand where the titles land, '
        'under "Searching…"; then "24 results" with a check, and no heading, '
        'chip or page of its own', (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.phoneLandscape,
        FormFactorPreset.tabletPortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        final why = preset.name;
        await _hold(tester, _one(_of(_searching)), preset: preset);
        expect(tester.widget<Text>(_line).data, 'Searching…', reason: why);
        expect(find.byIcon(NfIcons.check), findsNothing, reason: why);
        expect(_cards, findsNothing, reason: why);
        _expectBare();
        final first = tester.getRect(
          find
              .descendant(
                of: find.byType(GridSkeleton),
                matching: find.byType(NfSkeleton),
              )
              .first,
        );
        final words = tester.getRect(_line);

        await holdSearch(tester, _one(_of(_results, hits: 24)));
        await tester.pumpAndSettle();
        expect(find.byType(GridSkeleton), findsNothing, reason: why);
        expect(tester.widget<Text>(_line).data, '24 results', reason: why);
        expect(
          find.descendant(
            of: find.byType(SearchOneLine),
            matching: find.byIcon(NfIcons.check),
          ),
          findsOneWidget,
          reason: why,
        );
        _expectBare();
        final art = tester.getRect(_card(0));
        expect(art.topLeft, first.topLeft, reason: why);
        expect(art.width, moreOrLessEquals(first.width), reason: why);
        expect(tester.getRect(_line).top, words.top, reason: why);
        expect(art.top, greaterThan(words.bottom), reason: why);
      }
    });

    testWidgets('1, 4, 5 and 60 titles in View all\'s columns, each with its '
        'title alone, the last in reach over what covers the page\'s foot', (
      tester,
    ) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tabletPortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final count in [1, 4, 5, 60]) {
          final why = '${preset.name}, $count';
          await _hold(tester, _one(_of(_results, hits: count)), preset: preset);
          final grid = find.byType(NfPosterGrid);
          final layout = NfPosterGrid.layoutOf(
            tester.element(grid),
            tester.renderObject<RenderSliver>(grid).constraints.crossAxisExtent,
            captionLines: 1,
          );
          expect(
            _columns(tester),
            count < layout.columns ? count : layout.columns,
            reason: why,
          );
          if (preset == FormFactorPreset.tv) {
            expect(layout.columns, 4, reason: why);
          }
          final card = tester.widget<NfPosterCard>(_cards.first);
          expect(card.subtitle, isNull, reason: why);

          final position = _position(tester);
          while (position.pixels < position.maxScrollExtent) {
            position.jumpTo(position.maxScrollExtent);
            await tester.pump();
          }
          final last = tester.getRect(_card(count - 1));
          expect(last.bottom, lessThan(preset.logicalSize.height), reason: why);
        }
      }
    });

    testWidgets('cut short with titles it says how many there are so far, with '
        'Retry after the words, over the titles', (tester) async {
      final live = await _Live.open(tester, held: true);
      await live.choose(_nimbus);
      await live.give(_one(_of(_cutShort, hits: 1)));
      expect(tester.widget<Text>(_line.first).data, '1 result so far');
      expect(find.byIcon(NfIcons.check), findsNothing);
      expect(_cards, findsOneWidget);
      final words = tester.getRect(_line.first);
      final retry = tester.getRect(findStop(_retryStop));
      expect(retry.left, greaterThan(words.right));
      expect((retry.center.dy - words.center.dy).abs(), lessThan(1));
      await tester.tap(findStop(_retryStop));
      expect(live.retries, [_nimbus.id]);
    });

    testWidgets('ended with none it shows its state in the line\'s place: '
        'nothing found, failed and offline, with a way to all providers where '
        'they could answer better', (tester) async {
      for (final (section, offline, title, stops) in [
        (_of(_none), false, 'No results for “dune”', ['search-all']),
        (
          _of(_failed, failure: FailureReason.timeout),
          false,
          "Search didn't work",
          ['search-again', 'search-all'],
        ),
        (
          _of(_failed, failure: FailureReason.other),
          true,
          "You're offline",
          ['search-again'],
        ),
      ]) {
        final device = FakeConnection()..use();
        device.offline = offline;
        await _hold(tester, _one(section));
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        expect(find.byType(SearchOneLine), findsNothing, reason: title);
        expect(find.byType(GridSkeleton), findsNothing, reason: title);
        _expectBare();
        expect(
          [
            for (final stop in ['search-again', 'search-all'])
              if (findStop(stop).evaluate().isNotEmpty) stop,
          ],
          stops,
          reason: title,
        );
        final state = tester.getRect(find.byType(SearchStateView));
        final view = tester.getRect(_view);
        expect(state.center.dx, moreOrLessEquals(view.center.dx, epsilon: 1));
      }
    });

    testWidgets('ended with none while its site needs you it waits for the '
        'check, no error and no Retry, with the way to all providers, and says '
        'so to a screen reader', (tester) async {
      FakeConnection().use();
      final checks = [_check('one.site.test')];
      for (final (section, name) in [
        (_of(_failed, failure: FailureReason.other), 'failed'),
        (_of(_none), 'none'),
      ]) {
        await _hold(tester, _one(_of(_searching)));
        tester.takeAnnouncements();
        await holdSearch(tester, _one(section, checks: checks));
        await tester.pumpAndSettle();
        expect(find.text('Waiting for a site check'), findsOneWidget);
        final state = tester.widget<NfEmptyState>(find.byType(NfEmptyState));
        expect(state.error, isFalse, reason: name);
        expect(findStop('search-again'), findsNothing, reason: name);
        expect(findStop('search-all'), findsOneWidget, reason: name);
        expect(
          [for (final told in tester.takeAnnouncements()) told.message],
          ['Waiting for a site check'],
          reason: name,
        );
      }
    });

    testWidgets('the way to all providers from a state asks the others, and '
        'not the one again that had nothing', (tester) async {
      final live = await _Live.open(tester);
      await live.choose(_nimbus);
      await live.search({_nimbus: 0});
      expect(live.sources.asked, [_nimbus.id]);
      await tester.tap(findStop('search-all'));
      await tester.pump();
      live.answer(_harbor, 3);
      await tester.pumpAndSettle();
      expect(find.byType(SearchResultsView), findsOneWidget);
      expect(live.sources.asked, [_nimbus.id, _harbor.id]);
    });

    testWidgets('a site check stands in its box between the line and the grid; '
        'open, titles land under it, and it moves nothing in view as it goes', (
      tester,
    ) async {
      final checks = [_check('one.site.test'), _check('two.site.test')];
      await _hold(
        tester,
        _one(_of(_failed, failure: FailureReason.needsCheck), checks: checks),
      );
      final box = find.byType(SiteChecksBox);
      expect(box, findsOneWidget);
      expect(find.byType(SearchStateView), findsOneWidget);

      await holdSearch(
        tester,
        _one(_of(_searching), checks: checks, checksOpen: true),
      );
      expect(find.byType(GridSkeleton), findsOneWidget);
      await holdSearch(
        tester,
        _one(_of(_results, hits: 40), checks: checks, checksOpen: true),
      );
      await tester.pumpAndSettle();
      final line = tester.getRect(find.byType(SearchOneLine));
      expect(tester.getRect(box).top, greaterThanOrEqualTo(line.bottom - 20));
      expect(
        tester.getRect(_card(0)).top,
        greaterThanOrEqualTo(tester.getRect(box).bottom),
      );

      // Read on, the box out of view: it goes, and the titles stay.
      _position(tester).jumpTo(900);
      await tester.pump();
      final seen = tester.getRect(_card(12));
      await holdSearch(tester, _one(_of(_results, hits: 40)));
      expect(tester.getRect(_card(12)), seen);
      expect(_position(tester).pixels, lessThan(900));
      await holdSearch(tester, _one(_of(_results, hits: 40), checks: checks));
      expect(tester.getRect(_card(12)), seen);
    });

    testWidgets('at 200 % text, in both directions and 320 dp wide, the line, '
        'its Retry, the box and the grid fit', (tester) async {
      for (final (preset, size) in [
        (FormFactorPreset.phonePortrait, const Size(320, 640)),
        (FormFactorPreset.phoneLandscape, const Size(844, 390)),
        (FormFactorPreset.tabletPortrait, const Size(834, 1194)),
        (FormFactorPreset.desktop, const Size(1000, 700)),
        (FormFactorPreset.tv, const Size(960, 540)),
      ]) {
        for (final locale in [const Locale('en'), const Locale('ar')]) {
          final why = '${preset.name}, $locale';
          await _hold(
            tester,
            _one(_of(_cutShort, hits: 12), checks: [_check('one.site.test')]),
            preset: preset,
            size: size,
            textScale: 2,
            locale: locale,
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: why);
          final retry = tester.getRect(findStop(_retryStop));
          expect(retry.left, greaterThanOrEqualTo(0), reason: why);
          expect(retry.right, lessThanOrEqualTo(size.width), reason: why);
          final box = tester.getRect(find.byType(SiteChecksBox));
          final first = tester.getRect(_card(0));
          expect(first.top, greaterThanOrEqualTo(box.bottom), reason: why);
          expect(
            locale.languageCode == 'ar'
                ? first.right > size.width / 2
                : first.left < size.width / 2,
            isTrue,
            reason: why,
          );
        }
      }
    });

    testWidgets('failed at 200 % text, Retry and "Search all providers" are '
        'reached whole by a scroll, on a small phone and sideways', (
      tester,
    ) async {
      for (final size in const [Size(320, 640), Size(844, 390)]) {
        for (final locale in const [Locale('en'), Locale('ar')]) {
          final why = '$size $locale';
          await _hold(
            tester,
            _one(_of(_failed, failure: FailureReason.timeout)),
            size: size,
            textScale: 2,
            locale: locale,
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: why);
          final position = _position(tester);
          position.jumpTo(position.maxScrollExtent);
          await tester.pump();
          for (final stop in ['search-again', 'search-all']) {
            final box = tester.getRect(findStop(stop));
            expect(box.left, greaterThanOrEqualTo(0), reason: '$why $stop');
            expect(box.right, lessThanOrEqualTo(size.width), reason: why);
            expect(box.bottom, lessThanOrEqualTo(size.height), reason: why);
          }
        }
      }
    });

    testWidgets('its end is told once, not what stood as it was made', (
      tester,
    ) async {
      List<String> said() => [
        for (final told in tester.takeAnnouncements()) told.message,
      ];
      await _hold(tester, _one(_of(_searching)));
      said();
      await holdSearch(tester, _one(_of(_results, hits: 24)));
      await tester.pumpAndSettle();
      expect(said(), ['24 results']);
      await holdSearch(
        tester,
        _one(_of(_results, hits: 24), checks: [_check('one.site.test')]),
      );
      expect(said(), isEmpty);
      // A Retry's end is told again.
      await holdSearch(tester, _one(_of(_searching)));
      await holdSearch(tester, _one(_of(_none)));
      await tester.pumpAndSettle();
      expect(said(), ['No results for “dune”']);

      await _hold(tester, _one(_of(_results, hits: 24)));
      await tester.pumpAndSettle();
      expect(said(), isEmpty);
    });

    for (final (chosen, end) in [
      (_nimbus, '20 results'),
      (null, '2 providers · all answered'),
    ]) {
      testWidgets('an end under a page over Search is told once, as Search '
          'shows again, ${chosen?.name ?? 'all providers'} chosen', (
        tester,
      ) async {
        List<String> said() => [
          for (final told in tester.takeAnnouncements()) told.message,
        ];
        final live = await _Live.open(tester);
        await live.choose(chosen);
        await submitCheckQuery(tester);
        await tester.pump(const Duration(milliseconds: 300));
        final navigator = Navigator.of(
          tester.element(find.byType(SearchScreen)),
          rootNavigator: true,
        );
        unawaited(
          navigator.push(
            PageRouteBuilder<void>(
              pageBuilder: (_, _, _) =>
                  const ColoredBox(color: Color(0xFF000000)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        said();
        live.answer(_nimbus, 20);
        if (chosen == null) live.answer(_harbor, 20);
        await tester.pumpAndSettle();
        // A read under the page takes the state in, and its listeners hear it.
        final state = live.container.read(searchScreenControllerProvider);
        expect(state.settled, isTrue);
        await tester.pumpAndSettle();
        expect(said(), isEmpty);
        navigator.pop();
        await tester.pumpAndSettle();
        expect(said(), [end]);
        // A page that comes and goes after it tells nothing more.
        unawaited(
          navigator.push(
            PageRouteBuilder<void>(
              pageBuilder: (_, _, _) =>
                  const ColoredBox(color: Color(0xFF000000)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        navigator.pop();
        await tester.pumpAndSettle();
        expect(said(), isEmpty);
      });
    }

    testWidgets('a tap on Retry asks again, gives the field no focus and opens '
        'no keyboard; a provider that is away has no Retry', (tester) async {
      final views = StreamController<SearchableProviders>.broadcast();
      addTearDown(() => unawaited(views.close()));
      final live = await _Live.open(tester, held: true, views: views.stream);
      views.add(viewOf(_both));
      await tester.pumpAndSettle();
      await live.choose(_nimbus);
      await live.give(_one(_of(_cutShort, hits: 9)));
      await tester.tap(findStop(_retryStop));
      await tester.pump();
      expect(live.retries, hasLength(1));
      await live.give(_one(_of(_searching)));
      expect(focusedStopId(), isNot('search-field'));
      expect(tester.testTextInput.isVisible, isFalse);

      // The same after a key had put focus on it.
      await live.give(_one(_of(_cutShort, hits: 9)));
      await live.focus(_retryStop);
      await tester.tap(findStop(_retryStop));
      await tester.pump();
      await live.give(_one(_of(_searching)));
      expect(focusedStopId(), isNot('search-field'));
      expect(tester.testTextInput.isVisible, isFalse);

      await live.give(_one(_of(_cutShort, hits: 9)));
      expect(tester.widget<Text>(_line.first).data, '9 results so far');
      expect(findStop(_retryStop), findsOneWidget);
      final loading = skyEntry(
        'com.nimbus',
        name: 'Nimbus',
        state: SearchableState.pending,
      );
      views.add(viewOf([loading, _harbor]));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(_line.first).data, '9 results');
      expect(findStop(_retryStop), findsNothing);
    });
  });

  group('Its place:', () {
    /// The sections' own position.
    ScrollPosition sections(WidgetTester tester) => heldPosition(tester);

    testWidgets(
      'from all providers to one and back nothing is asked twice; the '
      'one starts at its top, and the sections stand where they stood',
      (tester) async {
        final providers = madeUpProviders(8);
        final live = await _Live.open(tester, providers: providers);
        await live.search({for (final entry in providers) entry: 20});
        expect(live.sources.asked, hasLength(8));
        sections(tester).jumpTo(700);
        await tester.pumpAndSettle();
        final stood = sections(tester).pixels;

        await live.choose(providers[2]);
        expect(find.byType(SearchOneView), findsOneWidget);
        expect(_position(tester).pixels, 0);
        expect(find.text('20 results'), findsOneWidget);
        _position(tester).jumpTo(500);
        await tester.pumpAndSettle();

        await live.choose(null);
        expect(find.byType(SearchOneView), findsNothing);
        expect(sections(tester).pixels, stood);
        await live.choose(providers[2]);
        expect(_position(tester).pixels, 0, reason: 'the same one again');
        _position(tester).jumpTo(500);
        await tester.pumpAndSettle();
        await live.choose(providers[3]);
        expect(_position(tester).pixels, 0, reason: "another provider's");
        expect(live.sources.asked, hasLength(8));
      },
    );

    testWidgets("a site's box that goes while another tab shows leaves the "
        'titles where they stood', (tester) async {
      final live = await _Live.open(tester, held: true);
      await live.choose(_nimbus);
      final titles = _of(_results, hits: 60);
      await live.give(_one(titles, checks: [_check('one.site.test')]));
      _position(tester).jumpTo(600);
      await tester.pumpAndSettle();
      final offset = _position(tester).pixels;
      final stood = tester.getRect(_card(9)).top;

      final navigator = live.container.read(appNavigatorProvider)
        ..goTab(AppDestination.home);
      await tester.pumpAndSettle();
      expect(find.byType(SearchScreen), findsNothing);
      await live.give(_one(titles));
      navigator.goTab(AppDestination.search);
      await tester.pumpAndSettle();
      expect(tester.getRect(_card(9)).top, moreOrLessEquals(stood));
      expect(_position(tester).pixels, lessThan(offset));
    });

    testWidgets('a next query shows the grey boxes at once, at the top', (
      tester,
    ) async {
      final live = await _Live.open(tester);
      await live.choose(_nimbus);
      await live.search({_nimbus: 20});
      _position(tester).jumpTo(500);
      await tester.pumpAndSettle();
      live.controller.submit('harbor lights');
      await tester.pump();
      expect(find.byType(GridSkeleton), findsOneWidget);
      expect(_cards, findsNothing);
      expect(_position(tester).pixels, 0);
      expect(live.sources.asked, [_nimbus.id, _nimbus.id]);
    });

    testWidgets('a provider that goes while it is the one chosen leaves the '
        'sections in place of its grid: its own titles and the others', (
      tester,
    ) async {
      final views = StreamController<SearchableProviders>.broadcast();
      addTearDown(() => unawaited(views.close()));
      final live = await _Live.open(tester, views: views.stream);
      views.add(viewOf(_both));
      await tester.pumpAndSettle();
      await live.choose(_nimbus);
      await live.search({_nimbus: 20});
      expect(_cards, findsWidgets);

      views.add(viewOf([_harbor]));
      await tester.pump();
      await tester.pump();
      expect(find.byType(SearchOneView), findsNothing);
      live.answer(_harbor, 3);
      await tester.pumpAndSettle();
      expect(find.byType(SearchResultsView), findsOneWidget);
      expect(find.text('Dune Harbor 0'), findsOneWidget);
      // Its section keeps what it holds until the next query (Ruling 3G-42).
      expect(find.text('Dune Nimbus 0'), findsOneWidget);
      expect(live.sources.asked, [_nimbus.id, _harbor.id]);
    });

    testWidgets(
      'the picker opened and closed over a scrolled grid leaves it as '
      'it is, with no card built again',
      (tester) async {
        final live = await _Live.open(tester);
        await live.choose(_nimbus);
        await live.search({_nimbus: 20});
        _position(tester).jumpTo(400);
        await tester.pumpAndSettle();
        final offset = _position(tester).pixels;
        final cards = {for (final card in _cards.evaluate()) card.widget};

        await tester.tap(findStop('search-provider'));
        await tester.pumpAndSettle();
        expect(find.text('Harbor'), findsWidgets, reason: 'the picker is open');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(_position(tester).pixels, offset);
        expect(
          {for (final card in _cards.evaluate()) card.widget}.difference(cards),
          isEmpty,
        );
      },
    );
  });

  group('On a TV:', () {
    testWidgets('four columns; Down from the pill and the way over from the '
        'letters go to the first card, later to the one left; Up and Down keep '
        'the column, and Up from row 1 is the pill again', (tester) async {
      final (live, start, end) = await _tv(tester);
      await live.choose(_nimbus);
      await live.search({_nimbus: 20});
      expect(_columns(tester), 4);

      await live.focus('search-provider');
      await live.walk('D');
      expectFocus('search-one.0');
      await live.walk('$end$end');
      expectFocus('search-one.2');
      await live.walk('DD');
      expectFocus('search-one.10');
      await live.walk('UU');
      expectFocus('search-one.2');
      expect(_position(tester).pixels, 0);
      await live.walk('U');
      expect(focusedStopId(), anyOf('search-provider', 'search-scope'));
      await live.walk('D');
      expectFocus('search-one.2');

      await live.walk('$start$start');
      expectFocus('search-one.0');
      await live.walk('D');
      expectFocus('search-one.4');
      // The letter at the card's height, by the engine's own pick.
      final keys = [
        for (final row in NfLetterGrid.letterRows) ...row.split(''),
        'space',
        'backspace',
        'clear',
        'keyboard',
        'submit',
      ];
      final boxes = [
        for (final key in keys)
          tester.getRect(findStop('search-grid.$key', skipOffstage: false)),
      ];
      final picked = pickInDirection(
        tester.getRect(_card(4)),
        boxes,
        start == 'L' ? TraversalDirection.left : TraversalDirection.right,
        textDirection: _tvs.currentValue!.direction,
      )!;
      await live.walk(start);
      expectFocus('search-grid.${keys[picked]}');
      await live.focus(_endKey);
      await live.walk(end);
      expectFocus('search-one.4');
    }, variant: _tvs);

    testWidgets('each provider chosen is entered on its first card, and a '
        'switch of tabs lands on no card of the one before', (tester) async {
      final (live, _, end) = await _tv(tester);
      await live.choose(_nimbus);
      await submitCheckQuery(tester);
      live.answer(_nimbus, 20);
      await tester.pumpAndSettle();
      await live.focus('search-one.5');
      await live.focus('search-provider');
      await live.choose(_harbor);
      live.answer(_harbor, 20);
      await tester.pumpAndSettle();
      expectFocus('search-provider');
      final navigator = live.container.read(appNavigatorProvider);
      navigator.goTab(AppDestination.home);
      await tester.pumpAndSettle();
      navigator.goTab(AppDestination.search);
      await tester.pumpAndSettle();
      expectFocus('search-provider');
      await live.walk('D');
      expectFocus('search-one.0');
      await live.focus('search-one.5');
      await live.focus('search-provider');
      await live.choose(_nimbus);
      await live.focus(_endKey);
      await live.walk(end);
      expectFocus('search-one.0');
    }, variant: _tvs);

    testWidgets('the ways in go to Retry first, then to the box, then to the '
        'grid, and Up comes back through them; what they pass is in view', (
      tester,
    ) async {
      final (live, _, end) = await _tv(tester, held: true);
      await live.choose(_nimbus);
      final checks = [_check('one.site.test')];
      for (final (state, first) in [
        (_one(_of(_cutShort, hits: 12), checks: checks), _retryStop),
        (_one(_of(_results, hits: 12), checks: checks), 'search-checks.verify'),
        (_one(_of(_results, hits: 12)), 'search-one.0'),
      ]) {
        await live.give(state);
        await live.focus('search-provider');
        await live.walk('D');
        expectFocus(first);
        await live.focus(_endKey);
        await live.walk(end);
        expectFocus(first);
      }

      await live.give(_one(_of(_cutShort, hits: 12), checks: checks));
      await live.focus('search-one.4');
      await live.walk('D');
      expectFocus('search-one.8');
      expect(_position(tester).pixels, greaterThan(0));
      final passed = <String?>[];
      for (var step = 0; step < 6; step++) {
        passed.add(focusedStopId());
        final at = FocusManager.instance.primaryFocus!.rect;
        expect(at.top, greaterThanOrEqualTo(0), reason: '$passed');
        expect(at.bottom, lessThanOrEqualTo(540), reason: '$passed');
        await live.walk('U');
      }
      expect(passed.take(3), ['search-one.8', 'search-one.4', 'search-one.0']);
      expect(passed[3], startsWith('search-checks.'));
      expect(passed[4], _retryStop);
      expect(_position(tester).pixels, 0);
    }, variant: _tvs);

    testWidgets('under an open box of four sites Down reaches the first row, '
        'whole in view', (tester) async {
      final (live, _, _) = await _tv(tester, held: true);
      await live.choose(_nimbus);
      final checks = [
        for (final site in ['one', 'two', 'three', 'four'])
          _check('$site.site.test'),
      ];
      await live.give(
        _one(_of(_results, hits: 12), checks: checks, checksOpen: true),
      );
      await live.focus('search-provider');
      final passed = <String?>[];
      while (!isSearchOneStop(focusedStopId() ?? '')) {
        expect(passed, hasLength(lessThan(12)), reason: '$passed');
        await live.walk('D');
        passed.add(focusedStopId());
        final at = FocusManager.instance.primaryFocus!.rect;
        expect(at.top, greaterThanOrEqualTo(0), reason: '$passed');
        expect(at.bottom, lessThanOrEqualTo(540), reason: '$passed');
      }
      expect(passed.last, 'search-one.0');
      final card = tester.getRect(_card(0));
      expect(card.top, greaterThanOrEqualTo(0));
      expect(card.bottom, lessThanOrEqualTo(540));
    }, variant: _tvs);

    testWidgets('titles that land take no focus from the letters', (
      tester,
    ) async {
      final (live, _, _) = await _tv(tester);
      await live.choose(_nimbus);
      await submitCheckQuery(tester);
      await live.focus('search-grid.m');
      live.answer(_nimbus, 20);
      await tester.pumpAndSettle();
      expect(_cards, findsWidgets);
      expectFocus('search-grid.m');
    }, variant: _tvs);

    testWidgets('failed, both buttons are reached from the pill and from the '
        'letters, and "Search all providers" hands focus on', (tester) async {
      final (live, _, end) = await _tv(tester);
      await live.choose(_nimbus);
      await submitCheckQuery(tester);
      live.sources.searchOf(_nimbus).fail(StateError('made up'));
      await tester.pumpAndSettle();
      final buttons = anyOf('search-again', 'search-all');
      await live.focus('search-provider');
      await live.walk('D');
      expect(focusedStopId(), buttons);
      await live.focus(_endKey);
      await live.walk(end);
      expect(focusedStopId(), buttons);
      await live.focus('search-again');
      // Beside it, or under it where a language's words are too long for that.
      final under =
          tester.getRect(findStop('search-all')).top >=
          tester.getRect(findStop('search-again')).bottom;
      if (_tvs.currentValue!.direction == TextDirection.ltr) {
        expect(under, isFalse);
      }
      await live.walk(under ? 'D' : end);
      expectFocus('search-all');
      await live.walk('O');
      expect(find.byType(SearchResultsView), findsOneWidget);
      expect(focusedStopId(), isNotNull);
      expect(live.sources.asked, [_nimbus.id, _harbor.id]);
    }, variant: _tvs);

    testWidgets('its extension updated meanwhile leaves the grid, its place '
        'and its focus, and asks nothing again', (tester) async {
      final views = StreamController<SearchableProviders>.broadcast();
      addTearDown(() => unawaited(views.close()));
      final (live, _, _) = await _tv(tester, views: views.stream);
      views.add(viewOf(_both));
      await tester.pumpAndSettle();
      await live.choose(_nimbus);
      await live.search({_nimbus: 20});
      await live.focus('search-provider');
      await live.walk('DDD');
      expectFocus('search-one.8');
      final offset = _position(tester).pixels;
      final asked = [...live.sources.asked];
      for (final view in [
        [
          skyEntry(
            'com.nimbus',
            name: 'Nimbus',
            state: SearchableState.pending,
          ),
          _harbor,
        ],
        _both,
      ]) {
        views.add(viewOf(view));
        await tester.pumpAndSettle();
        expectFocus('search-one.8');
        expect(_position(tester).pixels, offset);
        expect(live.sources.asked, asked);
      }
    }, variant: _tvs);

    testWidgets('nothing is built past the view as 60 titles are walked, and '
        'on TV-low that is three rows at most', (tester) async {
      final (live, _, _) = await _tv(tester, held: true);
      await live.choose(_nimbus);
      await live.give(_one(_of(_results, hits: 60)));
      await live.focus('search-one.1');
      var most = 0;
      for (var row = 1; row < 15; row++) {
        await live.walk('D');
        expectFocus('search-one.${row * 4 + 1}');
        final view = tester.getRect(_view);
        final built = _cardRects();
        most = math.max(most, built.length);
        if (_tvs.currentValue!.facts.isTvLow) {
          // A row goes once the 16 dp under its cards have left too.
          expect(
            built.where(
              (card) => !card.shift(const Offset(0, 16)).overlaps(view),
            ),
            isEmpty,
            reason: 'row $row',
          );
        }
      }
      if (_tvs.currentValue!.facts.isTvLow) {
        expect(most, lessThanOrEqualTo(12));
      }
    }, variant: _tvs);

    testWidgets('a stop that goes hands focus on: Retry and a card as the '
        'search runs again to the field, the box with its last site to the '
        'first card, and all of them with the provider to the others', (
      tester,
    ) async {
      final views = StreamController<SearchableProviders>.broadcast();
      addTearDown(() => unawaited(views.close()));
      final (live, _, _) = await _tv(tester, held: true, views: views.stream);
      views.add(viewOf(_both));
      await tester.pumpAndSettle();
      await live.choose(_nimbus);
      for (final stop in [_retryStop, 'search-one.5']) {
        await live.give(_one(_of(_cutShort, hits: 12)));
        await live.focus(stop);
        await live.give(_one(_of(_searching)));
        expectFocus('search-field');
      }
      await live.give(
        _one(_of(_results, hits: 12), checks: [_check('one.site.test')]),
      );
      await live.focus('search-checks.verify');
      await live.give(_one(_of(_results, hits: 12)));
      expectFocus('search-one.0');

      await live.focus('search-one.5');
      live.container
          .read(searchLastChoiceProvider.notifier)
          .keep(onlyOf(_harbor).withOnly(null));
      await live.give(heldQuery([heldSection(_harbor, _results, hits: 3)]));
      expectFocus('search-${_harbor.id}.0');
    }, variant: _tvs);

    testWidgets('a check a person does brings titles under the box, and focus '
        'stays on it', (tester) async {
      final (live, _, _) = await _tv(tester);
      live.checks.put(hostCheckOf('one.site.test', [_nimbus]));
      await live.choose(_nimbus);
      await submitCheckQuery(tester);
      live.sources
          .searchOf(_nimbus)
          .fail(ExtensionNeedsPerson(_nimbus.plugin, 'one.site.test'));
      await tester.pumpAndSettle();
      await live.focus('search-checks.verify');
      await live.walk('O');
      expect(live.checks.verifyCalls, ['one.site.test']);
      live.checks
        ..put(
          hostCheckOf(
            'one.site.test',
            [_nimbus],
            state: HostCheckState.cleared,
            minutes: 2,
          ),
        )
        ..emit()
        ..answer('one.site.test', cleared: true);
      await tester.pumpAndSettle();
      live.answer(_nimbus, 20);
      await tester.pumpAndSettle();
      expect(live.sources.asked, [_nimbus.id, _nimbus.id]);
      expect(find.byType(SiteChecksBox), findsOneWidget);
      expect(_cards, findsWidgets);
      expect(focusedStopId(), startsWith('search-checks.'));
    }, variant: _tvs);
  });

  group('Pictures', () {
    // Last in the file: once loaded, the app's fonts stay for its other cases.
    setUpAll(loadAppTestFonts);

    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      for (final (name, section) in [
        ('searching', _of(_searching)),
        ('results', _of(_results, hits: 24)),
        ('cut_short', _of(_cutShort, hits: 9)),
      ]) {
        testWidgets('golden: search, one provider, $name, ${preset.name}', (
          tester,
        ) async {
          await _hold(tester, _one(section), preset: preset);
          await tester.pumpAndSettle();
          await expectLater(
            find.byType(WidgetsApp),
            matchesGoldenFile('goldens/search_one_${name}_${preset.name}.png'),
          );
        }, skip: skipGoldens);
      }
    }
  });
}
