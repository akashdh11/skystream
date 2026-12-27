// What is known of a title by its downloads alone (`TitleDownloads.savedTitle`), over
// real files and a real database.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show DownloadRecord;
import 'package:skystream/common/downloads/saved_copies.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/downloads/title_watch.dart' show TitleEntries;

import 'support/saved_device.dart';

const _address = 'https://site.example/show';
const _plugin = ExtensionId(ExtensionSystem.skystream, 'com.example.plugin');
const _target = ProviderTitle(_plugin, _address, name: 'Sample Show');

Episode _entry(int season, int number, {DubStatus dub = DubStatus.none}) =>
    Episode(
      name: 'Part $number',
      url: '$_address/$season/$number/${dub.name}',
      season: season,
      episode: number,
      dubStatus: dub,
    );

MultimediaItem _show(List<Episode>? episodes, {String title = 'Sample Show'}) =>
    MultimediaItem(
      title: title,
      url: _address,
      posterUrl: 'https://img.example/a.jpg',
      contentType: MultimediaContentType.series,
      episodes: episodes,
      provider: _plugin.id,
      streamAddonUrl: 'https://addon.example/a-key/manifest.json',
    );

MultimediaItem _ofTmdb(TmdbKind kind) => MultimediaItem(
  title: 'Stand-in 1001',
  url: tmdbTitleKey(kind, 1001),
  posterUrl: '',
  contentType: kind == TmdbKind.tv
      ? MultimediaContentType.series
      : MultimediaContentType.movie,
  tmdbId: 1001,
  source: kTmdbItemSource,
);

void main() {
  late SavedDevice device;
  setUp(() => device = SavedDevice());

  SavedCopies copies() => SavedCopies(store: device.store, files: device.files);

  /// Saves [episode] of [item]. Its file is there, unless [isGone], or [isOut] with
  /// its card.
  Future<void> save(
    MultimediaItem item,
    Episode? episode, {
    int at = 1000,
    int? doneAt,
    DownloadPhase phase = DownloadPhase.done,
    bool isGone = false,
    bool isOut = false,
  }) async {
    final name = 'Skystream/${episode?.season}-${episode?.episode}-$at.mp4';
    await device.store.save(
      DownloadRecord.of(
        taskId: 'task-$at',
        item: item,
        episode: episode,
        createdAtMs: at,
        finishedAtMs: doneAt,
        phase: phase,
        file: isOut
            ? device.at(name, folder: device.card)
            : isGone
            ? device.at(name)
            : device.put(name),
      ),
    );
  }

  List<(int, int)> numbersIn(SavedTitle? saved) => [
    for (final episode in saved!.episodes) (episode.season, episode.episode),
  ];

  test(
    'a title that nothing was saved of is none, nor is one of which nothing is '
    'finished',
    () async {
      final show = _show([_entry(1, 1), _entry(1, 2)]);
      expect(await copies().titleOf(_target), isNull);
      await save(show, show.episodes!.first, phase: DownloadPhase.paused);
      expect(await copies().titleOf(_target), isNull);
    },
  );

  test('a listed title is what it was when something was saved last, with its whole '
      'list, and names the saved ones in their order', () async {
    final before = _show([_entry(1, 1), _entry(1, 2)], title: 'Before');
    final after = _show([
      for (var number = 1; number <= 4; number++) _entry(1, number),
      _entry(2, 1),
    ], title: 'After');
    await save(after, after.episodes!.last, at: 3000);
    await save(before, before.episodes![1]);
    final saved = await copies().titleOf(_target);
    expect(saved!.item.title, 'After');
    expect(saved.item.episodes, hasLength(5));
    expect(numbersIn(saved), [(1, 2), (2, 1)]);
    // By the very objects of the list, which the ids are worked out from.
    expect(saved.episodes.every(saved.item.episodes!.contains), isTrue);
    expect(saved.item.streamAddonUrl, isNull, reason: 'it can hold a key');
  });

  test(
    'names what the title\'s page is told is finished, and what plays',
    () async {
      final show = _show([
        for (final dub in [DubStatus.subbed, DubStatus.dubbed])
          for (var number = 1; number <= 3; number++)
            _entry(1, number, dub: dub),
      ]);
      // The item puts a Sub and a Dub of one number side by side.
      Episode entry(DubStatus dub, int number) => show.episodes!.singleWhere(
        (it) => it.dubStatus == dub && it.episode == number,
      );
      await save(show, entry(DubStatus.subbed, 2));
      await save(show, entry(DubStatus.dubbed, 1), at: 1001);
      final running = entry(DubStatus.dubbed, 2);
      await save(show, running, at: 1002, phase: DownloadPhase.running);
      final saved = await copies().titleOf(_target);
      final rows = await device.store.rowsOf(_address);
      final told = TitleEntries(show).among(rows);
      expect(
        [for (final it in saved!.episodes) (it.dubStatus, it.episode)],
        [(DubStatus.dubbed, 1), (DubStatus.subbed, 2)],
      );
      for (final episode in saved.item.episodes!) {
        final row = told[DownloadId.of(saved.item, episode)];
        expect(
          saved.episodes.contains(episode),
          row?.phase == DownloadPhase.done,
        );
        expect(
          await copies().copyOf(saved.item, episode),
          saved.episodes.contains(episode) ? isNotNull : isNull,
        );
      }
    },
  );

  test('the newest list counts, whenever its file was done', () async {
    final before = _show([for (var n = 1; n <= 5; n++) _entry(1, n)]);
    final after = _show([for (var n = 1; n <= 6; n++) _entry(1, n)]);
    await save(before, before.episodes![4], doneAt: 5000);
    await save(after, after.episodes![5], at: 2000, doneAt: 3000);
    expect(numbersIn(await copies().titleOf(_target)), [(1, 5), (1, 6)]);
  });

  test('a list that has nothing of what was saved is passed over', () async {
    final before = _show([_entry(1, 1), _entry(1, 2)], title: 'Before');
    final other = _show([_entry(3, 1), _entry(3, 2)], title: 'Other');
    await save(before, before.episodes![1]);
    await save(other, _entry(2, 7), at: 2000);
    final saved = await copies().titleOf(_target);
    expect(saved!.item.title, 'Before');
    expect(numbersIn(saved), [(1, 2)]);
  });

  test(
    'one whose file went is not among them, one whose card is out is',
    () async {
      final show = _show([_entry(1, 1), _entry(1, 2), _entry(1, 3)]);
      await save(show, show.episodes![0], isGone: true);
      expect(await copies().titleOf(_target), isNull);
      await save(show, show.episodes![1], at: 1001, isOut: true);
      await save(show, show.episodes![2], at: 1002);
      expect(numbersIn(await copies().titleOf(_target)), [(1, 2), (1, 3)]);
    },
  );

  test('a series of TMDB\'s, which comes without a list, has its saved ones with the '
      'addresses that history knows, the Specials last', () async {
    final series = _ofTmdb(TmdbKind.tv);
    const target = TmdbTitle(TmdbKind.tv, 1001, name: 'Stand-in 1001');
    Episode episode(int season, int number) => Episode(
      name: 'Part $number',
      url: tmdbEpisodeKey(1001, season, number),
      season: season,
      episode: number,
    );
    await save(series, episode(0, 1));
    await save(series, episode(2, 3), at: 1001);
    await save(series, episode(1, 9), at: 1002);
    final saved = await copies().titleOf(target);
    expect(saved!.item.episodes, isNull);
    expect(numbersIn(saved), [(1, 9), (2, 3), (0, 1)]);
    for (final one in saved.episodes) {
      expect(one.url, tmdbEpisodeKey(1001, one.season, one.episode));
      expect(await copies().copyOf(saved.item, one), isNotNull);
    }
  });

  test('a list of one has that one', () async {
    final show = _show([_entry(1, 1)]);
    await save(show, show.episodes!.single);
    expect(numbersIn(await copies().titleOf(_target)), [(1, 1)]);
  });

  test('a film has none, and is there all the same', () async {
    final film = _ofTmdb(TmdbKind.movie);
    await save(film, null);
    final saved = await copies().titleOf(const TmdbTitle(TmdbKind.movie, 1001));
    expect(saved!.episodes, isEmpty);
    expect(await copies().copyOf(saved.item), isNotNull);
    // A series has a number of its own.
    expect(await copies().titleOf(const TmdbTitle(TmdbKind.tv, 1001)), isNull);
  });

  test("an AniList title's downloads are kept under another address", () async {
    expect(await copies().titleOf(const AniListTitle(1)), isNull);
  });
}
