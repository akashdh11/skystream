// Explore's search, its controller (plan 3S, Task 3S-11, decisions 26 to 28):
// what the lines hold for each text, when suggestions are asked for and
// dropped, what a submit writes, and what a holder brings back. The clock is
// fake, the history and the suggestions are the case's, and every word is made
// up.
library;

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExploreSearchGrid;
import 'package:skystream/common/metadata/explore_suggestions.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/search/search_history.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/explore/application/explore_search_controller.dart';
import 'package:skystream/features/explore/application/explore_search_state.dart';

import '../../support/grid_fakes.dart' show gridItems;
import '../../support/test_logging.dart' show expectLogHoldsNone;
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/explore_search_fakes.dart';

const _wait = Duration(milliseconds: 350);

/// One search page's controller, watched as its page watches it.
final class _Rig {
  _Rig(
    this.time, {
    List<String> recents = const [],
    ExploreSearchHolder? holder,
    HistoryLog? history,
  }) : holder = holder ?? ExploreSearchHolder('tmdb'),
       history = history ?? HistoryLog(recents) {
    container = ProviderContainer.test(
      overrides: [
        searchHistoryProvider.overrideWith(() => LoggedHistory(this.history)),
        exploreSuggesterProvider.overrideWithValue(suggester.call),
        appNavigatorProvider.overrideWithValue(navigator),
      ],
    );
    screen = container.listen(_provider, (_, _) {});
    time.flushMicrotasks();
  }

  final FakeAsync time;
  final ExploreSearchHolder holder;
  final HistoryLog history;
  final suggester = FakeSuggester();
  final navigator = FakeNavigator();
  late final ProviderContainer container;
  late final ProviderSubscription<ExploreSearchState> screen;

  ExploreSearchControllerProvider get _provider =>
      exploreSearchControllerProvider(holder);

  ExploreSearchController get controller => container.read(_provider.notifier);

  ExploreSearchState get state => container.read(_provider);

  /// Types [text], and waits until its suggestions are asked for.
  SuggesterAsk typed(String text) {
    controller.setText(text);
    time.elapse(_wait);
    return suggester.asks.last;
  }
}

void main() {
  void inTime(String name, void Function(FakeAsync time) body) =>
      test(name, () => fakeAsync(body));

  const twelve = [
    'harbor lights',
    'the harbor',
    'Harbour town',
    'old harbor',
    'harbor nine',
    'meadow',
    'tin roof',
    'lantern',
    'orchard',
    'paper boats',
    'gravel',
    'quiet field',
  ];

  inTime('an empty field shows the ten newest, a text the four that match, '
      'those that start with it first', (time) {
    final rig = _Rig(time, recents: twelve);
    expect(rig.state.recents, twelve.take(10));
    expect(rig.state.lines, isTrue);
    rig.controller.setText('HARB');
    expect(rig.state.recents, [
      'harbor lights',
      'Harbour town',
      'harbor nine',
      'the harbor',
    ]);
    rig.controller.setText('');
    expect(rig.state.recents, twelve.take(10));
  });

  inTime('a text is asked for 350 ms after its last letter, from two '
      'characters, in the source of the page', (time) {
    final rig = _Rig(time);
    rig.controller.setText(' h ');
    time.elapse(const Duration(seconds: 5));
    expect(rig.suggester.asks, isEmpty);

    rig.controller.setText('ha');
    time.elapse(_wait - const Duration(milliseconds: 1));
    rig.controller.setText('har');
    time.elapse(_wait - const Duration(milliseconds: 1));
    expect(rig.suggester.asks, isEmpty);
    expect(rig.state.asking, isFalse);
    time.elapse(const Duration(milliseconds: 1));
    expect(
      rig.suggester.asks.single.search,
      const ExploreSearchGrid('tmdb', 'har'),
    );
    expect(rig.state.asking, isTrue);

    rig.suggester.asks.single.answer(gridItems(14));
    expect(rig.state.suggestions, gridItems(14).take(10));
    expect(rig.state.asking, isFalse);
  });

  inTime('a service with nothing for the text says so, until the text '
      'changes; the add-ons, a few catalogs of them, never do', (time) {
    for (final source in ['tmdb', 'anime', 'stremio']) {
      final rig = _Rig(time, holder: ExploreSearchHolder(source));
      rig.typed('zz').answer(const []);
      expect(rig.state.none, source != 'stremio', reason: source);
      rig.controller.setText('zzz');
      expect(rig.state.none, isFalse, reason: source);
      time.elapse(_wait);
      expect(rig.state.none, isFalse, reason: '$source asks');
      rig.suggester.asks.last.answer(gridItems(1));
      expect(rig.state.none, isFalse, reason: '$source has one');
      rig.typed('zzzz').fail();
      expect(rig.state.none, isFalse, reason: '$source failed');
      rig.container.dispose();
    }
  });

  inTime('a letter typed while a request runs ends it, and what shows stays '
      'until the next answer', (time) {
    final rig = _Rig(time);
    rig.typed('ha').answer(gridItems(3));
    final second = rig.typed('har');
    expect(second.scope.isCancelled, isFalse);

    rig.controller.setText('harb');
    expect(second.scope.isCancelled, isTrue);
    expect(rig.state.asking, isFalse);
    second.answer(gridItems(2, from: 50));
    expect(rig.state.suggestions, gridItems(3));

    time.elapse(_wait);
    expect(rig.suggester.queries, ['ha', 'har', 'harb']);
    expect(rig.state.suggestions, gridItems(3));
    rig.suggester.asks.last.answer(gridItems(1, from: 80));
    expect(rig.state.suggestions, gridItems(1, from: 80));

    // One letter is too short for the titles of a longer word.
    rig.controller.setText('h');
    expect(rig.state.suggestions, isEmpty);
  });

  inTime('a list that grows shows each time, and the spinner until its end', (
    time,
  ) {
    final rig = _Rig(time);
    final ask = rig.typed('harbor')..answer(gridItems(2), last: false);
    expect(rig.state.suggestions, gridItems(2));
    expect(rig.state.asking, isTrue);
    ask.answer(gridItems(5));
    expect(rig.state.suggestions, gridItems(5));
    expect(rig.state.asking, isFalse);
  });

  inTime('a request that fails shows no suggestion, and its text is asked for '
      'again once the lines are back', (time) {
    final rig = _Rig(time, recents: ['harbor lights']);
    rig.typed('ha').answer(gridItems(3));
    rig.typed('harbor').fail();
    expect(rig.state.suggestions, isEmpty);
    expect(rig.state.asking, isFalse);
    expect(rig.state.recents, ['harbor lights']);

    rig.controller
      ..submit('harbor')
      ..showLines();
    time.elapse(_wait);
    expect(rig.suggester.queries, ['ha', 'harbor', 'harbor']);
  });

  inTime('a submit writes the trimmed words, ends the request, and shows '
      'their grid', (time) {
    final rig = _Rig(time, recents: ['meadow']);
    final ask = rig.typed('harbor');
    expect(rig.controller.submit('  '), isFalse);
    expect(rig.history.added, isEmpty);

    expect(rig.controller.submit(' harbor '), isTrue);
    time.flushMicrotasks();
    expect(ask.scope.isCancelled, isTrue);
    expect(rig.history.added, ['harbor']);
    expect(rig.history.entries, ['harbor', 'meadow']);
    expect(rig.state.results, const ExploreSearchGrid('tmdb', 'harbor'));
    expect(rig.state.lines, isFalse);
    expect(rig.state.asking, isFalse);
  });

  inTime('the words go into the history whatever comes back, and a history '
      'that fails stops no search and logs no word', (time) {
    talker.cleanHistory();
    final rig = _Rig(time);
    rig.history.failing = true;
    expect(rig.controller.submit('harbor lights'), isTrue);
    time.flushMicrotasks();
    expect(rig.state.results?.query, 'harbor lights');
    expect(talker.history, isNotEmpty);
    expectLogHoldsNone(['harbor', 'lights']);
    expect('${rig.state} ${rig.holder}', isNot(contains('harbor')));
  });

  inTime('a suggestion opens its title, and the history does not take it', (
    time,
  ) {
    final rig = _Rig(time);
    rig.typed('harbor').answer(gridItems(3));
    rig.controller.open(rig.state.suggestions[1]);
    time.flushMicrotasks();
    expect(rig.navigator.targets, [gridItems(3)[1].target]);
    expect(rig.history.added, ['Title 1'], reason: 'its name, not "harbor"');
    expect(rig.state.lines, isTrue);
  });

  inTime('a title opened from a suggestion is the newest recent from the next '
      'text on; until then the lines stay as they were', (time) {
    final log = HistoryLog(['title 2', 'title 1', 'lantern']);
    final rig = _Rig(time, history: log);
    rig.typed('title').answer(gridItems(3));
    expect(rig.state.recents, ['title 2', 'title 1']);
    rig.controller.open(rig.state.suggestions[1]);
    time.flushMicrotasks();
    expect(log.entries, ['Title 1', 'title 2', 'lantern']);
    expect(rig.state.recents, ['title 2', 'title 1']);

    // A page built again on the way back, as after a tab switch, shows the
    // same, and a line taken away goes all the same.
    rig.container.dispose();
    final back = _Rig(time, history: log, holder: rig.holder);
    expect(back.state.recents, ['title 2', 'title 1']);
    back.controller.removeRecent('title 2');
    time.flushMicrotasks();
    expect(back.state.recents, ['title 1']);

    back.controller.setText('');
    expect(back.state.recents, ['Title 1', 'lantern']);
    back.container.read(searchHistoryProvider.notifier).add('orchard');
    time.flushMicrotasks();
    expect(back.state.recents, ['orchard', 'Title 1', 'lantern']);
  });

  inTime('Back from the lines over a grid returns to it, its query in the '
      'field, and asks nothing', (time) {
    final rig = _Rig(time);
    rig.controller.showResults();
    expect(rig.state.lines, isTrue);

    rig.typed('harbor').answer(gridItems(3));
    rig.controller.submit('harbor');
    expect(rig.state.lines, isFalse);
    expect(rig.state.results, isNotNull);
    rig.controller.setText('harbor li');
    expect(rig.state.lines, isTrue);
    expect(rig.state.results, isNotNull);
    rig.controller.showResults();
    time.elapse(const Duration(seconds: 1));
    expect(rig.state.text, 'harbor');
    expect(rig.state.lines, isFalse);
    expect(rig.suggester.queries, ['harbor']);

    // Its suggestions are held: the lines show them again and ask nothing.
    rig.controller.showLines();
    time.elapse(_wait);
    expect(rig.state.suggestions, gridItems(3));
    expect(rig.suggester.queries, ['harbor']);
  });

  inTime('a text typed again after Back, or after another search, has its '
      'suggestions again, and never "No results found"', (time) {
    final rig = _Rig(time);
    rig.typed('harbor').answer(gridItems(3));
    rig.controller.submit('harbor');
    for (final leave in [
      rig.controller.showResults,
      () => rig.controller.submit('meadow'),
    ]) {
      rig.typed('harbor lights').answer(gridItems(2));
      expect(rig.state.suggestions, gridItems(2));
      leave();
      expect(rig.state.lines, isFalse);
      rig.controller.setText('harbor lights');
      expect(rig.state.none, isFalse);
      time.elapse(_wait);
      expect(rig.suggester.queries.last, 'harbor lights');
      expect(rig.state.none, isFalse);
      rig.suggester.asks.last.answer(gridItems(2));
      time.flushMicrotasks();
      expect(rig.state.suggestions, gridItems(2));
      leave();
    }
    expect(
      rig.suggester.queries.where((query) => query == 'harbor lights'),
      hasLength(4),
    );
  });

  inTime("another text's titles do not stay under a submitted one", (time) {
    final rig = _Rig(time, recents: ['meadow']);
    rig.typed('harbor').answer(gridItems(3));
    rig.controller
      ..submit('meadow')
      ..showLines();
    expect(rig.state.suggestions, isEmpty);
    time.elapse(_wait);
    expect(rig.suggester.queries, ['harbor', 'meadow']);
  });

  inTime('one recent goes, then all, and a change made in Search shows', (
    time,
  ) {
    final rig = _Rig(time, recents: ['harbor', 'meadow', 'lantern']);
    rig.controller.removeRecent('meadow');
    time.flushMicrotasks();
    expect(rig.state.recents, ['harbor', 'lantern']);

    rig.container.read(searchHistoryProvider.notifier).add('orchard');
    time.flushMicrotasks();
    expect(rig.state.recents, ['orchard', 'harbor', 'lantern']);

    rig.controller.clearRecents();
    time.flushMicrotasks();
    expect(rig.state.recents, isEmpty);
    expect(rig.history.entries, isEmpty);
  });

  inTime('a page back in the tree starts from what its holder keeps, and asks '
      'only for a text with no answer yet', (time) {
    final log = HistoryLog(['harbor lights']);
    final first = _Rig(time, history: log);
    first.typed('harbor').answer(gridItems(3));
    final kept = first.state;
    first.container.dispose();

    final back = _Rig(time, history: log, holder: first.holder);
    expect(back.state, kept);
    time.elapse(const Duration(seconds: 1));
    expect(back.suggester.asks, isEmpty);

    // This one leaves while its request runs.
    final running = back.typed('harbor li');
    back.container.dispose();
    expect(running.scope.isCancelled, isTrue);
    final again = _Rig(time, history: log, holder: first.holder);
    expect(again.state.text, 'harbor li');
    expect(again.state.asking, isFalse);
    time.elapse(_wait);
    expect(again.suggester.queries, ['harbor li']);
  });

  inTime('a history that can not be read takes no line away', (time) {
    final log = HistoryLog(['title 2', 'lantern']);
    final rig = _Rig(time, history: log);
    rig.typed('title').answer(gridItems(3));
    rig.controller.open(rig.state.suggestions[1]);
    time.flushMicrotasks();
    rig.container.dispose();

    log.unreadable = true;
    final back = _Rig(time, history: log, holder: rig.holder);
    expect(back.container.read(searchHistoryProvider).hasError, isTrue);
    expect(back.state.recents, ['title 2']);
  });

  inTime(
    'searches cleared in Search while the page is out of the tree are gone '
    'as it is back',
    (time) {
      final rig = _Rig(time, recents: ['harbor', 'meadow']);
      // Search follows the history all the while.
      rig.container.listen(searchHistoryProvider, (_, _) {});
      rig.screen.close();
      time.elapse(const Duration(seconds: 1));
      rig.container.read(searchHistoryProvider.notifier).clear();
      time.flushMicrotasks();
      expect(rig.state.recents, isEmpty);
    },
  );

  inTime('under a title page nothing is asked, and the text is asked for '
      'once the page is back', (time) {
    final rig = _Rig(time);
    rig.controller.setText('harbor');
    rig.screen.pause();
    time.elapse(const Duration(seconds: 2));
    expect(rig.suggester.asks, isEmpty);
    rig.screen.resume();
    time.elapse(_wait);
    expect(rig.suggester.queries, ['harbor']);
  });

  group('where the results come as the person types', () {
    _Rig typing(FakeAsync time, {List<String> recents = const [], String? of}) {
      final rig = _Rig(
        time,
        recents: recents,
        holder: ExploreSearchHolder(of ?? 'tmdb'),
      );
      rig.controller.searchAsTyped(true);
      return rig;
    }

    String? query(_Rig rig) => rig.state.results?.query;

    inTime(
      'they are those of the text 350 ms after its last letter, from two '
      'characters; the last ones stay until then, and no title is suggested',
      (time) {
        final rig = typing(time, recents: twelve);
        rig.controller.setText(' h ');
        time.elapse(const Duration(seconds: 5));
        expect(rig.state.results, isNull);

        rig.controller.setText('ha');
        time.elapse(_wait - const Duration(milliseconds: 1));
        rig.controller.setText('har');
        time.elapse(_wait - const Duration(milliseconds: 1));
        expect(rig.state.results, isNull);
        time.elapse(const Duration(milliseconds: 1));
        expect(rig.state.results, const ExploreSearchGrid('tmdb', 'har'));
        expect(rig.state.lines, isFalse);

        rig.controller.setText('harbor ');
        expect(query(rig), 'har');
        time.elapse(_wait);
        expect(query(rig), 'harbor');

        // The words are the same with a blank after them.
        final shown = rig.state.results;
        rig.controller.setText('harbor');
        time.elapse(_wait);
        expect(rig.state.results, same(shown));
        expect(rig.suggester.asks, isEmpty);
        expect(rig.history.added, isEmpty);
        expect(rig.state.recents, twelve.take(10));
      },
    );

    inTime('an empty field has none, and one letter keeps the last', (time) {
      final rig = typing(time);
      rig.controller.setText('harbor');
      time.elapse(_wait);
      rig.controller.setText('h');
      time.elapse(_wait);
      expect(query(rig), 'harbor');
      rig.controller.setText('');
      expect(rig.state.results, isNull);
      time.elapse(const Duration(seconds: 5));
      expect(rig.state.results, isNull);
    });

    inTime('the add-ons, asked all at once, wait 700 ms', (time) {
      final rig = typing(time, of: 'stremio');
      rig.controller.setText('harbor');
      time.elapse(const Duration(milliseconds: 699));
      expect(rig.state.results, isNull);
      time.elapse(const Duration(milliseconds: 1));
      expect(rig.state.results, const ExploreSearchGrid('stremio', 'harbor'));
    });

    inTime('Enter shows them at once and remembers the words; a title opened '
        'from them is remembered by its name, and one of a row is not', (time) {
      final rig = typing(time);
      rig.controller.setText('harbor');
      expect(rig.controller.submit('harbor'), isTrue);
      expect(query(rig), 'harbor');
      expect(rig.history.added, ['harbor']);
      time.elapse(_wait);
      final [found, shown] = gridItems(2);
      rig.controller.remember(found);
      rig.controller.openTitle(shown);
      time.flushMicrotasks();
      expect(rig.history.added, ['harbor', found.title]);
    });

    inTime('the text and its results stay as the window gets narrow and wide '
        'again', (time) {
      final rig = typing(time);
      rig.controller.setText('harbor');
      time.elapse(_wait);
      rig.controller.searchAsTyped(false);
      expect(query(rig), 'harbor');
      expect(rig.state.lines, isFalse);

      // Letters since the last results: a narrow window has the lines over them.
      rig.controller
        ..searchAsTyped(true)
        ..setText('harbor li')
        ..searchAsTyped(false);
      expect(rig.state.lines, isTrue);
      time.elapse(_wait);
      expect(rig.suggester.queries, ['harbor li']);

      // A wide one has the results of what was typed there.
      rig.controller.searchAsTyped(true);
      expect(rig.suggester.asks.single.scope.isCancelled, isTrue);
      expect(rig.state.lines, isFalse);
      time.elapse(_wait);
      expect(query(rig), 'harbor li');

      // An empty field shows no results in a wide window.
      rig.controller
        ..searchAsTyped(false)
        ..setText('')
        ..searchAsTyped(true);
      expect(rig.state.results, isNull);
      expect(rig.state.lines, isTrue);
    });

    inTime('a page back in the tree asks for what was typed last', (time) {
      final rig = typing(time);
      rig.controller.setText('harbor');
      rig.screen.close();
      time.elapse(const Duration(seconds: 5));
      final back = _Rig(time, holder: rig.holder);
      expect(back.state.results, isNull);
      time.elapse(_wait);
      expect(query(back), 'harbor');
    });
  });
}
