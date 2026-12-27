// Plan 5A (Task 5A-3; 5A-R14), line by line: what the player is opened with for
// a saved film or episode. "The title's page" here is what it hands over, by
// `SourcesRequest.videoUrl` and `metadata_titles.dart`.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        DownloadPhase,
        DubStatus,
        Episode,
        MultimediaContentType,
        MultimediaItem,
        PlayerLaunch,
        SubtitleFile,
        TmdbKind,
        downloadKeyOf,
        tmdbEpisodeKey,
        tmdbTitleKey;
import 'package:sky_data/sky_data.dart'
    show
        DownloadFile,
        DownloadRecord,
        EpisodeProgressEntry,
        HistoryEntry,
        HistoryStore,
        WatchedTitle;
import 'package:skystream/common/downloads/play_saved.dart';
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadedCopy;

const _path = '/dl/Skystream/Sample/Sample.mp4';

DownloadRecord _recordOf(MultimediaItem item, [Episode? episode]) =>
    DownloadRecord.of(
      taskId: 't',
      item: item,
      episode: episode,
      createdAtMs: 1000,
      phase: DownloadPhase.done,
      file: const DownloadFile(_path),
    );

/// What the player is opened with for the download of [episode] of [item], and
/// that it is the same download by what the player holds.
PlayerLaunch _launch(
  MultimediaItem item, [
  Episode? episode,
  DownloadedCopy copy = const DownloadedCopy(path: _path),
]) {
  final record = _recordOf(item, episode);
  final launch = launchOfSaved(record, copy, sourceName: 'Downloaded');
  expect(downloadKeyOf(launch.item, launch.episode), record.key);
  return launch;
}

MultimediaItem _film({String url = 'https://films.example/42', int? tmdbId}) =>
    MultimediaItem(
      title: 'Sample',
      url: url,
      posterUrl: 'https://img.example/a.jpg',
      tmdbId: tmdbId,
    );

MultimediaItem _show(
  List<Episode> episodes, {
  String url = 'https://series.example/7',
  int? tmdbId,
  String? source,
  MultimediaContentType type = MultimediaContentType.series,
}) => MultimediaItem(
  title: 'Sample Show',
  url: url,
  posterUrl: 'https://img.example/a.jpg',
  contentType: type,
  tmdbId: tmdbId,
  source: source,
  episodes: episodes,
);

Episode _entry(
  int season,
  int number, {
  String? name,
  String url = '',
  DubStatus dub = DubStatus.none,
  bool isCounted = false,
}) => Episode(
  name: name ?? 'Part $number',
  url: url,
  season: season,
  episode: number,
  numberIsPlace: isCounted,
  dubStatus: dub,
  posterUrl: 'https://img.example/$season-$number.jpg',
  runtime: 40 + number,
);

/// A history of made-up rows: each place in minutes, of 100.
final class _History extends Fake implements HistoryStore {
  _History({
    this.titles = const {},
    this.episodes = const {},
    this.on,
    this.season,
    this.number,
  });

  final Map<String, int> titles;
  final Map<String, int> episodes;

  /// The episode that the titles' rows were saved on.
  final String? on;
  final int? season;
  final int? number;

  static final _length = const Duration(minutes: 100).inMilliseconds;

  @override
  Future<WatchedTitle?> anyTitle(String titleUrl) async =>
      switch (titles[titleUrl]) {
        null => null,
        final minutes => (
          entry: HistoryEntry(
            titleUrl: titleUrl,
            title: '',
            posterUrl: '',
            contentType: '',
            lastEpisodeUrl: on,
            season: season,
            episode: number,
            positionMs: minutes * 60000,
            durationMs: _length,
            updatedAtMs: 0,
          ),
          isFinished: minutes >= 85,
        ),
      };

  @override
  Future<EpisodeProgressEntry?> episode(String episodeUrl) async =>
      switch (episodes[episodeUrl]) {
        null => null,
        final minutes => EpisodeProgressEntry(
          episodeUrl: episodeUrl,
          titleUrl: '',
          positionMs: minutes * 60000,
          durationMs: _length,
          updatedAtMs: 0,
        ),
      };
}

void main() {
  // The player opens a file on another machine for such a launch alone.
  test("the launch says that it is the app's own copy", () {
    expect(_launch(_film()).isSavedCopy, isTrue);
  });

  test('the file is the one link: called "Downloaded", with its subtitles and '
      'without headers', () {
    final subtitle = SubtitleFile(url: '/dl/a.srt', label: 'English');
    final [link] = _launch(
      _film(),
      null,
      DownloadedCopy(path: _path, subtitles: [subtitle]),
    ).preloadedStreams!;
    expect(link.url, _path);
    expect(link.displaySource, 'Downloaded');
    expect(link.subtitles, [subtitle]);
    expect(link.headers, isNull);
    expect(_launch(_film()).preloadedStreams!.single.subtitles, isNull);
  });

  group('a film', () {
    test("is played by the title's address, and is no episode", () {
      final launch = _launch(_film());
      expect(launch.item.url, 'https://films.example/42');
      expect(launch.videoUrl, 'https://films.example/42');
      expect(launch.episode, isNull);
      expect(launch.item.episodes, isNull);
    });

    test('that its provider lists as its one entry is played by that '
        "entry's address, as from its page", () {
      final entry = _entry(
        1,
        1,
        name: 'Sample',
        url: 'https://films.example/w',
      );
      final film = _film().copyWith(episodes: [entry]);
      // v2 saved the entry with it.
      for (final launch in [_launch(film), _launch(film, entry)]) {
        expect(launch.videoUrl, 'https://films.example/w');
        expect(launch.item.url, 'https://films.example/42');
        expect(launch.episode, isNull);
      }
      final bare = _film().copyWith(episodes: [_entry(1, 1)]);
      expect(_launch(bare).videoUrl, 'https://films.example/42');
      expect(_launch(bare).item.episodes!.single.url, isEmpty);
    });

    test("without an address has TMDB's key as one, as its page has", () {
      final launch = _launch(_film(url: '', tmdbId: 42));
      expect(launch.item.url, tmdbTitleKey(TmdbKind.movie, 42));
      expect(launch.videoUrl, launch.item.url);
    });
  });

  group('an episode', () {
    test('is played by its own address, as from its page', () {
      final entry = _entry(1, 2, url: 'https://series.example/7/1/2');
      final show = _show([
        _entry(1, 1, url: 'https://series.example/7/1/1'),
        entry,
      ]);
      final launch = _launch(show, entry);
      expect(launch.item.url, 'https://series.example/7');
      expect(launch.videoUrl, entry.url);
      expect(launch.episode, entry);
      expect(launch.episode?.runtime, 42);
      expect(launch.item.episodes, show.episodes);
    });

    test("without an address has TMDB's key as one, as its page has, and so "
        'have the others of its list', () {
      final entry = _entry(2, 3);
      final show = _show(
        [_entry(0, 1), _entry(1, 1), entry],
        url: '',
        tmdbId: 7,
      );
      final launch = _launch(show, entry);
      expect(launch.item.url, tmdbTitleKey(TmdbKind.tv, 7));
      expect(launch.videoUrl, tmdbEpisodeKey(7, 2, 3));
      expect(launch.episode?.url, launch.videoUrl);
      expect(launch.item.episodes!.map((it) => it.url), [
        tmdbEpisodeKey(7, 0, 1),
        tmdbEpisodeKey(7, 1, 1),
        tmdbEpisodeKey(7, 2, 3),
      ]);
      final given = launch.episode!;
      expect(
        (given.name, given.posterUrl, given.runtime, given.dubStatus),
        (entry.name, entry.posterUrl, null, entry.dubStatus),
        reason: 'the record keeps a runtime by the address alone',
      );
      expect(launch.item.episodes!.last.runtime, 43);
    });

    test("without an address has one made of the title's, where TMDB doesn't "
        'know it', () {
      final entry = _entry(1, 2);
      final show = _show([_entry(1, 1), entry]);
      expect(_launch(show, entry).videoUrl, 'https://series.example/7:1:2');
      final byName = _show([_entry(1, 1), entry], url: '', source: 'anilist');
      expect(_launch(byName, entry).item.url, 'Sample Show');
      expect(_launch(byName, entry).videoUrl, 'Sample Show:1:2');
      final far = _entry(1, 100000);
      expect(
        _launch(_show([entry, far], url: '', tmdbId: 7), far).videoUrl,
        'tmdb:tv:7:1:100000',
        reason: 'TMDB has no such number, and it still plays',
      );
    });

    test('without an address and a number of its own keeps none: its download '
        'is known by it', () {
      for (final entry in [
        _entry(0, 0, name: 'Special'),
        // Another one has this number once the list has grown.
        _entry(1, 2, name: 'Full match', isCounted: true),
      ]) {
        final launch = _launch(_show([_entry(1, 1), entry]), entry);
        expect(launch.videoUrl, isEmpty);
        expect(launch.episode?.name, entry.name);
      }
    });

    test('that is the only one, saved without a word of it, is still an '
        'episode', () {
      final launch = _launch(_show([_entry(1, 1)], url: '', tmdbId: 7));
      expect(launch.episode?.name, 'Part 1');
      expect(launch.videoUrl, tmdbEpisodeKey(7, 1, 1));
    });

    test('of a title that its provider calls a film is still an episode', () {
      final entry = _entry(1, 2, url: 'https://series.example/7/2');
      final show = _show([
        _entry(1, 1, url: 'https://series.example/7/1'),
        entry,
      ], type: MultimediaContentType.movie);
      final launch = _launch(show, entry);
      expect(launch.episode, entry);
      expect(launch.videoUrl, entry.url);
    });
  });

  test('a series saved with neither a list nor an episode plays by its '
      'address', () {
    final launch = _launch(_show(const []));
    expect(launch.episode, isNull);
    expect(launch.videoUrl, 'https://series.example/7');
  });

  test('the player finds the next episode by what it holds: every entry of its '
      'list has the id its download has', () {
    final shows = [
      _show([_entry(1, 1), _entry(1, 2), _entry(2, 1)], url: '', tmdbId: 7),
      _show([_entry(1, 1), _entry(1, 2)]),
      _show([
        _entry(1, 1, dub: DubStatus.dubbed),
        _entry(1, 1, dub: DubStatus.subbed),
        _entry(1, 1, name: 'Teil 1', dub: DubStatus.dubbed),
        _entry(0, 0, name: 'Special'),
      ]),
      _show([
        _entry(1, 1, name: 'Full match', url: 'x:monday', isCounted: true),
        _entry(1, 2, name: 'Full match', url: 'x:sunday', isCounted: true),
        _entry(1, 3, name: 'Highlights', isCounted: true),
      ]),
    ];
    for (final show in shows) {
      final item = _launch(show, show.episodes!.first).item;
      for (final (i, entry) in show.episodes!.indexed) {
        expect(
          downloadKeyOf(item, item.episodes![i]),
          downloadKeyOf(show, entry),
        );
      }
    }
  });

  group('another player', () {
    test('is handed the file, called what it is, at its place', () {
      final film = videoOfSaved(
        _launch(_film()),
        at: const Duration(minutes: 3),
      );
      expect(film.address, _path);
      expect(film.title, 'Sample');
      expect(film.at, const Duration(minutes: 3));
      expect(film.headers, isEmpty);

      String? nameOf(Episode entry) =>
          videoOfSaved(_launch(_show([_entry(1, 1), entry]), entry)).title;
      expect(nameOf(_entry(2, 4)), 'Sample Show · S2 E4');
      expect(
        nameOf(_entry(0, 3, name: 'The Making')),
        'Sample Show · The Making',
      );
      expect(
        nameOf(_entry(1, 2, name: 'Full match', isCounted: true)),
        'Sample Show · Full match',
        reason: 'its number is only its place in the list',
      );
      expect(nameOf(_entry(0, 0, name: ' ')), 'Sample Show');
    });

    const minutes = Duration(minutes: 1);

    test("goes on where the film was left, by the title's row", () async {
      final launch = _launch(_film());
      const film = 'https://films.example/42';
      expect(
        await placeOfSaved(launch, _History(titles: {film: 31})),
        minutes * 31,
      );
      for (final over in [0, 95]) {
        expect(
          await placeOfSaved(launch, _History(titles: {film: over})),
          isNull,
          reason: '$over of 100 minutes',
        );
      }
      expect(await placeOfSaved(launch, _History()), isNull);
    });

    test("goes on where the episode was left: on its own row, else on the "
        "title's when that was saved on it", () async {
      const show = 'https://series.example/7';
      final entry = _entry(1, 2, url: '$show/1/2');
      final launch = _launch(_show([_entry(1, 1), entry]), entry);
      expect(
        await placeOfSaved(
          launch,
          _History(
            titles: {show: 50},
            episodes: {entry.url: 12},
            on: entry.url,
          ),
        ),
        minutes * 12,
      );
      expect(
        await placeOfSaved(launch, _History(titles: {show: 50}, on: entry.url)),
        minutes * 50,
      );
      expect(
        await placeOfSaved(
          launch,
          _History(titles: {show: 50}, on: 'new:address', season: 1, number: 2),
        ),
        minutes * 50,
        reason: 'the address was new, and the number is its own',
      );
      expect(
        await placeOfSaved(
          launch,
          _History(titles: {show: 50}, on: '$show/1/1', season: 1, number: 1),
        ),
        isNull,
        reason: 'another episode was left there',
      );
    });

    test('begins an episode at the start that is known by neither', () async {
      final entry = _entry(1, 2, name: 'Full match', isCounted: true);
      final launch = _launch(_show([_entry(1, 1), entry]), entry);
      expect(
        await placeOfSaved(
          launch,
          _History(
            titles: {'https://series.example/7': 50},
            episodes: {'': 9},
            on: '',
            season: 1,
            number: 2,
          ),
        ),
        isNull,
      );
    });
  });
}
