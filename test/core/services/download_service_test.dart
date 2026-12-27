// Plan 5A (Task 5A-3): the one question the player asks of the downloads, for
// the next episode, over the app's own providers, real files and a real
// database. What it rests on is tested in test/common/downloads/.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show DownloadPhase, Episode, MultimediaContentType, MultimediaItem;
import 'package:sky_data/sky_data.dart' show DownloadFile, DownloadRecord;
import 'package:skystream/common/data/data_providers.dart'
    show downloadRecordStoreProvider;
import 'package:skystream/common/downloads/play_saved.dart';
import 'package:skystream/common/downloads/saved_copies.dart';
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/core/services/download_service.dart';

import '../../common/downloads/support/saved_device.dart';

/// A show from a TMDB page of v2: neither it nor its episodes have an address.
final MultimediaItem _show = MultimediaItem(
  title: 'Sample Show',
  url: '',
  posterUrl: 'https://img.example/show.jpg',
  contentType: MultimediaContentType.series,
  tmdbId: 7,
  episodes: [
    for (var number = 1; number <= 3; number++)
      Episode(name: 'Part $number', url: '', season: 1, episode: number),
  ],
);

void main() {
  late SavedDevice device;
  late ProviderContainer container;

  setUp(() {
    device = SavedDevice();
    container = ProviderContainer(
      overrides: [
        downloadRecordStoreProvider.overrideWithValue(device.store),
        savedFilesProvider.overrideWithValue(device.files),
      ],
    );
    addTearDown(container.dispose);
  });

  Future<void> save(int number, DownloadFile file) => device.store.save(
    DownloadRecord.of(
      taskId: 'part $number',
      item: _show,
      episode: _show.episodes![number - 1],
      createdAtMs: number,
      phase: DownloadPhase.done,
      file: file,
    ),
  );

  test('the next episode is played from its file when it is saved, and not '
      'when it is not, or its file has gone', () async {
    final first = device.put('films/one.mkv');
    final second = device.put('films/two.mkv');
    await save(1, first);
    await save(2, second);

    // The player holds the title as Library opened it.
    final saved = (await container
        .read(savedCopiesProvider)
        .download('part 1'))!;
    final launch = launchOfSaved(saved.record, saved.copy!, sourceName: '');
    final [_, next, last] = launch.item.episodes!;
    final service = container.read(downloadServiceProvider);

    final file = await service.getDownloadedFile(launch.item, episode: next);
    expect(file?.path, second.path);
    expect(file?.existsSync(), isTrue);
    expect(await service.getDownloadedFile(launch.item, episode: last), isNull);

    await save(3, device.at('films/three.mkv'));
    expect(await service.getDownloadedFile(launch.item, episode: last), isNull);
  });

  test('without an answer nothing was asked: whoever never saved a file, and '
      'whoever only makes the service', () async {
    final service = container.read(downloadServiceProvider);
    expect(await service.getDownloadedFile(_show), isNull);
    expect(device.foldersAsked, 0);
    expect(device.files.looked, isEmpty);

    // As the player's own tests make it, with nothing overridden for it.
    final bare = ProviderContainer();
    addTearDown(bare.dispose);
    expect(bare.read(downloadServiceProvider), isA<DownloadService>());
  });
}
