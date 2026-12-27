part of 'tmdb_client.dart';

// TMDB's answers, read forgivingly (plan 3A, Ruling 3A-18; Review Focus 1): an
// item keeps what it can, a field of the wrong type is absent, an item with no
// int `id` or no title is skipped, and only an answer that is no object, or
// whose list is no list, throws, as a FormatException the request core maps to
// `TmdbUnreadable`. A part of the client's library, so that each read stays
// private to it; Task 3A-5's details, seasons and `/find` are read here too,
// details with no title being of the wrong shape as well, and Task 4D-1's page
// of a title and its videos.

/// [data] as an object; an answer that is none is of the wrong shape.
Map<String, Object?> _objectOf(Object? data) => switch (data) {
  final Map<String, Object?> object => object,
  _ => throw const FormatException('The answer is no object.'),
};

/// The list under [name] in [object]; one that is no list is of the wrong
/// shape.
List<Object?> _listOf(Map<String, Object?> object, String name) =>
    switch (object[name]) {
      final List<Object?> list => list,
      _ => throw FormatException('The answer has no list of $name.'),
    };

/// A page of [data]: [items]' reading of its `results`, and its numbers.
///
/// A number of the wrong type is absent: the page is then the one [asked],
/// the pages end at it, and the results are those read.
TmdbPage<TmdbListItem> _pageOf(
  Object? data, {
  required int asked,
  required List<TmdbListItem> Function(List<Object?> results) items,
}) {
  final object = _objectOf(data);
  final read = items(_listOf(object, 'results'));
  final page = _intOf(object['page']) ?? asked;
  return TmdbPage(
    items: List.unmodifiable(read),
    page: page,
    totalPages: _intOf(object['total_pages']) ?? page,
    totalResults: _intOf(object['total_results']) ?? read.length,
  );
}

/// The genres of [data]: each with an int `id` and a name.
List<TmdbGenreItem> _genresOf(Object? data) => List.unmodifiable([
  for (final genre in _listOf(_objectOf(data), 'genres'))
    if (genre case {'id': final int id, 'name': final Object? name})
      if (_textOf(name) case final name?) TmdbGenreItem(id, name),
]);

/// [results] as items of [kind], those that cannot be one skipped.
List<TmdbListItem> _itemsOf(
  List<Object?> results,
  TmdbKind kind,
  String images,
) => [for (final result in results) ?_itemOf(result, kind, images)];

/// [results] as items each of the kind its `media_type` names: a film or a
/// series. A person, or any other, is skipped.
List<TmdbListItem> _kindedItemsOf(List<Object?> results, String images) => [
  for (final result in results)
    if (result case {'media_type': final Object? type})
      if (_kindNamed(type) case final kind?) ?_itemOf(result, kind, images),
];

/// A search's [results] as items: films and series as they come, a person
/// replaced by the titles they are known for, each without a `media_type`
/// taken as a film. A title found twice is kept the first time, by its kind
/// and id.
List<TmdbListItem> _searchItemsOf(List<Object?> results, String images) {
  final seen = <(TmdbKind, int)>{};
  final items = <TmdbListItem>[];
  void keep(Object? result, TmdbKind kind) {
    final item = _itemOf(result, kind, images);
    if (item != null && seen.add((item.kind, item.id))) items.add(item);
  }

  for (final result in results) {
    if (result is! Map<String, Object?>) continue;
    final type = result['media_type'];
    if (type == 'person') {
      if (result['known_for'] case final List<Object?> knownFor) {
        for (final known in knownFor) {
          if (known is! Map<String, Object?>) continue;
          final kind = switch (known['media_type']) {
            null => TmdbKind.movie,
            final knownType => _kindNamed(knownType),
          };
          if (kind != null) keep(known, kind);
        }
      }
    } else if (_kindNamed(type) case final kind?) {
      keep(result, kind);
    }
  }
  return items;
}

/// The titles of the films and series in [data]'s results, for suggestions:
/// trimmed, none empty, each once exactly, at most 10, in TMDB's order. A
/// person, or any other, is skipped.
List<String> _suggestionsOf(Object? data) {
  final seen = <String>{};
  final titles = <String>[];
  for (final result in _listOf(_objectOf(data), 'results')) {
    if (result is! Map<String, Object?>) continue;
    final kind = _kindNamed(result['media_type']);
    if (kind == null) continue;
    final title = _titleOf(result, kind)?.trim();
    if (title == null || !seen.add(title)) continue;
    titles.add(title);
    if (titles.length == 10) break;
  }
  return List.unmodifiable(titles);
}

/// [data] as the details of [kind]'s title [id], with their art on [images]
/// and the logo [bestTmdbLogo] picks for [logoLanguage].
///
/// The kind and id are those asked: the answer's own id is not read. An
/// answer that is no object, or that has no title, is of the wrong shape:
/// there is nothing to show. Every other field keeps what it can: one of the
/// wrong type is absent, a genre with no name and a season with no int
/// number are skipped, and genres, seasons or images of the wrong shape are
/// none. A film lists no seasons, and only a film's own `imdb_id` stands in
/// for `external_ids`'.
TmdbTitleDetails _detailsOf(
  Object? data, {
  required TmdbKind kind,
  required int id,
  required String images,
  required String logoLanguage,
}) {
  final details = _objectOf(data);
  final title = _titleOf(details, kind);
  if (title == null) throw const FormatException('The details have no title.');
  final film = kind == TmdbKind.movie;
  final logo = switch (details['images']) {
    {'logos': final List<Object?> logos} => bestTmdbLogo(logos, logoLanguage),
    _ => null,
  };
  return TmdbTitleDetails(
    kind: kind,
    id: id,
    title: title,
    overview: _textOf(details['overview']),
    tagline: _textOf(details['tagline']),
    posterUrl: _artOf(images, 'w500', details['poster_path']),
    backdropUrl: _artOf(images, 'w1280', details['backdrop_path']),
    logoUrl: _artOf(images, 'w500', logo),
    genres: List.unmodifiable([
      if (details['genres'] case final List<Object?> genres)
        for (final genre in genres)
          if (genre case {'name': final Object? name}) ?_textOf(name),
    ]),
    releaseDate: _dateOf(details[film ? 'release_date' : 'first_air_date']),
    voteAverage: _scoreOf(details['vote_average']),
    imdbId:
        switch (details['external_ids']) {
          {'imdb_id': final Object? imdbId} => _textOf(imdbId),
          _ => null,
        } ??
        (film ? _textOf(details['imdb_id']) : null),
    seasons: List.unmodifiable([
      if (!film)
        if (details['seasons'] case final List<Object?> seasons)
          for (final season in seasons) ?_seasonSummaryOf(season, images),
    ]),
    isAdult: details['adult'] == true,
  );
}

/// How many of a cast a page keeps: the first, by TMDB's billing.
const int _castKept = 30;

/// [data] as the page of [kind]'s title [id]: its details, as [_detailsOf]
/// reads them of the same answer, and what the page shows beyond them.
///
/// What TMDB says nothing of is null, or none in a list or a map: an empty
/// text, and a 0 as a length or as money, are its nothing. A field of the
/// wrong type costs itself alone. A film has no next episode, no last day on
/// the air and no creators, and a series no money, directors or writers: what
/// the answer holds of them is not read.
TmdbTitlePage _titlePageOf(
  Object? data, {
  required TmdbKind kind,
  required int id,
  required String images,
  required String logoLanguage,
}) {
  final page = _objectOf(data);
  final film = kind == TmdbKind.movie;
  final (:directors, :writers) = _makersOf(
    film ? _listIn(page['credits'], 'crew') : const [],
  );
  return TmdbTitlePage(
    details: _detailsOf(
      data,
      kind: kind,
      id: id,
      images: images,
      logoLanguage: logoLanguage,
    ),
    status: _textOf(page['status']),
    originalTitle: _textOf(page[film ? 'original_title' : 'original_name']),
    originalLanguage: _textOf(page['original_language']),
    countries: _countriesOf(page),
    runtimeMinutes: film ? _aboveZero(page['runtime']) : _seriesLengthOf(page),
    budget: film ? _aboveZero(page['budget']) : null,
    revenue: film ? _aboveZero(page['revenue']) : null,
    lastAirDate: film ? null : _dateOf(page['last_air_date']),
    nextEpisode: film
        ? null
        : _nextEpisodeOf(page['next_episode_to_air'], images),
    certificates: film
        ? _releaseCertificatesOf(_listIn(page['release_dates'], 'results'))
        : _ratingsOf(_listIn(page['content_ratings'], 'results')),
    cast: film
        ? _castOf(
            _listIn(page['credits'], 'cast'),
            images,
            (person) => _textOf(person['character']),
          )
        : _castOf(
            _listIn(page['aggregate_credits'], 'cast'),
            images,
            _mainRoleOf,
          ),
    directors: directors,
    writers: writers,
    creators: List.unmodifiable([
      if (!film)
        for (final person in _listIn(page, 'created_by'))
          if (person case {'name': final Object? name}) ?_textOf(name),
    ]),
    companies: List.unmodifiable([
      for (final company in _listIn(page, 'production_companies'))
        ?_companyOf(company, images),
    ]),
    videos: _videosOf(_listIn(page['videos'], 'results')),
    recommendations: List.unmodifiable(
      _kindedItemsOf([
        for (final other in _listIn(page['recommendations'], 'results'))
          if (other is Map && other['adult'] != true) other,
      ], images),
    ),
  );
}

/// [data] as what [kind]'s title [id] is, and what TMDB recommends after it, each
/// of its own kind and none for adults. An answer without a title is of the wrong
/// shape, as [_detailsOf]'s is.
TmdbRelated _relatedOf(
  Object? data, {
  required TmdbKind kind,
  required int id,
  required String images,
}) {
  final item = _itemOf({..._objectOf(data), 'id': id}, kind, images);
  if (item == null) throw const FormatException('The answer has no title.');
  final answer = _objectOf(data);
  return TmdbRelated(
    kind: kind,
    id: id,
    title: item.title,
    originalTitle: item.originalTitle,
    year: item.year,
    originalLanguage: item.originalLanguage,
    genres: Set.unmodifiable({
      for (final genre in _listIn(answer, 'genres'))
        if (genre case {'id': final int id}) id,
    }),
    isAdult: answer['adult'] == true,
    titles: List.unmodifiable([
      for (final other in _listIn(answer['recommendations'], 'results'))
        if (other is Map<String, Object?> && other['adult'] != true)
          if (_kindNamed(other['media_type']) case final kind?)
            if (_itemOf(other, kind, images) case final item?)
              TmdbRelatedTitle(
                item,
                genres: Set.unmodifiable(
                  _listIn(other, 'genre_ids').whereType<int>(),
                ),
              ),
    ]),
  );
}

/// The codes of the countries [page]'s title is from, each once, in TMDB's
/// order: `origin_country`'s, else those of the countries that produced it.
List<String> _countriesOf(Map<String, Object?> page) {
  final origin = {
    for (final code in _listIn(page, 'origin_country')) ?_textOf(code),
  };
  return List.unmodifiable(
    origin.isNotEmpty
        ? origin
        : {
            for (final country in _listIn(page, 'production_countries'))
              if (country case {'iso_3166_1': final Object? code})
                ?_textOf(code),
          },
  );
}

/// How long an episode of [page]'s series runs: the first length TMDB lists,
/// else its last aired episode's, since it lists none for many.
int? _seriesLengthOf(Map<String, Object?> page) =>
    _aboveZero(_listIn(page, 'episode_run_time').firstOrNull) ??
    switch (page['last_episode_to_air']) {
      {'runtime': final Object? runtime} => _aboveZero(runtime),
      _ => null,
    };

/// [episode], a series' `next_episode_to_air`, or null when it doesn't say
/// which it is: a season and a number, both ints. TMDB documents none of its
/// fields, so it is read as the last aired one is, and any may be missing.
TmdbEpisode? _nextEpisodeOf(Object? episode, String images) =>
    switch (episode) {
      {'season_number': final int season} => _episodeOf(
        episode,
        season,
        images,
      ),
      _ => null,
    };

/// A film's certificates by country, of [countries], its `release_dates`:
/// each country's first with a text, one of a release in cinemas before any
/// other. Most entries have none, and a country with none is left out.
Map<String, String> _releaseCertificatesOf(List<Object?> countries) {
  final found = <String, ({String certificate, int place})>{};
  for (final country in countries) {
    if (country is! Map<String, Object?>) continue;
    final code = _textOf(country['iso_3166_1']);
    if (code == null) continue;
    for (final release in _listIn(country, 'release_dates')) {
      if (release is! Map<String, Object?>) continue;
      final certificate = _textOf(release['certification']);
      if (certificate == null) continue;
      // TMDB's types: 3 in cinemas, 2 in a few, 1 a premiere, and then
      // digital, on a disc and on television.
      final place = switch (release['type']) {
        3 => 0,
        2 => 1,
        1 => 2,
        _ => 3,
      };
      final best = found[code];
      if (best == null || place < best.place) {
        found[code] = (certificate: certificate, place: place);
      }
    }
  }
  return Map.unmodifiable({
    for (final MapEntry(key: code, :value) in found.entries)
      code: value.certificate,
  });
}

/// A series' certificates by country, of [ratings], its `content_ratings`:
/// each country's first with a text.
Map<String, String> _ratingsOf(List<Object?> ratings) {
  final found = <String, String>{};
  for (final rating in ratings) {
    if (rating is! Map<String, Object?>) continue;
    final code = _textOf(rating['iso_3166_1']);
    final certificate = _textOf(rating['rating']);
    if (code == null || certificate == null) continue;
    found.putIfAbsent(code, () => certificate);
  }
  return Map.unmodifiable(found);
}

/// The first [_castKept] of [people] with a name, in the order sent, each with
/// the part [partOf] reads of them. Nobody after them is read: a long series
/// lists hundreds.
List<TmdbCastMember> _castOf(
  List<Object?> people,
  String images,
  String? Function(Map<String, Object?> person) partOf,
) {
  final cast = <TmdbCastMember>[];
  for (final person in people) {
    if (person is! Map<String, Object?>) continue;
    final name = _textOf(person['name']);
    if (name == null) continue;
    cast.add(
      TmdbCastMember(
        name: name,
        part: partOf(person),
        photoUrl: _artOf(images, 'w185', person['profile_path']),
      ),
    );
    if (cast.length == _castKept) break;
  }
  return List.unmodifiable(cast);
}

/// The part of [person], one of a series' `aggregate_credits`: of the roles
/// with a name the one with the most episodes, the first of those that tie.
String? _mainRoleOf(Map<String, Object?> person) {
  String? part;
  var most = 0;
  for (final role in _listIn(person, 'roles')) {
    if (role is! Map<String, Object?>) continue;
    final character = _textOf(role['character']);
    final episodes = _intOf(role['episode_count']) ?? 0;
    if (character == null || (part != null && episodes <= most)) continue;
    part = character;
    most = episodes;
  }
  return part;
}

/// The directors and the writers of a film, by name, from its [crew], gone
/// through once: the writers by their job, the screenplay's, then those named
/// writer, then the story's. Each is there once, whatever jobs they had.
({List<String> directors, List<String> writers}) _makersOf(List<Object?> crew) {
  final directors = <String>{};
  final screenplay = <String>{};
  final writers = <String>{};
  final story = <String>{};
  for (final person in crew) {
    if (person is! Map<String, Object?>) continue;
    final those = switch (person['job']) {
      'Director' => directors,
      'Screenplay' => screenplay,
      'Writer' => writers,
      'Story' => story,
      _ => null,
    };
    if (those == null) continue;
    if (_textOf(person['name']) case final name?) those.add(name);
  }
  return (
    directors: List.unmodifiable(directors),
    writers: List.unmodifiable({...screenplay, ...writers, ...story}),
  );
}

/// [company], one that produced a title, or null when it has no name.
TmdbCompany? _companyOf(Object? company, String images) {
  if (company is! Map<String, Object?>) return null;
  final name = _textOf(company['name']);
  if (name == null) return null;
  return TmdbCompany(
    name: name,
    logoUrl: _artOf(images, 'w185', company['logo_path']),
  );
}

/// The videos on YouTube among [results], in the order a page shows them:
/// official trailers, the other trailers, teasers, then the rest, each in
/// TMDB's order. A video listed twice is kept once, in the first of its places.
List<TmdbVideo> _videosOf(List<Object?> results) {
  final places = [for (var n = 0; n < 4; n++) <TmdbVideo>[]];
  for (final result in results) {
    if (result is! Map<String, Object?>) continue;
    final key = _textOf(result['key']);
    if (key == null || result['site'] != 'YouTube') continue;
    final type = _textOf(result['type']);
    final official = result['official'] == true;
    final place = switch (type) {
      'Trailer' => official ? 0 : 1,
      'Teaser' => 2,
      _ => 3,
    };
    places[place].add(
      TmdbVideo(
        key: key,
        name: _textOf(result['name']),
        type: type,
        official: official,
        language: _textOf(result['iso_639_1']),
      ),
    );
  }
  final seen = <String>{};
  return List.unmodifiable([
    for (final place in places)
      for (final video in place)
        if (seen.add(video.key)) video,
  ]);
}

/// [season] as a series' details list it, or null when it is no object or
/// has no int `season_number`.
TmdbSeasonSummary? _seasonSummaryOf(Object? season, String images) {
  if (season is! Map<String, Object?>) return null;
  final number = season['season_number'];
  if (number is! int) return null;
  return TmdbSeasonSummary(
    number: number,
    name: _textOf(season['name']),
    episodeCount: _intOf(season['episode_count']),
    posterUrl: _artOf(images, 'w500', season['poster_path']),
    airDate: _dateOf(season['air_date']),
  );
}

/// [data] as season [number] of the series [tvId], its stills on [images].
///
/// The series and the number are those asked. An answer that is no object, or
/// whose `episodes` is no list, is of the wrong shape. An episode with no int
/// `episode_number` is skipped, and one with no int `season_number` is of the
/// season asked.
TmdbSeasonDetails _seasonOf(
  Object? data, {
  required int tvId,
  required int number,
  required String images,
}) {
  final season = _objectOf(data);
  return TmdbSeasonDetails(
    tvId: tvId,
    number: number,
    name: _textOf(season['name']),
    overview: _textOf(season['overview']),
    posterUrl: _artOf(images, 'w500', season['poster_path']),
    airDate: _dateOf(season['air_date']),
    episodes: List.unmodifiable([
      for (final episode in _listOf(season, 'episodes'))
        ?_episodeOf(episode, number, images),
    ]),
  );
}

/// [episode] as a season gives it, of season [asked] unless it names its own,
/// or null when it is no object or has no int `episode_number`.
TmdbEpisode? _episodeOf(Object? episode, int asked, String images) {
  if (episode is! Map<String, Object?>) return null;
  final number = episode['episode_number'];
  if (number is! int) return null;
  return TmdbEpisode(
    season: _intOf(episode['season_number']) ?? asked,
    number: number,
    name: _textOf(episode['name']),
    overview: _textOf(episode['overview']),
    stillUrl: _artOf(images, 'w300', episode['still_path']),
    airDate: _dateOf(episode['air_date']),
    rating: switch (_scoreOf(episode['vote_average'])) {
      final score? when score > 0 => score,
      _ => null,
    },
    votes: _intOf(episode['vote_count']) ?? 0,
    runtimeMinutes: _aboveZero(episode['runtime']),
  );
}

/// The title `/find`'s [data] gives, in Ruling 3A-17's order: a film, a
/// series, then an episode's series; with [prefer] [TmdbKind.tv], a series,
/// an episode's series, then a film. Null when it gives none.
///
/// An answer that is no object, or whose `movie_results` or `tv_results` is
/// no list, is of the wrong shape, as is a `tv_episode_results` that is there
/// and no list. A missing one holds none: that list is the plan's inference
/// (MF§5), so a film or a series is still found (the final fix wave, item
/// 16). In each list, the first entry with an int id counts: its `id`, or an
/// episode's `show_id`.
TmdbRef? _refOf(Object? data, {required TmdbKind? prefer}) {
  final found = _objectOf(data);
  final film = _firstRefOf(
    _listOf(found, 'movie_results'),
    TmdbKind.movie,
    'id',
  );
  final series = _firstRefOf(_listOf(found, 'tv_results'), TmdbKind.tv, 'id');
  final episodes = found['tv_episode_results'] == null
      ? null
      : _firstRefOf(
          _listOf(found, 'tv_episode_results'),
          TmdbKind.tv,
          'show_id',
        );
  return prefer == TmdbKind.tv
      ? series ?? episodes ?? film
      : film ?? series ?? episodes;
}

/// The first of [results] whose [field] is an int, as a title of [kind].
TmdbRef? _firstRefOf(List<Object?> results, TmdbKind kind, String field) {
  for (final result in results) {
    if (result is! Map<String, Object?>) continue;
    if (result[field] case final int id) return TmdbRef(kind, id);
  }
  return null;
}

/// [result] as an item of [kind], or null when it is no object, has no int
/// `id` or has no title. Every other field of the wrong type is absent.
TmdbListItem? _itemOf(Object? result, TmdbKind kind, String images) {
  if (result is! Map<String, Object?>) return null;
  final id = result['id'];
  if (id is! int) return null;
  final title = _titleOf(result, kind);
  if (title == null) return null;
  final original = _textOf(
    result[kind == TmdbKind.movie ? 'original_title' : 'original_name'],
  );
  return TmdbListItem(
    kind: kind,
    id: id,
    title: title,
    posterUrl: _artOf(images, 'w500', result['poster_path']),
    backdropUrl: _artOf(images, 'w1280', result['backdrop_path']),
    releaseDate: _dateOf(
      result[kind == TmdbKind.movie ? 'release_date' : 'first_air_date'],
    ),
    voteAverage: _scoreOf(result['vote_average']),
    originalLanguage: _textOf(result['original_language']),
    originalTitle: original == title ? null : original,
  );
}

/// [result]'s title: a film's `title` or a series' `name`, else the other, as
/// v2 read either; null when neither is text.
String? _titleOf(Map<String, Object?> result, TmdbKind kind) {
  final film = kind == TmdbKind.movie;
  return _textOf(result[film ? 'title' : 'name']) ??
      _textOf(result[film ? 'name' : 'title']);
}

/// The kind a `media_type` of [type] names, or null for a person or any
/// other.
TmdbKind? _kindNamed(Object? type) => switch (type) {
  'movie' => TmdbKind.movie,
  'tv' => TmdbKind.tv,
  _ => null,
};

/// The list under [name] in [holder], or none when [holder] is no object or
/// holds no list there: a part of an answer, whose loss costs itself alone.
List<Object?> _listIn(Object? holder, String name) => switch (holder) {
  final Map<String, Object?> object => switch (object[name]) {
    final List<Object?> list => list,
    _ => const [],
  },
  _ => const [],
};

/// [value] when it is an int.
int? _intOf(Object? value) => value is int ? value : null;

/// [value] when it is an int above zero: TMDB writes 0 for a length and for
/// money it doesn't know.
int? _aboveZero(Object? value) => value is int && value > 0 ? value : null;

/// [value] as a score when it is a number, an int among them.
double? _scoreOf(Object? value) => value is num ? value.toDouble() : null;

/// [value] as it is when it is text with more than white space in it.
String? _textOf(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

/// The address of the art at TMDB's [path], at [size] on [images], or null
/// when there is no path.
String? _artOf(String images, String size, Object? path) =>
    path is String && path.isNotEmpty ? '$images/$size$path' : null;

/// A day as TMDB writes one, `YYYY-MM-DD`.
final RegExp _day = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// [value] as a date at UTC midnight when it is a day TMDB wrote, and null
/// otherwise: an empty date, another form, or a day its month lacks.
DateTime? _dateOf(Object? value) {
  if (value is! String) return null;
  final match = _day.firstMatch(value);
  if (match == null) return null;
  final [year, month, day] = [
    for (final group in [1, 2, 3]) int.parse(match.group(group)!),
  ];
  final date = DateTime.utc(year, month, day);
  // A day past its month's end, as 2023-02-29, rolls into the next month.
  return date.year == year && date.month == month && date.day == day
      ? date
      : null;
}
