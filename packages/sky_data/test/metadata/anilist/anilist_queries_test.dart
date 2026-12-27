// AniList's three operations and their variables (plan 3A, Rulings 3A-19 to
// 3A-22, as M6 and N4 amend them), checked offline: the stand-in reads only an
// operation's name and each variable by its exact name, so a misspelt
// argument, an unused variable or a variable no operation declares would pass
// every round trip, and AniList would refuse the query or drop the filter.
// Pure: the date is fixed at 2026-11-25.
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart'
    show AniListFilters, AniListSection, kAniListPageSize;
// The package's inside names: the query texts and their variables.
import 'package:sky_data/src/metadata/anilist/anilist_queries.dart'
    show
        aniListSearchVariables,
        aniListSectionVariables,
        kAniListDetailsQuery,
        kAniListSearchQuery,
        kAniListSectionQuery;

final DateTime _now = DateTime(2026, 11, 25);

/// The three operations, each under the name it must carry.
const Map<String, String> _operations = {
  'Section': kAniListSectionQuery,
  'Search': kAniListSearchQuery,
  'Details': kAniListDetailsQuery,
};

/// An operation's header, which opens its text:
/// `query <Name>(<declarations>) {`.
final RegExp _header = RegExp(r'^query (\w+)\(([^)]*)\)\s*\{');

/// A declaration in a header: `$<name>: <type>`.
final RegExp _declaration = RegExp(r'\$(\w+)\s*:\s*([\w\[\]!]+)');

/// A variable's use: `$<name>`.
final RegExp _use = RegExp(r'\$(\w+)');

/// What the stand-in names an operation by: the first `query (\w+)` in its
/// text (`packages/sky_test/lib/src/net/anilist_stand_in.dart`).
final RegExp _standInOperation = RegExp(r'query (\w+)');

/// AniList's values of the enums a variable may hold: the sorts the client
/// asks, those the stand-in serves, and every status, format and season.
const Set<String> _sorts = {
  'TRENDING_DESC',
  'POPULARITY_DESC',
  'SCORE_DESC',
  'START_DATE_DESC',
  'SEARCH_MATCH',
};
const Set<String> _statuses = {
  'FINISHED',
  'RELEASING',
  'NOT_YET_RELEASED',
  'CANCELLED',
  'HIATUS',
};
const Set<String> _formats = {
  'TV',
  'TV_SHORT',
  'MOVIE',
  'SPECIAL',
  'OVA',
  'ONA',
  'MUSIC',
  'MANGA',
  'NOVEL',
  'ONE_SHOT',
};
const Set<String> _seasons = {'WINTER', 'SPRING', 'SUMMER', 'FALL'};

/// The variables [text]'s header declares, each with its type. Each is
/// declared once.
Map<String, String> _declared(String text) {
  final header = _header.firstMatch(text);
  expect(header, isNotNull, reason: 'a header opens the text');
  final declared = <String, String>{};
  for (final match in _declaration.allMatches(header![2]!)) {
    expect(
      declared.containsKey(match[1]),
      isFalse,
      reason: '\$${match[1]} is declared once',
    );
    declared[match[1]!] = match[2]!;
  }
  return declared;
}

/// The variables [text]'s body, all after its header, uses.
Set<String> _used(String text) => {
  for (final match in _use.allMatches(
    text.substring(_header.firstMatch(text)!.end),
  ))
    match[1]!,
};

/// Checks that each of [variables] is one [declared] declares, is not null,
/// and holds a value of the type declared, as AniList and the stand-in read
/// it: an `Int` a 32-bit int, a `String` text, an enum one of AniList's
/// values, and a list a list of its element's type.
void _expectDeclared(
  Map<String, Object?> variables,
  Map<String, String> declared,
  String what,
) {
  for (final MapEntry(key: name, :value) in variables.entries) {
    expect(declared.keys, contains(name), reason: '$what: \$$name declared');
    expect(value, isNotNull, reason: '$what: \$$name is not null');
    expect(
      _isOfType(value, declared[name] ?? ''),
      isTrue,
      reason: '$what: \$$name, $value, is a ${declared[name]}',
    );
  }
}

bool _isOfType(Object? value, String type) {
  if (type.endsWith('!')) {
    return value != null &&
        _isOfType(value, type.substring(0, type.length - 1));
  }
  if (type.startsWith('[') && type.endsWith(']')) {
    final element = type.substring(1, type.length - 1);
    return value is List<Object?> &&
        value.every((item) => item != null && _isOfType(item, element));
  }
  return switch (type) {
    'Int' => value is int && value >= -0x80000000 && value <= 0x7FFFFFFF,
    'String' => value is String,
    'MediaSort' => _sorts.contains(value),
    'MediaStatus' => _statuses.contains(value),
    'MediaFormat' => _formats.contains(value),
    'MediaSeason' => _seasons.contains(value),
    _ => false,
  };
}

/// Whether every [open] in [text] is closed by a [close] after it.
bool _balanced(String text, String open, String close) {
  var depth = 0;
  for (var i = 0; i < text.length; i++) {
    if (text[i] == open) depth++;
    if (text[i] == close && --depth < 0) return false;
  }
  return depth == 0;
}

/// The index of the bracket in [text] that closes the one at [open].
int _closing(String text, int open) {
  final opening = text[open];
  final closing = const {'(': ')', '{': '}', '[': ']'}[opening]!;
  var depth = 0;
  for (var i = open; i < text.length; i++) {
    if (text[i] == opening) depth++;
    if (text[i] == closing && --depth == 0) return i;
  }
  throw StateError('The $opening at $open is never closed.');
}

/// The index of the `(` that opens [field]'s arguments: its first
/// `<field>(` in [text].
int _argumentsAt(String text, String field) {
  final start = text.indexOf('$field(');
  expect(start, isNot(-1), reason: '$field( is in the text');
  return start + field.length;
}

/// The arguments of [field] in [text], by name, each value as it is written.
Map<String, String> _argumentsOf(String text, String field) {
  final open = _argumentsAt(text, field);
  final arguments = <String, String>{};
  for (final argument in _topLevel(
    text.substring(open + 1, _closing(text, open)),
  )) {
    final colon = argument.indexOf(':');
    final name = argument.substring(0, colon).trim();
    expect(arguments.containsKey(name), isFalse, reason: '$field: $name once');
    arguments[name] = argument.substring(colon + 1).trim();
  }
  return arguments;
}

/// What [field]'s selection, after its arguments, holds, with no white space.
String _selectionOf(String text, String field) {
  final open = text.indexOf('{', _closing(text, _argumentsAt(text, field)));
  return text
      .substring(open + 1, _closing(text, open))
      .replaceAll(RegExp(r'\s'), '');
}

/// The fields [field]'s selection asks, in [_canonical] form, those inside it
/// without the arguments they are given.
String _fieldsOf(String text, String field) {
  final open = text.indexOf('{', _closing(text, _argumentsAt(text, field)));
  return _canonical(
    text
        .substring(open + 1, _closing(text, open))
        .replaceAll(RegExp(r'\([^)]*\)'), ''),
  );
}

/// [inner] split at its commas outside brackets, each part trimmed.
List<String> _topLevel(String inner) {
  final parts = <String>[];
  var depth = 0;
  var from = 0;
  for (var i = 0; i < inner.length; i++) {
    switch (inner[i]) {
      case '[' || '(' || '{':
        depth++;
      case ']' || ')' || '}':
        depth--;
      case ',' when depth == 0:
        parts.add(inner.substring(from, i));
        from = i + 1;
    }
  }
  parts.add(inner.substring(from));
  return [
    for (final part in parts)
      if (part.trim().isNotEmpty) part.trim(),
  ];
}

/// [selection], fields and their own selections with no arguments, in one
/// form whatever their order: each field's name, its selection after it in
/// braces, the fields sorted and joined by commas.
String _canonical(String selection) {
  final tokens = [
    for (final match in RegExp(r'\w+|[{}]').allMatches(selection)) match[0]!,
  ];
  var at = 0;
  String fields() {
    final names = <String>[];
    while (at < tokens.length && tokens[at] != '}') {
      final name = tokens[at++];
      if (at < tokens.length && tokens[at] == '{') {
        at++;
        final inner = fields();
        at++;
        names.add('$name{$inner}');
      } else {
        names.add(name);
      }
    }
    return (names..sort()).join(',');
  }

  return fields();
}

/// Filters built at run time, so that two with the same fields are two
/// objects, not one canonical constant.
AniListFilters _filters({String? genre, int? year, int? minScore}) =>
    AniListFilters(genre: genre, year: year, minScore: minScore);

/// The season and its year that [variables] ask, each null when absent.
(Object?, Object?) _seasonOf(Map<String, Object?> variables) =>
    (variables['season'], variables['seasonYear']);

/// The variables of page 1 of [section] with no filter, on [now].
Map<String, Object?> _plain(AniListSection section, DateTime now) =>
    aniListSectionVariables(section, const AniListFilters(), page: 1, now: now);

void main() {
  test('each operation declares exactly the variables its body uses', () {
    for (final MapEntry(key: name, value: text) in _operations.entries) {
      final header = _header.firstMatch(text);
      expect(header?[1], name, reason: '$name opens with its header');
      expect(
        _standInOperation.firstMatch(text)?[1],
        name,
        reason: 'the stand-in reads $name',
      );
      expect(_declared(text).keys.toSet(), _used(text), reason: name);
      // The header holds its declarations and nothing else, and every bracket
      // is closed.
      expect(
        header![2]!.replaceAll(_declaration, '').replaceAll(',', '').trim(),
        isEmpty,
        reason: name,
      );
      for (final (open, close) in const [('{', '}'), ('(', ')'), ('[', ']')]) {
        expect(_balanced(text, open, close), isTrue, reason: '$name $open');
      }
    }
    // The declarations, as Rulings 3A-20 and 3A-22 give them.
    expect(_declared(kAniListSectionQuery), {
      'page': 'Int',
      'perPage': 'Int',
      'sort': '[MediaSort]',
      'status': 'MediaStatus',
      'statusIn': '[MediaStatus]',
      'format': 'MediaFormat',
      'season': 'MediaSeason',
      'seasonYear': 'Int',
      'genre': 'String',
      'minScore': 'Int',
    });
    // Search's search and Details' id are required (Ruling 3A-46): AniList
    // refuses a request that leaves either out, where a nullable one would
    // answer every title, or some title.
    expect(_declared(kAniListSearchQuery), {
      'search': 'String!',
      'page': 'Int',
      'perPage': 'Int',
    });
    expect(_declared(kAniListDetailsQuery), {'id': 'Int!'});
  });

  test("each section's variables use only names Section declares, carry page "
      'and perPage 20, and none is null', () {
    withClock(Clock.fixed(_now), () {
      final declared = _declared(kAniListSectionQuery);
      // Ruling 3A-20's table, on 2026-11-25.
      const own = <AniListSection, Map<String, Object>>{
        AniListSection.trending: {
          'sort': ['TRENDING_DESC'],
        },
        AniListSection.airedRecently: {
          'sort': ['START_DATE_DESC'],
          'statusIn': ['FINISHED', 'RELEASING'],
        },
        AniListSection.topSeason: {
          'sort': ['SCORE_DESC'],
          'season': 'FALL',
          'seasonYear': 2026,
        },
        AniListSection.bestLastSeason: {
          'sort': ['SCORE_DESC'],
          'season': 'SUMMER',
          'seasonYear': 2026,
        },
        AniListSection.movies: {
          'sort': ['SCORE_DESC'],
          'format': 'MOVIE',
        },
        AniListSection.comingSoon: {
          'sort': ['POPULARITY_DESC'],
          'status': 'NOT_YET_RELEASED',
        },
      };
      expect(own.keys, unorderedEquals(AniListSection.values));
      for (final MapEntry(key: section, value: variables) in own.entries) {
        for (final page in [1, 3]) {
          final asked = aniListSectionVariables(
            section,
            const AniListFilters(),
            page: page,
            now: clock.now(),
          );
          final what = '$section, page $page';
          expect(asked, {
            'page': page,
            'perPage': 20,
            ...variables,
          }, reason: what);
          _expectDeclared(asked, declared, what);
        }
      }
      expect(kAniListPageSize, 20);
    });
  });

  test("Search's variables use only names Search declares: search as given, "
      'page, and perPage 20, none null', () {
    final declared = _declared(kAniListSearchQuery);
    for (final (query, page) in const [
      ('Sutandoin 11', 1),
      ('  進撃の巨人 & #1? ', 4),
      ('ಕನ್ನಡ 🎬', 2),
    ]) {
      final asked = aniListSearchVariables(query, page: page);
      expect(asked, {'search': query, 'page': page, 'perPage': 20});
      _expectDeclared(asked, declared, 'Search for "$query"');
    }
  });

  test('the season sections ask this quarter and the last', () {
    withClock(Clock.fixed(_now), () {
      expect(_seasonOf(_plain(AniListSection.topSeason, clock.now())), (
        'FALL',
        2026,
      ));
      expect(_seasonOf(_plain(AniListSection.bestLastSeason, clock.now())), (
        'SUMMER',
        2026,
      ));
    });
    // The date given, not the clock's.
    withClock(Clock.fixed(DateTime(2031, 5, 5)), () {
      expect(_seasonOf(_plain(AniListSection.topSeason, _now)), ('FALL', 2026));
      expect(_seasonOf(_plain(AniListSection.bestLastSeason, _now)), (
        'SUMMER',
        2026,
      ));
    });
    // At each quarter's turn, the year's among them.
    for (final (now, top, last) in [
      (DateTime(2026, 12, 31, 23, 59, 59), ('FALL', 2026), ('SUMMER', 2026)),
      (DateTime(2027), ('WINTER', 2027), ('FALL', 2026)),
      (DateTime(2027, 3, 31, 23, 59, 59), ('WINTER', 2027), ('FALL', 2026)),
      (DateTime(2027, 4), ('SPRING', 2027), ('WINTER', 2027)),
      (DateTime(2027, 6, 30, 23, 59, 59), ('SPRING', 2027), ('WINTER', 2027)),
      (DateTime(2027, 7), ('SUMMER', 2027), ('SPRING', 2027)),
      (DateTime(2027, 9, 30, 23, 59, 59), ('SUMMER', 2027), ('SPRING', 2027)),
      (DateTime(2027, 10), ('FALL', 2027), ('SUMMER', 2027)),
    ]) {
      expect(
        _seasonOf(_plain(AniListSection.topSeason, now)),
        top,
        reason: '$now',
      );
      expect(
        _seasonOf(_plain(AniListSection.bestLastSeason, now)),
        last,
        reason: '$now',
      );
    }
    // No other section asks a season or a year.
    for (final section in AniListSection.values) {
      if (section == AniListSection.topSeason ||
          section == AniListSection.bestLastSeason) {
        continue;
      }
      expect(_seasonOf(_plain(section, _now)), (
        null,
        null,
      ), reason: '$section');
    }
  });

  test('the filters: a genre by name, a year as seasonYear (a season section '
      'keeps its season), minScore as given, and one not set left out', () {
    final declared = _declared(kAniListSectionQuery);
    final every = _filters(genre: 'Action', year: 2020, minScore: 75);
    for (final section in AniListSection.values) {
      Map<String, Object?> ask(AniListFilters filters) =>
          aniListSectionVariables(section, filters, page: 2, now: _now);
      final plain = ask(const AniListFilters());
      // Not set, left out.
      expect(plain.keys, isNot(contains('genre')), reason: '$section');
      expect(plain.keys, isNot(contains('minScore')), reason: '$section');
      // All three, and each alone, added as given; the year in place of a
      // season section's own.
      final filtered = ask(every);
      expect(filtered, {
        ...plain,
        'genre': 'Action',
        'seasonYear': 2020,
        'minScore': 75,
      }, reason: '$section');
      _expectDeclared(filtered, declared, '$section, filtered');
      expect(ask(_filters(genre: 'Slice of Life')), {
        ...plain,
        'genre': 'Slice of Life',
      }, reason: '$section');
      expect(ask(_filters(year: 1998)), {
        ...plain,
        'seasonYear': 1998,
      }, reason: '$section');
      for (final minScore in [0, 100]) {
        expect(ask(_filters(minScore: minScore)), {
          ...plain,
          'minScore': minScore,
        }, reason: '$section');
      }
    }
    // A season section keeps its season, in the filter's year.
    expect(
      _seasonOf(
        aniListSectionVariables(
          AniListSection.topSeason,
          every,
          page: 1,
          now: _now,
        ),
      ),
      ('FALL', 2020),
    );
    expect(
      _seasonOf(
        aniListSectionVariables(
          AniListSection.bestLastSeason,
          every,
          page: 1,
          now: _now,
        ),
      ),
      ('SUMMER', 2020),
    );
  });

  test(
    'Section and Search hold isAdult: false and pageInfo { hasNextPage }',
    () {
      for (final (name, text) in const [
        ('Section', kAniListSectionQuery),
        ('Search', kAniListSearchQuery),
      ]) {
        final media = _argumentsOf(text, 'media');
        expect(media['type'], 'ANIME', reason: name);
        expect(media['isAdult'], 'false', reason: name);
        expect(
          _selectionOf(text, 'Page'),
          startsWith('pageInfo{hasNextPage}'),
          reason: name,
        );
      }
    },
  );

  test("each query passes its variables to AniList's arguments, and asks the "
      'fields the reads take', () {
    for (final text in [kAniListSectionQuery, kAniListSearchQuery]) {
      expect(_argumentsOf(text, 'Page'), {
        'page': r'$page',
        'perPage': r'$perPage',
      });
    }
    expect(_argumentsOf(kAniListSectionQuery, 'media'), {
      'type': 'ANIME',
      'isAdult': 'false',
      'sort': r'$sort',
      'status': r'$status',
      'status_in': r'$statusIn',
      'format': r'$format',
      'season': r'$season',
      'seasonYear': r'$seasonYear',
      'genre': r'$genre',
      'averageScore_greater': r'$minScore',
    });
    expect(_argumentsOf(kAniListSearchQuery, 'media'), {
      'type': 'ANIME',
      'isAdult': 'false',
      'sort': '[SEARCH_MATCH]',
      'search': r'$search',
    });
    expect(_argumentsOf(kAniListDetailsQuery, 'Media'), {
      'id': r'$id',
      'type': 'ANIME',
    });
    // What a title's page shows of its people (Task 4D-1): the main
    // characters first, 30 at most, with their Japanese voices, and the
    // studios that made it, not every company named with it.
    expect(_argumentsOf(kAniListDetailsQuery, 'characters'), {
      'sort': '[ROLE, RELEVANCE]',
      'perPage': '30',
    });
    expect(_argumentsOf(kAniListDetailsQuery, 'voiceActors'), {
      'language': 'JAPANESE',
    });
    expect(_argumentsOf(kAniListDetailsQuery, 'studios'), {'isMain': 'true'});
    // A list's fields (Ruling 3A-20), and details' (Ruling 3A-22; Task 4D-1),
    // whatever their order: what the reads take, and no more.
    const list =
        'id title { romaji english native } coverImage { extraLarge large } '
        'bannerImage format status season seasonYear startDate { year } '
        'averageScore genres';
    expect(_fieldsOf(kAniListSectionQuery, 'media'), _canonical(list));
    expect(_fieldsOf(kAniListSearchQuery, 'media'), _canonical(list));
    expect(
      _fieldsOf(kAniListDetailsQuery, 'Media'),
      _canonical(
        'id title { romaji english native } coverImage { extraLarge large } '
        'bannerImage format status season seasonYear '
        'startDate { year month day } endDate { year month day } '
        'averageScore genres description episodes duration '
        'nextAiringEpisode { airingAt episode } countryOfOrigin '
        'studios { nodes { name } } trailer { id site } '
        'characters { edges { role node { name { full } image { large } } '
        'voiceActors { name { full } image { large } } } } '
        'streamingEpisodes { title thumbnail }',
      ),
    );
  });
}
