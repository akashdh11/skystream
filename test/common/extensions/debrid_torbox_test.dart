// Batch 2, part A: a torrent's way through TorBox, the third debrid service.
//
// No account there was at hand, so nothing here is what the real service was
// seen to answer: [_TorBox] stands in for it and answers as its documentation
// says (api.torbox.app/openapi.json and api-docs.torbox.app, read on
// 2026-12-28), each of its refusals too. It is strict in what it is asked: a key
// that is missing, wrong or in the wrong place is refused as there.
//
// Its request for a link takes the key in the address alone. The last group
// holds that no log, no store, no file and no error has that address, whatever
// becomes of the request.
//
// Every key and every torrent in here is made up.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart'
    show Dio, FormData, HttpClientAdapter, RequestOptions, ResponseBody;
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show debugPrint, mapEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart'
    show GetPreferencesParameters, PreferencesFilters, SharedPreferencesOptions;
import 'package:sky_data/sky_data.dart'
    show Preferences, SecureKeys, SecureStore;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallResult,
        CallScope,
        ExtensionCall,
        ExtensionFailure,
        ExtensionScheduler,
        LaneLimits,
        LaneScheduler,
        SchedulerStats;
import 'package:sky_net/sky_net.dart'
    show CachedResponse, DohResolver, HttpCacheStore;
import 'package:sky_test/sky_test.dart' show TestHttpServer;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider, secureStoreProvider;
import 'package:skystream/common/extensions/debrid_service.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/net/net_providers.dart'
    show dohResolverProvider, httpCacheStoreProvider, skyDioProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/network/clearance/clearance.dart' show Clearance;
import 'package:skystream/core/network/clearance/clearance_solver.dart'
    show ClearanceSolver;
import 'package:skystream/core/network/clearance/clearance_store.dart'
    show ClearanceStore;
import 'package:skystream/core/network/clearance/site_keys.dart' show SiteKeys;

/// Made up, with the two characters that mean something in an address.
const _key = 'made-up&torbox=key-0123456789';
const _hash = '0123456789abcdef0123456789abcdef01234567';
const _magnet = 'magnet:?xt=urn:btih:$_hash&dn=Show';

const _create = 'POST /torrents/createtorrent';
const _look = 'GET /torrents/myitem';
const _list = 'GET /torrents/mylist';
const _linkOf = 'GET /torrents/requestdl';

/// The files of the made-up torrent, as an answer lists them.
const _files = [
  {'id': 0, 'name': 'Show/Show.S01E01.mkv', 'size': 900},
  {'id': 1, 'name': 'Show/Show.S01E02.mkv', 'size': 1900},
  {'id': 2, 'name': 'Show/readme.txt', 'size': 1},
];

Map<String, Object?> _file(Map<String, Object?> file) => {
  ...file,
  'short_name': '${file['name']}'.split('/').last,
  'mimetype': 'video/x-matroska',
  'zipped': file['zipped'] ?? false,
  'infected': false,
};

/// A torrent in the account, as `mylist` and `myitem` tell it.
Map<String, Object?> _torrent({
  int id = 7,
  String hash = _hash,
  String state = 'cached',
  num progress = 1,
  bool isFinished = true,
  bool? isPresent,
  List<Map<String, Object?>>? files = _files,
}) => {
  'id': id,
  'hash': hash,
  'name': 'Show',
  'download_state': state,
  'progress': progress,
  'active': !isFinished,
  'download_finished': isFinished,
  'download_present': isPresent ?? isFinished,
  'files': isFinished ? files?.map(_file).toList() : null,
};

Map<String, Object?> _coming(String state, [num progress = 0]) =>
    _torrent(state: state, progress: progress, isFinished: false);

typedef _Reply = ({int status, Object? body});

_Reply _ok(Object? data, [String detail = 'Done.']) => (
  status: 200,
  body: {'success': true, 'error': null, 'detail': detail, 'data': data},
);

_Reply _no(int status, String error, [String detail = 'Its own words.']) => (
  status: status,
  body: {'success': false, 'error': error, 'detail': detail, 'data': null},
);

/// It says "success" to this one.
const _Reply _notFound = (
  status: 404,
  body: {
    'success': true,
    'error': 'ITEM_NOT_FOUND',
    'detail': 'No torrents found for this user.',
    'data': null,
  },
);

/// The stand-in for TorBox.
final class _TorBox implements HttpClientAdapter {
  /// One that holds the torrent already when it is [held], and else tells one of
  /// [looks] at each look, the last of them again and again.
  _TorBox({this.held, this.looks = const []});

  final Map<String, Object?>? held;
  final List<Map<String, Object?>?> looks;

  /// What is in the account before anything is added.
  final account = <Map<String, Object?>>[];

  /// What a request is refused with, by its method and path, each once.
  final refusals = <String, List<_Reply>>{};

  /// What the link is.
  String link = 'https://cdn.torbox.test/dl/1?token=of-the-link';

  /// Every request, with its form.
  final calls =
      <({String what, Uri uri, String? key, Map<String, String> form})>[];

  int _looked = 0;

  List<String> get asked => [for (final call in calls) call.what];

  _Reply answer(
    String method,
    String path,
    Uri uri, {
    required String? authorization,
    Map<String, String> form = const {},
  }) {
    final what = '$method $path';
    calls.add((what: what, uri: uri, key: authorization, form: form));
    // The link's key is asked for in the address, "not as a header".
    final key = what == _linkOf
        ? uri.queryParameters['token']
        : authorization?.replaceFirst('Bearer ', '');
    if (key == null) return _no(401, 'NO_AUTH');
    if (key != _key) return _no(401, 'BAD_TOKEN');
    if (refusals[what] case final waiting? when waiting.isNotEmpty) {
      return waiting.removeAt(0);
    }
    final query = uri.queryParameters;
    switch (what) {
      case 'GET /user/me':
        return _ok({'id': 1, 'email': 'ann@mail.test', 'plan': 2});
      case _create:
        if (form['magnet'] == null) return _no(400, 'MISSING_REQUIRED_OPTION');
        return _ok({
          'hash': _hash,
          'torrent_id': 7,
          'auth_id': 'a',
          if (form['details'] == 'true')
            'details': held ?? {..._coming('downloading'), 'files': <Object>[]},
        });
      case _list:
        if (account.isEmpty) return _notFound;
        return _ok([
          for (final its in account)
            {
              for (final MapEntry(:key, :value) in its.entries)
                if (key != 'files' || query['files'] != 'false') key: value,
            },
        ]);
      case _look:
        if (int.tryParse(query['id'] ?? '') == null) {
          return _no(422, 'VALIDATION_ERROR');
        }
        if (looks.isEmpty) return held == null ? _notFound : _ok(held);
        final torrent =
            looks[_looked < looks.length ? _looked : looks.length - 1];
        _looked++;
        return torrent == null ? _notFound : _ok(torrent);
      case _linkOf:
        if (int.tryParse(query['torrent_id'] ?? '') == null) {
          return _no(422, 'VALIDATION_ERROR');
        }
        return _ok(link);
    }
    return _no(404, 'ENDPOINT_NOT_FOUND');
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final (:status, :body) = answer(
      options.method,
      options.uri.path.replaceFirst('/v1/api', ''),
      options.uri,
      authorization: options.headers['Authorization'] as String?,
      form: switch (options.data) {
        final FormData form => Map.fromEntries(form.fields),
        _ => const {},
      },
    );
    return ResponseBody.fromString(
      body is String ? body : jsonEncode(body),
      status,
      headers: {
        'content-type': [body is String ? 'text/html' : 'application/json'],
        if (body is String) 'server': ['cloudflare'],
        if (body is String) 'cf-mitigated': ['challenge'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// The secure store over memory.
final class _Store implements SecureStore {
  final entries = <String, String>{
    SecureKeys.debridProvider: DebridProvider.torBox.id,
    SecureKeys.debridApiKey: _key,
  };

  @override
  Future<String?> read(String key) async => entries[key];

  @override
  Future<void> write(String key, String value) async => entries[key] = value;

  @override
  Future<void> delete(String key) async => entries.remove(key);
}

late Preferences _prefs;

/// One ask of debrid.
final class _Ask {
  final steps = <String>[];
  final scope = CallScope();
  DebridAnswer? answer;

  /// When it answered, from the ask.
  Duration? answeredAt;
  DebridStanding? standing;

  DebridWhy? get why => switch (answer) {
    DebridNothing(:final why) => why,
    _ => null,
  };

  DebridLink? get link => switch (answer) {
    DebridDirect(:final link) => link,
    _ => null,
  };
}

/// Asks [service] for [magnet] under fake time, and lets [wait] pass.
_Ask _asked(
  _TorBox service, {
  String magnet = _magnet,
  String? fileName = 'Show.S01E01.mkv',
  bool isEpisode = false,
  bool isForDownload = false,
  bool wantsSeason = false,
  bool isSent = false,
  bool isAsked = false,
  Duration wait = const Duration(seconds: 30),
}) => fakeAsync((time) {
  final scheduler = _Listening();
  final container = ProviderContainer(
    overrides: [
      preferencesProvider.overrideWithValue(_prefs),
      secureStoreProvider.overrideWithValue(_Store()),
      extensionSchedulerProvider.overrideWithValue(scheduler),
      skyDioProvider.overrideWithValue(Dio()..httpClientAdapter = service),
    ],
  );
  final ask = _Ask();
  void onStep(DebridProgress progress) {
    expect(progress.service, DebridProvider.torBox);
    ask.steps.add([progress.step.name, ?progress.percent].join(' '));
  }

  final debrid = container.read(debridServiceProvider);
  unawaited(
    (isForDownload
            ? debrid.unrestrictForDownload(
                magnet,
                fileName: fileName,
                isEpisode: isEpisode,
                wantsSeason: wantsSeason,
                isSent: isSent,
                isAsked: isAsked,
                scope: ask.scope,
                onStep: onStep,
              )
            : debrid.unrestrict(
                magnet,
                fileName: fileName,
                isEpisode: isEpisode,
                scope: ask.scope,
                onStep: onStep,
              ))
        .then((answer) {
          ask
            ..answer = answer
            ..answeredAt = time.elapsed
            ..standing = container.read(debridStandingProvider);
        }),
  );
  time.elapse(wait);
  expect(ask.answer, isNotNull, reason: 'it has answered');
  expect(time.pendingTimers, isEmpty);
  container.dispose();
  unawaited(scheduler.close());
  time.elapse(const Duration(minutes: 1));
  return ask;
});

void main() {
  setUp(() async {
    final platform = SharedPreferencesAsyncPlatform.instance;
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = platform);
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    _prefs = await Preferences.open();
    final printing = debugPrint;
    debugPrint = (message, {wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    talker.cleanHistory();
  });
  tearDown(() {
    // Whatever happened, no log has the key, the torrent or a link in it.
    final said = _logged();
    expect(_holdsKey(said), isFalse, reason: 'the log');
    expect(said, isNot(contains(_hash)));
    expect(said, isNot(contains('.test/')));
    talker.cleanHistory();
  });

  group('the way of a torrent', () {
    test('one that it holds plays at once, without a look', () {
      final service = _TorBox(held: _torrent());
      final ask = _asked(service);
      expect(ask.link?.url, service.link);
      expect(ask.link?.filename, 'Show.S01E01.mkv');
      expect(ask.link?.sizeBytes, 900);
      expect(ask.answeredAt, Duration.zero);
      expect(ask.steps, ['sending', 'unlocking']);
      expect(service.asked, [_create, _linkOf]);
      expect(service.calls.first.form, {
        'magnet': _magnet,
        'allow_zip': 'false',
        'details': 'true',
      });
      final query = service.calls.last.uri.queryParameters;
      expect(query['torrent_id'], '7');
      expect(query['file_id'], '0');
      // Else the answer is the film itself.
      expect(query['redirect'], 'false');
    });

    test('one that it fetches: each step as it comes, and then the link', () {
      final service = _TorBox(
        looks: [
          _coming('metaDL'),
          _coming('downloading', 0.435),
          _coming('stalled (no seeds)', 0.5),
          // It has it, and puts it where it can be had.
          _torrent(state: 'uploading', isPresent: false),
          _torrent(state: 'completed'),
        ],
      );
      final ask = _asked(service);
      expect(ask.steps, [
        'sending', 'reading', 'fetching 43', 'fetching', 'unlocking', //
      ]);
      expect(ask.answeredAt, const Duration(seconds: 8));
      expect(service.asked, [
        _create, _look, _look, _look, _look, _look, _linkOf, //
      ]);
    });

    test('one that was just added may not be found for a moment', () {
      final found = _asked(_TorBox(looks: [null, null, _torrent()]));
      expect(found.link, isNotNull);
      // But not for good.
      final service = _TorBox(looks: [null]);
      expect(_asked(service).why, isNull);
      expect(service.asked, [_create, _look, _look, _look]);
    });

    test('one that takes longer than 25 seconds is still being fetched', () {
      final ask = _asked(_TorBox(looks: [_coming('downloading', 0.1)]));
      expect(ask.why, DebridWhy.fetching);
      expect(ask.answeredAt, const Duration(seconds: 25));
    });

    test('one that waits in the line of the account is told at once', () {
      for (final reply in [
        _ok({'hash': _hash, 'name': 'Show', 'queued_id': 3}),
        _no(400, 'DIFF_ISSUE', 'Download already queued.'),
      ]) {
        final service = _TorBox()..refusals[_create] = [reply];
        final ask = _asked(service);
        expect(ask.why, DebridWhy.fetching);
        expect(ask.answeredAt, Duration.zero);
        expect(service.asked, [_create]);
      }
      // One that found no place in it isn't fetched by anybody.
      const full =
          'You have reached the maximum queued downloads limit of 1000.';
      final service = _TorBox()
        ..refusals[_create] = [_no(400, 'DIFF_ISSUE', full)];
      expect(_asked(service).why, DebridWhy.account);
    });

    test('an answer to the add that names it only among its details', () {
      final service = _TorBox(held: _torrent())
        ..refusals[_create] = [
          _ok({'details': _torrent(id: 9)}),
        ];
      expect(_asked(service).link, isNotNull);
      expect(service.calls.last.uri.queryParameters['torrent_id'], '9');
    });

    test('one that it has given up', () {
      for (final state in [
        'failed (uploading)', 'error', 'missingFiles', 'expired', //
      ]) {
        final service = _TorBox(looks: [_coming(state)]);
        final ask = _asked(service);
        expect(ask.answer, isA<DebridNothing>(), reason: state);
        expect(ask.why, isNull, reason: state);
        expect(service.asked, [_create, _look], reason: state);
      }
    });
  });

  group('the right file', () {
    /// The number of the file that is linked, or null.
    String? linked({
      List<Map<String, Object?>> files = _files,
      String? fileName,
      String magnet = _magnet,
      bool isEpisode = false,
    }) {
      final service = _TorBox(held: _torrent(files: files));
      _asked(service, fileName: fileName, magnet: magnet, isEpisode: isEpisode);
      return service.calls.last.uri.queryParameters['file_id'];
    }

    test('by its name, and the largest for a film', () {
      expect(linked(fileName: 'show.s01e02.MKV'), '1');
      expect(linked(), '1');
    });

    test('an episode whose link says nothing, or a number alone, is left to '
        'the torrent: nobody says what its numbers count', () {
      expect(linked(isEpisode: true), isNull);
      expect(linked(isEpisode: true, magnet: '$_magnet&so=1'), isNull);
    });

    test('what it has packed is no film', () {
      const zip = {'id': 0, 'name': 'Show.zip', 'size': 9, 'zipped': true};
      expect(linked(files: [zip]), isNull);
      // Nor is what lies beside it.
      const text = {'id': 1, 'name': 'Show/readme.txt', 'size': 1};
      expect(linked(files: [zip, text]), isNull);
    });
  });

  group('for a download', () {
    _TorBox having(List<Map<String, Object?>> account, {bool isHeld = true}) =>
        _TorBox(held: isHeld ? _torrent() : null)..account.addAll(account);

    test('one in the account is not added again, neither while it is fetched '
        'nor when it is there', () {
      final there = having([
        _torrent(id: 3, hash: 'f' * 40),
        _torrent(id: 5, hash: _hash.toUpperCase()),
      ]);
      expect(_asked(there, isForDownload: true).link, isNotNull);
      expect(there.asked, [_list, _look, _linkOf]);
      expect(there.calls.last.uri.queryParameters['torrent_id'], '5');
      // The account can be large, and no file is asked for in it.
      expect(there.calls.first.uri.queryParameters['files'], 'false');

      final comes = _TorBox(looks: [_coming('downloading', 0.2)])
        ..account.add(_coming('downloading', 0.2));
      final ask = _asked(comes, isForDownload: true, isSent: true);
      expect(ask.why, DebridWhy.fetching);
      expect(comes.asked, isNot(contains(_create)));
    });

    test('an account without it, or without anything, gets it', () {
      for (final account in [
        [_torrent(id: 3, hash: 'f' * 40)],
        <Map<String, Object?>>[],
      ]) {
        final service = having(account);
        expect(_asked(service, isForDownload: true).link, isNotNull);
        expect(service.asked, [_list, _create, _linkOf]);
      }
    });

    test('one that has failed is added anew, but not for the download that '
        'waits for it', () {
      final anew = having([_coming('failed')]);
      expect(_asked(anew, isForDownload: true).link, isNotNull);
      expect(anew.asked, [_list, _create, _linkOf]);

      final waited = having([_coming('failed')]);
      final ask = _asked(waited, isForDownload: true, isSent: true);
      expect(ask.answer, isA<DebridNothing>());
      expect(ask.why, isNull);
      expect(waited.asked, [_list]);
    });

    test('one whose files are gone is added anew, once, and of two in the '
        'account the newest is used', () {
      const gone = 'DOWNLOAD_NOT_CACHED';
      final one = having([_torrent(id: 5)])
        ..refusals[_linkOf] = [_no(404, gone)];
      expect(_asked(one, isForDownload: true).link, isNotNull);
      expect(one.asked, [_list, _look, _linkOf, _create, _linkOf]);

      // An episode before this one has tried that for its season.
      for (final isAsked in [false, true]) {
        final two = having([
          _torrent(id: 5),
          _torrent(id: 6),
          _coming('failed'),
        ])..refusals[_linkOf] = [_no(404, gone)];
        _asked(
          two,
          isForDownload: true,
          isEpisode: true,
          wantsSeason: true,
          isAsked: isAsked,
        );
        expect(two.calls[1].uri.queryParameters['id'], '6');
        expect(two.asked.contains(_create), isAsked);
      }
    });

    test('one that is there and has no file for this is not added again: it '
        'would be the same', () {
      const zip = {'id': 0, 'name': 'Show.zip', 'size': 9, 'zipped': true};
      for (final (what, files, link) in [
        ('nobody can tell which', _files, null),
        ('packed', const [zip], null),
        ('a link with the key in it', _files, 'https://a.test/?token=$_key'),
      ]) {
        final service = _TorBox(held: _torrent(files: files))
          ..account.add(_torrent(files: files));
        if (link != null) service.link = link;
        final ask = _asked(
          service,
          fileName: link == null ? 'Show.S02E01.mkv' : 'Show.S01E01.mkv',
          isEpisode: true,
          isForDownload: true,
        );
        expect(ask.answer, isA<DebridNothing>(), reason: what);
        expect(service.asked, isNot(contains(_create)), reason: what);
      }
    });

    test('a season that has failed there for one episode is not sent for the '
        'next one, but for a person', () {
      for (final isAsked in [false, true]) {
        final service = having([_coming('failed')]);
        _asked(
          service,
          isForDownload: true,
          isEpisode: true,
          wantsSeason: true,
          isAsked: isAsked,
        );
        expect(service.asked.contains(_create), isAsked);
      }
    });

    test('nothing is sent while nobody knows what is there', () {
      final service = having([])
        ..refusals[_list] = [_no(429, 'RATE_LIMIT_EXCEEDED')];
      expect(_asked(service, isForDownload: true).why, DebridWhy.busy);
      expect(service.asked, [_list]);
    });

    test('a magnet whose hash nobody can read is sent once', () {
      const other = 'magnet:?xt=urn:btmh:1220abcd';
      final first = having([]);
      expect(_asked(first, magnet: other, isForDownload: true).link, isNotNull);
      expect(first.asked, [_create, _linkOf]);
      final again = having([]);
      _asked(again, magnet: other, isForDownload: true, isSent: true);
      expect(again.asked, isEmpty);
    });
  });

  group('each of its refusals', () {
    const account = DebridWhy.account;
    const busy = DebridWhy.busy;

    /// Its error table, as far as these requests can meet it.
    final table = <(int, String, DebridWhy?)>[
      (401, 'NO_AUTH', account),
      (401, 'BAD_TOKEN', DebridWhy.signIn),
      // For a key of the right shape that it doesn't know, whatever its words
      // say. With a 500 it couldn't look.
      (403, 'AUTH_ERROR', DebridWhy.signIn),
      (500, 'AUTH_ERROR', busy),
      (403, 'PLAN_RESTRICTED_FEATURE', account),
      (403, 'UPGRADE_REQUIRED', account),
      (429, 'MONTHLY_LIMIT', account),
      (429, 'COOLDOWN_LIMIT', account),
      (429, 'ACTIVE_LIMIT', account),
      (429, 'DAILY_BANDWIDTH_LIMIT_EXCEEDED', account),
      (429, 'RATE_LIMIT_EXCEEDED', busy),
      (500, 'DOWNLOAD_SERVER_ERROR', busy),
      (500, 'STORAGE_ERROR', busy),
      (500, 'DATABASE_ERROR', busy),
      (500, 'UNKNOWN_ERROR', busy),
      (503, 'NO_SERVERS_AVAILABLE_ERROR', busy),
      (503, 'AUTH_UNAVAILABLE', busy),
      // About this torrent, or about how it was asked for.
      (400, 'BOZO_TORRENT', null),
      (400, 'BAD_REQUEST', null),
      (400, 'DOWNLOAD_TOO_LARGE', null),
      (400, 'URL_NOT_ALLOWED', null),
      (403, 'ITEM_NOT_ALLOWED', null),
      (404, 'DOWNLOAD_NOT_CACHED', null),
      (422, 'VALIDATION_ERROR', null),
      (400, 'A_NEW_ONE', null),
    ];

    test('when the magnet is sent, at a look, and for the link', () {
      for (final (status, error, why) in table) {
        for (final what in [_create, _look, _linkOf]) {
          final service = _TorBox(
            held: what == _look ? null : _torrent(),
            looks: [if (what == _look) _torrent()],
          )..refusals[what] = [_no(status, error)];
          final ask = _asked(service);
          final reason = '$error at $what';
          expect(ask.answer, isA<DebridNothing>(), reason: reason);
          expect(ask.why, why, reason: reason);
          expect(ask.answeredAt, Duration.zero, reason: reason);
          expect(service.asked.last, what, reason: 'nothing after $reason');
          // Settings hears of a wrong key, and of nothing else.
          expect(
            ask.standing is DebridRefused,
            why == DebridWhy.signIn,
            reason: reason,
          );
        }
      }
    });

    test('one without a word is read by its status, and a page is somebody '
        'else\'s', () {
      const map = {'detail': 'Not Found'};
      for (final (answer, status, why) in <(Object?, int?, DebridWhy?)>[
        (map, 401, account),
        (map, 403, account),
        (map, 404, null),
        (map, 429, busy),
        (map, 503, busy),
        ('<html>', 403, busy),
        ('<html>', 502, busy),
        (null, null, null),
      ]) {
        expect(whyTorBoxRefused(answer, status), why, reason: '$status');
      }
    });
  });

  group('the key', () {
    test('goes in a header, and for the link in the address alone', () {
      final service = _TorBox(looks: [_coming('downloading'), _torrent()])
        ..account.add(_torrent(id: 3, hash: 'f' * 40));
      expect(_asked(service, isForDownload: true).link, isNotNull);
      expect(service.asked, [_list, _create, _look, _look, _linkOf]);
      for (final call in service.calls) {
        final isLink = call.what == _linkOf;
        expect(_holdsKey('${call.uri}'), isLink, reason: call.what);
        expect(call.key == null, isLink, reason: call.what);
        expect('${call.uri}', isNot(contains(_hash)), reason: call.what);
      }
    });

    test('a link that has the key in it is none: a link is kept', () {
      final escaped = Uri.encodeQueryComponent(_key);
      for (final key in [_key, escaped, escaped.toLowerCase()]) {
        final service = _TorBox(held: _torrent())
          ..link = 'https://api.torbox.test/requestdl?token=$key&redirect=true';
        talker.cleanHistory();
        final ask = _asked(service);
        expect(ask.answer, isA<DebridNothing>());
        // The log says why, and not the link.
        expect(
          talker.history.single.message,
          'Debrid: TorBox gave a link with the key in it',
        );
      }
    });

    test('its address is in no log, no error, no store and no file, whatever '
        'becomes of the request for the link', () async {
      final server = await TestHttpServer.start();
      addTearDown(server.close);
      final torBox = _TorBox(held: _torrent());
      const sentOn = 'it is sent on to the same address, without end';
      // What becomes of it, in turn. Each could tell the address again.
      final ends = <String, Future<void> Function(HttpRequest request)>{
        'the line breaks': (request) async =>
            (await request.response.detachSocket(writeHeaders: false))
                .destroy(),
        'it breaks in the answer': (request) async {
          final socket = await request.response.detachSocket(
            writeHeaders: false,
          );
          socket.write('HTTP/1.1 200 OK\r\nContent-Length: 900\r\n\r\n{');
          await socket.flush();
          socket.destroy();
        },
        'no answer that is one': (request) async {
          final socket = await request.response.detachSocket(
            writeHeaders: false,
          );
          socket.write('no HTTP at all\r\n\r\n');
          await socket.flush();
          socket.destroy();
        },
        'a fault that tells the address': (request) =>
            _give(request, 500, 'No link for ${request.uri}'),
        'a refusal that tells it': (request) => _give(
          request,
          400,
          jsonEncode(_no(400, 'BAD_${request.uri}', '${request.uri}').body),
        ),
        sentOn: (request) => _give(
          request,
          302,
          '',
          headers: {'location': '${request.requestedUri}'},
        ),
      };
      late Future<void> Function(HttpRequest request) end;
      var links = 0;
      server.routeUnder('/tb/', (request) async {
        final path = request.uri.path.replaceFirst('/tb', '');
        if (path == '/torrents/requestdl') {
          links++;
          expect(_holdsKey('${request.uri}'), isTrue, reason: 'it is asked');
          return end(request);
        }
        final (:status, :body) = torBox.answer(
          request.method,
          path,
          request.uri,
          authorization: request.headers.value('authorization'),
          form: {'magnet': await utf8.decodeStream(request), 'details': 'true'},
        );
        await _give(request, status, jsonEncode(body));
      });

      final app = _OwnClient('${server.base}tb');
      for (final MapEntry(key: what, value: how) in ends.entries) {
        end = how;
        links = 0;
        await app.play(what);
        expect(links, greaterThan(0), reason: what);
        // The key goes to the service, and is sent on by nobody.
        if (what == sentOn) expect(links, 1);
      }
      expect(app.scheduler.failures, hasLength(greaterThanOrEqualTo(4)));
      await app.expectNothingKept();
    });

    test('a bot check in the place of the link is filed nowhere', () async {
      // On a host that is no loopback: only there the clearance would look at
      // it, and file the address.
      final app = _OwnClient('https://api.torbox.test/v1/api');
      final service = _TorBox(held: _torrent())
        ..refusals[_linkOf] = [
          (
            status: 403,
            body:
                '<html><title>Just a moment...</title>'
                '<script>window._cf_chl_opt={}</script></html>',
          ),
        ];
      app.container.read(skyDioProvider).httpClientAdapter = service;
      final answer = await app.play('a bot check');
      // A page of somebody in between says nothing of the account.
      expect((answer as DebridNothing).why, DebridWhy.busy);
      expect(service.asked, [_create, _linkOf]);
      await app.expectNothingKept();
    });
  });
}

/// Debrid at [base] over the app's own client: with a cache, the clearance and
/// its file in a folder of the test's own, and the scheduler, whose failures are
/// told to whoever asks.
final class _OwnClient {
  _OwnClient(String base) {
    final siteKeys = SiteKeys.parse(
      File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
    );
    final solver = ClearanceSolver(
      store: _clearances,
      siteKeys: siteKeys,
      openPage: () async => throw StateError('no page opens in a test'),
    );
    Clearance.instance.debugUse(
      store: _clearances,
      siteKeys: siteKeys,
      solver: solver,
    );
    container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(_prefs),
        secureStoreProvider.overrideWithValue(_store),
        extensionSchedulerProvider.overrideWithValue(scheduler),
        httpCacheStoreProvider.overrideWithValue(_cache),
        dohResolverProvider.overrideWith((ref) {
          final resolver = DohResolver();
          ref.onDispose(resolver.close);
          return resolver;
        }),
        debridServiceProvider.overrideWith(
          (ref) => DebridService(ref, torBoxBase: base),
        ),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await solver.dispose();
      await scheduler.close();
      _support.deleteSync(recursive: true);
    });
  }

  /// What a play without a link says in the log.
  static final _said = RegExp(
    r'^Debrid: (a magnet could not be resolved \(\w+\)'
    r'|TorBox has no link for a torrent \(HTTP \d+\))$',
  );

  final scheduler = _Listening();
  late final ProviderContainer container;

  final Directory _support = Directory.systemTemp.createTempSync('torbox_');
  late final _clearances = ClearanceStore(
    file: File(p.join(_support.path, 'clearance', 'clearances.json')),
  );
  final _cache = _Cache();
  final _store = _Store();

  /// A play that gets no link, for [what] becomes of the request.
  Future<DebridAnswer> play(String what) async {
    final answer = await container
        .read(debridServiceProvider)
        .unrestrict(_magnet, fileName: 'Show.S01E01.mkv', scope: CallScope());
    expect(answer, isA<DebridNothing>(), reason: what);
    // The app's log cleans each line of keys and addresses, so a line that had
    // this one wouldn't show it. So there may be no line but these.
    expect(
      [for (final data in talker.history) data.message],
      everyElement(matches(_said)),
      reason: 'the log: $what',
    );
    expect(_holdsKey(_logged()), isFalse, reason: 'the log: $what');
    expect(_holdsKey('$answer'), isFalse, reason: 'the answer: $what');
    return answer;
  }

  /// The key is where it was, and nowhere else.
  Future<void> expectNothingKept() async {
    for (final failure in scheduler.failures) {
      expect(_holdsKey('$failure'), isFalse, reason: 'an error');
      expect(_holdsKey(failure.message), isFalse, reason: 'its words');
    }
    expect(_cache.touched, 0, reason: 'the cache');
    expect(
      mapEquals(_store.entries, _Store().entries),
      isTrue,
      reason: 'the secure store',
    );
    final settings = await SharedPreferencesAsyncPlatform.instance!
        .getPreferences(
          const GetPreferencesParameters(filter: PreferencesFilters()),
          const SharedPreferencesOptions(),
        );
    expect(_holdsKey('$settings'), isFalse, reason: 'the settings');
    expect(_clearances.all, isEmpty);
    await _clearances.flush();
    final holding = [
      for (final entity in _support.listSync(recursive: true))
        if (entity is File &&
            _holdsKey(latin1.decode(entity.readAsBytesSync())))
          p.relative(entity.path, from: _support.path),
    ];
    expect(holding, isEmpty);
  }
}

/// Whether [text] has the key, as it is or as an address writes it. A bool, for
/// a matcher would print it.
bool _holdsKey(String text) {
  final seen = text.toLowerCase();
  return seen.contains(_key) ||
      seen.contains(Uri.encodeQueryComponent(_key).toLowerCase()) ||
      seen.contains(Uri.encodeComponent(_key).toLowerCase()) ||
      seen.contains('key-0123456789');
}

String _logged() => [
  for (final data in talker.history)
    '${data.message} ${data.exception} ${data.error} ${data.stackTrace}',
].join('\n');

Future<void> _give(
  HttpRequest request,
  int status,
  String body, {
  Map<String, String> headers = const {},
}) {
  final response = request.response..statusCode = status;
  headers.forEach(response.headers.set);
  response.write(body);
  return response.close();
}

/// The app's scheduler, which hears of every call that fails.
final class _Listening implements ExtensionScheduler {
  final _inner = LaneScheduler(
    limits: const LaneLimits(js: 1, cloudstream: 1, http: 4),
  );

  final failures = <ExtensionFailure>[];

  @override
  Future<T> run<T>(ExtensionCall<T> call) async {
    try {
      return await _inner.run(call);
    } on ExtensionFailure catch (failure) {
      failures.add(failure);
      rethrow;
    }
  }

  @override
  Stream<CallResult<T>> runAll<T>(Iterable<ExtensionCall<T>> calls) =>
      _inner.runAll(calls);

  @override
  void resize(LaneLimits limits) => _inner.resize(limits);

  @override
  SchedulerStats get stats => _inner.stats;

  @override
  void pause() => _inner.pause();

  @override
  void resume() => _inner.resume();

  Future<void> close() => _inner.close();
}

/// The client's cache, which nothing here may touch.
final class _Cache implements HttpCacheStore {
  int touched = 0;

  @override
  Future<CachedResponse?> read(String key) async {
    touched++;
    return null;
  }

  @override
  Future<void> write(String key, CachedResponse value) async => touched++;

  @override
  Future<void> prune({required int maxEntries}) async {}
}
