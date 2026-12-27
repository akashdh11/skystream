// Plan 2I (Task 2I-4; Ruling 2I-7): debrid in its v3 home, v2's service
// moved. How a torrent goes through it, step by step, and which of its files
// is taken is debrid_unrestrict_test.dart's, v2's parser cases among them.
// Its credentials are the secure store's three entries v2 wrote, read once,
// and a store that fails
// to read gives debrid off at once, with no retry (Rulings 2I-20 and 2I-23,
// I5). Its requests are each one call on the scheduler's `http` lane, on the
// app's client: skyDioProvider's own, with no cache, no clearance and DoH
// off, against a real server on the loopback interface (sky_test's
// TestHttpServer). An answer of 16 KiB or more, such as a season pack's
// torrents/info, is decoded in a worker (Ruling 2I-23, I2), once its call
// has ended, and one of exactly 16 KiB is one of them.
//
// Every request skips the bot-check clearance (Ruling 2I-28), which files the
// address of a check it meets. One case runs the app's own
// clearance, v2's interceptor, store and solver, with the store's file in a
// support folder of the test's own: AllDebrid's API answers with Cloudflare's
// check, debrid is off for that play, and the planted key is in no file under
// that folder.
//
// No real debrid service is asked, and every key is made up: the store is
// one over memory, or one whose reads fail.
@Timeout(Duration(seconds: 60))
library;

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart' show Dio, Interceptor, InterceptorsWrapper;
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show debugPrint, mapEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart' show Preferences, SecureStore;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        ExtensionLane,
        LaneLimits,
        StremioStream,
        kExtensionHttpHeadBytes;
import 'package:sky_net/sky_net.dart'
    show ClearanceHook, DohResolver, kDefaultBrowserUserAgent;
import 'package:sky_test/sky_test.dart'
    show ScriptedAdapter, ScriptedAnswer, TestHttpServer;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider, secureStoreProvider;
import 'package:skystream/common/extensions/debrid_service.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/stremio_play.dart' show viaDebrid;
import 'package:skystream/common/net/net_providers.dart'
    show
        clearanceHookProvider,
        dohResolverProvider,
        httpCacheStoreProvider,
        skyDioProvider;
import 'package:skystream/common/riverpod/never_retry.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/network/clearance/clearance.dart' show Clearance;
import 'package:skystream/core/network/clearance/clearance_interceptor.dart'
    show ClearanceExtra;
import 'package:skystream/core/network/clearance/clearance_solver.dart'
    show ClearanceSolver;
import 'package:skystream/core/network/clearance/clearance_store.dart'
    show ClearanceStore;
import 'package:skystream/core/network/clearance/site_keys.dart' show SiteKeys;

import '../../support/recording_scheduler.dart';

/// v2's three entries, by the names v2 wrote them under: a person who set
/// debrid up in v2 keeps it.
const _providerEntry = 'debrid_provider';
const _keyEntry = 'debrid_api_key';
const _usernameEntry = 'debrid_username';

/// A made-up key: no real service is asked.
const _key = 'made-up-key';

/// The key planted for the bot check's case, searched for under its support
/// folder. Made up, and of characters a query leaves as they are, so its
/// encoded form is itself.
const _planted = 'planted-debrid-key-7f3a';

/// The Public Suffix List, which the clearance names sites by.
final _siteKeys = SiteKeys.parse(
  File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
);

/// What each call on the scheduler noted: its lane, priority and timeout,
/// and its extension's label.
typedef _Noted = ({
  ExtensionLane lane,
  CallPriority priority,
  Duration timeout,
  String label,
});

/// A call on the `http` lane at [priority], v2's 20 s, named by the test
/// server's host.
_Noted _http(CallPriority priority) => (
  lane: ExtensionLane.http,
  priority: priority,
  timeout: const Duration(seconds: 20),
  label: 'stremio:127.0.0.1',
);

/// A scheduler of the app's own kind that notes each call it runs, and what
/// [debugDebridLongAnswerDecodedOn] said as each call's run ended
/// (`notedAsRunsEnded`): a long answer decoded inside its call has set it by
/// then.
RecordingScheduler _scheduler() => RecordingScheduler(
  const LaneLimits(js: 1, cloudstream: 1, http: 4),
  noteAsRunEnds: () => debugDebridLongAnswerDecodedOn,
);

/// Every call [scheduler] ran, in order, as its lane, its priority, its
/// timeout and its extension's label.
List<_Noted> _noted(RecordingScheduler scheduler) => [
  for (final call in scheduler.runs)
    (
      lane: call.lane,
      priority: call.priority,
      timeout: call.timeout,
      label: call.extension.label,
    ),
];

/// The secure store over memory.
final class _MemoryStore implements SecureStore {
  _MemoryStore([Map<String, String> entries = const {}])
    : entries = {...entries};

  final Map<String, String> entries;

  @override
  Future<String?> read(String key) async => entries[key];

  @override
  Future<void> write(String key, String value) async => entries[key] = value;

  @override
  Future<void> delete(String key) async => entries.remove(key);
}

/// A secure store whose every read fails, as a locked keyring's does. It
/// counts the reads.
final class _LockedStore implements SecureStore {
  int reads = 0;

  @override
  Future<String?> read(String key) async {
    reads++;
    throw const _KeyringLocked();
  }

  @override
  Future<void> write(String key, String value) async =>
      throw const _KeyringLocked();

  @override
  Future<void> delete(String key) async => throw const _KeyringLocked();
}

/// A store's failure, whose text no log may carry.
final class _KeyringLocked implements Exception {
  const _KeyringLocked();

  @override
  String toString() => 'the store says: $_key';
}

/// A clearance hook that is ready at once and whose interceptor notes each
/// request's `extra` and adds nothing, so the client stays off the app's real
/// clearance.
final class _RecordingHook implements ClearanceHook {
  /// The `extra` of each request, in order.
  final extras = <Map<String, Object?>>[];

  late final Interceptor _interceptor = InterceptorsWrapper(
    onRequest: (options, handler) {
      extras.add(Map.of(options.extra));
      handler.next(options);
    },
  );

  @override
  Future<void> ready() async {}

  @override
  Interceptor? interceptorFor(Dio dio) => _interceptor;
}

/// [hook] saw [count] requests, and each skipped the bot-check clearance: it
/// carries the clearance interceptor's own opt-out (Ruling 2I-28).
void _expectNoClearance(_RecordingHook hook, int count) {
  expect(hook.extras, hasLength(count));
  expect(
    hook.extras,
    everyElement(containsPair(ClearanceExtra.enabled, false)),
  );
}

/// The app's settings, in memory and empty, where debrid's mark goes.
Future<Preferences> _settings() {
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.empty();
  return Preferences.open();
}

/// The running test's own.
late Preferences _prefs;

/// The name of the account that [checked] names.
String? _nameOf(DebridChecked checked) => (checked as DebridAccount).name;

/// A container whose debrid asks [server], over [store], a [_scheduler]
/// scheduler and the app's own client, disposed after the test.
({
  ProviderContainer container,
  RecordingScheduler scheduler,
  _RecordingHook hook,
})
_container(TestHttpServer server, SecureStore store) {
  final scheduler = _scheduler();
  final hook = _RecordingHook();
  final container = ProviderContainer(
    overrides: [
      preferencesProvider.overrideWithValue(_prefs),
      secureStoreProvider.overrideWithValue(store),
      extensionSchedulerProvider.overrideWithValue(scheduler),
      // skyDioProvider builds the client itself: with no cache, a clearance
      // that only notes each request, and a resolver with DoH off, which an
      // address that is an IP never asks.
      httpCacheStoreProvider.overrideWithValue(null),
      clearanceHookProvider.overrideWithValue(hook),
      dohResolverProvider.overrideWith((ref) {
        final resolver = DohResolver();
        ref.onDispose(resolver.close);
        return resolver;
      }),
      debridServiceProvider.overrideWith(
        (ref) => DebridService(
          ref,
          realDebridBase: '${server.base}rd',
          allDebridBase: '${server.base}ad',
        ),
      ),
    ],
  );
  addTearDown(() async {
    container.dispose();
    await scheduler.close();
  });
  return (container: container, scheduler: scheduler, hook: hook);
}

/// Cloudflare's answer to a request that carries no clearance: its check
/// page, a 403.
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

/// Real-Debrid's `/user` answer, the account `tester`, padded to [length]
/// characters exactly.
String _userAnswer(int length) {
  final bare = jsonEncode({'username': 'tester', 'pad': ''});
  final answer = jsonEncode({
    'username': 'tester',
    'pad': 'x' * (length - bare.length),
  });
  assert(answer.length == length);
  return answer;
}

/// A server on the loopback, closed after the test.
Future<TestHttpServer> _server() async {
  final server = await TestHttpServer.start();
  addTearDown(server.close);
  return server;
}

/// Answers [request] with [body] as JSON, and [status].
Future<void> _json(HttpRequest request, Object? body, {int status = 200}) {
  request.response
    ..statusCode = status
    ..headers.contentType = ContentType.json
    ..write(jsonEncode(body));
  return request.response.close();
}

/// The text of [request]'s body.
Future<String> _body(HttpRequest request) => utf8.decodeStream(request);

/// Matches a form's text that sends [value] as its [field].
Matcher _sends(String field, String value) =>
    contains('name="$field"\r\n\r\n$value\r\n');

/// The subtitles' languages in a season pack.
const _languages = [
  'English', 'Hindi', 'Kannada', 'Tamil', 'Telugu', 'Spanish', //
  'French', 'German', 'Italian', 'Portuguese', 'Japanese', 'Korean',
];

/// The bytes of the largest video in [_seasonPack].
const _largest = 2900000000;

/// A season pack's torrents/info, as Real-Debrid answers it: every file of
/// the torrent, 24 episodes, each with its subtitles in twelve languages, a
/// sample bigger than any episode, and an nfo. Episode 17 is the largest
/// video.
Map<String, Object?> _seasonPack({
  required String status,
  List<String> links = const [],
}) {
  var id = 0;
  String two(int n) => n.toString().padLeft(2, '0');
  const folder = '/Show.S01.1080p.WEB.x264-GROUP';
  return {
    'id': 'PACK',
    'filename': 'Show.S01.1080p.WEB.x264-GROUP',
    'status': status,
    'progress': status == 'downloaded' ? 100 : 0,
    'files': [
      for (var episode = 1; episode <= 24; episode++) ...[
        {
          'id': ++id,
          'path': '$folder/Show.S01E${two(episode)}.1080p.WEB.x264-GROUP.mkv',
          'bytes': episode == 17 ? _largest : 1400000000 + episode,
          'selected': 0,
        },
        for (final language in _languages)
          {
            'id': ++id,
            'path': '$folder/Subs/Show.S01E${two(episode)}/$language.srt',
            'bytes': 61234,
            'selected': 0,
          },
      ],
      {
        'id': ++id,
        'path': '$folder/Sample/show.s01.sample.mkv',
        'bytes': 9000000000,
        'selected': 0,
      },
      {
        'id': ++id,
        'path': '$folder/Show.S01.1080p.WEB.x264-GROUP.nfo',
        'bytes': 4096,
        'selected': 0,
      },
    ],
    'links': links,
  };
}

void main() {
  setUp(() async {
    debugDebridLongAnswerDecodedOn = null;
    final platform = SharedPreferencesAsyncPlatform.instance;
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = platform);
    _prefs = await _settings();
  });
  tearDown(() => debugDebridLongAnswerDecodedOn = null);

  // v2's case, from addon_protocol_test.dart (Ruling 2G-11).
  test('provider ids round-trip for storage', () {
    expect(DebridProvider.fromId('real-debrid'), DebridProvider.realDebrid);
    expect(DebridProvider.fromId('alldebrid'), DebridProvider.allDebrid);
    expect(DebridProvider.fromId('torbox'), DebridProvider.torBox);
    expect(DebridProvider.fromId(null), DebridProvider.none);
    expect(DebridProvider.fromId('nonsense'), DebridProvider.none);
  });

  test('the settings are the secure store\'s three keys, and debrid is off '
      'without a provider or a key', () async {
    Future<DebridConfig> settingsOver(Map<String, String> entries) async {
      final prefs = await _settings();
      final container = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          secureStoreProvider.overrideWithValue(_MemoryStore(entries)),
        ],
      );
      addTearDown(container.dispose);
      return container.read(debridSettingsProvider.future);
    }

    final set = await settingsOver({
      _providerEntry: 'alldebrid',
      _keyEntry: _key,
      _usernameEntry: 'tester',
    });
    expect(set.provider, DebridProvider.allDebrid);
    expect(set.apiKey == _key, isTrue, reason: 'the code');
    expect(set.username, 'tester');
    expect(set.isConfigured, isTrue);

    for (final entries in <Map<String, String>>[
      {},
      {_keyEntry: _key},
      {_providerEntry: 'real-debrid'},
      {_providerEntry: 'real-debrid', _keyEntry: '   '},
      {_providerEntry: 'premiumize', _keyEntry: _key},
    ]) {
      final off = await settingsOver(entries);
      expect(off.isConfigured, isFalse, reason: '${entries.keys}');
    }
  });

  test('a secure store whose read throws gives the unconfigured config at '
      'once, with no retry', () {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
    fakeAsync((time) {
      final store = _LockedStore();
      final container = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWithValue(_prefs),
          secureStoreProvider.overrideWithValue(store),
        ],
      );
      DebridConfig? config;
      container
          .read(debridSettingsProvider.future)
          .then((value) => config = value);
      time.flushMicrotasks();

      expect(config, isNotNull, reason: 'it waits on no timer');
      expect(time.elapsed, Duration.zero);
      expect(config!.isConfigured, isFalse);
      // Riverpod's own retry would read the store again from 200 ms on.
      time.elapse(const Duration(minutes: 1));
      expect(store.reads, 1);
      expect(debridSettingsProvider.retry, same(neverRetry));
      // The failure is logged by its type alone.
      final logged = [for (final data in talker.history) data.message ?? ''];
      expect(logged.length, 1);
      expect(
        logged.single.contains('(_KeyringLocked)'),
        isTrue,
        reason: 'the type',
      );
      expect(logged.single.contains(_key), isFalse, reason: 'the log');
      container.dispose();
    });
  });

  test('save asks the service for the account, one call on screen, then writes '
      'the three entries; clear deletes them', () async {
    final server = await _server();
    server
      ..route('/rd/user', (request) async {
        final taken = request.headers.value('authorization') == 'Bearer $_key';
        await _json(
          request,
          taken
              ? {'id': 7, 'username': 'tester', 'type': 'premium'}
              : {'error': 'bad_token', 'error_code': 8},
          status: taken ? 200 : 401,
        );
      })
      ..route('/ad/v4/user', (request) async {
        final taken = request.headers.value('authorization') == 'Bearer $_key';
        await _json(
          request,
          taken
              ? {
                  'status': 'success',
                  'data': {
                    'user': {'username': 'tester', 'isPremium': true},
                  },
                }
              : {
                  'status': 'error',
                  'error': {'code': 'AUTH_BAD_APIKEY', 'message': 'Refused'},
                },
        );
      });
    for (final (provider, path) in [
      (DebridProvider.realDebrid, '/rd/user'),
      (DebridProvider.allDebrid, '/ad/v4/user'),
    ]) {
      final store = _MemoryStore();
      final (:container, :scheduler, :hook) = _container(server, store);
      final settings = container.read(debridSettingsProvider.notifier);
      Future<DebridConfig> now() =>
          container.read(debridSettingsProvider.future);

      // A code that the service refuses: nothing is written.
      final refused = await settings.save(
        provider,
        'refused-$_key',
        scope: CallScope(),
      );
      expect(
        (refused as DebridNotKept).why.fault,
        DebridFault.refused,
        reason: provider.label,
      );
      expect(store.entries.isEmpty, isTrue, reason: 'the store');
      expect((await now()).isConfigured, isFalse);

      expect(
        await settings.save(provider, '  $_key ', scope: CallScope()),
        isA<DebridKept>(),
        reason: provider.label,
      );
      expect(
        mapEquals(store.entries, {
          _providerEntry: provider.id,
          _keyEntry: _key,
          _usernameEntry: 'tester',
        }),
        isTrue,
        reason: '${provider.label}, the store',
      );
      final saved = await now();
      expect(saved.provider, provider);
      expect(saved.apiKey == _key, isTrue, reason: provider.label);
      expect(saved.username, 'tester');
      expect(saved.isConfigured, isTrue);

      // The check goes out once per save, on screen, and v2's 20 s is the
      // call's own.
      expect(_noted(scheduler), [
        _http(CallPriority.onScreen),
        _http(CallPriority.onScreen),
      ]);
      expect(
        server.requests
            .map((r) => '${r.method} ${r.path}')
            .skip(server.requests.length - 2),
        ['GET $path', 'GET $path'],
      );
      _expectNoClearance(hook, 2);

      await settings.clear();
      expect(store.entries.isEmpty, isTrue, reason: 'the store');
      final cleared = await now();
      expect(cleared.isConfigured, isFalse);
    }
  });

  test('what was pasted along with a code is left out, seen or not, so that no '
      'error can quote the code', () async {
    final server = await _server();
    for (final path in ['/rd/user', '/ad/v4/user']) {
      server.route(
        path,
        (request) => _json(request, {
          'username': 'tester',
          'status': 'success',
          'data': {
            'user': {'username': 'tester'},
          },
        }),
      );
    }
    bool sentAlone() =>
        server.requests.last.headers['authorization'] == 'Bearer $_key';
    for (final provider in [
      DebridProvider.realDebrid,
      DebridProvider.allDebrid,
    ]) {
      final store = _MemoryStore();
      final (:container, scheduler: _, hook: _) = _container(server, store);
      // A byte-order mark, a zero-width space in its middle, a line's end.
      final pasted =
          '\uFEFF${_key.substring(0, 5)}\u200B${_key.substring(5)} \r\n';

      expect(
        await container
            .read(debridSettingsProvider.notifier)
            .save(provider, pasted, scope: CallScope()),
        isA<DebridKept>(),
      );
      expect(store.entries[_keyEntry] == _key, isTrue, reason: 'the store');
      expect(sentAlone(), isTrue, reason: 'the header, ${provider.label}');

      // One that is in the store like that already.
      final checked = await container
          .read(debridServiceProvider)
          .verify(provider: provider, apiKey: pasted, scope: CallScope());
      expect(_nameOf(checked), 'tester');
      expect(sentAlone(), isTrue, reason: 'the header, ${provider.label}');
    }
  });

  test("a magnet resolves through Real-Debrid's steps, each one http-lane "
      "call on the app's client", () async {
    final server = await _server();
    final sent = <String, String>{};
    var infos = 0;
    const files = [
      {'id': 1, 'path': '/Show/readme.txt', 'bytes': 10},
      {'id': 2, 'path': '/Show/sample.mkv', 'bytes': 50000000},
      {'id': 3, 'path': '/Show/S01E01.mkv', 'bytes': 900000000},
      {'id': 4, 'path': '/Show/S01E02.mkv', 'bytes': 1900000000},
    ];
    server
      ..route('/rd/torrents/addMagnet', (request) async {
        sent['addMagnet'] = await _body(request);
        await _json(request, {
          'id': 'T1',
          'uri': 'https://api.real-debrid.test/torrents/info/T1',
        }, status: 201);
      })
      ..route('/rd/torrents/info/T1', (request) async {
        infos++;
        await _json(request, {
          'id': 'T1',
          'status': infos == 1 ? 'waiting_files_selection' : 'downloaded',
          'progress': infos == 1 ? 0 : 100,
          'files': files,
          'links': [if (infos > 1) 'https://real-debrid.test/d/S01E02'],
        });
      })
      ..route('/rd/torrents/selectFiles/T1', (request) async {
        sent['selectFiles'] = await _body(request);
        request.response.statusCode = HttpStatus.noContent;
        await request.response.close();
      })
      ..route('/rd/unrestrict/link', (request) async {
        sent['unrestrict'] = await _body(request);
        await _json(request, {
          'id': 'U1',
          'filename': 'Show.S01E02.mkv',
          'filesize': 1900000000,
          'download': 'https://cdn.real-debrid.test/dl/Show.S01E02.mkv',
        });
      });
    final (:container, :scheduler, :hook) = _container(
      server,
      _MemoryStore({_providerEntry: 'real-debrid', _keyEntry: _key}),
    );

    final link = await container
        .read(debridServiceProvider)
        .resolveMagnet('magnet:?xt=urn:btih:0123456789abcdef');

    expect(link?.url, 'https://cdn.real-debrid.test/dl/Show.S01E02.mkv');
    expect(link?.filename, 'Show.S01E02.mkv');
    expect(link?.sizeBytes, 1900000000);
    expect(server.requests.map((r) => '${r.method} ${r.path}'), [
      'POST /rd/torrents/addMagnet',
      'GET /rd/torrents/info/T1',
      'POST /rd/torrents/selectFiles/T1',
      'GET /rd/torrents/info/T1',
      'POST /rd/unrestrict/link',
    ]);
    for (final request in server.requests) {
      expect(
        request.headers['authorization'] == 'Bearer $_key',
        isTrue,
        reason: 'the header',
      );
      // The app's client names itself as a browser.
      expect(request.headers['user-agent'], kDefaultBrowserUserAgent);
    }
    expect(_noted(scheduler), List.filled(5, _http(CallPriority.sources)));
    _expectNoClearance(hook, 5);
    expect(
      sent['addMagnet'],
      _sends('magnet', 'magnet:?xt=urn:btih:0123456789abcdef'),
    );
    expect(sent['selectFiles'], _sends('files', '4'));
    expect(
      sent['unrestrict'],
      _sends('link', 'https://real-debrid.test/d/S01E02'),
    );
    expect(
      debugDebridLongAnswerDecodedOn,
      isNull,
      reason: 'every answer was under 16 KiB, so read in place',
    );
  });

  test("a torrents/info answer over 16 KiB, a season pack's, still picks the "
      'largest video file', () async {
    final server = await _server();
    final waiting = _seasonPack(status: 'waiting_files_selection');
    final downloaded = _seasonPack(
      status: 'downloaded',
      links: ['https://real-debrid.test/d/PACK'],
    );
    expect(jsonEncode(waiting).length, greaterThan(kExtensionHttpHeadBytes));
    final largest = (waiting['files']! as List<Object?>)
        .cast<Map<String, Object?>>()
        .singleWhere((file) => file['bytes'] == _largest)['id']!;
    String? selected;
    var infos = 0;
    server
      ..route('/rd/torrents/addMagnet', (request) async {
        await _body(request);
        await _json(request, {'id': 'PACK'}, status: 201);
      })
      ..route('/rd/torrents/info/PACK', (request) async {
        infos++;
        await _json(request, infos == 1 ? waiting : downloaded);
      })
      ..route('/rd/torrents/selectFiles/PACK', (request) async {
        selected = await _body(request);
        request.response.statusCode = HttpStatus.noContent;
        await request.response.close();
      })
      ..route('/rd/unrestrict/link', (request) async {
        await _body(request);
        await _json(request, {
          'filename': 'Show.S01E17.1080p.WEB.x264-GROUP.mkv',
          'filesize': _largest,
          'download': 'https://cdn.real-debrid.test/dl/Show.S01E17.mkv',
        });
      });
    final (:container, scheduler: _, :hook) = _container(
      server,
      _MemoryStore({_providerEntry: 'real-debrid', _keyEntry: _key}),
    );

    final link = await container
        .read(debridServiceProvider)
        .resolveMagnet('magnet:?xt=urn:btih:fedcba9876543210');

    expect(selected, _sends('files', '$largest'));
    expect(link?.url, 'https://cdn.real-debrid.test/dl/Show.S01E17.mkv');
    expect(link?.sizeBytes, _largest);
    expect(debugDebridLongAnswerDecodedOn, 'debrid answer');
    _expectNoClearance(hook, 5);
  });

  test("a magnet resolves through AllDebrid's steps, each one http-lane call "
      'with the key in its header', () async {
    final server = await _server();
    final sent = <String>[];
    void answer(String path, Object body) =>
        server.route(path, (request) async {
          expect(request.uri.hasQuery, isFalse);
          sent.add(await _body(request));
          await _json(request, body);
        });
    answer('/ad/v4/magnet/upload', {
      'status': 'success',
      'data': {
        'magnets': [
          {'magnet': 'magnet:?xt=urn:btih:aa', 'id': 77, 'ready': true},
        ],
      },
    });
    answer('/ad/v4.1/magnet/status', {
      'status': 'success',
      'data': {
        'magnets': [
          {
            'id': 77,
            'status': 'Ready',
            'statusCode': 4,
            'files': [
              {'n': 'a.mkv', 's': 100, 'l': 'https://alldebrid.test/f/a'},
              {'n': 'b.mkv', 's': 800, 'l': 'https://alldebrid.test/f/b'},
            ],
          },
        ],
      },
    });
    answer('/ad/v4/link/unlock', {
      'status': 'success',
      'data': {
        'link': 'https://cdn.alldebrid.test/dl/a.mkv',
        'filename': 'a.mkv',
        'filesize': 100,
      },
    });
    final (:container, :scheduler, :hook) = _container(
      server,
      _MemoryStore({_providerEntry: 'alldebrid', _keyEntry: _key}),
    );

    // The name the link gave goes with it: b.mkv is the larger one.
    final link = await container
        .read(debridServiceProvider)
        .resolveMagnet('magnet:?xt=urn:btih:aa', preferredFilename: 'a.mkv');

    expect(link?.url, 'https://cdn.alldebrid.test/dl/a.mkv');
    expect(link?.filename, 'a.mkv');
    expect(link?.sizeBytes, 100);
    expect(server.requests.map((r) => '${r.method} ${r.path}'), [
      'POST /ad/v4/magnet/upload',
      'POST /ad/v4.1/magnet/status',
      'POST /ad/v4/link/unlock',
    ]);
    expect(sent, [
      _sends('magnets[]', 'magnet:?xt=urn:btih:aa'),
      _sends('id', '77'),
      _sends('link', 'https://alldebrid.test/f/a'),
    ]);
    for (final request in server.requests) {
      expect(
        request.headers['authorization'] == 'Bearer $_key',
        isTrue,
        reason: 'the header',
      );
    }
    expect(_noted(scheduler), List.filled(3, _http(CallPriority.sources)));
    _expectNoClearance(hook, 3);
  });

  test("every request skips the clearance: a bot check on AllDebrid's API "
      'fails it, so debrid is off for that play, and no file under the '
      'support folder holds the key', () async {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
    // The app's clearance, v2's interceptor, store and solver, with the
    // store's file where the app keeps it, under a support folder of the
    // test's own. Its solver opens no page: one asked would be counted.
    final support = Directory.systemTemp.createTempSync('debrid_support_');
    addTearDown(() => support.deleteSync(recursive: true));
    final clearances = File(
      p.join(support.path, 'clearance', 'clearances.json'),
    );
    final store = ClearanceStore(file: clearances);
    var pagesOpened = 0;
    final solver = ClearanceSolver(
      store: store,
      siteKeys: _siteKeys,
      openPage: () async {
        pagesOpened++;
        throw StateError('no page opens in a test');
      },
    );
    addTearDown(solver.dispose);
    Clearance.instance.debugUse(
      store: store,
      siteKeys: _siteKeys,
      solver: solver,
    );
    // The app's own client, with the app's own clearance hook: only the
    // network is scripted, and AllDebrid's API answers with Cloudflare's
    // check, on a host that is no loopback, which the clearance would judge.
    final scripted = ScriptedAdapter()
      ..enqueue(_cloudflareCheck())
      ..enqueue(_cloudflareCheck());
    final scheduler = _scheduler();
    final secure = _MemoryStore({
      _providerEntry: 'alldebrid',
      _keyEntry: _planted,
    });
    final container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(_prefs),
        secureStoreProvider.overrideWithValue(secure),
        extensionSchedulerProvider.overrideWithValue(scheduler),
        httpCacheStoreProvider.overrideWithValue(null),
        dohResolverProvider.overrideWith((ref) {
          final resolver = DohResolver();
          ref.onDispose(resolver.close);
          return resolver;
        }),
        debridServiceProvider.overrideWith(
          (ref) => DebridService(
            ref,
            realDebridBase: 'https://api.real-debrid.test/rest/1.0',
            allDebridBase: 'https://api.alldebrid.test',
          ),
        ),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await scheduler.close();
    });
    container.read(skyDioProvider).httpClientAdapter = scripted;
    final torrent = StremioStream(
      addon: const ExtensionId(
        ExtensionSystem.stremio,
        'https://torrents.test/manifest.json',
      ),
      addonName: 'Torrents',
      infoHash: '0123456789abcdef0123456789abcdef01234567',
      filename: 'Film.2024.2160p.WEB.mkv',
    );

    // A play of a torrent: the check fails the request, and the torrent
    // plays as it is.
    expect(await viaDebrid(container.read, torrent), same(torrent));
    // A check of the key meets the same, and writes nothing.
    final saved = await container
        .read(debridSettingsProvider.notifier)
        .save(DebridProvider.allDebrid, _planted, scope: CallScope());
    expect((saved as DebridNotKept).why.fault, DebridFault.unreadable);
    expect(
      mapEquals(secure.entries, {
        _providerEntry: 'alldebrid',
        _keyEntry: _planted,
      }),
      isTrue,
      reason: 'the store',
    );

    // Both went out with the clearance's opt-out, and the clearance never
    // saw them: no check met, nothing filed, no page opened.
    expect(scripted.calls.map((call) => call.uri.path), [
      '/v4/magnet/upload',
      '/v4/user',
    ]);
    expect(scripted.calls.map((call) => call.extra[ClearanceExtra.enabled]), [
      false,
      false,
    ]);
    final site = _siteKeys.siteOf('api.alldebrid.test');
    expect(store.all, isEmpty);
    expect(Clearance.instance.checks[site], isNull);
    expect(pagesOpened, 0);

    // The store writes what it holds, and no file under the support folder
    // holds the key.
    await store.flush();
    expect(clearances.existsSync(), isTrue, reason: 'the store wrote its file');
    final holding = [
      for (final entity in support.listSync(recursive: true))
        if (entity is File &&
            latin1.decode(entity.readAsBytesSync()).contains(_planted))
          p.relative(entity.path, from: support.path),
    ];
    expect(holding, isEmpty);
    expect(
      talker.history.any((data) => '${data.message}'.contains(_planted)),
      isFalse,
      reason: 'the log',
    );
  });

  test('an answer of exactly kExtensionHttpHeadBytes is decoded in the '
      'worker, and one a character shorter in place', () async {
    final server = await _server();
    var answer = '';
    server.route('/rd/user', (request) async {
      request.response
        ..headers.contentType = ContentType.json
        ..write(answer);
      await request.response.close();
    });
    final (:container, scheduler: _, hook: _) = _container(
      server,
      _MemoryStore(),
    );
    final service = container.read(debridServiceProvider);

    answer = _userAnswer(kExtensionHttpHeadBytes);
    expect(
      _nameOf(
        await service.verify(
          provider: DebridProvider.realDebrid,
          apiKey: _key,
          scope: CallScope(),
        ),
      ),
      'tester',
    );
    expect(debugDebridLongAnswerDecodedOn, 'debrid answer');

    debugDebridLongAnswerDecodedOn = null;
    answer = _userAnswer(kExtensionHttpHeadBytes - 1);
    expect(
      _nameOf(
        await service.verify(
          provider: DebridProvider.realDebrid,
          apiKey: _key,
          scope: CallScope(),
        ),
      ),
      'tester',
    );
    expect(debugDebridLongAnswerDecodedOn, isNull);
  });

  test('an answer is decoded once its call has ended', () async {
    final server = await _server();
    server.route('/rd/user', (request) async {
      request.response
        ..headers.contentType = ContentType.json
        ..write(_userAnswer(2 * kExtensionHttpHeadBytes));
      await request.response.close();
    });
    final (:container, :scheduler, hook: _) = _container(
      server,
      _MemoryStore(),
    );

    expect(
      _nameOf(
        await container
            .read(debridServiceProvider)
            .verify(
              provider: DebridProvider.realDebrid,
              apiKey: _key,
              scope: CallScope(),
            ),
      ),
      'tester',
    );

    // A long answer, so its decode names its worker: nothing had decoded it
    // when its call ended, and the worker did after.
    expect(scheduler.notedAsRunsEnded, [null]);
    expect(debugDebridLongAnswerDecodedOn, 'debrid answer');
  });
}
