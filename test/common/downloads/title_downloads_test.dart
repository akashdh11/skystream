// Plan 4A (Task 4A-1b; contract 2): what a download is known by, and the
// answers of the downloads interface. One film or episode has one id, whoever
// asks: the page, which shows a title of one episode as a film; the player;
// or a record v2 left, read back as the library reads it. The rule is
// `downloadKeyOf`; what it does where a list has two entries of one number, or
// entries without one, is tested beside it in `sky_core`.
//
// Every address is synthetic.
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        DubStatus,
        Episode,
        MultimediaContentType,
        MultimediaItem,
        StreamResult,
        TmdbKind;
import 'package:sky_data/sky_data.dart'
    show DownloadRecord, TmdbEpisode, TmdbSeasonDetails, TmdbTitleDetails;
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/metadata_titles.dart'
    show tmdbEpisodesOf, tmdbItemOf;

const _address = 'https://site.test/title/1';

/// A title at [_address], of [type], listing [episodes].
MultimediaItem _title(MultimediaContentType type, [List<Episode>? episodes]) =>
    MultimediaItem(
      title: 'Stand-in Title',
      url: _address,
      posterUrl: '',
      contentType: type,
      episodes: episodes,
    );

Episode _episode({
  int season = 1,
  int episode = 1,
  String url = 'https://site.test/watch/1',
  String name = 'Stand-in Episode',
  DubStatus dub = DubStatus.none,
}) => Episode(
  name: name,
  url: url,
  season: season,
  episode: episode,
  dubStatus: dub,
);

/// The id of a download that v2 made of [item] and [episode]: its record as
/// the store keeps it, read back as the library reads it.
DownloadId _recordId(MultimediaItem item, [Episode? episode]) {
  final record = DownloadRecord.of(
    taskId: 'task',
    item: item,
    episode: episode,
    createdAtMs: 0,
  );
  final kept = record.episode;
  return DownloadId.of(
    MultimediaItem.fromJson(record.title.toItemJson()),
    kept == null ? null : Episode.fromJson(kept.toJson()),
  );
}

void main() {
  group("an episode's id", () {
    test('is its season, number and dub, so an episode whose address and name '
        'changed is still the same one', () {
      final series = _title(MultimediaContentType.series);
      final id = DownloadId.of(series, _episode(season: 2, episode: 5));
      expect(id, const DownloadId(_address, '2:5:none'));
      expect(
        DownloadId.of(
          series,
          _episode(
            season: 2,
            episode: 5,
            url: 'https://site.test/watch/moved',
            name: 'Renamed',
          ),
        ),
        id,
      );
      // The same number in another language is another file.
      expect(
        DownloadId.of(
          series,
          _episode(season: 2, episode: 5, dub: DubStatus.dubbed),
        ),
        const DownloadId(_address, '2:5:dubbed'),
      );
    });

    test('is its address, name and dub when it has no number', () {
      expect(
        DownloadId.of(
          _title(MultimediaContentType.series),
          _episode(season: 1, episode: 0, name: 'OVA', dub: DubStatus.subbed),
        ),
        const DownloadId(_address, 'https://site.test/watch/1:OVA:subbed'),
      );
    });

    test(
      "keeps the provider's own season: 0 stays 0, where the page says 1",
      () {
        final series = _title(MultimediaContentType.series);
        final id = DownloadId.of(series, _episode(season: 0, episode: 3));
        expect(id, const DownloadId(_address, '0:3:none'));
        expect(id, isNot(DownloadId.of(series, _episode(episode: 3))));
        expect(_recordId(series, _episode(season: 0, episode: 3)), id);
      },
    );
  });

  group('a title of one episode or none', () {
    test('that is a film is known by its title alone, though its provider '
        'lists the film as an entry and v2 saved it with that entry', () {
      const id = DownloadId(_address);
      final entry = _episode(name: 'Stand-in Title');
      final film = _title(MultimediaContentType.movie, [entry]);
      expect(DownloadId.of(film), id);
      expect(DownloadId.of(film, entry), id);
      expect(_recordId(film, entry), id);
      // The entry's address can be another at each load, and it often has no
      // number.
      expect(
        DownloadId.of(
          film,
          _episode(season: 0, episode: 0, url: 'https://site.test/watch/2'),
        ),
        id,
      );
      // A Stremio film's item lists nothing, and v2 saved its first video.
      final stremio = _title(MultimediaContentType.movie);
      expect(DownloadId.of(stremio), id);
      expect(_recordId(stremio, entry), id);
    });

    test("that is no film keeps its episode's id, asked with it or as the film "
        'the page shows, so the next episode does not hide it', () {
      const id = DownloadId(_address, '1:1:none');
      for (final type in [
        MultimediaContentType.series,
        MultimediaContentType.anime,
        MultimediaContentType.other,
      ]) {
        final only = _episode();
        final series = _title(type, [only]);
        expect(DownloadId.of(series, only), id, reason: type.name);
        expect(DownloadId.of(series), id, reason: type.name);
        expect(_recordId(series, only), id, reason: type.name);
        final longer = _title(type, [only, _episode(episode: 2)]);
        expect(DownloadId.of(longer, only), id, reason: type.name);
      }
    });
  });

  test('a title typed as a film that lists several entries is a series: each '
      'entry has its own id', () {
    // A plugin that gives no type reads as a film, with all its episodes.
    final entries = [_episode(), _episode(episode: 2)];
    final series = _title(MultimediaContentType.movie, entries);
    expect(
      [for (final entry in entries) DownloadId.of(series, entry)],
      const [
        DownloadId(_address, '1:1:none'),
        DownloadId(_address, '1:2:none'),
      ],
    );
    expect(
      _recordId(series, entries.last),
      const DownloadId(_address, '1:2:none'),
    );
  });

  group('an item without an address', () {
    test("goes by its TMDB key: v2's downloads from a TMDB page and v3's title "
        'have one id', () {
      final film = tmdbItemOf(
        const TmdbTitleDetails(kind: TmdbKind.movie, id: 1, title: 'Film 1'),
      );
      expect(DownloadId.of(film), const DownloadId('tmdb:movie:1'));
      expect(
        _recordId(
          MultimediaItem(
            title: 'Film 1',
            url: '',
            posterUrl: '',
            contentType: MultimediaContentType.movie,
            tmdbId: 1,
          ),
        ),
        DownloadId.of(film),
      );

      // Films and series are numbered apart, so 1 is another title here.
      final series = tmdbItemOf(
        const TmdbTitleDetails(kind: TmdbKind.tv, id: 1, title: 'Series 1'),
      );
      final episode = tmdbEpisodesOf(
        const TmdbSeasonDetails(
          tvId: 1,
          number: 2,
          episodes: [TmdbEpisode(season: 2, number: 3, name: 'Third')],
        ),
      ).single;
      expect(
        DownloadId.of(series, episode),
        const DownloadId('tmdb:tv:1', '2:3:none'),
      );
      expect(
        _recordId(
          MultimediaItem(
            title: 'Series 1',
            url: '',
            posterUrl: '',
            contentType: MultimediaContentType.series,
            tmdbId: 1,
          ),
          // v2's page gave its episodes no address.
          _episode(season: 2, episode: 3, url: '', name: 'Third'),
        ),
        DownloadId.of(series, episode),
      );
    });

    test("that v2 saved from an AniList page goes by its name: its TMDB id can "
        "be the AniList number, which is another title's", () {
      MultimediaItem saved(String? source) => MultimediaItem(
        title: 'Anime 1',
        url: '',
        posterUrl: '',
        contentType: MultimediaContentType.anime,
        tmdbId: 1,
        source: source,
      );
      final other = tmdbItemOf(
        const TmdbTitleDetails(kind: TmdbKind.tv, id: 1, title: 'Series 1'),
      );
      expect(
        _recordId(saved('anilist'), _episode()),
        const DownloadId('Anime 1', '1:1:none'),
      );
      expect(
        _recordId(saved('anilist'), _episode()),
        isNot(DownloadId.of(other, _episode())),
      );
      // One that came from anywhere else is the title its number names.
      for (final source in [null, 'stremio']) {
        expect(
          _recordId(saved(source), _episode()),
          DownloadId.of(other, _episode()),
          reason: '$source',
        );
      }
    });

    test('and without a TMDB id that a key holds goes by its name, so two such '
        "titles don't share a download", () {
      for (final tmdbId in [null, 0, 1000000000]) {
        expect(
          DownloadId.of(
            MultimediaItem(
              title: 'Nowhere',
              url: '',
              posterUrl: '',
              tmdbId: tmdbId,
            ),
          ),
          const DownloadId('Nowhere'),
          reason: '$tmdbId',
        );
      }
    });
  });

  test("a provider's title goes by its address, also when v2 had found its "
      'TMDB number', () {
    MultimediaItem title(int? tmdbId) => MultimediaItem(
      title: 'Stand-in Title',
      url: _address,
      posterUrl: '',
      contentType: MultimediaContentType.series,
      tmdbId: tmdbId,
    );
    const id = DownloadId(_address, '1:1:none');
    expect(_recordId(title(7), _episode()), id);
    expect(DownloadId.of(title(null), _episode()), id);
  });

  test('an episode v2 saved in a list with a row for each language is one of '
      'the two, not both', () {
    final hindi = _episode(name: 'Episode 1 Hindi');
    final english = _episode(name: 'Episode 1 English');
    final series = _title(MultimediaContentType.series, [hindi, english]);
    expect(_recordId(series, hindi), DownloadId.of(series, hindi));
    expect(_recordId(series, hindi), isNot(DownloadId.of(series, english)));
  });

  test('ids are equal by value, and show no address', () {
    const id = DownloadId(_address, '1:1:none');
    final again = DownloadId.of(
      _title(MultimediaContentType.series),
      _episode(),
    );
    expect(again, id);
    expect(again.hashCode, id.hashCode);
    expect(id, isNot(const DownloadId(_address)));
    expect(id, isNot(const DownloadId('$_address/other', '1:1:none')));
    expect('$id', isNot(contains('/title/1')));
    expect('$id', contains('site.test'));
  });

  group("a download's state", () {
    test('is equal by value, so a tick that changes nothing rebuilds '
        'nothing', () {
      // Two objects: a constant would be the same one.
      DownloadState running(double progress) => DownloadState(
        phase: DownloadPhase.running,
        progress: progress,
        receivedBytes: 50,
        totalBytes: 100,
        bytesPerSecond: 10,
        left: const Duration(seconds: 5),
      );
      expect(running(0.5), running(0.5));
      expect(running(0.5).hashCode, running(0.5).hashCode);

      // Each field alone is a change.
      const plain = DownloadState(phase: DownloadPhase.running);
      for (final changed in const [
        DownloadState(phase: DownloadPhase.paused),
        DownloadState(phase: DownloadPhase.running, progress: 0.5),
        DownloadState(phase: DownloadPhase.running, receivedBytes: 50),
        DownloadState(phase: DownloadPhase.running, totalBytes: 100),
        DownloadState(phase: DownloadPhase.running, bytesPerSecond: 10),
        DownloadState(phase: DownloadPhase.running, left: Duration(seconds: 5)),
      ]) {
        expect(changed, isNot(plain));
      }
      expect(
        const DownloadState(
          phase: DownloadPhase.failed,
          problem: DownloadProblem.noSpace,
        ),
        isNot(
          const DownloadState(
            phase: DownloadPhase.failed,
            problem: DownloadProblem.noNetwork,
          ),
        ),
      );
    });

    test('has a problem when it failed, so that a page always has a sentence '
        'to show; it may have one while it waits, and never else', () {
      expect(
        () => DownloadState(phase: DownloadPhase.failed),
        throwsAssertionError,
      );
      expect(const DownloadState(phase: DownloadPhase.waiting).problem, isNull);
      for (final phase in DownloadPhase.values) {
        final canHave =
            phase == DownloadPhase.failed || phase == DownloadPhase.waiting;
        expect(
          () => DownloadState(phase: phase, problem: DownloadProblem.siteBusy),
          canHave ? returnsNormally : throwsAssertionError,
          reason: phase.name,
        );
      }
    });

    test('has a progress from 0 to 1, or none: not the negative numbers a '
        'downloader uses for its own ends', () {
      for (final progress in [-1.0, 1.01, double.nan]) {
        expect(
          () => DownloadState(phase: DownloadPhase.running, progress: progress),
          throwsAssertionError,
          reason: '$progress',
        );
      }
      expect(
        const DownloadState(phase: DownloadPhase.running, progress: 1).progress,
        1,
      );
    });
  });

  test('a download has a link, or is to find one like another: exactly one '
      'of them', () {
    final film = MultimediaItem(title: 'Film', url: 'a', posterUrl: '');
    const link = StreamResult(url: 'https://a.test/a.mkv', source: 'x');
    expect(
      () => DownloadRequest(item: film, link: link, like: link),
      throwsAssertionError,
    );
    expect(() => DownloadRequest(item: film), throwsAssertionError);
    expect(DownloadRequest(item: film, link: link).like, isNull);
    expect(DownloadRequest(item: film, like: link).link, isNull);
  });

  test('a guessed size is another state than a known one, and says '
      '"about"', () {
    DownloadState of({required bool isGuess}) => DownloadState(
      phase: DownloadPhase.running,
      totalBytes: 10,
      isSizeGuess: isGuess,
    );
    expect(of(isGuess: true), isNot(of(isGuess: false)));
    expect('${of(isGuess: true)}', contains('about 10'));
    expect('${of(isGuess: false)}', contains('total: 10'));
  });

  test('a link can be downloaded when its check found no problem, and when its '
      'site was only busy', () {
    expect(const DownloadCheck().canDownload, isTrue);
    expect(const DownloadCheck(bytes: 1, folder: 'F').canDownload, isTrue);
    for (final problem in DownloadProblem.values) {
      expect(
        DownloadCheck(problem: problem).canDownload,
        problem == DownloadProblem.siteBusy,
        reason: problem.name,
      );
    }
  });

  test('the app has no downloads to offer until they are bound', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(titleDownloadsProvider), isNull);
  });
}
