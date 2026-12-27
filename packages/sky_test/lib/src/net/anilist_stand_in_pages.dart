part of 'anilist_stand_in.dart';

// What the page of an anime that isn't linked to TMDB shows, which the stand-in
// serves when it is started with `titlePages` (plan 4D, Task 4D-1;
// [AniListStandIn]'s doc, "With titlePages"). Each figure follows from the
// title's id, as the catalogue's do.

/// How many characters a title has: as many as the client's query asks.
const _characters = 30;

extension on _Anime {
  /// How many of its episodes have aired: all of one that ended, half of one
  /// on the air, and none of one to come.
  int get _aired => switch (status) {
    'FINISHED' => _episodes,
    'RELEASING' => _episodes ~/ 2,
    _ => 0,
  };

  /// When [episode] airs: at 15:00 UTC, a week after the one before it. The
  /// weeks are counted from its start date, and moved until what has aired has
  /// done so by [now], and what comes next has not.
  DateTime _airs(int episode, DateTime now) {
    const week = Duration(days: 7);
    final start = DateTime.utc(seasonYear, _month, _day, 15);
    final weeks = (now.difference(start).inMicroseconds / week.inMicroseconds)
        .floor();
    final last = switch (status) {
      'FINISHED' => math.min(weeks, _episodes - 1),
      'RELEASING' => weeks,
      _ => math.max(weeks, -1),
    };
    return start.add(week * (last - _aired + episode));
  }

  /// The title as `Details` gives it with title pages: its details and what
  /// its page shows on the day [now], its art under [base].
  Map<String, Object?> page(String base, DateTime now) {
    final last = _airs(_episodes, now);
    final ended = status == 'FINISHED';
    return {
      ...details(base),
      'endDate': {
        'year': ended ? last.year : null,
        'month': ended ? last.month : null,
        'day': ended ? last.day : null,
      },
      'nextAiringEpisode': ended
          ? null
          : {
              'airingAt': _airs(_aired + 1, now).millisecondsSinceEpoch ~/ 1000,
              'episode': _aired + 1,
            },
      'countryOfOrigin': const ['TW', 'JP', 'KR', 'CN'][id % 4],
      'studios': {
        'nodes': [
          {'name': 'Stand-in Studio ${1 + (id - 1) % 3}'},
        ],
      },
      'trailer': {'id': 'stand-in-$id', 'site': 'youtube'},
      'characters': {
        'edges': [
          for (var n = 1; n <= _characters; n++)
            {
              'role': n <= 2
                  ? 'MAIN'
                  : n <= 10
                  ? 'SUPPORTING'
                  : 'BACKGROUND',
              'node': {
                'name': {'full': 'Stand-in Character $n'},
                'image': n % 5 == 0
                    ? null
                    : {'large': '${base}character/$n.png'},
              },
              'voiceActors': [
                if (n % 7 != 0)
                  {
                    'name': {'full': 'Stand-in Voice $n'},
                    'image': {'large': '${base}voice/$n.png'},
                  },
              ],
            },
        ],
      },
      // AniList promises no order.
      'streamingEpisodes': [
        for (var n = _aired; n >= 1; n--)
          {
            'title': 'Episode $n - Stand-in Episode $n',
            'thumbnail': '${base}streaming/$id-$n.png',
          },
      ],
    };
  }

  /// The `episodes` of ani.zip's answer for the title with title pages: those
  /// that have aired by [now], and a special once one has.
  Map<String, Object?> episodes(String base, DateTime now) => {
    for (var n = 1; n <= _aired; n++) '$n': _aniZipEpisode(base, n, now),
    if (_aired > 0)
      'S1': {
        ..._aniZipEpisode(base, 1, now),
        'title': const {'en': 'Stand-in Special 1', 'ja': 'テスト特別編1'},
        'image': '${base}episode/$id-S1.jpg',
        'overview': 'A special of ${english ?? romaji}, made up.',
      },
  };

  /// An episode as ani.zip gives it. Every third has no English name, and its
  /// text under `summary`.
  Map<String, Object?> _aniZipEpisode(String base, int n, DateTime now) {
    final day = _airs(n, now).toIso8601String().substring(0, 10);
    final title = english ?? romaji;
    return {
      'title': {
        if (n % 3 != 0) 'en': 'Stand-in Episode $n',
        'x-jat': 'Sutandoin wa $n',
        'ja': 'テスト話$n',
      },
      'image': '${base}episode/$id-$n.jpg',
      if (n % 3 == 0)
        'summary': 'Episode $n of $title, in short.'
      else
        'overview': 'Episode $n of $title, made up.',
      'rating': '7.50',
      'airDate': day,
      'airDateUtc': '${day}T15:00:00Z',
      'runtime': _duration,
      'length': _duration,
    };
  }
}
