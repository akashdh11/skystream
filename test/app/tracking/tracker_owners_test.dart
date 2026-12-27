/// What waits belongs to an account, over the app's own parts (plan 6E, task
/// 6E-8): the sign-ins in the secure store and the database, the queue, the teller
/// and the clients, as `trackingOverrides()` joins them. The app is killed wherever
/// one person's sign-in takes another's place, and starts again on the same device.
///
/// The plan's table is in `test/features/accounts/tracker_owners_test.dart`, the
/// sign-ins by themselves in `test/common/tracking/tracker_sessions_test.dart`.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart'
    show ProviderContainer;
import 'package:sky_data/sky_data.dart'
    show AppDatabase, TrackerSyncStore, TrackerTokens;
import 'package:skystream/app/tracking/tracking_overrides.dart';
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/data/data_providers.dart'
    show
        dataReadyProvider,
        preferencesProvider,
        secureStoreProvider,
        trackerSyncStoreProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/common/tracking/tracker_clients.dart';
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show trackerSessionProvider, trackerUpkeepProvider;
import 'package:skystream/common/tracking/trakt_providers.dart'
    show traktClientIdProvider, traktClientSecretProvider;
import 'package:skystream/common/tracking/watch_tracker.dart'
    show watchTrackerProvider;
import 'package:skystream/features/accounts/application/accounts_providers.dart'
    show networkReturnsSourceProvider, trackerReportsProvider;
import 'package:skystream/features/accounts/application/tracker_teller.dart'
    show kTrackerBreath;

import '../../common/tracking/support/session_rig.dart'
    show DeviceStore, msOf, now, secretNames, sessionTest;
import '../../features/accounts/support/reports_rig.dart';
import '../../support/test_logging.dart' show expectLogHoldsNone;

const _trakt = Tracker.trakt;

/// The question whose Trakt's sign-in is.
const _who = Asked.traktOwner;

/// What Trakt is told of episode [number], seen to its end.
String _seen(int number) => 'trakt stop 100 tt9 s1e$number';

/// The four services, and Trakt's sign-in address: a renewal gives a new pair to
/// whoever the last one was for.
final class _Network implements HttpClientAdapter {
  final TrackerServices services = TrackerServices();
  int renewals = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.uri.host != 'auth.trakt.tv') {
      return services.fetch(options, requestStream, cancelFuture);
    }
    renewals++;
    final sent = [await for (final chunk in requestStream!) ...chunk];
    final spent = (jsonDecode(utf8.decode(sent)) as Map)['refresh_token'];
    final pair = _pairOf(int.parse('$spent'.split(' ').last));
    return ResponseBody.fromString(
      jsonEncode({
        'access_token': pair.access,
        'refresh_token': pair.refresh,
        'expires_in': const Duration(days: 1).inSeconds,
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

TrackerTokens _pairOf(int person) => TrackerTokens(
  access: wordOf(person),
  refresh: 'renewal of $person',
  expiresAt: now.add(const Duration(days: 1)),
);

/// The app on one device, over as many launches as a case needs.
final class _App {
  final AppDatabase db = AppDatabase.memory();
  final DeviceStore device = DeviceStore();
  final _Network network = _Network();

  /// The app's version, which an update changes before [launch].
  String version = '3.0.0 +50';

  TrackerServices get services => network.services;

  ProviderContainer? _running;
  ProviderContainer get _container => _running!;

  /// The app starts. One that runs is killed first.
  Future<void> launch() async {
    _running?.dispose();
    final store = TrackerSyncStore(db);
    await store.warm();
    final prefs = await settingsAfterTheImport();
    _running = ProviderContainer(
      overrides: [
        ...trackingOverrides(),
        trackerSyncStoreProvider.overrideWithValue(store),
        preferencesProvider.overrideWithValue(prefs),
        secureStoreProvider.overrideWithValue(device),
        dataReadyProvider.overrideWith((ref) async {}),
        keptAppVersionProvider.overrideWith((ref) async => version),
        skyDioProvider.overrideWithValue(Dio()..httpClientAdapter = network),
        traktClientIdProvider.overrideWithValue('this app'),
        traktClientSecretProvider.overrideWithValue('this app'),
        simklClientIdProvider.overrideWithValue('this app'),
        malClientIdProvider.overrideWithValue('this app'),
        aniListClientIdProvider.overrideWithValue('this app'),
        networkReturnsSourceProvider.overrideWithValue(
          () => const Stream<void>.empty(),
        ),
      ],
    );
  }

  Future<void> close() async {
    _running?.dispose();
    await db.close();
  }

  /// Lets everything run that has nothing to wait for.
  Future<void> settle() => pumpEventQueue(times: 200);

  TrackerSession of(Tracker tracker) =>
      _container.read(trackerSessionProvider(tracker));

  Future<void> signIn(int person, [Tracker tracker = _trakt]) async {
    await of(tracker).connected(_pairOf(person));
    await settle();
  }

  /// The round, as start-up runs it.
  Future<void> round() async {
    await _container.read(trackerUpkeepProvider).run();
    await _container.read(trackerReportsProvider).wake();
    await settle();
  }

  /// Episode [number] was watched to its end.
  Future<void> watched(int number) async {
    await _container
        .read(watchTrackerProvider)
        .markWatched(showOf(), episodeAt(1, number), sessionKey: '');
    await settle();
  }

  /// A mark of [tracker]'s sign-in in the database, and the queue there.
  Future<String?> mark(String key, [Tracker tracker = _trakt]) =>
      TrackerSyncStore(db).read(tracker.storedName, key);
  Future<void> setMark(String key, String value) =>
      TrackerSyncStore(db).write(_trakt.storedName, key, value);
  Future<String?> get queue =>
      TrackerSyncStore(db)
          .read(TrackerSyncStore.outboxService, TrackerSyncStore.outboxKey);
  Future<void> setQueue(List<Object> rows) => TrackerSyncStore(db).write(
    TrackerSyncStore.outboxService,
    TrackerSyncStore.outboxKey,
    jsonEncode(rows),
  );
}

/// A case after which nobody's id has gone out or stands in the log.
void _appTest(String description, Future<void> Function(_App app) body) =>
    sessionTest(description, () async {
      final app = _App();
      addTearDown(app.close);
      await body(app);
      expect(app.services.saidAnId, isFalse);
      expectLogHoldsNone([ownersHold]);
    });

/// A report as the app kept it before this task: episode [number], a day ago.
Map<String, Object?> _oldRow(int number) => {
  'key': 'markWatched|show|1x$number|s1e$number|',
  'op': 'markWatched',
  'progress': 1.0,
  'lookedUpFit': true,
  'at': now.subtract(const Duration(days: 1)).millisecondsSinceEpoch,
  'owed': ['trakt'],
  'delivered': <String>[],
  'item': {
    'title': 'A show nobody may read of',
    'url': 'show',
    'type': 'anime',
    'tmdbId': null,
    'imdbId': 'tt9',
    'syncData': null,
  },
  'episode': {
    'name': 'E$number',
    'url': 's1e$number',
    'season': 1,
    'number': number,
  },
};

void main() {
  _appTest('each service is asked once who has signed in there, and the next '
      'launch knows them', (app) async {
    await app.launch();
    for (final tracker in Tracker.values) {
      await app.signIn(1, tracker);
    }
    Future<void> expectKnown() async {
      expect(app.services.asked, ownerAsked.values);
      for (final tracker in Tracker.values) {
        expect(app.of(tracker).owner, ownerOf(tracker, 1));
        expect(await app.mark('owner', tracker), ownerOf(tracker, 1));
      }
    }

    await expectKnown();
    await app.launch();
    await app.round();
    await expectKnown();
  });

  _appTest('a sign-in from before this task, with ten reports that wait: each '
      'goes once, and the round learns whose they are with one renewal', (
    app,
  ) async {
    final names = secretNames[_trakt]!;
    final pair = _pairOf(1);
    app.device.entries.addAll({
      names.access: pair.access,
      names.refresh!: pair.refresh!,
      names.expiry!: msOf(pair.expiresAt!),
    });
    await app.setMark('account', 'connected');
    await app.setMark('renewed', msOf(now.subtract(const Duration(days: 8))));
    await app.setQueue([
      for (var number = 1; number <= 10; number++) _oldRow(number),
    ]);

    await app.launch();
    await app.round();
    expect(app.services.told, [
      for (var number = 1; number <= 10; number++) _seen(number),
    ]);
    expect(await app.queue, isNull);
    expect(app.services.count(_who), 1);
    expect(app.network.renewals, 1);
    expect(await app.mark('owner'), ownerOf(_trakt, 1));

    await app.round();
    expect(app.services.count(_who), 1);
    expect(app.network.renewals, 1);
  });

  for (final ended in [false, true]) {
    group("person 2 signs in over person 1's sign-in, which "
        '${ended ? 'has ended' : 'still works'}, and the app is killed', () {
      for (final (written, moment) in [
        (0, 'before the first name of the new pair'),
        (1, 'after its first name'),
        (2, 'after its second name'),
        (3, 'before anybody knows who that is'),
      ]) {
        _appTest('$moment: nothing that person 1 watched goes out as '
            "person 2's", (app) async {
          await app.launch();
          app.services.down.add(Asked.trakt);
          await app.signIn(1);
          await app.watched(4);
          if (ended) {
            await app.setMark('account', 'ended');
            await app.launch();
          }
          expect(app.of(_trakt).owner, ownerOf(_trakt, 1));
          expect(await app.queue, contains(ownerOf(_trakt, 1)));

          if (written == 3) app.services.hold(_who);
          app.device.changesLeft = written;
          app.of(_trakt).connected(_pairOf(2)).ignore();
          await app.settle();
          expect(await app.mark('owner'), isNull);

          app.device.changesLeft = null;
          app.services.down.clear();
          // After an update, an ended sign-in is tried once more.
          app.version = '3.0.1 +51';
          await app.launch();
          await app.round();
          // The store still held person 1's pair.
          final ones = [if (ended && written == 0) _seen(4)];
          expect(app.services.told, ones);
          expect(app.services.askedAs, isNot(contains((2, Asked.trakt))));
          expect(await app.queue, isNull);

          await app.signIn(2);
          await app.watched(9);
          if (ones.isNotEmpty) {
            // Trakt has just been told of the other.
            await Future<void>.delayed(kTrackerBreath);
            await app.settle();
          }
          expect(app.services.told, [...ones, _seen(9)]);
          expect(app.services.askedAs, contains((2, Asked.trakt)));
          expect(await app.mark('owner'), ownerOf(_trakt, 2));
        });
      }
    });
  }
}
