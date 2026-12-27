// What an add-on's `tv` and `channel` titles are (plan 6G, 6G-5b): live, or a
// list of episodes, by what their videos say. Everything is read from the
// add-on's own JSON, as the app reads it, and seen on the item the app makes
// of it. Every id and name is made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaContentType, MultimediaItem;
import 'package:sky_extensions/sky_extensions.dart';

/// A video of an add-on's, with what it says beside its id and title.
Map<String, Object?> _video(
  String id, {
  Object? season,
  Object? episode,
  Object? start,
  Object? end,
}) => {
  'id': id,
  'title': 'Title of $id',
  'season': ?season,
  'episode': ?episode,
  'startTime': ?start,
  'endTime': ?end,
};

/// One hour of a day's programmes, as the protocol writes its times.
Map<String, Object?> _programme(
  String id,
  int hour, {
  Object? season,
  Object? episode,
}) => _video(
  id,
  season: season,
  episode: episode,
  start: '2026-12-23T${'$hour'.padLeft(2, '0')}:00:00.000Z',
  end: '2026-12-23T${'${hour + 1}'.padLeft(2, '0')}:00:00.000Z',
);

/// The details an add-on answers for a title of [type].
StremioMeta _details(
  String type, {
  List<Map<String, Object?>>? videos,
  Object? hints,
  Map<String, Object?> more = const {},
}) => parseStremioMeta({
  'meta': {
    'id': 'rig:one',
    'type': type,
    'name': 'Rig One',
    'videos': ?videos,
    'behaviorHints': ?hints,
    ...more,
  },
})!;

MultimediaItem _item(
  String type, {
  List<Map<String, Object?>>? videos,
  Object? hints,
}) => _details(type, videos: videos, hints: hints).toMultimediaItem();

/// Each entry of [item]'s list as (id, season, episode), or null for none.
List<(String, int, int)>? _listOf(MultimediaItem item) =>
    item.episodes?.map((e) => (e.url, e.season, e.episode)).toList();

/// What v2 had each entry of [item]'s list as, where that was another season or
/// number: (season, number), else nulls.
List<(int?, int?)> _inV2(MultimediaItem item) => [
  for (final e in item.episodes!)
    e.v2Number == null ? (null, null) : (e.v2Season ?? e.season, e.v2Number),
];

const _live = MultimediaContentType.livestream;
const _series = MultimediaContentType.series;
const _movie = MultimediaContentType.movie;

/// What a title is, and its list.
typedef _Is = (MultimediaContentType, List<(String, int, int)>?);

const _Is _isLive = (_live, null);
const _Is _isFilm = (_movie, null);

void main() {
  group('a tv title', () {
    test('with no entry is live', () {
      for (final videos in [null, <Map<String, Object?>>[]]) {
        final item = _item('tv', videos: videos);
        expect((item.contentType, _listOf(item)), _isLive);
        expect((item.url, item.addonType), ('rig:one', 'tv'));
      }
    });

    test('with a single entry without a number is live', () {
      final item = _item('tv', videos: [_video('hd')]);
      expect((item.contentType, _listOf(item)), _isLive);
      // Nor is a 0 a number.
      final zeros = _item(
        'tv',
        videos: [_video('hd', season: 0, episode: '0')],
      );
      expect((zeros.contentType, _listOf(zeros)), _isLive);
    });

    test('with a single entry with a number is a show with its first '
        'episode', () {
      // One that names no season is in season 1, as a `series` has it.
      for (final (season, episode, seasonOfItem) in [
        (1, 1, 1),
        (null, 1, 1),
        (1, null, 1),
        (0, 1, 0),
      ]) {
        final item = _item(
          'tv',
          videos: [_video('e1', season: season, episode: episode)],
        );
        expect(item.contentType, _series);
        expect(_listOf(item), [('e1', seasonOfItem, episode ?? 0)]);
      }
    });

    test('with two entries and with twenty, none with a number, is a show: '
        "the whole list, in the add-on's order", () {
      for (final count in [2, 20]) {
        final ids = [for (var i = count; i > 0; i--) 'part$i'];
        final item = _item('tv', videos: [for (final id in ids) _video(id)]);
        expect(item.contentType, _series, reason: '$count');
        expect(_listOf(item), [for (final id in ids) (id, 0, 0)]);
      }
      // A number below 0 is none, and moves nothing.
      final odd = _item('tv', videos: [_video('b'), _video('a', season: -1)]);
      expect(_listOf(odd), [('b', 0, 0), ('a', 0, 0)]);
    });

    test('with two entries that are a programme guide is live', () {
      final guide = [_programme('news', 9), _programme('film', 10)];
      final item = _item('tv', videos: guide);
      expect((item.contentType, _listOf(item)), _isLive);
    });

    test('with two entries and isLive is live', () {
      final item = _item(
        'tv',
        videos: [_video('hd'), _video('sd')],
        hints: {'isLive': true},
      );
      expect((item.contentType, _listOf(item)), _isLive);
    });
  });

  test("a channel's videos keep the add-on's order, and none has a number", () {
    final item = _item(
      'channel',
      videos: [
        _video('newest', season: 2026, episode: 12),
        _video('middle'),
        _video('oldest', season: 1, episode: 3),
        _video('loose', episode: 5),
      ],
    );
    expect(item.contentType, _series);
    expect(_listOf(item), [
      ('newest', 0, 0),
      ('middle', 0, 0),
      ('oldest', 0, 0),
      ('loose', 0, 0),
    ]);
    expect(item.episodes!.first.name, 'Title of newest');
    // v2 filed a person's marks under what each says.
    expect(_inV2(item), [(2026, 12), (null, null), (1, 3), (0, 5)]);
  });

  test('v2 had what names no season in season 0, and everything else where it '
      'is', () {
    for (final type in ['series', 'tv']) {
      final one = _item(
        type,
        videos: [_video('a', episode: 1), _video('b', episode: 2)],
      );
      expect(_listOf(one), [('a', 1, 1), ('b', 1, 2)], reason: type);
      expect(_inV2(one), [(0, 1), (0, 2)], reason: type);

      final named = _item(
        type,
        videos: [
          _video('special', episode: 1),
          _video('a', season: 1, episode: 1),
        ],
      );
      expect(_listOf(named), [('special', 0, 1), ('a', 1, 1)], reason: type);
      expect(_inV2(named), [(null, null), (null, null)], reason: type);
    }
  });

  // Each list is out of order on purpose: `b` comes before `a`.
  final lists = <String, List<Map<String, Object?>>>{
    'none': [],
    'by season': [_video('b', season: 2), _video('a', season: 1)],
    'by episode': [_video('b', episode: 2), _video('a', episode: 1)],
    'by both': [
      _video('b', season: 1, episode: 2),
      _video('a', season: 1, episode: 1),
    ],
    'unnumbered': [_video('b'), _video('a')],
    'broadcasts': [_programme('b', 10), _programme('a', 9)],
    'broadcasts with numbers': [
      _programme('b', 10, season: 1, episode: 2),
      _programme('a', 9, season: 1, episode: 1),
    ],
    'a mix': [
      _programme('p', 9, season: 1, episode: 1),
      _video('a', season: 1, episode: 1),
      _video('b'),
    ],
  };

  const tv = <String, _Is>{
    'none': _isLive,
    'by season': (_series, [('a', 1, 0), ('b', 2, 0)]),
    'by episode': (_series, [('a', 1, 1), ('b', 1, 2)]),
    'by both': (_series, [('a', 1, 1), ('b', 1, 2)]),
    'unnumbered': (_series, [('b', 0, 0), ('a', 0, 0)]),
    'broadcasts': _isLive,
    'broadcasts with numbers': _isLive,
    'a mix': (_series, [('b', 0, 0), ('a', 1, 1)]),
  };
  const channel = <String, _Is>{
    'none': _isLive,
    'by season': (_series, [('b', 0, 0), ('a', 0, 0)]),
    'by episode': (_series, [('b', 0, 0), ('a', 0, 0)]),
    'by both': (_series, [('b', 0, 0), ('a', 0, 0)]),
    'unnumbered': (_series, [('b', 0, 0), ('a', 0, 0)]),
    'broadcasts': _isLive,
    'broadcasts with numbers': _isLive,
    'a mix': (_series, [('a', 0, 0), ('b', 0, 0)]),
  };
  // These two as they were: a list with times, or under a guide's flag, which
  // Stremio's own catalog sets on every series, stays whole.
  const show = <String, _Is>{
    'none': (_series, []),
    'by season': (_series, [('a', 1, 0), ('b', 2, 0)]),
    'by episode': (_series, [('a', 1, 1), ('b', 1, 2)]),
    'by both': (_series, [('a', 1, 1), ('b', 1, 2)]),
    'unnumbered': (_series, [('b', 1, 0), ('a', 1, 0)]),
    'broadcasts': (_series, [('b', 1, 0), ('a', 1, 0)]),
    'broadcasts with numbers': (_series, [('a', 1, 1), ('b', 1, 2)]),
    'a mix': (_series, [('b', 0, 0), ('p', 1, 1), ('a', 1, 1)]),
  };
  const film = <String, _Is>{
    'none': _isFilm,
    'by season': _isFilm,
    'by episode': _isFilm,
    'by both': (_series, [('a', 1, 1), ('b', 1, 2)]),
    'unnumbered': _isFilm,
    'broadcasts': _isFilm,
    'broadcasts with numbers': (_series, [('a', 1, 1), ('b', 1, 2)]),
    'a mix': (_series, [('b', 0, 0), ('p', 1, 1), ('a', 1, 1)]),
  };
  const types = {
    'tv': tv,
    'TV': tv,
    'channel': channel,
    'Channel': channel,
    'series': show,
    'Series': show,
    'show': show,
    'movie': film,
    'other': film,
    'anime': film,
  };

  void expectItem(String type, String list, Object? hints, _Is expected) {
    final item = _item(type, videos: lists[list], hints: hints);
    final reason = '$type, $list, $hints';
    expect(item.contentType, expected.$1, reason: reason);
    expect(_listOf(item), expected.$2, reason: reason);
    expect(item.addonType, type.toLowerCase(), reason: reason);
  }

  for (final MapEntry(key: type, value: byList) in types.entries) {
    test('$type, by what its videos are and by the two flags', () {
      final onAir = const {'tv', 'channel'}.contains(type.toLowerCase());
      for (final list in lists.keys) {
        final said = byList[list]!;
        expectItem(type, list, null, said);
        expectItem(type, list, {
          'hasScheduledVideos': true,
        }, onAir ? _isLive : said);
        // No show loses its episodes to a flag that doesn't belong there.
        final hasList = said.$2?.isNotEmpty ?? false;
        expectItem(type, list, {
          'isLive': true,
        }, onAir || !hasList ? _isLive : said);
      }
    });
  }

  test('a tv show with specials beside its episodes keeps both apart', () {
    final item = _item(
      'tv',
      videos: [
        _video('e2', season: 1, episode: 2),
        _video('special', episode: 1),
        _video('trailer'),
      ],
    );
    expect(_listOf(item), [('trailer', 0, 0), ('special', 0, 1), ('e2', 1, 2)]);
  });

  test('an entry without a number stays without one beside season 1', () {
    final item = _item(
      'tv',
      videos: [_video('trailer'), _video('e1', episode: 1)],
    );
    expect(_listOf(item), [('trailer', 0, 0), ('e1', 1, 1)]);
  });

  test('a flag that is no true or false says nothing', () {
    for (final wrong in [
      'true',
      1,
      'yes',
      <Object?>[true],
      null,
    ]) {
      for (final flag in ['isLive', 'hasScheduledVideos']) {
        expectItem('tv', 'by both', {flag: wrong}, tv['by both']!);
        expectItem('channel', 'by both', {flag: wrong}, channel['by both']!);
      }
    }
    for (final hints in [
      'isLive',
      7,
      <Object?>['isLive'],
    ]) {
      expectItem('tv', 'by both', hints, tv['by both']!);
    }
    expectItem('tv', 'none', {'isLive': false}, _isLive);
  });

  test('times that can not be read, or that end before they start, make no '
      'broadcast', () {
    const at = '2026-12-23T10:00:00.000Z';
    for (final (start, end) in [
      (at, null),
      (null, at),
      (at, at),
      (at, '2026-12-23T09:00:00.000Z'),
      (at, 'in an hour'),
      ('soon', at),
      (at, 1798100000),
      (1798000000, 1798100000),
      (at, {'at': at}),
      ('', ''),
    ]) {
      final item = _item(
        'tv',
        videos: [
          _video('b', start: start, end: end),
          _video('a', start: start, end: end),
        ],
      );
      expect(item.contentType, _series, reason: '$start to $end');
      expect(_listOf(item), [('b', 0, 0), ('a', 0, 0)]);
    }
    // With a zone of its own, the end is an hour after the start.
    final zoned = _item(
      'tv',
      videos: [
        for (final id in ['b', 'a'])
          _video(id, start: at, end: '2026-12-23T16:30:00+05:30'),
      ],
    );
    expect(zoned.contentType, _live);
  });

  test("a preview's item is what its type says, in capitals too", () {
    const types = {
      'tv': _live,
      'TV': _live,
      'channel': _live,
      'Channel': _live,
      'series': _series,
      'show': _series,
      'Show': _series,
      'anime': MultimediaContentType.anime,
      'movie': _movie,
      'other': _movie,
      'collection': _movie,
    };
    for (final MapEntry(key: type, value: expected) in types.entries) {
      final item = StremioMetaPreview(
        id: 'rig:one',
        type: type,
        name: 'Rig One',
      ).toMultimediaItem();
      expect(item.contentType, expected, reason: type);
      expect(item.episodes, isNull);
      expect(item.addonType, type.toLowerCase());
    }
  });

  // The trackers are told of whatever has one of these ids.
  test('the item of a live title and of a channel has no IMDb and no TMDB id, '
      'a show its own', () {
    const ids = {'imdb_id': 'tt7000001', 'moviedb_id': 7001};
    (String?, int?) idsOf(
      String type, {
      List<Map<String, Object?>> videos = const [],
      Object? hints,
      Map<String, Object?> more = ids,
    }) {
      final item = _details(
        type,
        videos: videos,
        hints: hints,
        more: more,
      ).toMultimediaItem();
      return (item.imdbId, item.tmdbId);
    }

    final two = lists['unnumbered']!;
    expect(idsOf('tv'), (null, null));
    expect(idsOf('channel'), (null, null));
    expect(idsOf('channel', videos: two), (null, null));
    expect(idsOf('Channel', videos: two), (null, null));
    expect(idsOf('movie', hints: {'isLive': true}), (null, null));
    // An id that is the title's own address is no other.
    expect(idsOf('channel', videos: two, more: {'id': 'tt7000001'}), (
      null,
      null,
    ));

    expect(idsOf('tv', videos: two), ('tt7000001', 7001));
    expect(idsOf('series', videos: two), ('tt7000001', 7001));
    expect(idsOf('movie'), ('tt7000001', 7001));

    String? previewed(String type) => StremioMetaPreview(
      id: 'tt7000001',
      type: type,
      name: 'Rig One',
    ).toMultimediaItem().imdbId;
    expect(previewed('tv'), isNull);
    expect(previewed('Channel'), isNull);
    expect(previewed('series'), 'tt7000001');
    expect(previewed('movie'), 'tt7000001');
  });

  test('an entry keeps what it says beside its number', () {
    final item = _item(
      'channel',
      videos: [
        {
          'id': 'clip',
          'title': 'A Clip',
          'season': 3,
          'episode': 4,
          'released': '2026-12-01T00:00:00.000Z',
          'thumbnail': 'https://img.test/clip.jpg',
          'overview': 'What it is.',
        },
      ],
    );
    final Episode clip = item.episodes!.single;
    expect((clip.name, clip.url), ('A Clip', 'clip'));
    expect((clip.season, clip.episode), (0, 0));
    expect(clip.posterUrl, 'https://img.test/clip.jpg');
    expect(clip.description, 'What it is.');
    expect(clip.airDate, isNotNull);
  });
}
