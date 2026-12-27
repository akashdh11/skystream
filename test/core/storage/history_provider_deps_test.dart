/// `WatchHistory.saveProgress` reads the switch that turns Continue Watching
/// off from the app's preferences.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show ChosenTracks;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';

import '../../support/memory_preferences.dart';
import '../../support/no_storage.dart';
import 'contract/support.dart' show filmUrl, sampleItem;

/// What the database says when it is closing under a write (plan 2A).
class _Closed implements Exception {
  const _Closed();
}

/// A history that lists nothing and keeps the URL of each title it is told to
/// save. Given [fails], each save throws it instead; given [gate], each save
/// waits for it first.
class _Saved extends HistoryRepository {
  _Saved() : super(NoStorage());

  final List<String> urls = <String>[];

  Object? fails;

  Completer<void>? gate;

  @override
  List<HistoryItem> getWatchHistory() => const <HistoryItem>[];

  @override
  Future<void> saveProgress(
    MultimediaItem item,
    int position,
    int duration, {
    String? lastStreamUrl,
    String? lastEpisodeUrl,
    int? season,
    int? episode,
    String? episodeTitle,
    String? episodePosterUrl,
    bool moves = true,
  }) async {
    if (gate case final wait?) await wait.future;
    if (fails case final failure?) throw failure;
    urls.add(item.url);
  }

  @override
  Future<void> keepTracks(String url, ChosenTracks tracks) async {
    if (gate case final wait?) await wait.future;
    if (fails case final failure?) throw failure;
    urls.add('$url ${tracks.audio}');
  }
}

void main() {
  test(
    'saveProgress asks the preferences for the switch, every time',
    () async {
      final preferences = MemoryPreferences();
      final saved = _Saved();
      final container = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWithValue(preferences),
          historyRepositoryProvider.overrideWithValue(saved),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(watchHistoryProvider.notifier);

      await notifier.saveProgress(sampleItem(filmUrl('800')), 10, 100);
      await preferences.setRaw('watch_history_enabled', false);
      await notifier.saveProgress(sampleItem(filmUrl('801')), 10, 100);
      await preferences.setRaw('watch_history_enabled', true);
      await notifier.saveProgress(sampleItem(filmUrl('802')), 10, 100);

      expect(saved.urls, [filmUrl('800'), filmUrl('802')]);
    },
  );

  test('with the history switched off no choice of tracks is kept', () async {
    final preferences = MemoryPreferences();
    final saved = _Saved();
    final container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(preferences),
        historyRepositoryProvider.overrideWithValue(saved),
      ],
    );
    addTearDown(container.dispose);
    final notifier = container.read(watchHistoryProvider.notifier);
    await preferences.setRaw('watch_history_enabled', false);
    await notifier.keepTracks('film', (audio: 'ja', subtitle: null));
    expect(saved.urls, isEmpty);
    await preferences.setRaw('watch_history_enabled', true);
    await notifier.keepTracks('film', (audio: 'ko', subtitle: null));
    expect(saved.urls, ['film ko']);
  });

  test(
    'a choice of tracks that the store can’t take is logged, and an error is '
    'not hidden while the app runs',
    () async {
      final saved = _Saved()..fails = const _Closed();
      final container = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWithValue(MemoryPreferences()),
          historyRepositoryProvider.overrideWithValue(saved),
        ],
      );
      final notifier = container.read(watchHistoryProvider.notifier);
      const ja = (audio: 'ja', subtitle: null);
      await notifier.keepTracks('film', ja);
      expect(talker.history.last.message, 'History: tracks not kept (_Closed)');
      saved.fails = StateError('a bug');
      await expectLater(notifier.keepTracks('film', ja), throwsStateError);
      // As in the write of a place: the player lets go of it as the app closes.
      saved.gate = Completer<void>();
      final write = notifier.keepTracks('film', ja);
      container.dispose();
      saved.gate!.complete();
      await write;
      expect(saved.urls, isEmpty);
    },
  );

  // The player fires its progress writes and forgets them, so a write that
  // fails must end in the provider: an error out of it would be uncaught. On a
  // device the database closed under a write as a QoE row ended (plan 2A).
  List<String> warnings() => [
    for (final data in talker.history)
      if ((data.message ?? '').startsWith('History: progress not saved'))
        data.message!,
  ];

  test('a progress write the store fails is logged and goes no further, but '
      'an error is not hidden while the app runs', () async {
    final saved = _Saved()..fails = const _Closed();
    final container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(MemoryPreferences()),
        historyRepositoryProvider.overrideWithValue(saved),
      ],
    );
    addTearDown(container.dispose);
    final notifier = container.read(watchHistoryProvider.notifier);
    final before = warnings().length;

    await notifier.saveProgress(sampleItem(filmUrl('803')), 10, 100);
    expect(saved.urls, isEmpty);
    expect(warnings().skip(before), ['History: progress not saved (_Closed)']);

    saved.fails = StateError('a bug');
    await expectLater(
      notifier.saveProgress(sampleItem(filmUrl('804')), 10, 100),
      throwsStateError,
    );
  });

  // Drift says a statement sent after the connection closed with a StateError,
  // not an Exception: a write queued behind one the close interrupted meets it
  // once the app, or a test, has let the provider go (review M-2).
  test('a write that fails after the provider has gone is dropped, even as an '
      'error', () async {
    final saved = _Saved()..gate = Completer<void>();
    final container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(MemoryPreferences()),
        historyRepositoryProvider.overrideWithValue(saved),
      ],
    );
    final notifier = container.read(watchHistoryProvider.notifier);

    final write = notifier.saveProgress(sampleItem(filmUrl('805')), 10, 100);
    container.dispose();
    saved.fails = StateError(
      'Tried to send Request over isolate channel, but the connection was '
      'closed!',
    );
    saved.gate!.complete();

    await write;
    expect(saved.urls, isEmpty);
  });
}
