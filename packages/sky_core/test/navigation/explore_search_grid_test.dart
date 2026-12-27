// Explore's search as a grid's target (plan 3S, Task 3S-11): it never leaves
// memory, so neither its query as a location nor its toString holds the words.

import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

void main() {
  test('two are equal by their source and their words', () {
    const search = ExploreSearchGrid('tmdb', 'harbor');
    // ignore: prefer_const_constructors, so that the two are two objects.
    final same = ExploreSearchGrid('tmdb', 'harbor');
    expect(search, same);
    expect(search.hashCode, same.hashCode);
    expect(search, isNot(const ExploreSearchGrid('anime', 'harbor')));
    expect(search, isNot(const ExploreSearchGrid('tmdb', 'harbour')));
  });

  test('it has no location: its query is empty, and names no grid', () {
    const search = ExploreSearchGrid('tmdb', 'harbor');
    expect(search.toQuery(), isEmpty);
    expect(GridTarget.fromQuery(search.toQuery()), isNull);
    expect(search.name, isNull);
  });

  test('its toString holds how long the words are, never the words', () {
    const search = ExploreSearchGrid('tmdb', 'harbor');
    expect('$search', isNot(contains('harbor')));
    expect('$search', contains('6 characters'));
  });
}
