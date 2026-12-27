// Pull request 150: which names and pictures of ani.zip's go to an extension's
// episodes that came without, and that those which may be another title's go to none.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show DubStatus, Episode, MultimediaContentType, MultimediaItem;
import 'package:sky_data/sky_data.dart' show AniZipEpisode;
import 'package:skystream/features/title/domain/episode_names.dart';

final _now = DateTime(2026, 12, 28, 12);

/// The day of ani.zip's episode [n], one a week from [from] on.
DateTime _day(int n, {int from = 2021}) =>
    DateTime.utc(from, 4, 3 + 7 * (n - 1));

/// [count] episodes of ani.zip's, begun in the year [from], and a special.
List<AniZipEpisode> _theirs(int count, {int? from = 2021}) => [
  for (var n = 1; n <= count; n++)
    AniZipEpisode(
      number: n,
      nameEnglish: 'Name $n',
      nameRomaji: 'Namae $n',
      imageUrl: 'https://art.test/$n.jpg',
      airDate: from == null ? null : _day(n, from: from),
    ),
  const AniZipEpisode(number: 1, special: true, nameEnglish: 'A special'),
];

Episode _bare(
  int number, {
  int season = 1,
  String? name,
  String? picture,
  DateTime? aired,
  DubStatus dub = DubStatus.none,
  bool isPlace = false,
}) => Episode(
  name: name ?? 'Episode $number',
  url: 'https://site.test/$season/$number/${dub.name}/$name',
  season: season,
  episode: number,
  posterUrl: picture,
  headers: const {'Referer': 'https://site.test/'},
  airedAt: aired,
  dubStatus: dub,
  numberIsPlace: isPlace,
);

List<Episode> _season(int count, {int season = 1, int first = 1}) => [
  for (var n = first; n < first + count; n++) _bare(n, season: season),
];

EpisodeNames _in(
  List<AniZipEpisode> theirs,
  Map<int, List<Episode>> here, {
  String title = 'Hollow Peak',
  int? year,
  DateTime? now,
}) => namesIn(theirs, here: here, title: title, year: year, now: now ?? _now);

/// What the episodes of [season] are called with [names].
List<String> _called(EpisodeNames names, List<Episode> season) => [
  for (final episode in season) names.of(episode).name,
];

List<String> _names(int from, int to) => [
  for (var n = from; n <= to; n++) 'Name $n',
];

List<String> _none(List<Episode> season) => [
  for (final episode in season) episode.name,
];

void main() {
  group('what an episode gets', () {
    test('is a name and a picture, and nothing that it came with is lost', () {
      final aired = DateTime.utc(2021, 4, 3);
      final own = Episode(
        name: 'Episode 1',
        url: 'https://site.test/1',
        season: 1,
        episode: 1,
        description: 'Fog.',
        posterUrl: ' ',
        headers: const {'Referer': 'https://site.test/'},
        rating: 7.1,
        runtime: 24,
        airDate: '2021-04-03',
        airedAt: aired,
        dubStatus: DubStatus.subbed,
        playbackPolicy: 'policy',
      );
      final found = _in(_theirs(1), {
        1: [own],
      }).of(own);
      expect(found.name, 'Name 1');
      expect(found.posterUrl, 'https://art.test/1.jpg');
      expect(
        found.headers,
        isNull,
        reason: "the picture's host isn't the site: it gets nothing of it",
      );
      expect(found.toJson(), {
        ...own.toJson(),
        'name': 'Name 1',
        'posterUrl': 'https://art.test/1.jpg',
        'headers': null,
      });
    });

    test('never takes the place of what it came with', () {
      final season = [
        _bare(1, name: 'Its own'),
        _bare(2, picture: 'https://site.test/2.jpg'),
        _bare(3, name: '3. Its own', picture: 'https://site.test/3.jpg'),
      ];
      final names = _in(_theirs(3), {1: season});
      final [first, second, third] = season.map(names.of).toList();
      expect(
        (first.name, first.posterUrl),
        ('Its own', 'https://art.test/1.jpg'),
      );
      expect(
        (second.name, second.posterUrl),
        ('Name 2', 'https://site.test/2.jpg'),
      );
      expect(second.headers, season[1].headers, reason: 'the picture is its');
      expect(third, same(season[2]));
    });

    test('is the same one at each call, and itself where nothing is found', () {
      final season = _season(3);
      final names = _in(_theirs(2), {1: season}, year: 2021);
      expect(names.of(season.first), same(names.of(season.first)));
      expect(names.of(season.last), same(season.last));
      expect(EpisodeNames.none.of(season.first), same(season.first));
    });

    test('is its romanised name where it has no English one', () {
      final season = _season(1);
      final names = _in(
        const [AniZipEpisode(number: 1, nameRomaji: 'Namae', nameNative: '名前')],
        {1: season},
      );
      expect(_called(names, season), ['Namae']);
      expect(names.of(season.first).headers, isNotNull);
    });
  });

  test('a Sub and a Dub of one number get the same, and rows that only their '
      'names tell apart get none', () {
    final both = [
      _bare(1, dub: DubStatus.subbed),
      _bare(1, dub: DubStatus.dubbed),
    ];
    expect(_called(_in(_theirs(1), {1: both}), both), ['Name 1', 'Name 1']);
    final rows = [_bare(1), _bare(1, name: 'French'), _bare(2)];
    expect(_called(_in(_theirs(2), {1: rows}), rows), [
      'Episode 1',
      'French',
      'Name 2',
    ]);
  });

  test('the Specials get none, nor does an entry without a number', () {
    final specials = [_bare(1, season: 0)], first = _season(1);
    final names = _in(_theirs(1), {0: specials, 1: first});
    expect(_called(names, [...specials, ...first]), ['Episode 1', 'Name 1']);
    final counted = [_bare(1, isPlace: true), _bare(2)];
    expect(_in(_theirs(2), {1: counted}, year: 2021).isEmpty, isTrue);
  });

  group('without any day or year', () {
    test('it has to be as many episodes', () {
      final season = _season(12);
      expect(
        _called(_in(_theirs(12, from: null), {1: season}), season),
        _names(1, 12),
      );
      for (final count in [11, 13, 24]) {
        final other = _season(count);
        expect(
          _called(_in(_theirs(12, from: 2015), {1: other}), other),
          _none(other),
          reason: '$count',
        );
      }
    });

    test('a show in seasons is counted through', () {
      final one = _season(12), two = _season(10, season: 2);
      final names = _in(_theirs(22), {1: one, 2: two});
      expect(_called(names, one), _names(1, 12));
      expect(_called(names, two), _names(13, 22));
    });

    test('a title that names a later season may have come with the id of the '
        'first', () {
      final season = _season(12);
      for (final title in ['Hollow Peak Season 2', 'Hollow Peak 2nd Season']) {
        expect(
          _in(_theirs(12), {1: season}, title: title).isEmpty,
          isTrue,
          reason: title,
        );
        expect(
          _called(
            _in(_theirs(12), {1: season}, title: title, year: 2021),
            season,
          ),
          _names(1, 12),
          reason: '$title, whose year is that of the id',
        );
      }
    });
  });

  group('by its year', () {
    test('another one is another title, however many episodes it has', () {
      final season = _season(12);
      expect(_in(_theirs(12), {1: season}, year: 2023).isEmpty, isTrue);
    });

    test('the same one names a season that a site has some of', () {
      final season = [_bare(1), _bare(2), _bare(5)];
      final names = _in(_theirs(12), {1: season}, year: 2021);
      expect(_called(names, season), ['Name 1', 'Name 2', 'Name 5']);
    });

    test('and the first of several, and no other', () {
      final one = _season(12), two = _season(12, season: 2);
      final names = _in(_theirs(12), {1: one, 2: two}, year: 2021);
      expect(_called(names, one), _names(1, 12));
      expect(_called(names, two), _none(two));
    });

    test('and what ani.zip has so far of a show that a site is ahead of', () {
      final season = _season(14);
      final names = _in(_theirs(12), {1: season}, year: 2021);
      expect(_called(names, season), [
        ..._names(1, 12),
        'Episode 13',
        'Episode 14',
      ]);
    });

    test('but not one that is numbered on from an earlier title', () {
      final season = _season(12, first: 13);
      expect(_in(_theirs(24), {1: season}, year: 2021).isEmpty, isTrue);
    });
  });

  group('by its days', () {
    List<Episode> aired(int count, {int from = 1, int year = 2021}) => [
      for (var n = 1; n <= count; n++)
        _bare(n, aired: _day(from + n - 1, from: year)),
    ];

    test('they say it alone, whatever the year and the count are', () {
      final second = aired(12, from: 13);
      expect(
        _called(_in(_theirs(24), {1: second}, year: 2019), second),
        _names(13, 24),
      );
    });

    test('and others say that it is another', () {
      final other = aired(12, year: 2018);
      expect(_in(_theirs(12), {1: other}, year: 2021).isEmpty, isTrue);
    });
  });

  test('what is still to come counts only where a site lists it too', () {
    // The fourth is out, and the other eight aren't.
    final now = DateTime(2021, 4, 25);
    for (final count in [4, 12]) {
      final season = _season(count);
      expect(
        _called(_in(_theirs(12), {1: season}, now: now), season),
        _names(1, count),
        reason: '$count',
      );
    }
    expect(_in(_theirs(12), {1: _season(8)}, now: now).isEmpty, isTrue);
  });

  test('a title goes on with them, but for the episodes that stay', () {
    final season = _season(2);
    final names = _in(_theirs(2), {1: season});
    final item = MultimediaItem(
      title: 'Hollow Peak',
      url: 'https://site.test/title',
      posterUrl: '',
      contentType: MultimediaContentType.anime,
      tmdbId: 7,
      episodes: season,
    );
    final named = names.on(item, stay: (episode) => episode.episode == 1);
    expect(named.episodes!.first, same(season.first));
    expect(named.episodes!.last, same(names.of(season.last)));
    expect(named.toJson(), {
      ...item.toJson(),
      'episodes': [for (final it in named.episodes!) it.toJson()],
    });
  });
}
