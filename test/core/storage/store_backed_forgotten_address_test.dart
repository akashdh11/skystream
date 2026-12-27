// Plan 6G, task 6G-3b (R8 and R9): a title page or a player that was open while
// a Stremio add-on was removed or replaced still holds its address. What it
// saves after that doesn't bring the address back.
//
// An address can hold a person's key, and so do these, made up as they are: no
// matcher gets one. Ask with a bool and name the place.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:skystream/core/storage/storage_service.dart';

const _key = 'made-up-key-one';
const _one = 'https://one.test/$_key/manifest.json';
const _two = 'https://one.test/made-up-key-two/manifest.json';

/// What a page opened from the add-on at [_one] holds.
final _show = MultimediaItem(
  title: 'A Show',
  url: 'tt1',
  posterUrl: '',
  contentType: MultimediaContentType.series,
  source: 'stremio',
  addonUrl: _one,
  streamAddonUrl: 'stremio://one.test/$_key/',
  addonType: 'channel',
  episodes: [Episode(name: 'Part 1', url: 'tt1:1:1', season: 1, episode: 1)],
);

void main() {
  late AppDatabase db;
  late HistoryStore history;
  late DownloadRecordStore downloads;
  late StorageService storage;

  setUp(() async {
    db = AppDatabase.memory();
    addTearDown(db.close);
    history = HistoryStore(db);
    downloads = DownloadRecordStore(db);
    storage = StorageService(
      history: history,
      episodeWatch: EpisodeWatchStore(db),
      clock: () => DateTime.fromMillisecondsSinceEpoch(5000),
    );
    await history.warm();
  });

  Future<void> play([int position = 100]) => storage.saveProgress(
    _show,
    position,
    1000,
    lastEpisodeUrl: 'tt1:1:1',
    season: 1,
    episode: 1,
  );

  /// The columns of the whole database that hold [_key].
  Future<Set<String>> columnsHoldingIt() async => {
    for (final table in db.allTables)
      for (final row
          in await db
              .customSelect('SELECT * FROM ${table.actualTableName}')
              .get())
        for (final MapEntry(key: column, :value) in row.data.entries)
          if (value is String && value.contains(_key))
            '${table.actualTableName}.$column',
  };

  Future<bool> historyHas(String? address) async =>
      (await history.title('tt1'))!.addonUrl == address;

  test('a player left open saves where it is, and no forgotten address, until '
      'its add-on is added again', () async {
    await play();
    expect(await historyHas(_one), isTrue, reason: 'before');
    final rows = await history.readdress(_one, null);
    await play(200);
    expect(await columnsHoldingIt(), isEmpty);
    final row = (await history.title('tt1'))!;
    expect(row.positionMs, 200);
    expect(row.addonType, 'channel', reason: 'what opens it elsewhere');
    expect((await history.episode('tt1:1:1'))?.positionMs, 200);

    await history.restore(rows, _one);
    expect(await historyHas(_one), isTrue, reason: 'put back');
    await play(300);
    expect(await historyHas(_one), isTrue, reason: 'and saved again');
  });

  test('nor one that it saves while the address is being forgotten', () async {
    final before = play();
    final forgetting = history.readdress(_one, null);
    final after = play(200);
    await Future.wait([before, forgetting, after]);
    expect(await columnsHoldingIt(), isEmpty);
    expect((await history.title('tt1'))?.positionMs, 200);
  });

  test('a player left open over a new setup saves the new address', () async {
    await play();
    await history.readdress(_one, _two);
    await play(200);
    expect(await columnsHoldingIt(), isEmpty);
    expect(await historyHas(_two), isTrue);
  });

  test("a download's title is saved without it too", () async {
    await downloads.readdress(_one, null);
    // As the download manager saves it, which asks no storage service.
    await downloads.save(
      DownloadRecord.of(
        taskId: 'd',
        item: _show,
        episode: _show.episodes![0],
        createdAtMs: 5000,
      ),
    );
    expect(await columnsHoldingIt(), isEmpty);
    expect((await downloads.record('d'))?.title.addonType, 'channel');
  });
}
