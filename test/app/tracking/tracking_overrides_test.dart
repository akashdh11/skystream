/// How the trackers are joined to the app (plan 6E, task 6E-6b): the player's
/// tracker is the accounts', and a sign-out takes along what waits.
library;

import 'package:dio/dio.dart' show Dio;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart'
    show ProviderContainer;
import 'package:sky_data/sky_data.dart'
    show AppDatabase, TrackerSyncStore, TrackerTokens;
import 'package:skystream/app/tracking/tracking_overrides.dart';
import 'package:skystream/common/data/data_providers.dart'
    show
        dataReadyProvider,
        preferencesProvider,
        secureStoreProvider,
        trackerSyncStoreProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show trackerSessionProvider;
import 'package:skystream/common/tracking/watch_tracker.dart'
    show watchTrackerProvider;
import 'package:skystream/features/accounts/application/accounts_providers.dart'
    show networkReturnsSourceProvider;

import '../../features/accounts/support/reports_rig.dart';
import '../../support/memory_secure_store.dart';

void main() {
  test("the player's reports go to the accounts' queue, and a sign-out takes "
      'them off it', () async {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final store = TrackerSyncStore(db);
    await store.warm();
    final services = TrackerServices();
    final container = ProviderContainer(
      overrides: [
        ...trackingOverrides(),
        trackerSyncStoreProvider.overrideWithValue(store),
        secureStoreProvider.overrideWithValue(MemorySecureStore()),
        dataReadyProvider.overrideWith((ref) async {}),
        preferencesProvider.overrideWithValue(await settingsAfterTheImport()),
        skyDioProvider.overrideWithValue(Dio()..httpClientAdapter = services),
        networkReturnsSourceProvider.overrideWithValue(
          () => const Stream<void>.empty(),
        ),
      ],
    );
    addTearDown(container.dispose);
    Future<String?> kept() =>
        store.read(TrackerSyncStore.outboxService, TrackerSyncStore.outboxKey);
    final session = container.read(trackerSessionProvider(Tracker.trakt));
    await session.connected(const TrackerTokens(access: 'made-up'));

    // This build has no id at Trakt, so the report stays.
    await container
        .read(watchTrackerProvider)
        .markWatched(showOf(), episodeAt(1, 4), sessionKey: 'a viewing');
    await pumpEventQueue();
    expect(await kept(), contains('"owed":["trakt"]'));

    await session.signOut();
    expect(await kept(), isNull);
    expect(services.asked, isEmpty);
  });
}
