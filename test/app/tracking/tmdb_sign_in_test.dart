// TMDB's account over the app's own parts, as `trackingOverrides()` joins them (batch 2,
// part B): the sign-in in the secure store and the database, the film that waits, and the
// sign-out. The account by itself is in test/common/tmdb_account.
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        SecureKeys,
        TmdbEndpoints,
        TrackerSyncStore,
        TrackerTokens;
import 'package:skystream/app/tracking/tracking_overrides.dart';
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/data/data_providers.dart'
    show
        dataReadyProvider,
        preferencesProvider,
        secureStoreProvider,
        trackerSyncStoreProvider;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbEndpointsProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/common/tmdb_account/tmdb_account.dart';
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/common/tracking/tracker_clients.dart'
    show tmdbAccountKeyProvider;
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show trackerSessionProvider;

import '../../common/tracking/support/session_rig.dart'
    show DeviceStore, sessionTest;
import '../../features/accounts/support/reports_rig.dart'
    show settingsAfterTheImport;
import '../../support/test_logging.dart' show expectLogHoldsNone;
import '../../support/tmdb_account_stand_in.dart';

const _tmdb = TitleAccount.tmdb;
const _word = 'a stand-in for a session';

void main() {
  late AppDatabase db;
  late DeviceStore device;
  late StandInTmdb tmdb;
  ProviderContainer? running;

  /// The app starts. One that runs is killed first.
  Future<ProviderContainer> launch() async {
    running?.dispose();
    final store = TrackerSyncStore(db);
    await store.warm();
    return running = ProviderContainer(
      overrides: [
        ...trackingOverrides(),
        trackerSyncStoreProvider.overrideWithValue(store),
        preferencesProvider.overrideWithValue(await settingsAfterTheImport()),
        secureStoreProvider.overrideWithValue(device),
        dataReadyProvider.overrideWith((ref) async {}),
        keptAppVersionProvider.overrideWith((ref) async => '3.0.0 +50'),
        skyDioProvider.overrideWithValue(Dio()..httpClientAdapter = tmdb),
        tmdbAccountKeyProvider.overrideWithValue('this app'),
        tmdbEndpointsProvider.overrideWithValue(
          const TmdbEndpoints(api: 'https://tmdb.example/3'),
        ),
      ],
    );
  }

  Future<void> settle() => pumpEventQueue(times: 200);
  Future<String?> kept(String name) =>
      TrackerSyncStore(db).read(_tmdb.storedName, name);
  // Beside the trackers' reports, whose fate it has with Reset Data and a backup.
  Future<String?> waiting() =>
      TrackerSyncStore(db)
          .read(TrackerSyncStore.outboxService, 'tmdb-watched-films');

  setUp(() {
    db = AppDatabase.memory();
    device = DeviceStore();
    tmdb = StandInTmdb(listed: [film(7)]);
    running = null;
  });
  tearDown(() async {
    running?.dispose();
    await db.close();
  });

  sessionTest('a sign-in is kept where the trackers have theirs, and TMDB is '
      'asked once whose it is', () async {
    var app = await launch();
    await app
        .read(trackerSessionProvider(_tmdb))
        .connected(const TrackerTokens(access: _word));
    await settle();
    expect(device.entries, {SecureKeys.tmdbSession: _word});
    expect(await kept('account'), 'connected');
    expect(await kept('owner'), '548');

    app = await launch();
    await app.read(dataReadyProvider.future);
    expect(app.read(signedInTmdbAccountProvider), isNotNull);
    expect(app.read(trackerSessionProvider(_tmdb)).owner, '548');
    await app.read(tmdbAccountProvider).stateOf(film(7));
    expect(tmdb.asked, ['GET /account', 'GET /movie/7/account_states']);
    expectLogHoldsNone([_word, '548', 'this app']);
  });

  sessionTest(
    'a sign-out has TMDB forget the session, and nothing of it is left '
    'on the device, a film that waits neither',
    () async {
      final app = await launch();
      final session = app.read(trackerSessionProvider(_tmdb));
      await session.connected(const TrackerTokens(access: _word));
      await settle();
      tmdb.status = 0;
      await app.read(tmdbAccountProvider).filmWatched('7');
      expect(await waiting(), contains('548'));

      tmdb.status = null;
      await session.signOut();
      await settle();
      expect(tmdb.asked.last, 'DELETE /authentication/session');
      expect(device.entries, isEmpty);
      expect(await kept('owner'), isNull);
      expect(await waiting(), isNull);
      expect(app.read(signedInTmdbAccountProvider), isNull);
      expect(tmdb.listed, [film(7)]);
      expectLogHoldsNone([_word, '548', 'this app']);
    },
  );
}
