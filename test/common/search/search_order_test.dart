// The order of several lists' titles for one search: the nearest first,
// whichever list answered first.

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/search/search_order.dart';

typedef _Title = (String name, int? year);

/// What is searched for, a title and its year, and how near it is.
const _nearness = <(String, String, int?, TitleNearness)>[
  // The name, however it is written.
  ('dune', 'Dune', 2021, TitleNearness.same),
  ('spiderman', 'Spider-Man', 2002, TitleNearness.same),
  ('Spider-Man', 'Spiderman', null, TitleNearness.same),
  ('pokemon', 'Pokémon', null, TitleNearness.same),
  ('fast and furious', 'Fast & Furious', 2009, TitleNearness.same),
  ('batman', 'The Batman', 2022, TitleNearness.same),
  ('the office', 'Office', null, TitleNearness.same),
  ('गेम', 'गेम', null, TitleNearness.same),
  // As German writes an umlaut without one, and as others do.
  ('fuer elise', 'Für Elise', null, TitleNearness.same),
  ('fur elise', 'Für Elise', null, TitleNearness.same),
  ('Für Elise', 'Für Elise', null, TitleNearness.same),
  ('fuer', 'Für Elise', null, TitleNearness.begins),
  // A name that is an article, or starts with one that is its own.
  ('a', 'A', null, TitleNearness.same),
  ('a team', 'The A-Team', 2010, TitleNearness.same),
  ('a-team', 'Team', null, TitleNearness.other),
  ('a team 2010', 'The A-Team', 1983, TitleNearness.sameOtherYear),
  ('ai', 'A.I. Artificial Intelligence', 2001, TitleNearness.begins),
  ('ap bio', 'A.P. Bio', 2018, TitleNearness.same),
  // With a year.
  ('your name 2016', 'Your Name.', 2016, TitleNearness.same),
  ('Your Name (2016)', 'Your Name.', 2016, TitleNearness.same),
  ('your name 2017', 'Your Name.', 2016, TitleNearness.sameNearYear),
  ('dune 2021', 'Dune', 1984, TitleNearness.sameOtherYear),
  ('dune 2021', 'Dune', null, TitleNearness.sameOtherYear),
  // With its year in its name, as some add-ons write it.
  ('your name', 'Your Name (2016)', null, TitleNearness.same),
  ('your name', 'Your Name. [2016]', 2016, TitleNearness.same),
  ('your name 2016', 'Your Name (2016)', null, TitleNearness.same),
  ('your name 2017', 'Your Name (2016)', null, TitleNearness.sameNearYear),
  ('harbor', 'Harbor (2008–2013)', null, TitleNearness.same),
  ('harbor', 'Harbor (2008-)', null, TitleNearness.same),
  ('harbor', 'Harbor (Part 2)', null, TitleNearness.begins),
  ('2012', '(2012)', 2009, TitleNearness.same),
  // A number that is the name's own.
  ('blade runner 2049', 'Blade Runner 2049', 2017, TitleNearness.same),
  ('blade runner 2049', 'Blade Runner', 1982, TitleNearness.sameOtherYear),
  ('1917', '1917', 2019, TitleNearness.same),
  // It begins the name, or stands further on in it.
  ('dune', 'Dune: Part Two', 2024, TitleNearness.begins),
  ('dune 2024', 'Dune: Part Two', 2024, TitleNearness.begins),
  ('spiderman', 'Spider-Man: Homecoming', 2017, TitleNearness.begins),
  ('spiderman', 'The Amazing Spider-Man', 2012, TitleNearness.holds),
  ('rings lord', 'The Lord of the Rings', null, TitleNearness.holds),
  // A script without spaces.
  ('進撃', '進撃の巨人', 2013, TitleNearness.begins),
  ('進撃の巨人', '劇場版 進撃の巨人', 2014, TitleNearness.holds),
  ('기생', '기생충', 2019, TitleNearness.begins),
  // Whole words alone, and all of them.
  ('it', 'Italian Job', null, TitleNearness.other),
  ('man', 'Batman', null, TitleNearness.other),
  ('your name 2016', 'Your Lie in April', 2014, TitleNearness.other),
  ('your name', 'Kimi no Na wa.', 2016, TitleNearness.other),
  ('', 'Dune', 2021, TitleNearness.other),
  ('dune', '', null, TitleNearness.other),
];

void main() {
  test('how near a title is to what was searched for', () {
    for (final (query, title, year, near) in _nearness) {
      expect(
        SearchedTitle(query).nearnessOf(title, year: year),
        near,
        reason: '"$title" ($year) for "$query"',
      );
    }
  });

  /// The names of [lists], by their places, for [query], in the order [came].
  List<String> order(
    String query,
    Map<int, List<_Title>> lists, {
    required List<int> came,
  }) {
    final searched = SearchedTitle(query);
    return [
      for (final (name, _) in nearestFirst([
        for (final place in came)
          AnsweredList<_Title>(
            searched,
            place: place,
            titles: lists[place]!,
            nameOf: (title) => title.$1,
            yearOf: (title) => title.$2,
          ),
      ]))
        name,
    ];
  }

  test('the nearest titles of all lists stand first, then each list has its '
      'turn, whichever answered first', () {
    const films = [
      ('Your Name Engraved Herein', 2020),
      ('Your Name.', 2016),
      ('Weathering with You', 2019),
      ('Call Me by Your Name', 2017),
    ];
    const series = [
      ('Your Name Here', 2015),
      ('Your Lie in April', 2014),
      ('Your Honor', 2020),
    ];
    for (final came in [
      [0, 1],
      [1, 0],
    ]) {
      expect(order('Your Name 2016', {0: films, 1: series}, came: came), [
        'Your Name.',
        'Your Name Engraved Herein',
        'Your Name Here',
        'Call Me by Your Name',
        'Your Lie in April',
        'Weathering with You',
        'Your Honor',
      ], reason: 'they came as $came');
    }
  });

  test('what a list ranks first stands with the names that begin with it, '
      'since the list may know it by another name', () {
    const films = [('Your Name.', 2016), ('What Is Your Name?', 1953)];
    const series = [
      ('Kimi no na wa', 1991),
      ('Your Lie in April', 2014),
      ('Kimi no na wa Special', null),
    ];
    expect(order('kimi no na wa', {0: films, 1: series}, came: [0, 1]), [
      'Kimi no na wa',
      'Your Name.',
      'Kimi no na wa Special',
      'What Is Your Name?',
      'Your Lie in April',
    ]);
  });

  test('titles that are no nearer than another keep their list\'s order', () {
    final names = [for (var i = 0; i < 100; i++) ('Harbor $i', null)];
    expect(order('harbor', {0: names}, came: [0]), [
      for (final (name, _) in names) name,
    ]);
    expect(order('harbor', const {0: []}, came: [0]), isEmpty);
  });
}
