// Plan 3I (Task 3I-5, decisions 2 to 4): what a person chose to ask of in
// Search, what is left of it as the providers change, and the scope it leads
// to.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/search/search_choice.dart';
import 'package:skystream/common/search/search_scope.dart';

import '../../support/search_fakes.dart';

const _pending = SearchableState.pending;
const _failed = SearchableState.failed;

void main() {
  final films = skyEntry('com.test.films', name: 'Films');
  final live = skyEntry('com.test.live', name: 'Lumen', kinds: liveKinds);
  const all = SearchChoice();
  const liveTv = SearchChoice(live: true);

  SearchScope scopeOf(
    SearchChoice choice,
    List<SearchableProvider> entries, {
    bool tmdb = true,
  }) => choice.scopeIn(viewOf(entries), tmdb: tmdb);

  test('with providers of both sorts, Movies & Shows asks all but the live '
      'ones and Live TV asks those; with one sort every one is asked', () {
    expect(scopeOf(all, [films, live]), const SearchScope.titles());
    expect(scopeOf(liveTv, [films, live]), const SearchScope.live());

    // Films alone, live channels alone, and none.
    expect(scopeOf(all, [films]), const SearchScope.all());
    expect(scopeOf(all, [live]), const SearchScope.all());
    expect(scopeOf(all, []), const SearchScope.all());
    expect(scopeOf(liveTv, [films]), const SearchScope.all());

    // Before the providers are known.
    expect(all.scopeIn(null, tmdb: true), const SearchScope.all());
  });

  test("Nuvio's entry is a provider of films only while TMDB can be asked: "
      'without a key somebody with live extensions alone still has theirs '
      'asked', () {
    expect(scopeOf(all, [live, nuvioEntry]), const SearchScope.titles());
    expect(
      scopeOf(all, [live, nuvioEntry], tmdb: false),
      const SearchScope.all(),
    );
    expect(
      scopeOf(all, [films, live, nuvioEntry], tmdb: false),
      const SearchScope.titles(),
    );
  });

  test('one provider wins over the first half, which holds again once it is '
      'let go', () {
    final one = liveTv.withOnly(films);
    expect(one, SearchChoice(live: true, only: ChosenProvider.of(films)));
    expect(scopeOf(one, [films, live]), onlyScopeOf(films));
    expect(one.withOnly(null), liveTv);
    expect(
      scopeOf(one.withOnly(null), [films, live]),
      const SearchScope.live(),
    );
    // Changing the half leaves the provider.
    expect(one.withLive(live: false), onlyOf(films));
  });

  test('Live TV ends once every provider is known and none is live only', () {
    final loads = skyEntry('com.test.loads', state: _pending);
    expect(liveTv.within(null), same(liveTv));
    expect(liveTv.within(viewOf([films, live])), same(liveTv));
    // One that loads may turn out to be live.
    expect(liveTv.within(viewOf([films, loads])), same(liveTv));
    expect(scopeOf(liveTv, [films, loads]), const SearchScope.live());
    for (final entries in [
      [films],
      [films, skyEntry('com.test.loads', state: _failed)],
      <SearchableProvider>[],
    ]) {
      expect(liveTv.within(viewOf(entries)), all, reason: '$entries');
    }
  });

  test('one provider ends once its plugin is known without it, or gone, and '
      'never while the plugin loads', () {
    final anime = skyEntry('com.test.a', sub: 'anime', name: 'Anime');
    final manga = skyEntry('com.test.a', sub: 'manga', name: 'Manga');
    final loads = skyEntry('com.test.a', state: _pending);
    final chosen = liveTv.withOnly(anime);

    expect(chosen.within(null), same(chosen));
    expect(chosen.within(viewOf([live, anime, manga])), same(chosen));
    // Its plugin loads, or couldn't: still chosen, by the name it had, with the
    // plugin's own entry in the scope.
    for (final standIn in [loads, skyEntry('com.test.a', state: _failed)]) {
      expect(chosen.within(viewOf([live, standIn])), same(chosen));
      expect(scopeOf(chosen, [live, standIn]).includes(standIn), isTrue);
    }
    expect(chosen.only!.name, 'Anime');
    // Loaded without it, and uninstalled: the first half is what is left.
    expect(chosen.within(viewOf([live, manga])), liveTv);
    expect(chosen.within(viewOf([live])), liveTv);
    expect(chosen.within(viewOf([films])), all);
  });

  test('equal by value, and its text names an id, never what a provider is '
      'called', () {
    final one = onlyOf(films);
    expect(one, onlyOf(skyEntry('com.test.films', name: 'Films')));
    expect(
      one.hashCode,
      onlyOf(skyEntry('com.test.films', name: 'Films')).hashCode,
    );
    // Another name is another choice: the pill says it.
    expect(one, isNot(onlyOf(skyEntry('com.test.films', name: 'Renamed'))));
    expect(one, isNot(all));
    expect(liveTv, isNot(all));
    expect('$one', 'SearchChoice(live: false, only: ${films.id})');
  });

  test('both sorts: one that is live only beside one that is not', () {
    expect(hasBothSorts([films, live]), isTrue);
    expect(hasBothSorts([films]), isFalse);
    expect(hasBothSorts([live]), isFalse);
    expect(hasBothSorts([]), isFalse);
  });
}
