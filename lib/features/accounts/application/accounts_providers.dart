/// The trackers' reports, wired to the app's sessions, clients and database.
/// `trackingOverrides()` in `lib/app` gives them to the player.
library;

import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart'
    show PrefKeys, TrackerSyncStore, V2Importer;
import 'package:skystream/common/data/data_providers.dart'
    show dataReadyProvider, preferencesProvider, trackerSyncStoreProvider;
import 'package:skystream/common/tracking/tracker_clients.dart'
    show aniListAccountClientProvider, malClientProvider, simklClientProvider;
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show trackerSessionsProvider;
import 'package:skystream/common/tracking/trakt_providers.dart'
    show traktClientProvider;
import 'package:skystream/features/accounts/application/accounts_watch_tracker.dart';
import 'package:skystream/features/accounts/application/film_watched.dart';
import 'package:skystream/features/accounts/application/network_returns.dart';
import 'package:skystream/features/accounts/application/tracker_reports.dart';
import 'package:skystream/features/accounts/application/tracker_teller.dart';

part 'accounts_providers.g.dart';

/// Tells the services. One for the app: it knows which of them asked for quiet.
@Riverpod(keepAlive: true)
TrackerTeller trackerTeller(Ref ref) {
  final sessions = ref.watch(trackerSessionsProvider);
  return TrackerTeller(
    session: sessions.of,
    trakt: () => ref.read(traktClientProvider),
    simkl: () => ref.read(simklClientProvider),
    mal: () => ref.read(malClientProvider),
    aniList: () => ref.read(aniListAccountClientProvider),
  );
}

/// What says that the device has a network again, listened to only while a report
/// waits. A test gives its own: the plugin's needs a platform.
@Riverpod(keepAlive: true)
Stream<void> Function() networkReturnsSource(Ref ref) => networkReturns;

/// The queue of the reports that must not get lost, in the row of the database
/// where v2's lay. A change of a sign-in wakes it.
@Riverpod(keepAlive: true)
TrackerReports trackerReports(Ref ref) {
  final sessions = ref.watch(trackerSessionsProvider);
  final store = ref.watch(trackerSyncStoreProvider);
  final reports = TrackerReports(
    readKept: () async {
      // Before that an import may still bring v2's.
      await ref.read(dataReadyProvider.future);
      final isOver =
          ref.read(preferencesProvider).peek(PrefKeys.v2ImportVersion) >=
          V2Importer.version;
      if (!isOver) {
        await store.warm();
        if (!store.secretsImported) throw const SignInsAwaited();
      }
      return store.read(
        TrackerSyncStore.outboxService,
        TrackerSyncStore.outboxKey,
      );
    },
    keep: (kept) => store.write(
      TrackerSyncStore.outboxService,
      TrackerSyncStore.outboxKey,
      kept,
    ),
    session: sessions.of,
    teller: ref.watch(trackerTellerProvider),
    networkReturns: ref.watch(networkReturnsSourceProvider),
  );
  ref
    ..onDispose(reports.close)
    ..onDispose(sessions.listen(() => unawaited(reports.wake())));
  return reports;
}

/// The queue isn't read in a launch that goes on without v2's sign-ins, by "Not
/// now", and so nothing is written over it either (plan 7A, R1): v2's reports
/// may lie there, and as long as nobody is signed in they would be owed to no
/// service and go. The next launch brings the sign-ins and reads both. A report
/// for somebody who signs in meanwhile is sent at once, and isn't kept.
final class SignInsAwaited implements Exception {
  const SignInsAwaited();
}

/// What the player tells of a play, and what it asks for the places of other
/// devices.
@Riverpod(keepAlive: true)
AccountsWatchTracker accountsWatchTracker(Ref ref) {
  final sessions = ref.watch(trackerSessionsProvider);
  return AccountsWatchTracker(
    accountOf: (tracker) => sessions.of(tracker).account,
    teller: ref.watch(trackerTellerProvider),
    reports: ref.watch(trackerReportsProvider),
    filmWatched: ref.watch(filmWatchedProvider),
  );
}
