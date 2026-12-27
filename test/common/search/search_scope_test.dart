// Plan 3G (Task 3G-5; Ruling 3G-6; D9) and plan 3I (Task 3I-5, decision 2):
// which sections a query is asked of. All of them, films and shows, live
// channels, or one provider's with what stands in for it while its plugin
// loads. Hand-written values (Ruling 2J-11): equal by kind, id and plugin, and
// printed by kind and id.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/extensions/provider_kinds.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/search/search_scope.dart';

import '../../support/search_fakes.dart';

void main() {
  final films = skyEntry('com.test.a', kinds: {ProviderKind.movies});
  final undeclared = skyEntry('com.test.b');
  final live = skyEntry('com.test.live', kinds: liveKinds);
  final both = csEntry(
    'Nimbus',
    provider: 'Nimbus',
    kinds: {ProviderKind.movies, ProviderKind.live},
  );
  final addon = addonEntry('addon.test');
  final entries = [films, undeclared, live, both, addon, nuvioEntry];

  List<String> inScope(SearchScope scope) => [
    for (final entry in entries)
      if (scope.includes(entry)) entry.id,
  ];

  test('all has every section; Movies & Shows every one but those with live '
      'channels alone, which Live TV has', () {
    expect(inScope(const SearchScope.all()), [for (final e in entries) e.id]);
    expect(inScope(const SearchScope.titles()), [
      films.id,
      undeclared.id,
      both.id,
      addon.id,
      nuvioEntry.id,
    ]);
    expect(inScope(const SearchScope.live()), [live.id]);
  });

  test("one provider's scope has its own section, and what stands for its "
      'plugin while that loads or once it failed', () {
    final anime = skyEntry('com.test.a', sub: 'anime');
    final manga = skyEntry('com.test.a', sub: 'manga');
    final only = onlyScopeOf(anime);
    expect(only.includes(anime), isTrue);
    // Not a sibling, not another package, nor the plugin's own ready entry.
    for (final other in [
      manga,
      skyEntry('com.test.ab', sub: 'anime'),
      skyEntry('com.test.a'),
      csEntry('com.test.a'),
    ]) {
      expect(only.includes(other), isFalse, reason: other.id);
    }
    for (final state in [SearchableState.pending, SearchableState.failed]) {
      final standIn = skyEntry('com.test.a', state: state);
      expect(only.includes(standIn), isTrue, reason: state.name);
      expect((only as SearchScopeOnly).standsIn(standIn), isTrue);
      // Another plugin's says nothing of this one.
      expect(only.includes(skyEntry('com.test.b', state: state)), isFalse);
    }
    // Its own entry doesn't stand in for itself, and without a plugin nothing
    // does.
    expect((only as SearchScopeOnly).standsIn(anime), isFalse);
    expect(
      SearchScope.only(anime.id)
          .includes(skyEntry('com.test.a', state: SearchableState.pending)),
      isFalse,
    );
  });

  test('each is equal by value, and its text holds its kind and an id, with '
      'any address in it cut to its host', () {
    final id = films.id;
    // Made here, not the const ones, so that == alone makes them equal.
    final made = <SearchScope>[
      // ignore: prefer_const_constructors
      SearchScopeAll(),
      // ignore: prefer_const_constructors
      SearchScopeTitles(),
      // ignore: prefer_const_constructors
      SearchScopeLive(),
      SearchScope.only(id),
      SearchScope.only(id, plugin: films.plugin),
      SearchScope.only(undeclared.id),
    ];
    final again = <SearchScope>[
      const SearchScope.all(),
      const SearchScope.titles(),
      const SearchScope.live(),
      SearchScope.only(id),
      SearchScope.only(id, plugin: films.plugin),
      SearchScope.only(undeclared.id),
    ];
    for (var i = 0; i < made.length; i++) {
      for (var j = 0; j < again.length; j++) {
        expect(made[i] == again[j], i == j, reason: '${made[i]}, ${again[j]}');
      }
      expect(made[i].hashCode, again[i].hashCode, reason: '${made[i]}');
      expect(identical(made[i], again[i]), isFalse, reason: '${made[i]}');
    }

    expect(
      [for (final scope in made.take(4)) '$scope'],
      [
        'SearchScope.all()',
        'SearchScope.titles()',
        'SearchScope.live()',
        'SearchScope.only(skystream:com.test.a)',
      ],
    );
    // A CloudStream id carries its provider's own name, the plugin's text: an
    // address in it is cut to its host, as in every id the app prints.
    const odd = SearchScope.only(
      'cloudstream:a1b2c3d4e5/Odd::https://h.test/k3y/path?token=abc',
    );
    expect(
      '$odd',
      'SearchScope.only(cloudstream:a1b2c3d4e5/Odd::https://h.test/…)',
    );
  });
}
