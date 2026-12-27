// Plan 3H, Task 3H-4 (Ruling 3H-9, the app's level; I2, M3, N3): the token's
// secrecy, end to end. A planted token and client id go through the app's own
// network layer, clearance, drift, HTTP cache and talker, under every answer
// Trakt can give, and reach no log line, failure, state, error in the zone,
// file under the support folder, cache row or preference, and no host but
// Trakt's and TMDB's. The secure store is only read.
//
// The providers are the app's: the synced feed, Trakt's and TMDB's clients,
// and skyDioProvider's client with the app's real clearance (v2's interceptor,
// store and solver, the store's file in a support folder of the test's own,
// as 3A's end-to-end test has them), the app's database in that folder with
// the HTTP cache on it, and talker. The token is in a store in memory, the
// client id is traktClientIdProvider's, and the idle scheduler is one the test
// runs by hand. Only the network is scripted: skyDioProvider's adapter is a
// ScriptedAdapter answering api.trakt.tv's list and DELETE and TMDB's details
// and /find, none of them loopback, which the clearance would judge.
//
// Each answer runs twice (I2): as the list's answer, and as a remove's after a
// list of one title that a 200 lands. Each run is a container of its own over
// the same support folder, preferences and secure store, as one launch after
// another: the one before is disposed and its database closed first, and each
// marks somebody as signed in again, so a 401 ends its own run's sign-in alone.
// The feed is driven as Home drives it, listened
// to as Home's controller listens, its sync the one the idle scheduler
// recorded, run by hand. ScriptedAdapter plays its answers in order whatever
// the host, so each run queues Trakt's and TMDB's in the order they are asked,
// with titles of its own, none of which drift has stored.
//
// The runs go once, before the cases, which each read what they left. Each run
// goes in a zone of its own that keeps every error it is handed. talker's
// history is emptied before each run and checked after it, before any line
// could drop out of it, then kept whole, each entry with its level (Ruling
// 3H-30).
//
// They run under test(), with a binding for the memory-pressure bus the
// clients' providers read. flutter_test's mocked HttpClient is lifted, and a
// socket may open to the loopback alone: nothing here should open one at all.
//
// Both values are made up (Ruling 3H-9), and no case prints one: each compares
// them as truth values, counts the texts that hold them, or compares texts
// with both masked (Ruling 3H-30). Every title and id is made up.
@Timeout(Duration(seconds: 120))
library;

import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:io';
import 'dart:typed_data' show Uint8List;

import 'package:crypto/crypto.dart' show sha256;
import 'package:dio/dio.dart' show DioException, RequestOptions;
import 'package:flutter/foundation.dart' show debugPrint, mapEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart'
    show SharedPreferencesAsyncPlatform;
import 'package:shared_preferences_platform_interface/types.dart'
    show GetPreferencesParameters, PreferencesFilters, SharedPreferencesOptions;
import 'package:sky_core/sky_core.dart' show TmdbConfig;
import 'package:sky_data/sky_data.dart'
    show PrefKeys, Preferences, SecureKeys, kDatabaseFileName;
import 'package:sky_net/sky_net.dart' show DohResolver, SkyNetExtra;
import 'package:sky_test/sky_test.dart'
    show
        LoopbackOnly,
        ScriptedAdapter,
        ScriptedAnswer,
        TraktStandInEntry,
        filesHolding;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/background/idle_scheduler_provider.dart'
    show idleSchedulerProvider;
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        appSupportDirectoryProvider,
        dataReadyProvider,
        preferencesProvider,
        secureStoreProvider,
        trackerSyncStoreProvider;
import 'package:skystream/common/net/net_providers.dart'
    show dohResolverProvider, httpCacheStoreProvider, skyDioProvider;
import 'package:skystream/common/tracking/synced_progress_feed.dart';
import 'package:skystream/common/tracking/trakt_providers.dart'
    show traktClientIdProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/network/clearance/clearance.dart' show Clearance;
import 'package:skystream/core/network/clearance/clearance_interceptor.dart'
    show ClearanceExtra;
import 'package:skystream/core/network/clearance/clearance_solver.dart'
    show ClearanceSolver;
import 'package:skystream/core/network/clearance/clearance_store.dart'
    show ClearanceStore, StoredCookie;
import 'package:skystream/core/network/clearance/site_keys.dart' show SiteKeys;

import '../../app/support/test_preferences.dart';
import '../../support/loopback_only.dart';
import '../../support/memory_secure_store.dart';
import '../../support/recording_idle_scheduler.dart';
import '../../support/test_logging.dart';

/// The planted token and client id (Ruling 3H-9): made up, never a real token
/// or id, of characters a header and a query leave as they are.
const _token = 'planted-3h-trakt-token-0042';
const _clientId = 'planted-3h-trakt-client-0042';

/// The person's TMDB key, which TMDB's client asks with: made up too.
const _tmdbKey = 'made-up-3h4-tmdb-key-0043';

/// The four needles of Ruling 3H-9: the token, the client id, a bearer and the
/// list's path, for log lines, failures, states, errors, files, cache rows and
/// preferences.
const _needles = [_token, _clientId, 'Bearer ', '/sync/playback'];

/// Trakt's API host, as the app's endpoints have it, and TMDB's API hosts.
const _traktHost = 'api.trakt.tv';
const _tmdbHosts = {'api.themoviedb.org', 'api.tmdb.org'};

/// What the preferences hold before the runs: a made-up choice, which the
/// case that reads them back finds, so its read is seen to reach the store.
const _language = 'kn';

/// When each run's entries were paused: made up.
final _pausedAt = DateTime.utc(2026, 12, 2, 11);

/// The Public Suffix List, which the clearance names sites by.
final _siteKeys = SiteKeys.parse(
  File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
);

/// A call of the synced feed that an answer meets: the list's GET, or a
/// remove's DELETE.
enum _Call { list, remove }

/// One answer Trakt can give (I2), as sky_net's client meets it: [times]
/// copies, since sky_net retries a 5xx twice.
final class _Answer {
  const _Answer(this.name, this._reply, {this.times = 1});

  final String name;
  final ScriptedAnswer Function(_Call call, _Titles titles) _reply;
  final int times;

  /// What [call] meets, in order.
  List<ScriptedAnswer> sent(_Call call, _Titles titles) =>
      List.filled(times, _reply(call, titles));
}

/// Every answer Trakt can give, each sent as the list's answer and as a
/// remove's: a 200; a refusal; a 403 with Cloudflare's check; a 429 asking a
/// wait past sky_net's 10 s, which it never retries; a 500 three times; and a
/// captive portal's HTML.
final _answers = [
  _Answer(
    '200',
    (call, titles) => switch (call) {
      _Call.list => ScriptedAnswer.json(titles.list(withEpisode: true)),
      _Call.remove => ScriptedAnswer.bytes(const [], status: 200),
    },
  ),
  _Answer('401', (_, _) => _traktError(401)),
  _Answer("a check's 403", (_, _) => _cloudflareCheck()),
  _Answer(
    '429 for 30 s',
    (_, _) => _traktError(
      429,
      headers: {
        'retry-after': ['30'],
      },
    ),
  ),
  _Answer('500', (_, _) => _traktError(500), times: 3),
  _Answer('HTML', (_, _) => _captivePortal()),
];

/// Trakt's error answer of [status], a JSON body of its own.
ScriptedAnswer _traktError(
  int status, {
  Map<String, List<String>> headers = const {},
}) => ScriptedAnswer.json(
  {'error': 'made up', 'status': status},
  status: status,
  headers: headers,
);

/// Cloudflare's check, as a site behind it answers a request it challenges: a
/// 403 with `cf-mitigated: challenge` and its HTML page.
ScriptedAnswer _cloudflareCheck() => ScriptedAnswer.bytes(
  utf8.encode(
    '<html><title>Just a moment...</title>'
    '<script>window._cf_chl_opt={}</script></html>',
  ),
  status: 403,
  headers: {
    'content-type': ['text/html; charset=utf-8'],
    'server': ['cloudflare'],
    'cf-mitigated': ['challenge'],
  },
);

/// A captive portal's page, a 200 of HTML in place of Trakt's answer.
ScriptedAnswer _captivePortal() => ScriptedAnswer.bytes(
  utf8.encode(
    '<html><title>Sign in to the network</title>'
    '<body>Made-up portal</body></html>',
  ),
  headers: {
    'content-type': ['text/html; charset=utf-8'],
  },
);

/// The made-up titles of the run at [index]: ids of their own, so drift, which
/// keeps TMDB's answers across the runs, has stored none of theirs.
final class _Titles {
  _Titles(int index) : _base = 1000 * (index + 1);

  final int _base;

  /// A film with a TMDB id, under the playback id [filmPlayback].
  int get film => _base + 1;
  int get filmPlayback => _base + 11;

  /// A series known by its IMDb id alone, which `/find` places at [series]:
  /// its episode is under the playback id [episodePlayback].
  int get series => _base + 2;
  String get seriesImdb => 'tt7${_base + 2}';
  int get episodePlayback => _base + 12;

  /// Trakt's list: the film, and with [withEpisode] an episode of the series,
  /// paused an hour before it.
  List<Map<String, Object?>> list({required bool withEpisode}) => [
    TraktStandInEntry.movie(
      id: filmPlayback,
      title: 'Stand-in Film $film',
      year: 2020,
      tmdb: film,
      progress: 40,
      pausedAt: _pausedAt,
    ).toJson(),
    if (withEpisode)
      TraktStandInEntry.episode(
        id: episodePlayback,
        show: 'Stand-in Series $series',
        year: 2021,
        showImdb: seriesImdb,
        season: 1,
        number: 2,
        progress: 62.5,
        pausedAt: _pausedAt.subtract(const Duration(hours: 1)),
      ).toJson(),
  ];

  /// `/find`'s answer for [seriesImdb]: the series.
  ScriptedAnswer get found => ScriptedAnswer.json({
    'movie_results': <Object?>[],
    'person_results': <Object?>[],
    'tv_results': [
      {'id': series},
    ],
    'tv_episode_results': <Object?>[],
    'tv_season_results': <Object?>[],
  });

  /// TMDB's details of the film and of the series, each with its poster.
  ScriptedAnswer get filmDetails => ScriptedAnswer.json({
    'id': film,
    'title': 'Stand-in Film $film',
    'poster_path': '/poster/m$film.png',
  });
  ScriptedAnswer get seriesDetails => ScriptedAnswer.json({
    'id': series,
    'name': 'Stand-in Series $series',
    'poster_path': '/poster/t$series.png',
  });
}

/// One run: [answer] met by the feed's [call], in a container of its own, and
/// what it left.
final class _Run {
  _Run(this.answer, this.call, int index) : titles = _Titles(index) {
    script = switch (call) {
      // The list's answer, and after a 200 TMDB's, as the sync asks them:
      // `/find` as it maps the series, then each card's details.
      _Call.list => [
        ...answer.sent(call, titles),
        if (answer.name == '200') ...[
          titles.found,
          titles.filmDetails,
          titles.seriesDetails,
        ],
      ],
      // A list of the film, which a 200 lands, its details, then the remove's
      // answer.
      _Call.remove => [
        ScriptedAnswer.json(titles.list(withEpisode: false)),
        titles.filmDetails,
        ...answer.sent(call, titles),
      ],
    };
  }

  final _Answer answer;
  final _Call call;
  final _Titles titles;

  /// What the adapter is given to answer, in order.
  late final List<ScriptedAnswer> script;

  String get name =>
      '${answer.name}, as ${call == _Call.list ? "the list's" : "a remove's"} '
      'answer';

  /// The requests the network got, as the last interceptor left them.
  List<RequestOptions> calls = const [];

  /// Trakt's requests among them.
  List<RequestOptions> get traktCalls => [
    for (final call in calls)
      if (call.uri.host == _traktHost) call,
  ];

  /// TMDB's requests among them.
  List<RequestOptions> get tmdbCalls => [
    for (final call in calls)
      if (call.uri.host != _traktHost) call,
  ];

  /// Whether the feed's sync was pending, for the run to start it.
  bool scheduled = false;

  /// Each state the feed gave, from its first.
  final states = <SyncedProgressState>[];

  /// The remove's answer: null when no remove was asked.
  bool? removed;

  /// Each failure that came out of the run, by where: the sync's run, the
  /// remove, or the run itself.
  final escaped = <(String, Object, StackTrace)>[];

  /// Each error the run's zone was handed.
  final zoneErrors = <(Object, StackTrace)>[];

  /// The words of talker's check after the run when it failed, which quote no
  /// needle, and what its history kept beyond its text.
  String? logFinding;
  List<String> carried = const [];

  /// talker's whole history after the run, once the check has passed: each
  /// entry as `'<level>: <message>'`, so a line at any level shows (Ruling
  /// 3H-30).
  List<String> history = const [];

  /// Whether drift held each of TMDB's answers when the run closed.
  bool cached = false;
}

/// One row of drift's HTTP cache, as its columns hold it.
typedef _Row = ({String key, String headers, Uint8List body});

/// What [error] holds as text: its own and its stack's, and for dio's failure
/// what it carries of its request and its answer, whose headers are Trakt's
/// when a client keeps the error whole, as v2's kept it (HF§1.2).
List<String> _textsOf(Object error, StackTrace? stack) => [
  '$error',
  if (stack != null) '$stack',
  if (error is DioException) ..._carriedBy(error),
];

/// What [error] carries beyond its own text: its request's address, headers,
/// query and body, and its answer's address, headers and body.
List<String> _carriedBy(DioException error) => [
  '${error.requestOptions.uri}',
  '${error.requestOptions.headers}',
  '${error.requestOptions.queryParameters}',
  '${error.requestOptions.data}',
  if (error.response case final response?) ...[
    '${response.realUri}',
    '${response.headers}',
    '${response.data}',
  ],
];

/// [text] with the planted token and client id masked, as `<token>` and
/// `<client id>`: what a failing comparison of it may print (Ruling 3H-30).
String _masked(String text) =>
    text.replaceAll(_token, '<token>').replaceAll(_clientId, '<client id>');

/// The places in [_needles] of those [texts] hold: never a needle itself.
Set<int> _heldIn(Iterable<String> texts) => {
  for (final text in texts)
    for (final (place, needle) in _needles.indexed)
      if (text.contains(needle)) place,
};

/// What talker's history kept beyond its text that holds a needle: dio's
/// failure, kept whole, carries its request's headers. Each finding names the
/// entry, its field and the needle's place, and quotes neither.
List<String> _carriedByHistory() => [
  for (final (entry, data) in talker.history.indexed)
    for (final (field, thrown) in [
      ('exception', data.exception),
      ('error', data.error),
    ])
      if (thrown is DioException)
        for (final place in _heldIn(_carriedBy(thrown)))
          'entry $entry: its $field carries needle $place',
];

/// [value] as text, a list's items one a line; null when there is none.
String? _textOfValue(Object? value) => switch (value) {
  null => null,
  final List<Object?> list => list.join('\n'),
  _ => '$value',
};

/// Each state's text, a shown list's items' with it.
List<String> _textsOfState(SyncedProgressState state) => [
  '$state',
  if (state case SyncedShown(:final items))
    for (final item in items) '$item',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory support;
  late ClearanceStore clearances;
  late Preferences preferences;
  late SharedPreferencesAsyncPlatform preferenceStore;
  late MemorySecureStore secure;
  late LoopbackOnly guard;
  var pagesOpened = 0;

  // The clearance store's file, by its SHA-256, before the runs and after.
  late String clearancesBefore;
  late String clearancesAfter;

  // drift's rows when the last run closed, and the key of each answer TMDB's
  // requests stored: no Trakt request asked for one.
  var rows = <_Row>[];

  final runs = <_Run>[];

  setUpAll(() async {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
    guard = holdSocketsToLoopback();
    void forgetKeys() {
      TmdbConfig.setUserApiKey(null);
      TmdbConfig.setNuvioApiKey(null);
    }

    forgetKeys();
    addTearDown(forgetKeys);
    TmdbConfig.setUserApiKey(_tmdbKey);

    // The app's clearance, v2's interceptor, store and solver, with the
    // store's file where the app keeps it, under a support folder of the
    // test's own. Its solver opens no page: one asked is counted.
    support = Directory.systemTemp.createTempSync('trakt_secrets_');
    addTearDown(() => support.deleteSync(recursive: true));
    clearances = ClearanceStore(file: _clearancesFile(support));
    // A clearance of trakt.tv's, made up: a Trakt request that met the
    // clearance would take its cookie and mark it accepted, or meet the check
    // and file it, and the store's file would change at its next write.
    clearances.recordSolve(
      'trakt.tv',
      cookies: const [
        StoredCookie(
          name: 'made_up_check',
          value: 'made-up-3h4-cookie',
          domain: '.trakt.tv',
        ),
      ],
      agent: 'MadeUpAgent/1.0',
      url: 'https://trakt.tv/',
    );
    await clearances.flush();
    clearancesBefore = _digestOfClearances(support);
    final solver = ClearanceSolver(
      store: clearances,
      siteKeys: _siteKeys,
      openPage: () async {
        pagesOpened++;
        throw StateError('no page opens in a test');
      },
    );
    addTearDown(solver.dispose);
    Clearance.instance.debugUse(
      store: clearances,
      siteKeys: _siteKeys,
      solver: solver,
    );

    // What every launch shares: the preferences, holding one made-up choice,
    // over the store in memory they were opened on, and the secure store,
    // holding the planted token.
    preferences = await testPreferences({PrefKeys.language.name: _language});
    preferenceStore = SharedPreferencesAsyncPlatform.instance!;
    secure = MemorySecureStore({SecureKeys.traktAccessToken: _token});

    /// [run], in a container of its own: the feed listened to, its sync run,
    /// then for a remove's run the remove of the title the sync landed; then,
    /// once drift holds TMDB's answers, the container disposed and its
    /// database closed.
    Future<void> go(_Run run) async {
      final scheduler = RecordingIdleScheduler();
      final container = ProviderContainer(
        overrides: [
          appSupportDirectoryProvider.overrideWithValue(support),
          preferencesProvider.overrideWithValue(preferences),
          secureStoreProvider.overrideWithValue(secure),
          traktClientIdProvider.overrideWithValue(_clientId),
          idleSchedulerProvider.overrideWithValue(scheduler),
          keptAppVersionProvider.overrideWith((ref) async => '3.0.0 +50'),
          dataReadyProvider.overrideWith((ref) async {
            final marks = ref.read(trackerSyncStoreProvider);
            await marks.write('trakt', 'account', 'connected');
            await marks.warm();
          }),
          // DoH is off. Only the network is scripted.
          dohResolverProvider.overrideWith((ref) {
            final resolver = DohResolver();
            ref.onDispose(resolver.close);
            return resolver;
          }),
        ],
      );
      final adapter = ScriptedAdapter();
      run.script.forEach(adapter.enqueue);
      try {
        container.read(skyDioProvider).httpClientAdapter = adapter;
        final listening = container.listen<SyncedProgressState>(
          syncedProgressFeedProvider,
          (_, next) => run.states.add(next),
          fireImmediately: true,
        );
        // The build, the data layer's readiness and the first showing, which
        // schedules the sync a microtask on.
        await container.read(dataReadyProvider.future);
        await pumpEventQueue();
        run.scheduled = scheduler.pending(kSyncedTaskId) != null;
        if (run.scheduled) {
          try {
            await scheduler.run(kSyncedTaskId);
          } catch (error, stackTrace) {
            run.escaped.add(('the sync', error, stackTrace));
          }
        }
        if (run.call == _Call.remove) {
          if (listening.read() case SyncedShown(items: [final item])) {
            try {
              run.removed = await container
                  .read(syncedProgressFeedProvider.notifier)
                  .remove(item);
            } catch (error, stackTrace) {
              run.escaped.add(('the remove', error, stackTrace));
            }
          }
        }
        // drift's rows for TMDB's answers: the cache writes them without
        // waiting, so each is awaited, for 5 s at most, before the database
        // closes.
        final cache = container.read(httpCacheStoreProvider)!;
        final keys = [
          for (final call in adapter.calls)
            if (call.extra[SkyNetExtra.cacheKey] case final String key) key,
        ];
        final giveUp = DateTime.now().add(const Duration(seconds: 5));
        while (true) {
          final found = await Future.wait([
            for (final key in keys) cache.read(key),
          ]);
          run.cached = found.every((entry) => entry != null);
          if (run.cached || DateTime.now().isAfter(giveUp)) break;
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        rows = [
          for (final row
              in await container
                  .read(appDatabaseProvider)
                  .customSelect(
                    'SELECT key, headers_json, body FROM http_cache_entries',
                  )
                  .get())
            (
              key: row.read<String>('key'),
              headers: row.read<String>('headers_json'),
              body: row.read<Uint8List>('body'),
            ),
        ];
        listening.close();
      } finally {
        run.calls = List.of(adapter.calls);
        final database = container.read(appDatabaseProvider);
        container.dispose();
        await database.close();
      }
    }

    for (final (index, answer) in _answers.indexed) {
      for (final call in _Call.values) {
        final run = _Run(answer, call, 2 * index + call.index);
        runs.add(run);
        talker.cleanHistory();
        final ended = Completer<void>();
        // Its own future is never awaited: an error zone's future never
        // reaches the zone outside it. The run ends by [ended].
        unawaited(
          runZonedGuarded(() async {
            try {
              await go(run);
            } catch (error, stackTrace) {
              run.escaped.add(('the run', error, stackTrace));
            }
            // What the run left in flight lands in its zone.
            await pumpEventQueue();
            ended.complete();
          }, (error, stackTrace) => run.zoneErrors.add((error, stackTrace))),
        );
        await ended.future;
        // talker's history, checked before the next run empties it.
        try {
          expectLogHoldsNone(_needles);
          run.history = [
            for (final data in talker.history)
              '${data.logLevel?.name ?? 'no level'}: ${data.message}',
          ];
        } on TestFailure catch (failure) {
          run.logFinding = failure.message ?? '';
        }
        run.carried = _carriedByHistory();
      }
    }

    await clearances.flush();
    clearancesAfter = _digestOfClearances(support);
  });

  test('the planted token and client id reach no log line, no failure, no '
      "state's or SyncedItem's toString, and no error in the zone", () {
    expect(runs, hasLength(12));
    // Each run's log, checked when it ended: the words of a check that
    // failed, which quote no needle; and what the history kept beyond its
    // text, dio's failure, which v2's log kept whole (HF§1.2).
    expect({for (final run in runs) run.name: ?run.logFinding}, isEmpty);
    expect({
      for (final run in runs)
        if (run.carried.isNotEmpty) run.name: run.carried,
    }, isEmpty);
    // Each state the feed gave, and each card of a shown list.
    expect({
      for (final run in runs)
        for (final (place, state) in run.states.indexed)
          for (final needle in _heldIn(_textsOfState(state)))
            '${run.name}: state $place holds needle $needle',
    }, isEmpty);
    // Each failure that came out of a run, and each error its zone was
    // handed: their text, their stack, and what dio's carries.
    expect({
      for (final run in runs)
        for (final (where, error, stackTrace) in run.escaped)
          for (final needle in _heldIn(_textsOf(error, stackTrace)))
            '${run.name}: $where failed holding needle $needle',
    }, isEmpty);
    expect({
      for (final run in runs)
        for (final (place, (error, stackTrace)) in run.zoneErrors.indexed)
          for (final needle in _heldIn(_textsOf(error, stackTrace)))
            '${run.name}: zone error $place holds needle $needle',
    }, isEmpty);
    // None came out at all: a failure out of a sync is one the app's idle
    // scheduler would log whole (`Idle task … failed`). By its type alone.
    expect({
      for (final run in runs)
        if (run.escaped.isNotEmpty || run.zoneErrors.isNotEmpty)
          run.name: [
            for (final (where, error, _) in run.escaped)
              '$where: ${error.runtimeType}',
            for (final (error, _) in run.zoneErrors)
              'zone: ${error.runtimeType}',
          ],
    }, isEmpty);
    // The log was in play: each failed call logged one warning, by its kind
    // alone, a sign-in that this ended one line more, and nothing else was
    // logged at any level. Each run's whole history, each entry with its level
    // (Ruling 3H-30): a line at another level, such as a dump of a request's
    // headers at error, fails here even where the redaction leaves no needle
    // in it.
    expect(
      {for (final run in runs) run.name: run.history},
      {
        "200, as the list's answer": <String>[],
        "200, as a remove's answer": <String>[],
        "401, as the list's answer": [
          'warning: trakt: playback failed (refused)',
          'info: Trakt: the sign-in has ended',
        ],
        "401, as a remove's answer": [
          'warning: trakt: remove failed (refused)',
          'info: Trakt: the sign-in has ended',
        ],
        "a check's 403, as the list's answer": [
          'warning: trakt: playback failed (blocked)',
        ],
        "a check's 403, as a remove's answer": [
          'warning: trakt: remove failed (blocked)',
        ],
        "429 for 30 s, as the list's answer": [
          'warning: trakt: playback failed (rateLimited)',
        ],
        "429 for 30 s, as a remove's answer": [
          'warning: trakt: remove failed (rateLimited)',
        ],
        "500, as the list's answer": [
          'warning: trakt: playback failed (offline)',
        ],
        "500, as a remove's answer": [
          'warning: trakt: remove failed (offline)',
        ],
        "HTML, as the list's answer": [
          'warning: trakt: playback failed (blocked)',
        ],
        "HTML, as a remove's answer": [
          'warning: trakt: remove failed (blocked)',
        ],
      },
    );
    // The states were in play: where each run left its feed, and the cards
    // of a shown list. A remove's 2xx took its title away, and a 401 signed
    // its own feed out.
    expect(
      {
        for (final run in runs)
          run.name: switch (run.states.lastOrNull) {
            SyncedShown(:final items) => 'shown, ${items.length}',
            final state => '${state.runtimeType}',
          },
      },
      {
        "200, as the list's answer": 'shown, 2',
        "200, as a remove's answer": 'shown, 0',
        "401, as the list's answer": 'SyncedSignedOut',
        "401, as a remove's answer": 'SyncedSignedOut',
        "a check's 403, as the list's answer": 'SyncedFailed',
        "a check's 403, as a remove's answer": 'shown, 1',
        "429 for 30 s, as the list's answer": 'SyncedFailed',
        "429 for 30 s, as a remove's answer": 'shown, 1',
        "500, as the list's answer": 'SyncedFailed',
        "500, as a remove's answer": 'shown, 1',
        "HTML, as the list's answer": 'SyncedFailed',
        "HTML, as a remove's answer": 'shown, 1',
      },
    );
  });

  test('no file under the support folder holds them, the database\'s and the '
      "clearance store's among them", () {
    // The scan reads the database, whose file holds drift's rows, and the
    // clearance store's file, which it wrote at its flush.
    for (final name in [
      kDatabaseFileName,
      p.join('clearance', 'clearances.json'),
    ]) {
      expect(
        File(p.join(support.path, name)).existsSync(),
        isTrue,
        reason: name,
      );
    }
    expect(rows, isNotEmpty, reason: "drift stored TMDB's answers");
    expect(filesHolding(support, rows.first.key), [
      kDatabaseFileName,
    ], reason: "the database's bytes hold drift's rows");
    for (final (place, needle) in _needles.indexed) {
      expect(filesHolding(support, needle), isEmpty, reason: 'needle $place');
    }
  });

  test('every Trakt request carried the clearance\'s opt-out, and the '
      "clearance store's file is unchanged by them", () {
    final trakt = [for (final run in runs) ...run.traktCalls];
    expect(trakt, hasLength(22));
    expect([
      for (final call in trakt) call.extra[ClearanceExtra.enabled],
    ], List.filled(22, false));
    // TMDB's requests too, as 3A's client sends them.
    final tmdb = [for (final run in runs) ...run.tmdbCalls];
    expect(tmdb, hasLength(9));
    expect([
      for (final call in tmdb) call.extra[ClearanceExtra.enabled],
    ], List.filled(9, false));
    // The store holds the clearance it held, and nothing more: no check was
    // filed, by the store or as one noted this run, and no page opened.
    // Counted, never printed: a filed check holds its whole address.
    expect(
      (
        clearances.all.length,
        Clearance.instance.checks
            .since(DateTime.fromMillisecondsSinceEpoch(0))
            .length,
        pagesOpened,
      ),
      (1, 0, 0),
      reason: 'clearances held, sites with a check noted, pages opened',
    );
    expect(
      clearancesAfter,
      clearancesBefore,
      reason: "the clearance store's file, by its SHA-256",
    );
  });

  test("nothing of Trakt's reached drift's HTTP cache", () {
    // No Trakt request asked the cache: none carried a policy, or a key of
    // its own.
    expect([
      for (final run in runs)
        for (final call in run.traktCalls)
          (
            call.extra.containsKey(SkyNetExtra.cache),
            call.extra.containsKey(SkyNetExtra.cacheKey),
          ),
    ], List.filled(22, (false, false)));
    // Each run's TMDB answers were stored before its database closed.
    expect({
      for (final run in runs)
        if (!run.cached) run.name: false,
    }, isEmpty);
    // No row holds a needle or Trakt's name, in its key, its headers or its
    // body: places alone.
    expect([
      for (final (place, row) in rows.indexed)
        for (final text in [
          row.key,
          row.headers,
          utf8.decode(row.body, allowMalformed: true),
        ]) ...[
          for (final needle in _heldIn([text]))
            'row $place holds needle $needle',
          if (text.toLowerCase().contains('trakt'))
            "row $place holds Trakt's name",
        ],
    ], isEmpty);
    // drift holds TMDB's answers, each under the key its request gave, and
    // nothing else: the film's and the series' details and the series' find,
    // then each remove's film.
    expect(
      {for (final row in rows) row.key},
      {
        for (final run in runs)
          for (final call in run.tmdbCalls)
            call.extra[SkyNetExtra.cacheKey]! as String,
      },
    );
    expect(rows, hasLength(9));
  });

  test('no host but api.trakt.tv and TMDB\'s API hosts was asked', () {
    final hosts = {
      for (final run in runs)
        for (final call in run.calls) call.uri.host,
    };
    expect(hosts.difference({_traktHost, ..._tmdbHosts}), isEmpty);
    expect(hosts, containsAll([_traktHost, 'api.themoviedb.org']));
    expect(guard.refused, isEmpty, reason: 'a socket asked off the loopback');
    // The values went to Trakt alone, in its headers alone: no request's
    // address holds either, and no other host's headers do.
    expect([
      for (final run in runs)
        for (final (place, call) in run.calls.indexed)
          for (final value in [_token, _clientId])
            if ('${call.uri}'.contains(value) ||
                (call.uri.host != _traktHost &&
                    '${call.headers}'.contains(value)))
              '${run.name}: request $place holds needle '
                  '${_needles.indexOf(value)}',
    ], isEmpty);
  });

  test('the secure store saw reads alone', () {
    expect((secure.writes, secure.deletes), (0, 0));
    // Each run's session read its three names once; a remove asks with what
    // the sync read.
    expect(secure.reads, 36);
    expect(
      mapEquals(secure.entries, {SecureKeys.traktAccessToken: _token}),
      isTrue,
      reason: 'it holds what it was given',
    );
  });

  test("each answer's Trakt request went, and each remove's DELETE", () {
    // Each run's sync was scheduled and ran, and every answer scripted for
    // it was asked for, and nothing more.
    expect({
      for (final run in runs)
        if (!run.scheduled) run.name: false,
    }, isEmpty);
    expect({
      for (final run in runs)
        if (run.calls.length != run.script.length)
          run.name: (run.calls.length, run.script.length),
    }, isEmpty);
    // Trakt's requests, by method and path, in order: a 500 sent three times,
    // each remove's DELETE after its list. Each text is masked before it is
    // compared, so a planted value that reached a path prints as its mask
    // when the case fails (Ruling 3H-30).
    expect(
      {
        for (final run in runs)
          run.name: [
            for (final call in run.traktCalls)
              _masked('${call.method} ${call.uri.path}'),
          ],
      },
      {
        for (final run in runs)
          run.name: [
            ...List.filled(
              run.call == _Call.list ? run.answer.times : 1,
              'GET /sync/playback',
            ),
            if (run.call == _Call.remove)
              ...List.filled(
                run.answer.times,
                'DELETE /sync/playback/${run.titles.filmPlayback}',
              ),
          ],
      },
    );
    // The planted values were in play: each request carried both, in its
    // two headers.
    expect([
      for (final run in runs)
        for (final call in run.traktCalls)
          (
            call.headers['trakt-api-key'] == _clientId,
            call.headers['Authorization'] == 'Bearer $_token',
          ),
    ], List.filled(22, (true, true)));
    // Each remove's answer: Trakt's own 2xx removed the title, any other
    // answer not. A web page is somebody else's, whatever its status says.
    expect(
      {
        for (final run in runs)
          if (run.call == _Call.remove) run.name: run.removed,
      },
      {
        "200, as a remove's answer": true,
        "401, as a remove's answer": false,
        "a check's 403, as a remove's answer": false,
        "429 for 30 s, as a remove's answer": false,
        "500, as a remove's answer": false,
        "HTML, as a remove's answer": false,
      },
    );
  });

  test("no preference's raw value holds them", () async {
    // Every name the app keeps a preference under, and every name of the
    // secure store's, read raw (M3, N3): the importer gives the secure
    // store's name to a plaintext copy where the store refused a write.
    expect(SecureKeys.all, contains('trakt_access_token'));
    final stored = {
      for (final key in PrefKeys.all) key.name: preferences.peekRaw(key.name),
      for (final name in SecureKeys.all) name: preferences.peekRaw(name),
    };
    // The count alone: a failure prints no raw value (Ruling 3H-30).
    expect(stored.length, PrefKeys.all.length + SecureKeys.all.length);
    // The read reaches the store: the choice made before the runs is read
    // back.
    expect(stored[PrefKeys.language.name] == _language, isTrue);
    // No value holds a needle: names alone.
    expect([
      for (final MapEntry(key: name, :value) in stored.entries)
        if (_textOfValue(value) case final text?)
          if (_heldIn([text]).isNotEmpty) name,
    ], isEmpty);
    // Nor does an entry under any other name: every entry the store in
    // memory holds, as its platform hands it back.
    final held = await preferenceStore.getPreferences(
      const GetPreferencesParameters(filter: PreferencesFilters()),
      const SharedPreferencesOptions(),
    );
    expect(held[PrefKeys.language.name] == _language, isTrue);
    expect([
      for (final MapEntry(key: name, :value) in held.entries)
        if (_heldIn([_textOfValue(value)!]).isNotEmpty) name,
    ], isEmpty);
  });
}

/// The SHA-256 of the clearance store's file under [support].
String _digestOfClearances(Directory support) =>
    sha256.convert(_clearancesFile(support).readAsBytesSync()).toString();

/// The clearance store's file, where the app keeps it under [support].
File _clearancesFile(Directory support) =>
    File(p.join(support.path, 'clearance', 'clearances.json'));
