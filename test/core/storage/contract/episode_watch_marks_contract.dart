/// The episode-marks group of the storage contract: the two methods through
/// which `EpisodeWatchRepository` keeps the marks a viewer sets on episodes,
/// `setEpisodeWatchOverrides` and `getEpisodeWatchOverride`, and the key a mark
/// is filed under. What the repository makes of the marks (the 90 percent rule,
/// the revision) is the `EpisodeWatchRepository` group's.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/core/storage/episode_watch_repository.dart';

import '../../../support/v2/v2_storage_service.dart';
import 'support.dart';

void episodeWatchMarksContract(ContractBackend backend) {
  V2StorageService storage() => backend.storage;

  group('episode watch marks', () {
    test('marks are stored through V2StorageService', () async {
      await storage().setEpisodeWatchOverrides({'k1': true});
      expect(storage().getEpisodeWatchOverride('k1'), isTrue);
      expect(storage().getEpisodeWatchOverride('k2'), isNull);
    });

    test('unwatched is a mark of its own, not no mark', () async {
      expect(storage().getEpisodeWatchOverride('k1'), isNull);

      await storage().setEpisodeWatchOverrides({'k1': false});
      expect(storage().getEpisodeWatchOverride('k1'), isFalse);
    });

    test(
      'a write adds to the marks already kept and replaces the one it names',
      () async {
        await storage().setEpisodeWatchOverrides({'k1': true, 'k2': false});
        await storage().setEpisodeWatchOverrides({'k2': true, 'k3': false});

        expect(
          storage().getEpisodeWatchOverride('k1'),
          isTrue,
          reason: 'kept from the first write',
        );
        expect(
          storage().getEpisodeWatchOverride('k2'),
          isTrue,
          reason: 'replaced by the second',
        );
        expect(storage().getEpisodeWatchOverride('k3'), isFalse);

        await storage().setEpisodeWatchOverrides({'k1': false});
        expect(storage().getEpisodeWatchOverride('k1'), isFalse);
        expect(storage().getEpisodeWatchOverride('k2'), isTrue);
        expect(storage().getEpisodeWatchOverride('k3'), isFalse);
      },
    );

    test('a write of no marks changes none', () async {
      await storage().setEpisodeWatchOverrides({});
      expect(storage().getEpisodeWatchOverride('k1'), isNull);

      await storage().setEpisodeWatchOverrides({'k1': true});
      await storage().setEpisodeWatchOverrides({});
      expect(storage().getEpisodeWatchOverride('k1'), isTrue);
    });

    test('a batch of marks is written whole', () async {
      final batch = {for (var n = 0; n < 300; n++) 'mark-$n': n.isEven};
      await storage().setEpisodeWatchOverrides(batch);

      for (final MapEntry(:key, :value) in batch.entries) {
        expect(storage().getEpisodeWatchOverride(key), value, reason: key);
      }
      expect(storage().getEpisodeWatchOverride('mark-300'), isNull);
    });

    test('the repository keeps its marks through the seam, filed by v2\'s '
        'sha256 key', () async {
      final main = showUrl('610');
      final repository = backend.container.read(episodeWatchRepositoryProvider);
      String key(String identity) =>
          sha256.convert(utf8.encode('$main|$identity')).toString();
      final numbered = sampleEpisode(main, 1, 2, dub: DubStatus.dubbed);
      final numberedKey = key('1:2:dubbed');
      final special = Episode(name: 'Special', url: '$main/watch/special');
      final specialKey = key('$main/watch/special:Special:none');

      await repository.setWatched(main, numbered, true);
      expect(storage().getEpisodeWatchOverride(numberedKey), isTrue);
      expect(storage().getEpisodeWatchOverride(specialKey), isNull);

      await repository.setWatched(main, numbered, false);
      await repository.setWatched(main, special, false);
      expect(storage().getEpisodeWatchOverride(numberedKey), isFalse);
      expect(storage().getEpisodeWatchOverride(specialKey), isFalse);
    });

    test('an episode whose number is only its place is known by its address, '
        'so its mark stays with it when the list grows', () async {
      final main = showUrl('612');
      final repository = backend.container.read(episodeWatchRepositoryProvider);
      Episode at(int place, String name) => Episode(
        name: name,
        url: '$main/watch/$name',
        season: 1,
        episode: place,
        numberIsPlace: true,
      );
      await repository.setWatched(main, at(1, 'old'), true);
      expect(repository.isWatched(main, at(1, 'old')), isTrue);
      // A newer one is on top now.
      expect(repository.isWatched(main, at(1, 'new')), isFalse);
      expect(repository.isWatched(main, at(2, 'old')), isTrue);
      final key = sha256.convert(utf8.encode('$main|$main/watch/old:old:none'));
      expect(storage().getEpisodeWatchOverride('$key'), isTrue);
    });

    test("v2's mark by the place in the whole list counts until the episode "
        'has its own', () async {
      final main = showUrl('613');
      final repository = backend.container.read(episodeWatchRepositoryProvider);
      // The second dub, after three subs.
      final episode = Episode(
        name: 'Part',
        url: '$main/watch/part',
        season: 1,
        episode: 2,
        numberIsPlace: true,
        v2Number: 5,
        dubStatus: DubStatus.dubbed,
      );
      final byPlace = sha256.convert(utf8.encode('$main|1:5:dubbed'));
      await storage().setEpisodeWatchOverrides({'$byPlace': true});
      expect(repository.getExplicitState(main, episode), isTrue);

      await repository.setWatched(main, episode, false);
      expect(repository.getExplicitState(main, episode), isFalse);
      expect(storage().getEpisodeWatchOverride('$byPlace'), isTrue);
    });

    test("v2's mark in the season it had the episode in counts too", () async {
      final main = showUrl('615');
      final repository = backend.container.read(episodeWatchRepositoryProvider);
      // An add-on that names no season, and a video of a channel.
      final episode = Episode(
        name: 'Part',
        url: 'part',
        season: 1,
        episode: 3,
        v2Number: 3,
        v2Season: 0,
      );
      final video = Episode(
        name: 'Video',
        url: 'video',
        v2Number: 4,
        v2Season: 2,
      );
      for (final (of, own) in [(episode, '0:3'), (video, '2:4')]) {
        final inV2 = sha256.convert(utf8.encode('$main|$own:none'));
        await storage().setEpisodeWatchOverrides({'$inV2': true});
        expect(repository.isWatched(main, of), isTrue, reason: own);

        await repository.setWatched(main, of, false);
        expect(repository.isWatched(main, of), isFalse, reason: own);
      }
      // A Special of that number is not the episode of season 1.
      expect(
        repository.getExplicitState(main, sampleEpisode(main, 1, 3)),
        isFalse,
        reason: 'its own mark, set above',
      );
      final other = showUrl('616');
      await repository.setWatched(other, sampleEpisode(other, 0, 3), true);
      expect(
        repository.getExplicitState(other, sampleEpisode(other, 1, 3)),
        isNull,
      );
    });

    test('a mark on an episode with a number is not one on the entry without '
        'a number at that place', () async {
      final main = showUrl('614');
      final repository = backend.container.read(episodeWatchRepositoryProvider);
      final special = Episode(
        name: 'Special',
        url: '$main/watch/special',
        season: 1,
        episode: 3,
        numberIsPlace: true,
      );
      await repository.setWatched(main, sampleEpisode(main, 1, 3), true);
      expect(repository.getExplicitState(main, special), isNull);
      expect(repository.isWatched(main, special), isFalse);
    });

    test('a repository in use sees a mark written through the seam, as an '
        'import writes it', () async {
      final main = showUrl('611');
      final repository = backend.container.read(episodeWatchRepositoryProvider);
      final episode = sampleEpisode(main, 3, 4);
      final key = sha256.convert(utf8.encode('$main|3:4:none')).toString();
      expect(repository.getExplicitState(main, episode), isNull);

      await storage().setEpisodeWatchOverrides({key: true});

      expect(repository.getExplicitState(main, episode), isTrue);
      expect(repository.isWatched(main, episode), isTrue);
    });
  });
}
