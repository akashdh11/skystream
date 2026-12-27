/// How the trackers' reports are wired (plan 6E, task 6E-6a): where the queue
/// lies, what it waits for, and who wakes it.
library;

import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart'
    show ProviderContainer;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        ImportStep,
        PrefKeys,
        Preferences,
        TrackerSyncStore,
        V2Importer;
import 'package:skystream/common/data/data_providers.dart'
    show dataReadyProvider, preferencesProvider, trackerSyncStoreProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show TrackerSessions, trackerSessionsProvider;
import 'package:skystream/features/accounts/accounts.dart';
import 'package:skystream/features/accounts/application/accounts_providers.dart'
    show networkReturnsSourceProvider;
import 'package:skystream/features/accounts/application/tracker_reports.dart'
    show TrackerReports;
import 'package:skystream/features/accounts/domain/tracker_report.dart'
    show WatchEvent;

import 'support/reports_rig.dart';

class _Sessions extends Fake implements TrackerSessions {
  final Map<Tracker, StandInSession> all = {
    for (final tracker in Tracker.values) tracker: StandInSession(),
  };
  int listeners = 0;

  @override
  TrackerSession of(SignInService service) => all[service]!;

  @override
  void Function() listen(void Function() changed) {
    listeners++;
    final ends = [for (final session in all.values) session.listen(changed)];
    return () {
      listeners--;
      for (final end in ends) {
        end();
      }
    };
  }
}

void main() {
  late AppDatabase db;
  late Preferences prefs;

  setUp(() async {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    db = AppDatabase.memory();
    addTearDown(db.close);
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    prefs = await Preferences.open();
  });

  Future<void> importIsOver() =>
      prefs.set(PrefKeys.v2ImportVersion, V2Importer.version);

  test("the queue lies where v2's lay, isn't read before the import is over, "
      'and wakes when a sign-in changes', () async {
    final store = TrackerSyncStore(db);
    final services = TrackerServices();
    final sessions = _Sessions();
    final ready = Completer<void>();
    final container = ProviderContainer(
      overrides: [
        trackerSyncStoreProvider.overrideWithValue(store),
        preferencesProvider.overrideWithValue(prefs),
        dataReadyProvider.overrideWith((ref) => ready.future),
        trackerSessionsProvider.overrideWithValue(sessions),
        skyDioProvider.overrideWithValue(Dio()..httpClientAdapter = services),
        networkReturnsSourceProvider.overrideWithValue(
          () => const Stream<void>.empty(),
        ),
      ],
    );
    addTearDown(container.dispose);
    Future<String?> kept() =>
        store.read(TrackerSyncStore.outboxService, TrackerSyncStore.outboxKey);

    sessions.all[Tracker.trakt]!.account = TrackerAccount.ended;
    final tracker = container.read(accountsWatchTrackerProvider);
    expect(sessions.listeners, 1);
    final marked = tracker.markWatched(
      showOf(),
      episodeAt(1, 4),
      sessionKey: 'a viewing',
    );
    await pumpEventQueue();
    expect(await kept(), isNull, reason: "v2's may still come");

    await importIsOver();
    ready.complete();
    await marked;
    expect(await kept(), contains('"owed":["trakt"]'));
    expect(services.asked, isEmpty);

    // A build without an id asks Trakt nothing, and the report waits.
    sessions.all[Tracker.trakt]!.account = TrackerAccount.connected;
    await pumpEventQueue();
    expect(services.asked, isEmpty);
    expect(container.read(trackerReportsProvider).waiting, hasLength(1));

    await container.read(trackerReportsProvider).drop(Tracker.trakt);
    expect(await kept(), isNull);

    container.dispose();
    expect(sessions.listeners, 0);
  });

  group("v2's reports that weren't sent", () {
    final kept = jsonEncode([
      {
        'key': 'markWatched|show|1x4|s1e4|',
        'op': 'markWatched',
        'progress': 1.0,
        'at': DateTime.now().millisecondsSinceEpoch,
        'attempts': 1,
        'next': 0,
        'delivered': <String>[],
        'item': {'title': 'A show', 'url': 'show', 'imdbId': 'tt9'},
        'episode': {'name': 'E4', 'url': 's1e4', 'season': 1, 'number': 4},
      },
    ]);

    /// The importer's record that [step] is over.
    Future<void> isOver(ImportStep step) => db.customStatement(
      'INSERT INTO import_checkpoints (step, version, state, read_count, '
      'written_count, skipped_count, pruned_count, verified, updated_at_ms, '
      "notes_json) VALUES ('${step.name}', ${V2Importer.version}, 'done', "
      "0, 0, 0, 0, 1, 1, '[]')",
    );

    /// The next launch, with the services that somebody is signed in to.
    Future<TrackerReports> launch([Set<Tracker> signedIn = const {}]) async {
      final sessions = _Sessions();
      for (final tracker in signedIn) {
        sessions.all[tracker]!.account = TrackerAccount.connected;
      }
      final container = ProviderContainer(
        overrides: [
          trackerSyncStoreProvider.overrideWithValue(TrackerSyncStore(db)),
          preferencesProvider.overrideWithValue(prefs),
          dataReadyProvider.overrideWith((ref) async {}),
          trackerSessionsProvider.overrideWithValue(sessions),
          skyDioProvider.overrideWithValue(
            Dio()..httpClientAdapter = TrackerServices(),
          ),
          networkReturnsSourceProvider.overrideWithValue(
            () => const Stream<void>.empty(),
          ),
        ],
      );
      addTearDown(container.dispose);
      final reports = container.read(trackerReportsProvider);
      await reports.wake();
      await pumpEventQueue();
      return reports;
    }

    Future<String?> onDisk() =>
        TrackerSyncStore(db)
            .read(TrackerSyncStore.outboxService, TrackerSyncStore.outboxKey);

    setUp(
      () => TrackerSyncStore(
        db,
      ).write(TrackerSyncStore.outboxService, TrackerSyncStore.outboxKey, kept),
    );

    test('outlive a launch that goes on without its sign-ins, and are owed to '
        'them in the next', () async {
      await isOver(ImportStep.settings);
      final without = await launch();
      expect(without.waiting, isEmpty);
      // One that is sent at once doesn't write over them either.
      await without.drop(Tracker.simkl);
      expect(await onDisk() == kept, isTrue);

      await isOver(ImportStep.secrets);
      await importIsOver();
      final next = await launch({Tracker.trakt});
      final report = next.waiting.single;
      expect((report.event, report.item.imdbId), (WatchEvent.watched, 'tt9'));
      expect(report.owed, {Tracker.trakt});
      expect(await onDisk(), isNotNull);
    });

    test('are read in the same launch when the sign-ins came and a later part '
        "didn't", () async {
      await isOver(ImportStep.settings);
      await isOver(ImportStep.secrets);
      expect((await launch({Tracker.trakt})).waiting, hasLength(1));
    });

    // Without a sign-in nobody is owed anything.
    test(
      'go as any other does once the import is over, however it ended',
      () async {
        await importIsOver();
        expect((await launch()).waiting, isEmpty);
        expect(await onDisk(), isNull);
      },
    );
  });
}
