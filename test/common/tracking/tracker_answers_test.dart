// What each service's answers make of a sign-in (plan 6E, task 6E-5b; Ruling
// 6E-R2): the app's own providers, clients and sessions over a scripted
// network. Only the service's own word ends a sign-in: `invalid_grant` from the
// address that renews, and AniList's "Invalid token", since that one can't be
// renewed. A wrong id in the build, a refusal of the app, too many requests, an
// outage, no answer and a web page end nothing.
//
// The ids and tokens are plain words, and no log line may hold one of them.
library;

import 'dart:convert' show utf8;

import 'package:dio/dio.dart' show Dio, DioExceptionType, RequestOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        TrackerBlocked,
        TrackerEnded,
        TrackerOffline,
        TrackerRateLimited,
        TrackerSyncStore,
        TrackerTitle,
        TrackerUnreadable,
        TrackerWrongApp;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/data/data_providers.dart'
    show dataReadyProvider, secureStoreProvider, trackerSyncStoreProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/common/tracking/tracker_clients.dart';
import 'package:skystream/common/tracking/tracker_sessions.dart';
import 'package:skystream/common/tracking/trakt_providers.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

import 'support/session_rig.dart';

import '../../support/first_profile.dart';

/// The app with [tracker] signed in, on a scripted network.
final class _App {
  _App._(this.device, this.container, this.network);

  final DeviceStore device;
  final ProviderContainer container;
  final ScriptedAdapter network;

  /// [token] is the one it is signed in with; `pin`, of Simkl's old app, has no
  /// renewal token. Without [ids] the build was given none.
  static Future<_App> signedIn(
    Tracker tracker, {
    String token = 'first',
    bool ids = true,
  }) async {
    String given(String id) => ids ? id : '';
    final names = secretNames[tracker]!;
    final device = DeviceStore({
      names.access: token,
      if (names.refresh case final refresh? when token != 'pin')
        refresh: 'first renewal',
    });
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final marks = TrackerSyncStore(db);
    await marks.warm();
    await marks.write(tracker.storedName, 'account', 'connected');
    final network = ScriptedAdapter();
    final container = ProviderContainer(
      overrides: [
        skyDioProvider.overrideWith((ref) {
          final dio = Dio()..httpClientAdapter = network;
          ref.onDispose(dio.close);
          return dio;
        }),
        dataReadyProvider.overrideWith((ref) async {}),
        trackerSyncStoreProvider.overrideWithValue(marks),
        firstProfileOpen,
        secureStoreProvider.overrideWithValue(device),
        keptAppVersionProvider.overrideWith((ref) async => '3.0.0 +50'),
        traktClientIdProvider.overrideWithValue(given('trakt app')),
        traktClientSecretProvider.overrideWithValue(given('trakt word')),
        simklClientIdProvider.overrideWithValue(given('simkl app')),
        simklOldClientIdProvider.overrideWithValue(given('simkl pin app')),
        malClientIdProvider.overrideWithValue(given('mal app')),
        malClientSecretProvider.overrideWithValue(given('mal word')),
        aniListClientIdProvider.overrideWithValue(given('anilist app')),
      ],
    );
    addTearDown(container.dispose);
    return _App._(device, container, network);
  }

  TrackerSession of(Tracker tracker) =>
      container.read(trackerSessionProvider(tracker));

  /// A request to [tracker]'s service through its own client.
  Future<Object?> ask(Tracker tracker) => of(tracker).call<Object?>(
    (access) async => switch (tracker) {
      Tracker.trakt =>
        await container.read(traktClientProvider).playback(token: access.token),
      Tracker.simkl =>
        await container
            .read(simklClientProvider)
            .startWatching(
              const TrackerTitle.series(tmdbId: 1),
              access: access.simkl,
            )
            .then((_) => null),
      Tracker.myAnimeList =>
        await container.read(malClientProvider).entry(1, token: access.token),
      Tracker.aniList =>
        await container
            .read(aniListAccountClientProvider)
            .entry(1, token: access.token),
    },
  );

  void answer(Object body, {int status = 200}) =>
      network.enqueue(ScriptedAnswer.json(body, status: status));

  /// What the calls said, as `<method> <host><path>`.
  List<String> get asked => [
    for (final call in network.calls)
      '${call.method} ${call.uri.host}${call.uri.path}',
  ];
}

/// The service's refusal of a token.
void _refuse(_App app, Tracker tracker) => switch (tracker) {
  Tracker.trakt => app.answer({'error': 'unauthorized'}, status: 401),
  Tracker.simkl => app.answer({'error': 'user_token_failed'}, status: 401),
  Tracker.myAnimeList => app.answer({'error': 'invalid_token'}, status: 401),
  Tracker.aniList => app.answer({
    'errors': [
      {'message': 'Invalid token', 'status': 400},
    ],
  }, status: 400),
};

ScriptedAnswer _page(int status) => ScriptedAnswer.bytes(
  utf8.encode('<html><body>Sign in to the network</body></html>'),
  status: status,
  headers: {
    'content-type': ['text/html'],
  },
);

/// What a request holds, the headers and the body, to look for a word in.
String _held(RequestOptions call) => '${call.headers} ${call.data}';

/// A case, whose log must hold no token, id or secret at its end.
void _answersTest(String description, Future<void> Function() body) =>
    sessionTest(description, () async {
      await body();
      for (final entry in talker.history) {
        for (final word in const [
          'first',
          'renewed renewal',
          'simkl_at_',
          'trakt app',
          'trakt word',
          'simkl app',
          'simkl pin app',
          'mal app',
          'mal word',
        ]) {
          expect('${entry.message}'.contains(word), isFalse, reason: word);
        }
      }
    });

void main() {
  final renewing = [Tracker.trakt, Tracker.simkl, Tracker.myAnimeList];

  _answersTest(
    'a refused session that a renewal says is over has ended',
    () async {
      for (final tracker in renewing) {
        for (final status in [400, 401]) {
          final app = await _App.signedIn(tracker);
          _refuse(app, tracker);
          app.answer({'error': 'invalid_grant'}, status: status);
          expect(await failureOf(app.ask(tracker)), TrackerEnded);
          expect(app.network.calls, hasLength(2), reason: tracker.title);
          expect(
            app.of(tracker).account,
            TrackerAccount.ended,
            reason: '${tracker.title}, $status',
          );
          expect(app.device.of(tracker).$1, 'first', reason: 'it stays');
        }
      }
    },
  );

  _answersTest('nothing else a renewal comes back with ends one', () async {
    final answers = <(String, ScriptedAnswer, Type)>[
      (
        'the build has a wrong id',
        ScriptedAnswer.json({'error': 'invalid_client'}, status: 401),
        TrackerWrongApp,
      ),
      ('too many', ScriptedAnswer.json({}, status: 429), TrackerRateLimited),
      ('an outage', ScriptedAnswer.json({}, status: 503), TrackerOffline),
      (
        'no answer',
        ScriptedAnswer.error(DioExceptionType.connectionTimeout),
        TrackerOffline,
      ),
      ("a hotel's page", _page(200), TrackerBlocked),
      ('a page that refuses', _page(403), TrackerBlocked),
      ('words nobody knows', ScriptedAnswer.json([1]), TrackerUnreadable),
    ];
    for (final tracker in renewing) {
      for (final (what, answer, failure) in answers) {
        final app = await _App.signedIn(tracker);
        _refuse(app, tracker);
        app.network.enqueue(answer);
        final where = '${tracker.title}: $what';
        expect(await failureOf(app.ask(tracker)), failure, reason: where);
        expect(
          app.of(tracker).account,
          TrackerAccount.connected,
          reason: where,
        );
      }
    }
  });

  _answersTest("AniList's session ends with its own word, and with no other "
      'answer', () async {
    final gone = await _App.signedIn(Tracker.aniList);
    _refuse(gone, Tracker.aniList);
    expect(await failureOf(gone.ask(Tracker.aniList)), TrackerEnded);
    expect(gone.network.calls, hasLength(1), reason: 'nothing renews it');
    expect(gone.of(Tracker.aniList).account, TrackerAccount.ended);

    for (final answer in [
      ScriptedAnswer.json({'errors': <Object>[]}, status: 403),
      ScriptedAnswer.json({}, status: 429),
      ScriptedAnswer.json({}, status: 500),
      _page(403),
      ScriptedAnswer.error(DioExceptionType.connectionError),
    ]) {
      final app = await _App.signedIn(Tracker.aniList);
      app.network.enqueue(answer);
      expect(await failureOf(app.ask(Tracker.aniList)), isNot(TrackerEnded));
      expect(app.of(Tracker.aniList).account, TrackerAccount.connected);
    }
  });

  _answersTest('a renewal goes to the address that signs in, with the ids of '
      'the build, and the request goes out again with the new token', () async {
    for (final (tracker, address, id, secret) in [
      (Tracker.trakt, 'POST auth.trakt.tv/oauth/token', 'trakt app', true),
      (Tracker.simkl, 'POST api.simkl.com/oauth2/token', 'simkl app', false),
      (
        Tracker.myAnimeList,
        'POST myanimelist.net/v1/oauth2/token',
        'mal app',
        true,
      ),
    ]) {
      final app = await _App.signedIn(tracker);
      _refuse(app, tracker);
      app
        ..answer({
          'access_token': 'renewed',
          'refresh_token': 'renewed renewal',
          'expires_in': 86400,
        })
        ..answer(tracker == Tracker.trakt ? <Object>[] : <String, Object>{});
      // What the last answer means is the client's to know: here it only counts
      // that the request went out again.
      await app.ask(tracker).then((_) {}, onError: (_) {});
      expect(app.asked, hasLength(3), reason: tracker.title);
      expect(app.asked[1], address);
      expect(app.asked[2], app.asked[0]);
      final [first, renewal, second] = app.network.calls;
      expect(_held(first), contains('Bearer first'));
      expect(_held(renewal), contains('first renewal'));
      expect(_held(renewal), contains(id));
      expect(_held(renewal).contains(' word'), secret, reason: tracker.title);
      expect(_held(second), contains('Bearer renewed'));
      await pumpEventQueue();
      expect(app.device.of(tracker).$1, 'renewed');
      expect(app.device.of(tracker).$2, 'renewed renewal');
    }
  });

  _answersTest("a session of Simkl's old app goes on in that app's name, and "
      'ends when it is refused; one of the new app that lost its renewal token '
      'keeps the new name', () async {
    for (final (token, name) in [
      ('pin', 'simkl pin app'),
      ('simkl_at_lost', 'simkl app'),
    ]) {
      final app = await _App.signedIn(Tracker.simkl, token: token);
      app.device.entries.remove(secretNames[Tracker.simkl]!.refresh);
      app.answer(<String, Object>{});
      await app.ask(Tracker.simkl).then((_) {}, onError: (_) {});
      final call = app.network.calls.single;
      final said = '${call.uri} ${_held(call)}'.replaceAll(
        RegExp(r'%20|\+'),
        ' ',
      );
      expect(said, contains(name), reason: 'the app that issued the token');
      _refuse(app, Tracker.simkl);
      expect(await failureOf(app.ask(Tracker.simkl)), TrackerEnded);
      expect(app.network.calls, hasLength(2), reason: 'no renewal was asked');
    }
  });

  _answersTest('a sign-out tells the services that can be told, and nobody '
      'hears when that fails', () async {
    for (final (tracker, token, address) in [
      (Tracker.trakt, 'first', 'POST auth.trakt.tv/oauth/revoke'),
      (Tracker.simkl, 'first', 'POST api.simkl.com/oauth2/revoke'),
      (Tracker.simkl, 'pin', null),
      (Tracker.myAnimeList, 'first', null),
      (Tracker.aniList, 'first', null),
    ]) {
      final app = await _App.signedIn(tracker, token: token);
      app.answer({'error': 'broken'}, status: 500);
      await app.of(tracker).signOut();
      await pumpEventQueue();
      expect(app.asked, [?address], reason: '${tracker.title}, $token');
      expect(app.of(tracker).account, TrackerAccount.notConnected);
      expect(app.device.entries, isEmpty);
    }
  });

  _answersTest('a build without its ids renews nothing and asks nothing, and '
      'the sign-ins stand', () async {
    for (final tracker in renewing) {
      final app = await _App.signedIn(tracker, ids: false);
      // Without a token, a renewal comes first.
      app.device.entries.remove(secretNames[tracker]!.access);
      expect(await failureOf(app.ask(tracker)), TrackerWrongApp);
      expect(app.network.calls, isEmpty, reason: tracker.title);
      expect(app.of(tracker).account, TrackerAccount.connected);
    }
  });
}
