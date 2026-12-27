/// Watch history keeps where a Stremio title came from: the add-on that
/// described it and the type it published the title as. Continue Watching
/// reopens the title through them, and without them it took the title to a
/// plugin's details page, whose provider has never heard of a `cnc:` id.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show StremioMeta, kStremioItemSource;
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/core/storage/storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late HistoryRepository history;

  setUp(() async {
    db = AppDatabase.memory();
    final titles = HistoryStore(db);
    await titles.warm();
    history = HistoryRepository(
      StorageService(history: titles, episodeWatch: EpisodeWatchStore(db)),
    );
  });

  tearDown(() => db.close());

  final show =
      StremioMeta.fromJson({
        'id': 'cnc:show',
        'type': 'other',
        'name': 'Money Heist',
        'videos': [
          {'id': 'cnc:s1e1', 'title': 'One', 'season': 1, 'episode': 1},
          {'id': 'cnc:s1e2', 'title': 'Two', 'season': 1, 'episode': 2},
        ],
      }).toMultimediaItem(
        addonUrl: 'https://bridge.test/manifest.json',
        addonName: 'Bridge',
      );

  test(
    'a Stremio show comes back with its add-on and published type',
    () async {
      await history.saveProgress(
        show,
        60000,
        3600000,
        lastEpisodeUrl: 'cnc:s1e1',
        season: 1,
        episode: 1,
      );

      final back = history.getWatchHistory().single.item;
      expect(back.source, kStremioItemSource);
      expect(back.addonUrl, 'https://bridge.test/manifest.json');
      expect(back.addonType, 'other');
      expect(back.contentType, MultimediaContentType.series);
    },
  );

  test('a position saved again keeps them', () async {
    for (final position in [60000, 90000]) {
      await history.saveProgress(
        show,
        position,
        3600000,
        lastEpisodeUrl: 'cnc:s1e1',
        season: 1,
        episode: 1,
      );
    }

    final back = history.getWatchHistory().single;
    expect(back.position, 90000);
    expect(back.item.source, kStremioItemSource);
    expect(back.item.addonUrl, 'https://bridge.test/manifest.json');
    expect(back.item.addonType, 'other');
  });

  test('a plugin title has none of them', () async {
    await history.saveProgress(
      MultimediaItem(
        title: 'A film',
        url: 'https://plugin.test/film',
        posterUrl: '',
        provider: 'Plugin',
      ),
      60000,
      3600000,
    );

    final back = history.getWatchHistory().single.item;
    expect(back.source, isNull);
    expect(back.addonUrl, isNull);
    expect(back.addonType, isNull);
    expect(back.provider, 'Plugin');
  });
}
