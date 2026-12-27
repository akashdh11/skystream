/// The `WatchHistory` group of the storage contract: the notifier the player
/// saves its position through and Continue Watching reads. The switch that turns
/// history off, a livestream's position and duration, and the state following
/// each write.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';

import '../../../support/v2/v2_storage_service.dart';
import 'support.dart';

void watchHistoryContract(ContractBackend backend) {
  V2StorageService storage() => backend.storage;
  HistoryRepository history() =>
      backend.container.read(historyRepositoryProvider);
  ProviderContainer container() => backend.container;

  group('WatchHistory', () {
    test('it starts from what is stored', () async {
      await history().saveProgress(sampleItem(filmUrl('500')), 100, 1000);
      expect(
        container().read(watchHistoryProvider).single.item.url,
        filmUrl('500'),
      );
    });

    test('saveProgress stores the row and the state shows it', () async {
      final notifier = container().read(watchHistoryProvider.notifier);
      expect(container().read(watchHistoryProvider), isEmpty);

      final show = sampleItem(
        showUrl('501'),
        type: MultimediaContentType.series,
      );
      await notifier.saveProgress(
        show,
        120000,
        1500000,
        lastStreamUrl: streamUrl('a'),
        lastEpisodeUrl: episodeUrl('501', 2),
        season: 1,
        episode: 2,
        episodeTitle: 'Episode 2',
        episodePosterUrl: imageUrl('e2'),
      );

      final state = container().read(watchHistoryProvider);
      expect(state, hasLength(1));
      expect(state.single.item.url, show.url);
      expect(state.single.position, 120000);
      expect(state.single.duration, 1500000);
      expect(state.single.lastStreamUrl, streamUrl('a'));
      expect(state.single.lastEpisodeUrl, episodeUrl('501', 2));
      expect(state.single.season, 1);
      expect(state.single.episode, 2);
      expect(state.single.episodeTitle, 'Episode 2');
      expect(state.single.episodePosterUrl, imageUrl('e2'));
      expect(storage().getEpisodePosition(episodeUrl('501', 2)), 120000);
      expect(storage().getWatchHistory().single['url'], show.url);
    });

    test('saveProgress does nothing while watch history is off', () async {
      // The notifier reads the switch from the settings repository at every
      // save, so it is the same whether it is set before the notifier is first
      // built or after.
      await storage().setWatchHistoryEnabled(false);
      final notifier = container().read(watchHistoryProvider.notifier);

      final show = sampleItem(
        showUrl('502'),
        type: MultimediaContentType.series,
      );
      await notifier.saveProgress(
        show,
        120000,
        1500000,
        lastEpisodeUrl: episodeUrl('502', 1),
        season: 1,
        episode: 1,
      );
      await notifier.saveProgress(sampleItem(filmUrl('503')), 5, 10);

      expect(container().read(watchHistoryProvider), isEmpty);
      expect(storage().getWatchHistory(), isEmpty);
      expect(storage().getPosition(show.url), 0);
      expect(storage().getEpisodePosition(episodeUrl('502', 1)), 0);
      expect(storage().getPosition(filmUrl('503')), 0);
    });

    test('saveProgress follows the switch stored after the notifier was '
        'built', () async {
      final notifier = container().read(watchHistoryProvider.notifier);
      expect(container().read(watchHistoryProvider), isEmpty);

      await storage().setWatchHistoryEnabled(false);
      await notifier.saveProgress(sampleItem(filmUrl('506')), 5, 10);
      expect(container().read(watchHistoryProvider), isEmpty);
      expect(storage().getPosition(filmUrl('506')), 0, reason: 'not saved');

      await storage().setWatchHistoryEnabled(true);
      await notifier.saveProgress(sampleItem(filmUrl('507')), 5, 10);
      expect(container().read(watchHistoryProvider).map((i) => i.item.url), [
        filmUrl('507'),
      ]);
      expect(storage().getPosition(filmUrl('507')), 5);
    });

    test('watch history on is the default and saves', () async {
      expect(storage().isWatchHistoryEnabled(), isTrue);
      final notifier = container().read(watchHistoryProvider.notifier);
      await notifier.saveProgress(sampleItem(filmUrl('504')), 5, 10);
      expect(container().read(watchHistoryProvider), hasLength(1));
    });

    test(
      'a livestream saves position and duration 0 and is still listed',
      () async {
        final notifier = container().read(watchHistoryProvider.notifier);
        final live = sampleItem(
          'https://live.example.test/channel/1',
          title: 'Channel 1',
          type: MultimediaContentType.livestream,
        );

        await notifier.saveProgress(
          live,
          5000,
          9000,
          lastStreamUrl: streamUrl('live'),
        );

        final listed = container().read(watchHistoryProvider).single;
        expect(listed.item.url, live.url);
        expect(listed.item.contentType, MultimediaContentType.livestream);
        expect(listed.position, 0);
        expect(listed.duration, 0);
        expect(listed.lastStreamUrl, streamUrl('live'));
        expect(storage().getPosition(live.url), 0);
        expect(storage().getDuration(live.url), 0);

        // Any other kind keeps what it is given.
        final film = sampleItem(filmUrl('505'));
        await notifier.saveProgress(film, 5000, 9000);
        expect(storage().getPosition(film.url), 5000);
        expect(storage().getDuration(film.url), 9000);
      },
    );

    test('the state follows every write', () async {
      final notifier = container().read(watchHistoryProvider.notifier);
      final a = sampleItem(filmUrl('510'), title: 'Film 510');
      final b = sampleItem(filmUrl('511'), title: 'Film 511');

      await notifier.saveProgress(a, 100, 1000);
      expect(
        container().read(watchHistoryProvider).map((i) => i.item.url).toSet(),
        {a.url},
      );

      await notifier.saveProgress(b, 200, 2000);
      expect(
        container().read(watchHistoryProvider).map((i) => i.item.url).toSet(),
        {a.url, b.url},
      );

      final listed = container()
          .read(watchHistoryProvider)
          .firstWhere((i) => i.item.url == a.url);
      // A minute ahead of the saves, so that this row is the newest.
      final later = DateTime.now().millisecondsSinceEpoch + 60000;
      await touch(storage(), listed, later, 555);
      notifier.refresh();
      final updated = container()
          .read(watchHistoryProvider)
          .firstWhere((i) => i.item.url == a.url);
      expect(updated.position, 555);
      expect(updated.timestamp, later);
      expect(
        container().read(watchHistoryProvider).first.item.url,
        a.url,
        reason: 'the newest timestamp is first',
      );

      await notifier.removeFromHistory(a.url);
      expect(container().read(watchHistoryProvider).map((i) => i.item.url), [
        b.url,
      ]);

      await storage().clearAllHistory();
      notifier.refresh();
      expect(container().read(watchHistoryProvider), isEmpty);
      expect(storage().getWatchHistory(), isEmpty);
    });

    test('removeFromHistory takes a title\'s episodes with it', () async {
      final notifier = container().read(watchHistoryProvider.notifier);
      final show = sampleItem(
        showUrl('512'),
        type: MultimediaContentType.series,
      );
      await notifier.saveProgress(
        show,
        10,
        100,
        lastEpisodeUrl: episodeUrl('512', 1),
        season: 1,
        episode: 1,
      );
      await notifier.removeFromHistory(show.url);
      expect(container().read(watchHistoryProvider), isEmpty);
      expect(storage().getEpisodePosition(episodeUrl('512', 1)), 0);
    });

    test('refresh reads the rows again', () async {
      final notifier = container().read(watchHistoryProvider.notifier);
      expect(container().read(watchHistoryProvider), isEmpty);

      await history().saveProgress(sampleItem(filmUrl('513')), 100, 1000);
      notifier.refresh();

      expect(
        container().read(watchHistoryProvider).single.item.url,
        filmUrl('513'),
      );
    });
  });
}
