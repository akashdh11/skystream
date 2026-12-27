part of 'tmdb_stand_in.dart';

// What a title's page shows beyond its details, which the stand-in serves when
// it is started with `titlePages` (plan 4D, Task 4D-1; [TmdbStandIn]'s doc, "With
// titlePages"). Each figure follows from the title's id, as the catalogue's do.

/// How many people are in a cast: more than a page keeps.
const _people = 40;

/// When a next episode airs: a day still to come whenever a suite runs.
const _dayToCome = '2099-12-31';

/// Which of the catalogue's texts a language has: English all of them, Hindi
/// half, and any other none.
enum _Words {
  english,
  hindi,
  none;

  /// The words of a request's `language`, English's when it names none.
  static _Words of(String? language) => switch (_codeOf(language)) {
    'en' => english,
    'hi' => hindi,
    _ => none,
  };
}

/// The ISO 639-1 code of [language], a tag such as `hi-IN`, or `en`.
String _codeOf(String? language) => (language ?? 'en').split('-').first;

/// A list of names in a query, such as `append_to_response`'s, split at its
/// commas.
Set<String> _split(String? names) => {
  for (final name in (names ?? '').split(','))
    if (name.trim().isNotEmpty) name.trim(),
};

extension on _Title {
  String get _hindiName =>
      isFilm ? 'Stand-in फ़िल्म $id' : 'Stand-in सीरीज़ $id';

  /// The title it has at home, where every third one is Hindi.
  String get _originalName => originalLanguage == 'hi' ? _hindiName : name;

  String get _country => originalLanguage == 'hi' ? 'IN' : 'US';

  /// The title as `/<kind>/<id>` answers it with title pages: its details,
  /// what its page shows, in the language of [query], and what [query]
  /// appends. Its genres are named as [genres] names them.
  Map<String, Object?> page(
    Map<String, String> query,
    Map<int, String> genres,
  ) {
    final words = _Words.of(query['language']);
    final appended = _split(query['append_to_response']);
    return {
      ...details(query),
      ..._texts(words),
      'genres': [
        for (final genre in genreIds) {'id': genre, 'name': genres[genre]},
      ],
      isFilm ? 'original_title' : 'original_name': _originalName,
      'origin_country': [_country],
      'production_companies': const [
        {'id': 1, 'logo_path': '/company/1.png', 'name': 'Stand-in Pictures'},
        {'id': 2, 'logo_path': null, 'name': 'Stand-in Films'},
      ],
      'production_countries': [
        {'iso_3166_1': _country, 'name': 'Stand-in Country'},
      ],
      ...isFilm ? _filmPage(appended) : _seriesPage(appended, words),
      if (appended.contains('recommendations'))
        'recommendations': {
          'results': [for (final other in _liked) other.item(withKind: true)],
        },
      if (appended.contains('videos'))
        'videos': {
          'results': _videosIn({
            _codeOf(query['language']),
            if (!isFilm) ..._split(query['include_video_language']),
          }),
        },
    };
  }

  /// The three of its kind after it, which people who liked it like.
  List<_Title> get _liked => [
    for (var n = 1; n <= 3; n++)
      isFilm ? _Title.film(id + n) : _Title.series(id + n),
  ];

  /// The title's answer to `/<kind>/<id>/videos`: those of the one language
  /// [query] names.
  Map<String, Object?> videos(Map<String, String> query) => {
    'id': id,
    'results': _videosIn({_codeOf(query['language'])}),
  };

  /// Its name and its two texts in [words]: in Hindi every odd title's name
  /// and overview, and every even one's tagline.
  Map<String, Object?> _texts(_Words words) => {
    isFilm ? 'title' : 'name': switch (words) {
      _Words.english => name,
      _Words.hindi when _n.isOdd => _hindiName,
      _ => _originalName,
    },
    'overview': switch (words) {
      _Words.english => _overview,
      _Words.hindi when _n.isOdd =>
        '$_hindiName एक बनाई हुई ${isFilm ? 'फ़िल्म' : 'सीरीज़'} है।',
      _ => '',
    },
    'tagline': switch (words) {
      _Words.english => 'The line of $name.',
      _Words.hindi when _n.isEven => '$_hindiName की पंक्ति।',
      _ => '',
    },
  };

  Map<String, Object?> _filmPage(Set<String> appended) => {
    'budget': _n * 2000000,
    'revenue': _n * 6000000,
    if (appended.contains('credits'))
      'credits': {
        'cast': [
          for (var n = 1; n <= _people; n++)
            {
              ..._castMember(n),
              'character': n % 10 == 0 ? '' : 'Stand-in Role $n',
            },
        ],
        // The director wrote it too, and the screenplay's writer comes after
        // the story's.
        'crew': [
          _hand(1, 'Director', 'Stand-in Director'),
          _hand(2, 'Producer', 'Stand-in Producer'),
          _hand(3, 'Story', 'Stand-in Writer 2'),
          _hand(4, 'Screenplay', 'Stand-in Writer 1'),
          _hand(1, 'Writer', 'Stand-in Director'),
        ],
      },
    if (appended.contains('release_dates'))
      'release_dates': {
        'results': [
          {
            'iso_3166_1': 'GB',
            'release_dates': [_release('', 3)],
          },
          {
            'iso_3166_1': 'US',
            'release_dates': [
              _release('', 1),
              _release('NR', 4),
              _release('PG-13', 3),
            ],
          },
          {
            'iso_3166_1': 'IN',
            'release_dates': [_release('UA 13+', 3)],
          },
        ],
      },
  };

  Map<String, Object?> _seriesPage(Set<String> appended, _Words words) => {
    'status': _n.isOdd ? 'Returning Series' : 'Ended',
    'created_by': [
      for (var n = 1; n <= 2; n++)
        {
          'credit_id': 'creator-$n',
          'id': 700 + n,
          'name': 'Stand-in Creator $n',
          'profile_path': null,
        },
    ],
    'episode_run_time': const <Object?>[],
    'last_episode_to_air': {
      ..._episode(_seasons, _episodes),
      ..._episodeTexts(_episodes, words),
    },
    // What TMDB has of one that hasn't aired: its name and its day.
    'next_episode_to_air': _n.isEven
        ? null
        : {
            ..._episode(_seasons, _episodes + 1),
            ..._episodeTexts(_episodes + 1, words),
            'air_date': _dayToCome,
            'overview': '',
            'runtime': null,
            'still_path': null,
            'vote_average': 0.0,
            'vote_count': 0,
          },
    'seasons': [
      for (var season = 1; season <= _seasons; season++)
        {..._summary(season), ..._seasonTexts(season, words)},
    ],
    if (appended.contains('aggregate_credits'))
      'aggregate_credits': {
        // Each person's smaller part first.
        'cast': [
          for (var n = 1; n <= _people; n++)
            {
              ..._castMember(n),
              'roles': [
                {
                  'character': 'Stand-in Guest $n',
                  'credit_id': 'guest-$n',
                  'episode_count': 1,
                },
                {
                  'character': n % 10 == 0 ? '' : 'Stand-in Role $n',
                  'credit_id': 'role-$n',
                  'episode_count': 5,
                },
              ],
              'total_episode_count': 6,
            },
        ],
        'crew': const <Object?>[],
      },
    if (appended.contains('content_ratings'))
      'content_ratings': {
        'results': [
          for (final (country, rating) in const [
            ('GB', ''),
            ('US', 'TV-14'),
            ('IN', 'UA 16+'),
          ])
            {
              'descriptors': const <Object?>[],
              'iso_3166_1': country,
              'rating': rating,
            },
        ],
      },
  };

  /// A season of the series with title pages: [season]'s answer, its texts and
  /// its episodes' in the language of [query].
  Map<String, Object?> seasonPage(int number, Map<String, String> query) {
    final words = _Words.of(query['language']);
    return {
      ...season(number),
      ..._seasonTexts(number, words),
      'episodes': [
        for (var episode = 1; episode <= _episodes; episode++)
          {..._episode(number, episode), ..._episodeTexts(episode, words)},
      ],
    };
  }

  /// A season's name and overview: numbered, and with no overview, in a
  /// language that has neither.
  Map<String, Object?> _seasonTexts(int season, _Words words) =>
      switch (words) {
        _Words.english => {
          'name': 'Stand-in Season $season',
          'overview': 'Season $season of $name, made up.',
        },
        _Words.hindi => {'name': 'सीज़न $season', 'overview': ''},
        _Words.none => {'name': 'Season $season', 'overview': ''},
      };

  /// An episode's name and overview, which in Hindi every odd one has: the
  /// others are numbered, and have no overview.
  Map<String, Object?> _episodeTexts(int episode, _Words words) =>
      switch (words) {
        _Words.english => {
          'name': 'Stand-in Episode $episode',
          'overview': 'Episode $episode of $name, made up.',
        },
        _Words.hindi when episode.isOdd => {
          'name': 'Stand-in एपिसोड $episode',
          'overview': '$_hindiName का एपिसोड $episode।',
        },
        _Words.hindi => {'name': 'एपिसोड $episode', 'overview': ''},
        _Words.none => {'name': 'Episode $episode', 'overview': ''},
      };

  /// Its videos in [languages], ISO 639-1 codes: English's, the official
  /// trailer last, and in Hindi every odd title's one trailer.
  List<Map<String, Object?>> _videosIn(Set<String> languages) => [
    if (languages.contains('en')) ...[
      _video('clip', 'Clip'),
      _video('teaser', 'Teaser'),
      _video('fan-trailer', 'Trailer', official: false),
      _video('other-site', 'Trailer', site: 'Vimeo'),
      _video('trailer', 'Trailer'),
    ],
    if (languages.contains('hi') && _n.isOdd)
      _video('trailer-hi', 'Trailer', language: 'hi'),
  ];

  /// A video, as `videos.results` lists one, its key the title's own.
  Map<String, Object?> _video(
    String what,
    String type, {
    bool official = true,
    String site = 'YouTube',
    String language = 'en',
  }) => {
    'id': 'video-$_letter$id-$what',
    'iso_3166_1': language == 'hi' ? 'IN' : 'US',
    'iso_639_1': language,
    'key': '$_letter$id-$what',
    'name': 'Stand-in $type',
    'official': official,
    'published_at': '${_dayOf(date)}T12:00:00.000Z',
    'site': site,
    'size': 1080,
    'type': type,
  };
}

/// Person [n] of a cast, but for the part: every seventh has no photo.
Map<String, Object?> _castMember(int n) => {
  'adult': false,
  'gender': 0,
  'id': 500 + n,
  'known_for_department': 'Acting',
  'name': 'Stand-in Actor $n',
  'order': n - 1,
  'original_name': 'Stand-in Actor $n',
  'popularity': 1.0,
  'profile_path': n % 7 == 0 ? null : '/profile/$n.png',
};

/// One of a film's crew.
Map<String, Object?> _hand(int id, String job, String name) => {
  'credit_id': 'crew-$id-$job',
  'department': 'Stand-in Department',
  'id': 600 + id,
  'job': job,
  'name': name,
  'original_name': name,
  'profile_path': null,
};

/// A release of a film in a country, of TMDB's [type]: 3 in cinemas, 1 a
/// premiere, 4 digital.
Map<String, Object?> _release(String certificate, int type) => {
  'certification': certificate,
  'descriptors': const <Object?>[],
  'iso_639_1': '',
  'note': '',
  'release_date': '2010-01-01T00:00:00.000Z',
  'type': type,
};

/// [TmdbStandIn.bareFilm]: a film nobody has filled in, whatever the language,
/// each thing it lacks written as TMDB writes nothing.
Map<String, Object?> _bareFilm(Map<String, String> query) {
  const id = TmdbStandIn.bareFilm;
  const name = 'Stand-in Film $id';
  final appended = _split(query['append_to_response']);
  return {
    'adult': false,
    'backdrop_path': null,
    'budget': 0,
    'genres': const <Object?>[],
    'id': id,
    'imdb_id': null,
    'origin_country': const <Object?>[],
    'original_language': 'en',
    'original_title': name,
    'overview': '',
    'popularity': 0.0,
    'poster_path': null,
    'production_companies': const <Object?>[],
    'production_countries': const <Object?>[],
    'release_date': '',
    'revenue': 0,
    'runtime': 0,
    'status': 'Released',
    'tagline': '',
    'title': name,
    'vote_average': 0.0,
    'vote_count': 0,
    if (appended.contains('external_ids'))
      'external_ids': {'id': id, 'imdb_id': null},
    if (appended.contains('images'))
      'images': const {
        'backdrops': <Object?>[],
        'logos': <Object?>[],
        'posters': <Object?>[],
      },
    if (appended.contains('credits'))
      'credits': const {'cast': <Object?>[], 'crew': <Object?>[]},
    if (appended.contains('videos')) 'videos': const {'results': <Object?>[]},
    if (appended.contains('release_dates'))
      'release_dates': const {'results': <Object?>[]},
  };
}
