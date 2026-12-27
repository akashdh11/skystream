// Plan 5A (Task 5A-1b): the page of a title finds what v2 saved of it, because
// both have one id (`downloadKeyOf`). The kinds of title are those of the
// research on v2's library (docs/superpowers/redesign/phase-5/research/
// 5-v2-library.md, §3.5).
//
// v2's side is the JSON it kept, read as the importer reads it. The page's is
// made by what makes the items of today's pages. What an id looks like is
// tested in title_downloads_test.dart.
//
// Every name, number and address is made up.
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaItem, TmdbKind, downloadKeyOf;
import 'package:sky_data/sky_data.dart'
    show
        AniListDetails,
        AniListTitleLanguage,
        AppDatabase,
        DownloadRecord,
        DownloadRecordStore,
        TmdbEpisode,
        TmdbSeasonDetails,
        TmdbTitleDetails,
        downloadRowFor;
import 'package:sky_extensions/sky_extensions.dart'
    show finishCloudStreamDetails, parseCloudStreamDetails, parseStremioMeta;
import 'package:skystream/common/extensions/metadata_titles.dart'
    show aniListItemOf, tmdbEpisodesOf, tmdbItemOf;

typedef _Json = Map<String, Object?>;

/// A download as v2 kept it, and what its page asks for today.
typedef _Download = ({
  _Json title,
  _Json? episode,
  MultimediaItem page,
  Episode? entry,
});

/// A title as v2 kept it with a download, and as a plugin gives it.
_Json _title(
  String title,
  String url,
  String type, {
  List<_Json>? episodes,
  int? tmdbId,
  String? source,
}) => {
  'title': title,
  'url': url,
  'posterUrl': '',
  'type': type,
  'episodes': episodes,
  'tmdbId': tmdbId,
  'source': source,
};

/// An episode as v2 kept it, and as a plugin gives it.
_Json _episode(
  String name,
  String url,
  int season,
  int number, [
  String dub = 'none',
]) => {
  'name': name,
  'url': url,
  'season': season,
  'episode': number,
  'dubStatus': dub,
};

/// The page of the CloudStream title at [url], whose extension gives [answer].
MultimediaItem _cloudStreamPage(String url, _Json answer) =>
    finishCloudStreamDetails(
      parseCloudStreamDetails(answer),
      url: url,
      packageName: 'cs3:0123456789/SamplePlugin/Sample Toons',
      providerName: 'Sample Toons',
    );

/// The page of the title [id] of an add-on.
MultimediaItem _addonPage(String id, String type, List<_Json> videos) =>
    parseStremioMeta({
      'meta': {'id': id, 'type': type, 'name': 'Sample', 'videos': videos},
    })!.toMultimediaItem();

/// The page of a title of TMDB, and an entry of a show's.
MultimediaItem _tmdbPage(TmdbKind kind, int id) =>
    tmdbItemOf(TmdbTitleDetails(kind: kind, id: id, title: 'Sample'));
Episode _tmdbEntry(int show, int season, int number) => tmdbEpisodesOf(
  TmdbSeasonDetails(
    tvId: show,
    number: season,
    episodes: [TmdbEpisode(season: season, number: number, name: 'Renamed')],
  ),
).single;

void main() {
  late DownloadRecordStore store;

  setUp(() {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    store = DownloadRecordStore(db);
  });

  /// Saves what v2 kept of a download, and gives its record.
  Future<DownloadRecord> import(
    String taskId,
    _Json title, [
    _Json? episode,
  ]) async {
    final record = DownloadRecord.of(
      taskId: taskId,
      item: MultimediaItem.fromJson(title),
      episode: episode == null ? null : Episode.fromJson(episode),
      createdAtMs: 0,
    );
    await store.save(record);
    return record;
  }

  /// The task id of the download that [page] finds for its [entry].
  Future<String?> found(MultimediaItem page, [Episode? entry]) async {
    final key = downloadKeyOf(page, entry);
    final rows = await store.rowsOf(key.title);
    return downloadRowFor(rows, key, entry)?.taskId;
  }

  /// Saves each of [downloads] as v2 kept it, and checks that its page finds
  /// it, by its id.
  Future<void> expectFound(Map<String, _Download> downloads) async {
    for (final MapEntry(key: name, value: it) in downloads.entries) {
      final record = await import(name, it.title, it.episode);
      expect(record.key, downloadKeyOf(it.page, it.entry), reason: name);
    }
    for (final MapEntry(key: name, value: it) in downloads.entries) {
      expect(await found(it.page, it.entry), name);
    }
  }

  test("a plugin's film, whatever it is called, and whether or not it had an "
      'entry then and has one now', () async {
    const films = 'https://films.example/film';
    MultimediaItem page(int id, [List<_Json>? episodes]) =>
        MultimediaItem.fromJson(
          _title('Sample', '$films/$id', 'movie', episodes: episodes),
        );
    final entry = _episode('Sample Film', '$films/42/watch', 1, 1);
    // Its address is another one at each load.
    final now = page(42, [_episode('Sample Film', '$films/42/again', 1, 1)]);
    await expectFound({
      'with its entry': (
        title: _title(
          'Sample Film',
          '$films/42',
          'movie',
          episodes: [entry],
          tmdbId: 900042,
        ),
        episode: entry,
        page: now,
        entry: now.episodes!.single,
      ),
      for (final (index, name) in [
        'Sample Film',
        'नमूना फ़िल्म',
        '見本',
        'Tom &amp; Jane',
        'a' * 300,
      ].indexed)
        name: (
          title: _title(name, '$films/$index', 'movie'),
          episode: null,
          page: page(index),
          entry: null,
        ),
    });
    expect(await found(now), 'with its entry');
    expect(await found(page(42)), 'with its entry');
    final listed = page(0, [entry]);
    expect(await found(listed, listed.episodes!.single), 'Sample Film');
  });

  test(
    "a plugin's episode, also where another season has its number, and one "
    'of two that v2 gave one file, since their names have no Latin letters',
    () async {
      const show = 'https://series.example/show/7';
      final hindi = _episode('हिंदी', '$show/1/hi', 1, 1);
      final tamil = _episode('தமிழ்', '$show/1/ta', 1, 1);
      final start = _episode('The Start', '$show/s2e1', 2, 1);
      final end = _episode('The End', '$show/s3e1', 3, 1);
      final title = _title(
        'Sample Show',
        show,
        'series',
        episodes: [hindi, tamil, start, end],
      );
      final page = MultimediaItem.fromJson({
        ...title,
        'episodes': [
          hindi,
          tamil,
          _episode('Renamed', '$show/moved', 2, 1),
          end,
        ],
      });
      await expectFound({
        for (final (index, episode) in [hindi, tamil, start, end].indexed)
          '${episode['name']}': (
            title: title,
            episode: episode,
            page: page,
            entry: page.episodes![index],
          ),
      });
    },
  );

  test(
    "a CloudStream title's: the dub and the sub are two downloads, though v2 "
    'gave them one file',
    () async {
      const anime = 'https://anime.example/a/3';
      const film = 'https://anime.example/f/4';
      const data = 'cs3data:eyJpZCI6M30=';
      final episodes = [
        for (final dub in ['subbed', 'dubbed'])
          _episode('Episode 1', data, 1, 1, dub),
      ];
      final page = _cloudStreamPage(anime, {
        'name': '見本',
        'type': 'Anime',
        'episodes': [
          for (final dub in ['Subbed', 'Dubbed'])
            {'data': '{"id":3}', 'episode': 1, 'dub': dub},
        ],
      });
      final filmPage = _cloudStreamPage(film, {
        'name': 'Tom & Jane',
        'type': 'Movie',
        'dataUrl': 'another at each load',
      });
      final entry = _episode('Tom &amp; Jane', data, 1, 1);
      await expectFound({
        for (final (index, name) in ['sub', 'dub'].indexed)
          name: (
            title: _title('見本', anime, 'anime', episodes: episodes),
            episode: episodes[index],
            page: page,
            entry: page.episodes![index],
          ),
        'film': (
          title: _title('Tom &amp; Jane', film, 'movie', episodes: [entry]),
          episode: entry,
          page: filmPage,
          entry: filmPage.episodes!.single,
        ),
      });
    },
  );

  test("an add-on's, also from v2.8, which saved its shows without a list, and "
      'its film with its first video', () async {
    const saga = 'tt9900001';
    const tale = 'tt9900002';
    final pilot = _episode('Pilot', '$saga:1:1', 1, 1);
    final page = _addonPage(saga, 'series', [
      for (final number in [1, 2])
        {
          'id': '$saga:1:$number',
          'title': 'Renamed',
          'season': 1,
          'episode': number,
        },
    ]);
    await expectFound({
      'first': (
        title: _title(
          'Sample Saga',
          saga,
          'series',
          episodes: [pilot],
          source: 'addon',
        ),
        episode: pilot,
        page: page,
        entry: page.episodes!.first,
      ),
      'second': (
        title: _title('Sample Saga', saga, 'series', source: 'addon'),
        episode: _episode('Second', '$saga:1:2', 1, 2),
        page: page,
        entry: page.episodes!.last,
      ),
      'film': (
        title: _title('Sample Tale', tale, 'movie', source: 'addon'),
        episode: _episode('Sample Tale', tale, 0, 0),
        page: _addonPage(tale, 'movie', [
          {'id': tale, 'title': 'Sample Tale'},
        ]),
        entry: null,
      ),
    });
  });

  test("a TMDB page's, which v2 kept without an address: a film and a show of "
      'one number are two titles', () async {
    const id = 900010;
    await expectFound({
      'film': (
        title: _title('Sample Movie', '', 'movie', tmdbId: id),
        episode: null,
        page: _tmdbPage(TmdbKind.movie, id),
        entry: null,
      ),
      'episode': (
        title: _title('Sample Series', '', 'series', tmdbId: id),
        episode: _episode('Pilot', '', 1, 1),
        page: _tmdbPage(TmdbKind.tv, id),
        entry: _tmdbEntry(id, 1, 1),
      ),
    });
  });

  test('an entry of a CloudStream list without numbers, which v2 counted, by '
      'its address: by its number it would be the newest one', () async {
    const league = 'https://league.example/l/5';
    final sunday = _episode('Full match', 'cs3data:c3VuZGF5', 1, 1);
    await import(
      'sunday',
      _title('Sample League', league, 'series', episodes: [sunday]),
      sunday,
    );
    final page = _cloudStreamPage(league, {
      'name': 'Sample League',
      'type': 'TvSeries',
      'episodes': [
        for (final day in ['monday', 'sunday'])
          {'data': day, 'name': 'Full match'},
      ],
    });
    expect(
      [for (final entry in page.episodes!) await found(page, entry)],
      [null, 'sunday'],
    );
  });

  group('no page finds', () {
    /// What v2 kept of the AniList title [name]: always season 1, and in
    /// [tmdbId] TMDB's number, or AniList's when nobody knew that.
    Future<DownloadRecord> aniList(
      String name, {
      required int tmdbId,
      bool isFilm = false,
    }) => import(
      name,
      _title(
        name,
        '',
        isFilm ? 'movie' : 'series',
        tmdbId: tmdbId,
        source: 'anilist',
      ),
      isFilm ? null : _episode('Episode 5', '', 1, 5),
    );

    test('two seasons of one AniList show, which are two downloads: v2 counted '
        "both as the first, and both have the show's TMDB number", () async {
      const show = 900020;
      final first = await aniList('Sample Show', tmdbId: show);
      final second = await aniList('Sample Show Season 2', tmdbId: show);
      expect(first.key, isNot(second.key));
      for (final season in [1, 2]) {
        final entry = _tmdbEntry(show, season, 5);
        expect(await found(_tmdbPage(TmdbKind.tv, show), entry), isNull);
      }
    });

    test('an AniList title by its number, which another title has on TMDB, or '
        "on AniList's own page", () async {
      const id = 101;
      await aniList('Sample Anime', tmdbId: id);
      await aniList('Sample Anime Film', tmdbId: id, isFilm: true);
      final entry = _tmdbEntry(id, 1, 5);
      expect(await found(_tmdbPage(TmdbKind.tv, id), entry), isNull);
      expect(await found(_tmdbPage(TmdbKind.movie, id)), isNull);
      final page = aniListItemOf(
        const AniListDetails(id: id, titleEnglish: 'Sample Anime'),
        AniListTitleLanguage.english,
      );
      expect(await found(page, entry), isNull);
    });
  });
}
