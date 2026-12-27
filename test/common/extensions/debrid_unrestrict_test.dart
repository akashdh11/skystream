// Plan 4A (Task 4A-9a; Ruling 4A-R8): a torrent's way through debrid as the
// sources panel shows it. It tells each step, ends at once when whoever waits
// stops, gives the service 25 s to hold the file, and answers "nothing" when
// nobody can tell which file of a torrent was meant, so that a season pack
// never plays another episode.
//
// The network is scripted, one answer a request in the order they are asked,
// and time is fake. No debrid service is asked, and every key is made up. The
// answers have the shape of the services' own documentation: Real-Debrid's
// API 1.0, AllDebrid's 4 with its `/v4.1/magnet/status`.
import 'dart:async';

import 'package:dio/dio.dart'
    show Dio, FormData, InterceptorsWrapper, RequestOptions;
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_data/sky_data.dart'
    show Preferences, SecureKeys, SecureStore;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, LaneLimits, LaneScheduler;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider, secureStoreProvider;
import 'package:skystream/common/extensions/debrid_service.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

const _key = 'made-up-key';
const _hash = '0123456789abcdef0123456789abcdef01234567';
const _magnet = 'magnet:?xt=urn:btih:$_hash';

/// The secure store over memory. With [gate], a read waits for it.
final class _Store implements SecureStore {
  _Store(this._entries, this._gate);

  final Map<String, String> _entries;
  final Future<void>? _gate;

  @override
  Future<String?> read(String key) async {
    if (_gate case final gate?) await gate;
    return _entries[key];
  }

  @override
  Future<void> write(String key, String value) async => _entries[key] = value;

  @override
  Future<void> delete(String key) async => _entries.remove(key);
}

/// The running test's time.
late FakeAsync _time;

/// The running test's settings, where debrid's mark goes.
late Preferences _prefs;

/// A test under fake time, all of it: a gate that is made outside would open
/// outside.
void _test(String what, void Function() body) => test(what, () {
  fakeAsync((time) {
    _time = time;
    body();
  });
});

/// One ask of debrid.
final class _Ask {
  _Ask(this.api);

  FakeAsync get time => _time;

  /// What it was asked, in order.
  final ScriptedAdapter api;
  final scope = CallScope();

  /// The steps told, as `fetching 37`.
  final steps = <String>[];
  DebridAnswer? answer;

  /// When it answered, from the ask.
  Duration? answeredAt;

  /// What Settings says of debrid in that moment.
  DebridStanding? standing;

  List<String> get asked => [
    for (final call in api.calls) '${call.method} ${call.uri.path}',
  ];

  /// Lets everything happen that needs no time to pass.
  void settle() => time.elapse(Duration.zero);

  /// It has answered with a [T], and right now nothing of it is left: no
  /// timer, and nothing on the scope of whoever asked.
  void expectOver<T extends DebridAnswer>() {
    expect(answer, isA<T>());
    expect(time.pendingTimers, isEmpty);
    expect(scope.debugChildCount, 0);
  }

  /// Why there is nothing.
  DebridWhy? get why => switch (answer) {
    DebridNothing(:final why) => why,
    _ => null,
  };

  String? get url => switch (answer) {
    DebridDirect(:final link) => link.url,
    _ => null,
  };
}

/// The app's debrid, set to [provider], over [dio], and its scheduler, which
/// the test closes.
(ProviderContainer, LaneScheduler) _containerOf(
  DebridProvider provider,
  Dio dio, {
  Future<void>? settings,
}) {
  final scheduler = LaneScheduler(
    limits: const LaneLimits(js: 1, cloudstream: 1, http: 4),
  );
  final container = ProviderContainer(
    overrides: [
      preferencesProvider.overrideWithValue(_prefs),
      secureStoreProvider.overrideWithValue(
        _Store({
          SecureKeys.debridProvider: provider.id,
          SecureKeys.debridApiKey: _key,
        }, settings),
      ),
      extensionSchedulerProvider.overrideWithValue(scheduler),
      skyDioProvider.overrideWithValue(dio),
    ],
  );
  return (container, scheduler);
}

/// Asks debrid at [provider] for [magnet], which it answers with [answers],
/// and hands the ask to [body] before anything has answered.
void _asking(
  DebridProvider provider,
  List<ScriptedAnswer> answers,
  void Function(_Ask ask) body, {
  String magnet = _magnet,
  String? fileName,
  bool isEpisode = false,
  bool isForDownload = false,
  bool wantsSeason = false,
  bool isSent = false,
  bool isAsked = false,
  Future<void>? settings,
}) {
  final api = ScriptedAdapter();
  answers.forEach(api.enqueue);
  final (container, scheduler) = _containerOf(
    provider,
    Dio()..httpClientAdapter = api,
    settings: settings,
  );
  final ask = _Ask(api);
  final begun = _time.elapsed;
  final service = container.read(debridServiceProvider);
  void onStep(DebridProgress progress) {
    expect(progress.service, provider);
    expect(ask.answer, isNull, reason: 'no step after the answer');
    ask.steps.add([progress.step.name, ?progress.percent].join(' '));
  }

  final answered = isForDownload
      ? service.unrestrictForDownload(
          magnet,
          fileName: fileName,
          isEpisode: isEpisode,
          wantsSeason: wantsSeason,
          isSent: isSent,
          isAsked: isAsked,
          scope: ask.scope,
          onStep: onStep,
        )
      : service.unrestrict(
          magnet,
          fileName: fileName,
          isEpisode: isEpisode,
          scope: ask.scope,
          onStep: onStep,
        );
  var isOver = false;
  unawaited(
    answered.then((answer) {
      ask.answer = answer;
      ask.answeredAt = _time.elapsed - begun;
      // One that is cancelled at the end answers when all is closed.
      if (!isOver) ask.standing = container.read(debridStandingProvider);
    }),
  );
  ask.settle();
  body(ask);
  isOver = true;
  container.dispose();
  unawaited(scheduler.close());
  _time.elapse(const Duration(minutes: 1));
  expect(_time.pendingTimers, isEmpty, reason: 'nothing is left running');
}

// -- Real-Debrid's answers ----------------------------------------------------

ScriptedAnswer _json(Object body, {int status = 200}) =>
    ScriptedAnswer.json(body, status: status);

final _added = _json({'id': 'T1', 'uri': 'x'}, status: 201);
final _noContent = ScriptedAnswer.bytes(const [], status: 204);

const _episodes = [
  ('/Show/Show.S01E01.mkv', 900),
  ('/Show/Show.S01E02.mkv', 1900),
  ('/Show/Show.S01E03.mkv', 1000),
  ('/Show/readme.txt', 1),
];

/// `torrents/info` at [status], its [files] numbered from 1 as they stand.
ScriptedAnswer _info(
  String status, {
  List<(String, int)> files = _episodes,
  Set<int> selected = const {},
  List<String> links = const [],
  num progress = 0,
}) => _json({
  'id': 'T1',
  'status': status,
  'progress': progress,
  'files': [
    for (final (at, (path, bytes)) in files.indexed)
      {
        'id': at + 1,
        'path': path,
        'bytes': bytes,
        'selected': selected.contains(at + 1) ? 1 : 0,
      },
  ],
  'links': links,
});

ScriptedAnswer _direct(String url, {int bytes = 900}) =>
    _json({'filename': 'Show.mkv', 'filesize': bytes, 'download': url});

/// Which files were selected at Real-Debrid, for each entry.
List<String?> _allSelected(_Ask ask) => [
  for (final call in ask.api.calls)
    if (call.uri.path.contains('selectFiles')) _formOf(call)['files'],
];

/// Which files were selected at Real-Debrid, or null when none were.
String? _selected(_Ask ask) => _allSelected(ask).singleOrNull;

/// What [call] posts.
Map<String, String> _formOf(RequestOptions call) =>
    Map.fromEntries((call.data as FormData).fields);

// -- AllDebrid's answers ------------------------------------------------------

ScriptedAnswer _ad(Object data) => _json({'status': 'success', 'data': data});

final _uploaded = _ad({
  'magnets': [
    {'magnet': _magnet, 'id': 77, 'ready': true},
  ],
});

/// `/v4.1/magnet/status` for one magnet at [code].
ScriptedAnswer _state(
  int code, {
  int downloaded = 0,
  Object files = const <Object>[],
}) => _ad({
  'magnets': [
    {
      'id': 77,
      'filename': 'Show',
      'size': 1000,
      'status': 'said in words',
      'statusCode': code,
      'downloaded': downloaded,
      'files': files,
    },
  ],
});

const _tree = [
  {
    'n': 'Season 1',
    'e': [
      {'n': 'Show.S01E01.mkv', 's': 900, 'l': 'https://ad.test/f/1'},
      {'n': 'Show.S01E02.mkv', 's': 1900, 'l': 'https://ad.test/f/2'},
      {
        'n': 'Extras',
        'e': [
          {'n': 'Show.S01E03.mkv', 's': 100, 'l': 'https://ad.test/f/3'},
        ],
      },
    ],
  },
  {'n': 'readme.txt', 's': 1, 'l': 'https://ad.test/f/4'},
];

ScriptedAnswer _unlocked(String url) =>
    _ad({'link': url, 'filename': 'Show.mkv', 'filesize': 900});

void main() {
  late void Function(String? message, {int? wrapWidth}) printing;
  setUp(() async {
    final platform = SharedPreferencesAsyncPlatform.instance;
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = platform);
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    _prefs = await Preferences.open();
    printing = debugPrint;
    debugPrint = (message, {wrapWidth}) {};
    talker.cleanHistory();
  });
  tearDown(() {
    debugPrint = printing;
    // Whatever happened, no log has the key, the magnet or a link in it.
    final said = [
      for (final data in talker.history)
        '${data.message} ${data.exception} ${data.error}',
    ].join('\n');
    expect(said.contains(_key), isFalse, reason: 'what is said');
    expect(said, isNot(contains(_hash)));
    expect(said, isNot(contains('.test/')));
    talker.cleanHistory();
  });

  group('the steps', () {
    _test(
      'Real-Debrid: each as it begins, a share once, and then the link',
      () {
        _asking(
          DebridProvider.realDebrid,
          [
            _added,
            _info('waiting_files_selection'),
            _noContent,
            _info('queued', selected: {2}),
            _info('downloading', selected: {2}, progress: 37),
            _info('downloading', selected: {2}, progress: 37),
            _info('downloaded', selected: {2}, links: ['https://rd.test/d/2']),
            _direct('https://cdn.test/2.mkv'),
          ],
          fileName: 'Show.S01E02.mkv',
          (ask) {
            ask.time.elapse(const Duration(seconds: 20));
            expect(ask.steps, [
              'sending', 'reading', 'fetching', 'fetching 37', 'unlocking', //
            ]);
            expect(ask.url, 'https://cdn.test/2.mkv');
            expect(ask.answeredAt, const Duration(seconds: 6));
            expect(ask.asked, [
              'POST /rest/1.0/torrents/addMagnet',
              'GET /rest/1.0/torrents/info/T1',
              'POST /rest/1.0/torrents/selectFiles/T1',
              for (var look = 0; look < 4; look++)
                'GET /rest/1.0/torrents/info/T1',
              'POST /rest/1.0/unrestrict/link',
            ]);
          },
        );
      },
    );

    _test('AllDebrid: the share it fetched, then the link', () {
      _asking(
        DebridProvider.allDebrid,
        [
          _uploaded,
          _state(0),
          _state(1, downloaded: 435),
          _state(4, files: _tree),
          _unlocked('https://cdn.test/1.mkv'),
        ],
        fileName: 'Show.S01E01.mkv',
        (ask) {
          ask.time.elapse(const Duration(seconds: 20));
          expect(ask.steps, [
            'sending', 'fetching', 'fetching 43', 'unlocking', //
          ]);
          expect(ask.url, 'https://cdn.test/1.mkv');
          expect(ask.asked, [
            'POST /v4/magnet/upload',
            for (var look = 0; look < 3; look++) 'POST /v4.1/magnet/status',
            'POST /v4/link/unlock',
          ]);
        },
      );
    });

    _test('Real-Debrid: what it does with the file before it can be had is '
        'fetching too', () {
      for (final status in ['queued', 'compressing', 'uploading']) {
        _asking(
          DebridProvider.realDebrid,
          [
            _added,
            _info(status, selected: {1}),
            _info('downloaded', selected: {1}, links: ['https://rd.test/d/1']),
            _direct('https://cdn.test/1'),
          ],
          fileName: 'Show.S01E01.mkv',
          (ask) {
            ask.time.elapse(const Duration(seconds: 3));
            expect(ask.steps, [
              'sending', 'reading', 'fetching', 'unlocking', //
            ], reason: status);
          },
        );
      }
    });

    _test('AllDebrid: one magnet may come without a list', () {
      _asking(
        DebridProvider.allDebrid,
        [
          _uploaded,
          _ad({
            'magnets': {'id': 77, 'statusCode': 4, 'files': _tree},
          }),
          _unlocked('https://cdn.test/1'),
        ],
        fileName: 'Show.S01E01.mkv',
        (ask) {
          ask.settle();
          expect(ask.url, 'https://cdn.test/1');
        },
      );
    });

    _test('a file the service holds is never "fetched"', () {
      _asking(
        DebridProvider.allDebrid,
        [_uploaded, _state(4, files: _tree), _unlocked('https://cdn.test/1')],
        fileName: 'Show.S01E01.mkv',
        (ask) {
          ask.settle();
          expect(ask.steps, ['sending', 'unlocking']);
          expect(ask.answeredAt, Duration.zero);
          ask.expectOver<DebridDirect>();
        },
      );
    });

    _test('the key goes in a header and the magnet in a form, and no address '
        'holds either', () {
      for (final (provider, answers) in [
        (
          DebridProvider.realDebrid,
          [
            _added,
            _info('downloaded', selected: {1}, links: ['https://rd.test/d/1']),
            _direct('https://cdn.test/1'),
          ],
        ),
        (
          DebridProvider.allDebrid,
          [_uploaded, _state(4, files: _tree), _unlocked('https://cdn.test/1')],
        ),
      ]) {
        _asking(provider, answers, fileName: 'Show.S01E01.mkv', (ask) {
          ask.settle();
          expect(ask.url, 'https://cdn.test/1');
          expect(ask.api.calls, hasLength(3));
          for (final call in ask.api.calls) {
            expect(
              call.headers['Authorization'] == 'Bearer $_key',
              isTrue,
              reason: 'the header',
            );
            expect('${call.uri}'.contains(_key), isFalse, reason: 'an address');
            expect('${call.uri}', isNot(contains(_hash)));
          }
        });
      }
    });
  });

  group('whoever waits stops', () {
    _test('while a request is out: it is cancelled, and nothing is asked '
        'after it', () {
      _asking(
        DebridProvider.realDebrid,
        [_added, ScriptedAnswer.hold(Completer())],
        (ask) {
          expect(ask.steps, ['sending', 'reading']);
          ask.scope.cancel();
          ask.settle();
          ask.expectOver<DebridCancelled>();
          expect(ask.api.cancels, 1);
          ask.time.elapse(const Duration(minutes: 1));
          expect(ask.api.calls, hasLength(2));
          expect(ask.steps, ['sending', 'reading']);
        },
      );
    });

    _test('between two looks', () {
      _asking(DebridProvider.allDebrid, [_uploaded, _state(0)], (ask) {
        ask.time.elapse(const Duration(seconds: 1));
        expect(ask.steps, ['sending', 'fetching']);
        ask.scope.cancel();
        ask.settle();
        ask.expectOver<DebridCancelled>();
        ask.time.elapse(const Duration(minutes: 1));
        expect(ask.api.calls, hasLength(2));
      });
    });

    _test('while the link is made, also when it comes all the same', () {
      final gate = Completer<ScriptedAnswer>();
      _asking(
        DebridProvider.allDebrid,
        [_uploaded, _state(4, files: _tree), ScriptedAnswer.hold(gate)],
        fileName: 'Show.S01E01.mkv',
        (ask) {
          ask.settle();
          expect(ask.steps.last, 'unlocking');
          gate.complete(_unlocked('https://cdn.test/1'));
          ask.scope.cancel();
          ask.settle();
          expect(ask.answer, isA<DebridCancelled>());
        },
      );
    });

    _test('while the link is made, and it never comes', () {
      _asking(
        DebridProvider.realDebrid,
        [
          _added,
          _info('downloaded', selected: {1}, links: ['https://rd.test/d/1']),
          ScriptedAnswer.hold(Completer()),
        ],
        fileName: 'Show.S01E01.mkv',
        (ask) {
          expect(ask.steps.last, 'unlocking');
          ask.scope.cancel();
          ask.settle();
          expect(ask.answer, isA<DebridCancelled>());
          expect(ask.api.cancels, 1);
        },
      );
    });

    _test('while the settings are read: nothing is asked at all', () {
      final settings = Completer<void>();
      _asking(DebridProvider.realDebrid, [], settings: settings.future, (ask) {
        ask.scope.cancel();
        ask.settle();
        expect(ask.answer, isA<DebridCancelled>());
        settings.complete();
        ask.time.elapse(const Duration(minutes: 1));
        expect(ask.api.calls, isEmpty);
        expect(ask.steps, isEmpty);
      });
    });

    // In real time, as the worker's is that reads a long answer.
    test('while a long answer is read: no step comes after it', () async {
      debugDebridLongAnswerDecodedOn = null;
      final scope = CallScope();
      final pack = [for (var at = 0; at < 20000; at++) ('/Show/$at.mkv', at)];
      final api = ScriptedAdapter()
        ..enqueue(_added)
        ..enqueue(_info('downloading', files: pack, progress: 37));
      final (container, scheduler) = _containerOf(
        DebridProvider.realDebrid,
        Dio()
          ..httpClientAdapter = api
          ..interceptors.add(
            InterceptorsWrapper(
              onResponse: (response, handler) {
                handler.next(response);
                // Its text is here, and the worker has only just begun.
                if (api.calls.length == 2) Timer.run(scope.cancel);
              },
            ),
          ),
      );
      final steps = <String>[];

      final answer = await container
          .read(debridServiceProvider)
          .unrestrict(
            _magnet,
            scope: scope,
            onStep: (progress) => steps.add(progress.step.name),
          );

      expect(answer, isA<DebridCancelled>());
      expect(debugDebridLongAnswerDecodedOn, 'debrid answer');
      expect(steps, ['sending', 'reading']);
      expect(api.calls, hasLength(2));
      container.dispose();
      await scheduler.close();
    });

    _test('after the answer: nothing of the ask is left on a scope that may '
        'live as long as a page', () {
      var callbacks = 0;
      runZoned(
        () => _asking(
          DebridProvider.allDebrid,
          [
            _uploaded,
            _state(0),
            _state(4, files: _tree),
            _unlocked('https://cdn.test/1'),
          ],
          fileName: 'Show.S01E01.mkv',
          (ask) {
            ask.time.elapse(const Duration(seconds: 3));
            expect(ask.url, 'https://cdn.test/1');
            callbacks = 0;
            ask.scope.cancel();
            ask.settle();
            expect(callbacks, 0);
          },
        ),
        zoneSpecification: ZoneSpecification(
          runUnary: <R, T>(self, parent, zone, run, value) {
            callbacks++;
            return parent.runUnary(zone, run, value);
          },
        ),
      );
    });

    _test('is no failure: the log says nothing', () {
      _asking(DebridProvider.realDebrid, [ScriptedAnswer.hold(Completer())], (
        ask,
      ) {
        ask.scope.cancel();
        ask.time.elapse(const Duration(minutes: 1));
        expect(talker.history, isEmpty);
      });
    });
  });

  group('25 seconds', () {
    _test('without the file: nothing, on the dot, and the request that is out '
        'is cancelled', () {
      _asking(
        DebridProvider.realDebrid,
        [
          _added,
          _info('waiting_files_selection'),
          _noContent,
          for (var look = 0; look < 3; look++) _info('queued', selected: {1}),
          ScriptedAnswer.hold(Completer()),
        ],
        fileName: 'Show.S01E01.mkv',
        (ask) {
          ask.time.elapse(const Duration(seconds: 24, milliseconds: 999));
          expect(ask.answer, isNull);
          ask.time.elapse(const Duration(milliseconds: 1));
          ask.expectOver<DebridNothing>();
          expect(ask.why, DebridWhy.fetching);
          expect(ask.api.cancels, 1);
        },
      );
    });

    _test('the requests count too: an upload that hangs has no 25 s more', () {
      final gate = Completer<ScriptedAnswer>();
      _asking(
        DebridProvider.allDebrid,
        [
          ScriptedAnswer.hold(gate),
          for (var look = 0; look < 20; look++) _state(0),
        ],
        (ask) {
          ask.time.elapse(const Duration(seconds: 15));
          gate.complete(_uploaded);
          ask.time.elapse(const Duration(seconds: 10));
          expect(ask.answer, isA<DebridNothing>());
          expect(ask.why, DebridWhy.fetching);
          expect(ask.answeredAt, const Duration(seconds: 25));
        },
      );
    });

    _test('a service that never took the magnet does not work at it', () {
      _asking(DebridProvider.allDebrid, [ScriptedAnswer.hold(Completer())], (
        ask,
      ) {
        ask.time.elapse(const Duration(seconds: 25));
        expect(ask.why, DebridWhy.busy);
      });
    });

    _test('a file that is there at 24 s still gets its link', () {
      final gate = Completer<ScriptedAnswer>();
      _asking(
        DebridProvider.allDebrid,
        [
          _uploaded,
          for (var look = 0; look < 12; look++) _state(0),
          _state(4, files: _tree),
          ScriptedAnswer.hold(gate),
        ],
        fileName: 'Show.S01E01.mkv',
        (ask) {
          ask.time.elapse(const Duration(seconds: 24));
          expect(ask.steps.last, 'unlocking');
          ask.time.elapse(const Duration(seconds: 6));
          expect(ask.answer, isNull);
          gate.complete(_unlocked('https://cdn.test/1'));
          ask.settle();
          expect(ask.url, 'https://cdn.test/1');
        },
      );
    });
  });

  group('the service has no link: nothing, at once', () {
    void nothing(
      String what,
      DebridProvider provider,
      List<ScriptedAnswer> answers, {
      String? fileName = 'Show.S01E01.mkv',
      DebridWhy? why,
    }) => _test(what, () {
      _asking(provider, answers, fileName: fileName, (ask) {
        ask.settle();
        expect(ask.answer, isA<DebridNothing>());
        expect(ask.why, why);
        expect(ask.api.calls, hasLength(answers.length));
      });
    });

    nothing('Real-Debrid refuses the key', DebridProvider.realDebrid, [
      _json({'error': 'bad_token', 'error_code': 8}, status: 401),
    ], why: DebridWhy.signIn);
    for (final status in [401, 403, 404]) {
      nothing(
        'Real-Debrid refuses to say more of the torrent, $status',
        DebridProvider.realDebrid,
        [
          _added,
          _json({
            'error': 'unknown_ressource',
            'error_code': 7,
          }, status: status),
        ],
      );
    }
    for (final status in ['magnet_error', 'error', 'virus', 'dead']) {
      nothing('Real-Debrid says "$status"', DebridProvider.realDebrid, [
        _added,
        _info(status),
      ]);
    }
    for (final status in [400, 403, 404]) {
      nothing(
        'Real-Debrid refuses the file, $status',
        DebridProvider.realDebrid,
        [
          _added,
          _info('waiting_files_selection'),
          _json({'error': 'wrong_parameter', 'error_code': 2}, status: status),
        ],
      );
    }
    nothing(
      'Real-Debrid holds a torrent whose file nobody can tell',
      DebridProvider.realDebrid,
      [
        _added,
        _info('downloaded', selected: {1}),
      ],
      fileName: 'Show.S02E01.mkv',
    );
    nothing('Real-Debrid makes no link', DebridProvider.realDebrid, [
      _added,
      _info('downloaded', selected: {1}, links: ['https://rd.test/d/1']),
      _json({'error': 'hoster_unavailable', 'error_code': 19}, status: 403),
    ], why: DebridWhy.busy);
    nothing(
      'Real-Debrid makes no more links today',
      DebridProvider.realDebrid,
      [
        _added,
        _info('downloaded', selected: {1}, links: ['https://rd.test/d/1']),
        _json({'error': 'traffic_exhausted', 'error_code': 23}, status: 503),
      ],
      why: DebridWhy.account,
    );
    nothing('Real-Debrid has no room for one more', DebridProvider.realDebrid, [
      _json({
        'error': 'too_many_active_downloads',
        'error_code': 21,
      }, status: 503),
    ], why: DebridWhy.account);
    nothing('Real-Debrid makes an empty one', DebridProvider.realDebrid, [
      _added,
      _info('downloaded', selected: {1}, links: ['https://rd.test/d/1']),
      _direct(' '),
    ]);
    nothing('AllDebrid refuses the magnet', DebridProvider.allDebrid, [
      _ad({
        'magnets': [
          {
            'magnet': _magnet,
            'error': {'code': 'MAGNET_INVALID_URI', 'message': _magnet},
          },
        ],
      }),
    ]);
    nothing('AllDebrid refuses the key', DebridProvider.allDebrid, [
      _json({
        'status': 'error',
        'error': {'code': 'AUTH_BAD_APIKEY', 'message': 'bad $_key'},
      }),
    ], why: DebridWhy.signIn);
    nothing(
      'AllDebrid refuses one magnet for want of a better account',
      DebridProvider.allDebrid,
      [
        _ad({
          'magnets': [
            {
              'magnet': _magnet,
              'error': {'code': 'MAGNET_MUST_BE_PREMIUM', 'message': _magnet},
            },
          ],
        }),
      ],
      why: DebridWhy.account,
    );
    nothing('AllDebrid gives the torrent up', DebridProvider.allDebrid, [
      _uploaded,
      _state(7),
    ]);
    nothing('AllDebrid makes no link', DebridProvider.allDebrid, [
      _uploaded,
      _state(4, files: _tree),
      _json({
        'status': 'error',
        'error': {'code': 'LINK_DOWN'},
      }),
    ]);
    for (final status in [500, 503]) {
      nothing('the service is down, $status', DebridProvider.realDebrid, [
        _added,
        _json({'error': 'service_unavailable'}, status: status),
      ], why: DebridWhy.busy);
    }
  });

  _test('debrid that is off, and a magnet with nothing in it, ask nobody', () {
    _asking(DebridProvider.none, [], (ask) {
      expect(ask.answer, isA<DebridNothing>());
      expect(ask.why, DebridWhy.off);
      expect(ask.steps, isEmpty);
    });
    _asking(DebridProvider.realDebrid, [], magnet: ' ', (ask) {
      expect(ask.answer, isA<DebridNothing>());
      expect(ask.why, isNull);
      expect(ask.steps, isEmpty);
    });
  });

  group('the right file', () {
    /// What Real-Debrid is told to fetch for a link to [magnet] and
    /// [fileName], out of [files].
    String? selected(
      List<(String, int)> files, {
      String magnet = _magnet,
      String? fileName,
      bool isEpisode = false,
    }) {
      String? file;
      _asking(
        DebridProvider.realDebrid,
        [
          _added,
          _info('waiting_files_selection', files: files),
          _noContent,
          for (var look = 0; look < 15; look++) _info('queued', files: files),
        ],
        magnet: magnet,
        fileName: fileName,
        isEpisode: isEpisode,
        (ask) {
          ask.time.elapse(const Duration(seconds: 1));
          file = _selected(ask);
          if (file == null) expect(ask.answer, isA<DebridNothing>());
          ask.scope.cancel();
        },
      );
      return file;
    }

    _test('Real-Debrid: by its name, else by the number in the magnet', () {
      expect(selected(_episodes, fileName: 'show.s01e01.MKV'), '1');
      expect(selected(_episodes, magnet: '$_magnet&so=2'), '3');
      expect(
        selected(
          _episodes,
          magnet: '$_magnet&dn=x&so=0,4',
          fileName: 'Renamed.mkv',
        ),
        '1',
      );
      expect(
        selected(_episodes, magnet: '$_magnet&dn=also=2'),
        '2',
        reason: 'no number at all, so the largest',
      );
    });

    _test('Real-Debrid: a pack whose file nobody can tell is left to the '
        'torrent, and nothing is fetched', () {
      expect(selected(_episodes, fileName: 'Show.S02E01.mkv'), isNull);
      expect(selected(_episodes, magnet: '$_magnet&so=3'), isNull);
    });

    _test(
      'Real-Debrid: an episode whose link says nothing is no largest file',
      () {
        expect(selected(_episodes), '2');
        expect(selected(_episodes, isEpisode: true), isNull);
        const withFilm = [..._episodes, ('/Show/The Film.mkv', 9000)];
        expect(selected(withFilm, magnet: '$_magnet&so=0'), '5');
        expect(
          selected(withFilm, magnet: '$_magnet&so=0', isEpisode: true),
          '1',
        );
      },
    );

    _test(
      'AllDebrid: an episode whose link says nothing is no largest file',
      () {
        for (final isEpisode in [true, false]) {
          _asking(
            DebridProvider.allDebrid,
            [
              _uploaded,
              _state(4, files: _tree),
              if (!isEpisode) _unlocked('https://cdn.test/2'),
            ],
            isEpisode: isEpisode,
            (ask) {
              ask.settle();
              expect(
                ask.answer,
                isEpisode ? isA<DebridNothing>() : isA<DebridDirect>(),
              );
            },
          );
        }
      },
    );

    _test('AllDebrid: by its name, in whatever folder', () {
      _asking(
        DebridProvider.allDebrid,
        [_uploaded, _state(4, files: _tree), _unlocked('https://cdn.test/3')],
        fileName: 'Show.S01E03.mkv',
        (ask) {
          ask.settle();
          expect(_formOf(ask.api.calls.last), {'link': 'https://ad.test/f/3'});
        },
      );
    });

    _test('AllDebrid: a folder in the name tells two of one name apart', () {
      _asking(
        DebridProvider.allDebrid,
        [
          _uploaded,
          _state(
            4,
            files: [
              for (final season in [1, 2])
                {
                  'n': 'Season $season',
                  'e': [
                    {'n': '01.mkv', 's': 9, 'l': 'https://ad.test/f/$season'},
                  ],
                },
            ],
          ),
          _unlocked('https://cdn.test/2'),
        ],
        fileName: 'Season 2/01.mkv',
        (ask) {
          ask.settle();
          expect(_formOf(ask.api.calls.last), {'link': 'https://ad.test/f/2'});
        },
      );
    });

    _test('AllDebrid: a link that says nothing means the film', () {
      _asking(
        DebridProvider.allDebrid,
        [
          _uploaded,
          _state(
            4,
            files: const [
              {'n': 'a.mkv', 's': 100, 'l': 'https://ad.test/f/a'},
              {'n': 'sample.mkv', 's': 900, 'l': 'https://ad.test/f/sample'},
              {'n': 'b.mkv', 's': 800, 'l': 'https://ad.test/f/b'},
            ],
          ),
          _unlocked('https://cdn.test/b'),
        ],
        (ask) {
          ask.settle();
          expect(_formOf(ask.api.calls.last), {'link': 'https://ad.test/f/b'});
        },
      );
    });

    _test('AllDebrid numbers no file: a number alone tells nothing', () {
      _asking(
        DebridProvider.allDebrid,
        [_uploaded, _state(4, files: _tree)],
        magnet: '$_magnet&so=1',
        (ask) {
          ask.settle();
          expect(ask.answer, isA<DebridNothing>());
          expect(ask.steps, ['sending']);
        },
      );
    });

    _test('a torrent whose files come later is read until they do, and one '
        'file is selected once', () {
      _asking(
        DebridProvider.realDebrid,
        [
          _added,
          _info('magnet_conversion', files: []),
          _info('magnet_conversion', files: []),
          _info('waiting_files_selection'),
          _noContent,
          // It hasn't noticed yet.
          _info('waiting_files_selection', selected: {2}),
          _info('downloaded', selected: {2}, links: ['https://rd.test/d/2']),
          _direct('https://cdn.test/2'),
        ],
        fileName: 'Show.S01E02.mkv',
        (ask) {
          ask.time.elapse(const Duration(seconds: 10));
          expect(_selected(ask), '2');
          expect(ask.steps, ['sending', 'reading', 'unlocking']);
          expect(ask.url, 'https://cdn.test/2');
        },
      );
    });

    _test('Real-Debrid: a link that comes a look later than "downloaded" is '
        'waited for', () {
      _asking(
        DebridProvider.realDebrid,
        [
          _added,
          _info('waiting_files_selection'),
          _noContent,
          _info('downloaded', selected: {2}),
          _info('downloaded', selected: {2}, links: ['https://rd.test/d/2']),
          _direct('https://cdn.test/2'),
        ],
        fileName: 'Show.S01E02.mkv',
        (ask) {
          ask.settle();
          expect(ask.answer, isNull);
          ask.time.elapse(const Duration(seconds: 2));
          expect(ask.url, 'https://cdn.test/2');
        },
      );
    });

    _test('Real-Debrid: a torrent that was in the account gives the link of '
        'its file, or none', () {
      /// The link that is asked for when episode [number] is wanted.
      String? linkFor(int number, Set<int> selected, List<int> links) {
        String? asked;
        _asking(
          DebridProvider.realDebrid,
          [
            _added,
            _info(
              'downloaded',
              selected: selected,
              links: [for (final file in links) 'https://rd.test/d/$file'],
            ),
            _direct('https://cdn.test/x'),
          ],
          fileName: 'Show.S01E0$number.mkv',
          (ask) {
            ask.settle();
            final last = ask.api.calls.last;
            if (last.uri.path.endsWith('/unrestrict/link')) {
              asked = _formOf(last)['link'];
            } else {
              ask.expectOver<DebridNothing>();
            }
          },
        );
        return asked;
      }

      expect(linkFor(2, {2}, [2]), 'https://rd.test/d/2');
      expect(linkFor(3, {1, 3}, [1, 3]), 'https://rd.test/d/3');
      const never = 'its file was never fetched';
      expect(linkFor(2, {1}, [1]), isNull, reason: never);
      expect(linkFor(2, {1, 3}, [1, 3]), isNull, reason: never);
      const packed = 'packed otherwise: no place says whose a link is';
      expect(linkFor(2, {1, 2, 3}, [1]), isNull, reason: packed);
      expect(linkFor(2, {1, 2, 3}, [1, 3]), isNull, reason: packed);
    });
  });

  group('for a download', () {
    /// The account's torrents, as `/torrents` lists them.
    ScriptedAnswer listed([List<(String id, String status)> its = const []]) =>
        _json([
          {'id': 'X9', 'hash': 'f' * 40, 'status': 'downloaded'},
          for (final (id, status) in its)
            {'id': id, 'hash': _hash.toUpperCase(), 'status': status},
        ]);
    const list = 'GET /rest/1.0/torrents';
    const add = 'POST /rest/1.0/torrents/addMagnet';
    const select = 'POST /rest/1.0/torrents/selectFiles/T1';
    const look = 'GET /rest/1.0/torrents/info/T1';
    const make = 'POST /rest/1.0/unrestrict/link';

    _test('Real-Debrid: the whole season of a new torrent is asked for, and '
        'each episode gets its own link', () {
      _asking(
        DebridProvider.realDebrid,
        [
          listed(),
          _added,
          _info(
            'waiting_files_selection',
            files: const [
              ..._episodes,
              ('/Show/Show.S02E01.mkv', 900),
              ('/Show/Sample/show.s01e01.sample.mkv', 9),
            ],
          ),
          _noContent,
          _info(
            'downloaded',
            selected: {1, 2, 3},
            links: [for (var k = 1; k < 4; k++) 'https://rd.test/d/$k'],
          ),
          _direct('https://cdn.test/2.mkv', bytes: 1900),
        ],
        fileName: 'Show.S01E02.mkv',
        isEpisode: true,
        isForDownload: true,
        wantsSeason: true,
        (ask) {
          expect(_selected(ask), '1,2,3');
          expect(ask.url, 'https://cdn.test/2.mkv');
          expect(_formOf(ask.api.calls.last)['link'], 'https://rd.test/d/2');
          expect(ask.asked, [list, add, look, select, look, make]);
          ask.expectOver<DebridDirect>();
        },
      );
    });

    _test('Real-Debrid: each step is told, as for a play', () {
      _asking(
        DebridProvider.realDebrid,
        [
          listed([('T1', 'downloading')]),
          _info('downloading', selected: {2}, progress: 37),
          _info('downloading', selected: {2}, progress: 62),
          _info('downloaded', selected: {2}, links: ['https://rd.test/d/2']),
          _direct('https://cdn.test/2.mkv', bytes: 1900),
        ],
        fileName: 'Show.S01E02.mkv',
        isEpisode: true,
        isForDownload: true,
        (ask) {
          ask.time.elapse(const Duration(seconds: 20));
          expect(ask.steps.first, 'sending');
          expect(ask.steps, containsAllInOrder(['fetching 62', 'unlocking']));
          expect(ask.url, 'https://cdn.test/2.mkv');
        },
      );
    });

    _test('Real-Debrid: a film alone, an episode whose name says no season, '
        'and one of which no season is wanted', () {
      for (final (files, isEpisode, wantsSeason) in [
        (_episodes, false, false),
        (const [('/Show/one.mkv', 900), ('/Show/two.mkv', 900)], true, true),
        (_episodes, true, false),
      ]) {
        _asking(
          DebridProvider.realDebrid,
          [
            listed(),
            _added,
            _info('waiting_files_selection', files: files),
            _noContent,
            _info(
              'downloaded',
              files: files,
              selected: {2},
              links: ['https://rd.test/d/2'],
            ),
            _direct('https://cdn.test/2.mkv'),
          ],
          fileName: files[1].$1.split('/').last,
          isEpisode: isEpisode,
          isForDownload: true,
          wantsSeason: wantsSeason,
          (ask) {
            expect(_selected(ask), '2');
            expect(ask.url, 'https://cdn.test/2.mkv');
          },
        );
      }
    });

    _test('Real-Debrid: a film whose magnet gives its title alone is the '
        'largest video, as where it gives nothing', () {
      const two = [('/F/Film (2024).mkv', 900), ('/F/Other cut.mkv', 800)];
      String? selected(String? name, {bool isForDownload = true}) {
        String? files;
        _asking(
          DebridProvider.realDebrid,
          [
            if (isForDownload) listed(),
            _added,
            _info('waiting_files_selection', files: two),
            _noContent,
            for (var k = 0; k < 15; k++) _info('queued', files: two),
          ],
          fileName: name,
          isForDownload: isForDownload,
          (ask) {
            ask.time.elapse(const Duration(seconds: 1));
            files = _selected(ask);
            ask.scope.cancel();
          },
        );
        return files;
      }

      expect(selected(null), '1');
      expect(selected('The film, in 1080p'), '1');
      expect(selected('Other cut'), '2');
      expect(selected('Another.mkv'), isNull, reason: 'the name of a file');
      const plays = 'a play has the torrent to go on with';
      expect(
        selected('The film, in 1080p', isForDownload: false),
        isNull,
        reason: plays,
      );
    });

    _test('Real-Debrid: one that the account has isn\'t added once more, '
        'neither while it is fetched nor when it is there', () {
      _asking(
        DebridProvider.realDebrid,
        [
          // One that failed, one without the file, and the one.
          listed([('T7', 'dead'), ('T8', 'downloaded'), ('T1', 'downloading')]),
          _info('downloaded', selected: {1}, links: ['https://rd.test/d/1']),
          for (var k = 0; k < 14; k++)
            _info('downloading', selected: {1, 2, 3}, progress: k),
        ],
        fileName: 'Show.S01E02.mkv',
        isEpisode: true,
        isForDownload: true,
        (ask) {
          ask.time.elapse(const Duration(seconds: 25));
          expect(ask.why, DebridWhy.fetching);
          expect(ask.asked.take(3), [
            list,
            'GET /rest/1.0/torrents/info/T8',
            look,
          ]);
          expect(ask.asked, isNot(contains(add)));
        },
      );
      _asking(
        DebridProvider.realDebrid,
        [
          listed([('T1', 'downloaded')]),
          for (var k = 0; k < 2; k++)
            _info(
              'downloaded',
              selected: {1, 3},
              links: ['https://rd.test/d/1', 'https://rd.test/d/3'],
            ),
          _direct('https://cdn.test/3.mkv', bytes: 1000),
        ],
        fileName: 'Show.S01E03.mkv',
        isEpisode: true,
        isForDownload: true,
        (ask) {
          expect(ask.url, 'https://cdn.test/3.mkv');
          expect(_formOf(ask.api.calls.last)['link'], 'https://rd.test/d/3');
          expect(ask.asked, [list, look, look, make]);
        },
      );
    });

    _test('Real-Debrid: one in the account whose file is gone is added '
        'anew', () {
      _asking(
        DebridProvider.realDebrid,
        [
          listed([('T0', 'downloaded')]),
          for (var k = 0; k < 2; k++)
            _info('downloaded', selected: {2}, links: ['https://rd.test/d/2']),
          _json({'error': 'any', 'error_code': 24}, status: 404),
          _added,
          _info('waiting_files_selection'),
          _noContent,
          _info('downloaded', selected: {2}, links: ['https://rd.test/n/2']),
          _direct('https://cdn.test/2.mkv'),
        ],
        fileName: 'Show.S01E02.mkv',
        isForDownload: true,
        (ask) {
          expect(ask.url, 'https://cdn.test/2.mkv');
          expect(_formOf(ask.api.calls.last)['link'], 'https://rd.test/n/2');
          ask.expectOver<DebridDirect>();
        },
      );
    });

    _test('Real-Debrid: one that a download waits for is not added again '
        'when it has failed there, or its file is gone', () {
      for (final answers in [
        [
          listed([('T7', 'dead')]),
        ],
        // The season came packed, and the one file alone has failed.
        [
          listed([('T7', 'error'), ('T8', 'downloaded')]),
          _info(
            'downloaded',
            selected: {1, 2, 3},
            links: ['https://rd.test/d/rar'],
          ),
        ],
        [
          listed([('T0', 'downloaded')]),
          for (var k = 0; k < 2; k++)
            _info('downloaded', selected: {2}, links: ['https://rd.test/d/2']),
          _json({'error': 'any', 'error_code': 24}, status: 404),
        ],
      ]) {
        _asking(
          DebridProvider.realDebrid,
          answers,
          fileName: 'Show.S01E02.mkv',
          isEpisode: true,
          isForDownload: true,
          wantsSeason: true,
          isSent: true,
          (ask) {
            expect(ask.answer, isA<DebridNothing>());
            expect(ask.why, isNull);
            expect(ask.asked, isNot(contains(add)));
            expect(ask.asked, hasLength(answers.length));
          },
        );
      }
      // In a form that nobody finds in the list: it isn't sent at every look.
      _asking(
        DebridProvider.realDebrid,
        const [],
        magnet: 'magnet:?xt=urn:btmh:1220${'ab' * 32}',
        isForDownload: true,
        isSent: true,
        (ask) => expect(ask.asked, isEmpty),
      );
    });

    _test('Real-Debrid: a season that has failed there for one episode is not '
        'sent for the next one, but for a person', () {
      for (final isAsked in [false, true]) {
        _asking(
          DebridProvider.realDebrid,
          [
            listed([('T7', 'dead')]),
            _added,
            for (var k = 0; k < 14; k++) _info('queued', selected: {1, 2, 3}),
          ],
          fileName: 'Show.S01E02.mkv',
          isEpisode: true,
          isForDownload: true,
          wantsSeason: true,
          isAsked: isAsked,
          (ask) {
            ask.time.elapse(const Duration(seconds: 25));
            expect(ask.asked.contains(add), isAsked);
            expect(ask.why, isAsked ? DebridWhy.fetching : null);
          },
        );
      }
    });

    _test('Real-Debrid: a season whose files it refuses is sent once more, and '
        'not again for each episode', () {
      final there = _info(
        'downloaded',
        selected: {1, 2, 3},
        links: [for (var k = 1; k < 4; k++) 'https://rd.test/d/$k'],
      );
      for (final (its, isAsked, isAdded) in [
        ([('T1', 'downloaded')], false, true),
        ([('T1', 'downloaded'), ('T2', 'downloaded')], false, false),
        ([('T1', 'downloaded'), ('T2', 'dead')], false, false),
        ([('T1', 'downloaded'), ('T2', 'downloaded')], true, true),
      ]) {
        _asking(
          DebridProvider.realDebrid,
          [
            listed(its),
            there,
            there,
            _json({'error': 'any', 'error_code': 35}, status: 403),
            if (isAdded) ...[
              _added,
              for (var k = 0; k < 14; k++) _info('queued', selected: {1, 2, 3}),
            ],
          ],
          fileName: 'Show.S01E02.mkv',
          isEpisode: true,
          isForDownload: true,
          wantsSeason: true,
          isAsked: isAsked,
          (ask) {
            ask.time.elapse(const Duration(seconds: 25));
            expect(ask.asked.contains(add), isAdded, reason: '$its $isAsked');
            expect(ask.why, isAdded ? DebridWhy.fetching : null);
          },
        );
      }
    });

    _test('Real-Debrid: a season that came packed after one that had failed: '
        'the one file is still asked for alone', () {
      final packed = _info(
        'downloaded',
        selected: {1, 2, 3},
        links: ['https://rd.test/d/rar'],
      );
      _asking(
        DebridProvider.realDebrid,
        [
          listed([('T1', 'downloaded'), ('T7', 'dead')]),
          packed,
          packed,
          _added,
          _info('waiting_files_selection'),
          _noContent,
          _info('downloaded', selected: {2}, links: ['https://rd.test/n/2']),
          _direct('https://cdn.test/2.mkv'),
        ],
        fileName: 'Show.S01E02.mkv',
        isEpisode: true,
        isForDownload: true,
        wantsSeason: true,
        isSent: true,
        (ask) {
          expect(_selected(ask), '2');
          expect(ask.url, 'https://cdn.test/2.mkv');
        },
      );
    });

    _test('Real-Debrid: a packed season is found behind the episodes that were '
        'asked for alone, and behind very many no season is asked for', () {
      final packed = _info(
        'downloaded',
        selected: {1, 2, 3},
        links: ['https://rd.test/d/rar'],
      );
      final other = _info(
        'downloaded',
        selected: {1},
        links: ['https://rd.test/d/1'],
      );
      for (final (before, isFound) in [(9, true), (10, false)]) {
        _asking(
          DebridProvider.realDebrid,
          [
            listed([
              for (var k = 0; k < before; k++) ('E$k', 'downloaded'),
              ('T1', 'downloaded'),
            ]),
            for (var k = 0; k < before; k++) other,
            if (isFound) ...[packed, packed],
            _added,
            _info('waiting_files_selection'),
            _noContent,
            _info('downloaded', selected: {2}, links: ['https://rd.test/n/2']),
            _direct('https://cdn.test/2.mkv', bytes: 1900),
          ],
          fileName: 'Show.S01E02.mkv',
          isEpisode: true,
          isForDownload: true,
          wantsSeason: true,
          (ask) {
            expect(ask.url, 'https://cdn.test/2.mkv');
            expect(_selected(ask), '2', reason: '$before');
          },
        );
      }
    });

    _test('Real-Debrid: nothing is sent while nobody knows what is there', () {
      _asking(
        DebridProvider.realDebrid,
        [
          _json({'error': 'any', 'error_code': 34}, status: 429),
        ],
        isForDownload: true,
        (ask) {
          expect(ask.why, DebridWhy.busy);
          expect(ask.asked, [list]);
        },
      );
    });

    _test('Real-Debrid: a size that it does not know says nothing', () {
      _asking(
        DebridProvider.realDebrid,
        [
          listed([('T1', 'downloaded')]),
          for (var k = 0; k < 2; k++)
            _info(
              'downloaded',
              selected: {1, 2},
              links: ['https://rd.test/d/1', 'https://rd.test/d/2'],
            ),
          _direct('https://cdn.test/2.mkv', bytes: 0),
        ],
        fileName: 'Show.S01E02.mkv',
        isEpisode: true,
        isForDownload: true,
        (ask) => expect(ask.url, 'https://cdn.test/2.mkv'),
      );
    });

    _test('Real-Debrid: one that the account knows nothing of goes there: the '
        'person has moved here since', () {
      _asking(
        DebridProvider.realDebrid,
        [
          listed(),
          _added,
          _info('waiting_files_selection'),
          _noContent,
          _info('downloaded', selected: {2}, links: ['https://rd.test/d/2']),
          _direct('https://cdn.test/2.mkv'),
        ],
        fileName: 'Show.S01E02.mkv',
        isEpisode: true,
        isForDownload: true,
        isSent: true,
        (ask) => expect(ask.url, 'https://cdn.test/2.mkv'),
      );
    });

    group('Real-Debrid: a season in which nobody can tell whose a link is: the '
        'one file is asked for alone', () {
      final alone = [
        _added,
        _info('waiting_files_selection'),
        _noContent,
        _info('downloaded', selected: {2}, links: ['https://rd.test/n/2']),
        _direct('https://cdn.test/2.mkv', bytes: 1900),
      ];
      final packed = _info(
        'downloaded',
        selected: {1, 2, 3},
        links: ['https://rd.test/d/rar'],
      );
      for (final (what, answers, selected) in [
        (
          'it came packed just now',
          [
            listed(),
            _added,
            _info('waiting_files_selection'),
            _noContent,
            packed,
          ],
          ['1,2,3', '2'],
        ),
        (
          'the account has it packed',
          [
            listed([('T1', 'downloaded')]),
            packed,
            packed,
          ],
          ['2'],
        ),
        (
          'the link leads to a file of another size',
          [
            listed([('T1', 'downloaded')]),
            for (var k = 0; k < 2; k++)
              _info(
                'downloaded',
                selected: {1, 2, 3},
                links: [for (var k = 1; k < 4; k++) 'https://rd.test/d/$k'],
              ),
            _direct('https://cdn.test/another.mkv', bytes: 1000),
          ],
          ['2'],
        ),
      ]) {
        _test(what, () {
          _asking(
            DebridProvider.realDebrid,
            [...answers, ...alone],
            fileName: 'Show.S01E02.mkv',
            isEpisode: true,
            isForDownload: true,
            wantsSeason: true,
            (ask) {
              expect(ask.url, 'https://cdn.test/2.mkv');
              expect(_allSelected(ask), selected);
              ask.expectOver<DebridDirect>();
            },
          );
        });
      }

      _test('and the next time that one is taken, though the packed one stands '
          'before it', () {
        _asking(
          DebridProvider.realDebrid,
          [
            listed([('T8', 'downloaded'), ('T1', 'downloaded')]),
            packed,
            for (var k = 0; k < 2; k++)
              _info(
                'downloaded',
                selected: {2},
                links: ['https://rd.test/n/2'],
              ),
            _direct('https://cdn.test/2.mkv', bytes: 1900),
          ],
          fileName: 'Show.S01E02.mkv',
          isEpisode: true,
          isForDownload: true,
          wantsSeason: true,
          (ask) {
            expect(ask.url, 'https://cdn.test/2.mkv');
            expect(ask.asked, isNot(contains(add)));
          },
        );
      });
    });

    _test('Settings hears of a wrong code too, before the download has its '
        'answer, and of nothing else', () {
      ScriptedAnswer all(String word) => _json({
        'status': 'error',
        'error': {'code': word, 'message': 'any'},
      });
      ScriptedAnswer real(int code, int status) =>
          _json({'error': 'any', 'error_code': code}, status: status);
      for (final (provider, answer, why) in [
        (DebridProvider.realDebrid, real(8, 401), DebridWhy.signIn),
        (DebridProvider.realDebrid, real(9, 403), DebridWhy.account),
        (DebridProvider.allDebrid, all('AUTH_BAD_APIKEY'), DebridWhy.signIn),
        (DebridProvider.allDebrid, all('AUTH_USER_BANNED'), DebridWhy.account),
      ]) {
        _asking(provider, [answer], isForDownload: true, (ask) {
          expect(ask.why, why);
          expect(ask.standing is DebridRefused, why == DebridWhy.signIn);
        });
      }
    });

    _test('Real-Debrid: what stands in the way of the account is said at '
        'once', () {
      _asking(
        DebridProvider.realDebrid,
        [
          _json({'error': 'any', 'error_code': 8}, status: 401),
        ],
        isForDownload: true,
        (ask) {
          expect(ask.why, DebridWhy.signIn);
          expect(ask.asked, [list]);
        },
      );
    });

    _test('Real-Debrid: an empty account, or a magnet in another form, adds '
        'it', () {
      _asking(
        DebridProvider.realDebrid,
        [
          _noContent,
          _added,
          _info('downloaded', selected: {2}, links: ['https://rd.test/d/2']),
          _direct('https://cdn.test/2.mkv'),
        ],
        fileName: 'Show.S01E02.mkv',
        isForDownload: true,
        (ask) => expect(ask.url, 'https://cdn.test/2.mkv'),
      );
      _asking(
        DebridProvider.realDebrid,
        [
          _added,
          _info('downloaded', selected: {2}, links: ['https://rd.test/d/2']),
          _direct('https://cdn.test/2.mkv'),
        ],
        magnet: 'magnet:?xt=urn:btmh:1220${'ab' * 32}',
        fileName: 'Show.S01E02.mkv',
        isForDownload: true,
        (ask) => expect(ask.asked, isNot(contains(list))),
      );
    });

    _test('AllDebrid: as for a play, where the same torrent stays one', () {
      _asking(
        DebridProvider.allDebrid,
        [
          _uploaded,
          _state(4, files: _tree),
          _unlocked('https://cdn.test/2.mkv'),
        ],
        fileName: 'Show.S01E02.mkv',
        isEpisode: true,
        isForDownload: true,
        (ask) => expect(ask.url, 'https://cdn.test/2.mkv'),
      );
    });
  });

  test('debridSeasonOf: the videos whose names say the same season', () {
    List<int> of(List<String> paths, int at) => debridSeasonOf([
      for (final path in paths) (path: path, bytes: 1, index: null),
    ], at);
    expect(
      of([
        'Show/Show.S01E01.mkv',
        'Show/Show S1 E02.mkv',
        'Show/Show.1x03.mkv',
        'Show/Show.S01E03.srt',
        'Show/Show.S11E01.mkv',
        'Show/Trailers/Show.S01E01.mkv',
        'Show/Show.1920x1080.mkv',
      ], 1),
      [0, 1, 2],
    );
    expect(of(['a.mkv', 'b.mkv'], 1), [1]);
  });

  test('magnetHashOf: as services list it, or none', () {
    expect(
      magnetHashOf('magnet:?dn=a&xt=urn:btih:${'AB' * 20}&tr=b'),
      'ab' * 20,
    );
    // The same twenty bytes in base 32.
    expect(
      magnetHashOf('magnet:?xt=urn:btih:VOV2XK5LVOV2XK5LVOV2XK5LVOV2XK5L'),
      'ab' * 20,
    );
    expect(
      magnetHashOf('magnet:?xt=urn:btih:aerukz4jvpg66ajdivtytk6n54asgrlh&dn=a'),
      _hash,
    );
    for (final other in ['btmh:1220${'ab' * 32}', 'btih:${'A2' * 17}']) {
      expect(magnetHashOf('magnet:?xt=urn:$other'), isNull, reason: other);
    }
    expect(magnetHashOf('https://site.test/a'), isNull);
  });

  group('debridFileOf', () {
    int? of(
      List<(String, int)> files, {
      String? name,
      int? index,
      bool isEpisode = false,
      bool mayBeTitle = false,
    }) => debridFileOf(
      [
        for (final (at, (path, bytes)) in files.indexed)
          (path: path, bytes: bytes, index: at),
      ],
      name: name,
      index: index,
      isEpisode: isEpisode,
      mayBeTitle: mayBeTitle,
    );

    const film = [
      ('/Film/poster.jpg', 9999),
      ('/Film/Sample/film-sample.mkv', 5000),
      ('/Film/Extras/Interview.mkv', 300),
      ('/Film/Film.2024.1080p.WEB.x264-GRP.mkv', 4000),
      ('/Film/Extras/Deleted scenes.mkv', 200),
    ];
    const pack = [
      ('/Show/Show.S01E01.1080p.WEB.x264-GRP.mkv', 900),
      ('/Show/Show.S01E01.1080p.WEB.x264-GRP.srt', 1),
      ('/Show/Show.S01E02.1080p.WEB.x264-GRP.mkv', 950),
      ('/Show/Show.S01E02.1080p.WEB.x264-GRP.srt', 1),
      ('/Show/Show.S01E03.1080p.WEB.x264-GRP.mkv', 990),
    ];

    test('a link that says neither means the film: the largest video, no '
        'sample, nothing else', () {
      expect(of(film), 3);
      expect(of(pack), 4);
      expect(of(pack, name: ' '), 4);
      expect(of([('/film.mkv', 900), ('/-.mkv', 5)]), 0);
      expect(of([('/a/notes.nfo', 10), ('/a/poster.jpg', 9)]), isNull);
      expect(of([]), isNull);
    });

    test('a name counts however an add-on writes it', () {
      for (final name in [
        'Show.S01E02.1080p.WEB.x264-GRP.mkv',
        'SHOW.S01E02.1080P.WEB.X264-GRP.MKV',
        'Show S01E02 1080p WEB x264-GRP.mkv',
        'Show S01E02 1080p WEB x264-GRP',
        ' Show.S01E02.1080p.WEB.x264-GRP ',
        'Show/Show.S01E02.1080p.WEB.x264-GRP.mkv',
        'Show.S01.1080p.WEB.x264-GRP/Show.S01E02.1080p.WEB.x264-GRP.mkv',
      ]) {
        expect(of(pack, name: name), 2, reason: name);
      }
      expect(of([('/लो.mkv', 9), ('/शो.mkv', 9)], name: 'शो'), 1);
    });

    test('a name is no name of a file it only ends, or begins', () {
      const parts = [
        ('/11.mkv', 10),
        ('/1.mkv', 9),
        ('/Extras/The Making of 1.mkv', 8),
        ('/1.mkv.part.mkv', 7),
      ];
      expect(of(parts, name: '1.mkv'), 1);
      expect(of(parts, name: '1'), 1);
      expect(of([('/E11.mkv', 10), ('/E12.mkv', 11)], name: '1.mkv'), isNull);
      expect(of(pack, name: 'Show S01E02'), isNull);
      const films = [('/Rocky.mkv', 10), ('/Rocky IV.mkv', 10)];
      expect(of(films, name: 'Rocky II'), isNull);
    });

    test('a name without a letter is no name', () {
      expect(of(pack, name: '...'), isNull);
      const odd = [('/a.mkv', 9), ('/-.mkv', 5), ('/b.mkv', 8)];
      expect(of(odd, name: '...'), isNull);
      expect(of(odd, name: '-.mkv'), 1, reason: 'but the file itself');
    });

    test('a pack whose file nobody can tell has none', () {
      expect(of(pack, name: 'Show S01 1080p WEB x264-GRP'), isNull);
      expect(of(pack, index: 9), isNull);
      expect(of(pack, name: 'Show S01 1080p', index: 2), 2);
    });

    test('a film beside its extras is the one, whatever the link calls it', () {
      expect(of(film, name: 'Film (2024) [1080p]'), 3);
      expect(of(film, index: 9), 3);
      const two = 'three times the next one';
      expect(of([('/a.mkv', 300), ('/b.mkv', 100)], name: 'x'), 0, reason: two);
      expect(
        of([('/a.mkv', 299), ('/b.mkv', 100)], name: 'x'),
        isNull,
        reason: two,
      );
      const more = 'a season with its film';
      const season = [
        ('/Film.mkv', 1000),
        ('/01.mkv', 250),
        ('/02.mkv', 250),
        ('/03.mkv', 250),
        ('/04.mkv', 250),
      ];
      expect(of(season, name: 'x'), isNull, reason: more);
      expect(of(season.take(4).toList(), name: 'x'), 0, reason: more);
    });

    test('a name that may be the film\'s title is none when nothing is called '
        'so, but for an episode', () {
      const two = [('/a.mkv', 299), ('/b.mkv', 300), ('/x.nfo', 1)];
      expect(of(two, name: 'x', mayBeTitle: true), 1);
      expect(of(two, name: 'a', mayBeTitle: true), 0);
      expect(of(two, name: 'x.mkv', mayBeTitle: true), isNull);
      expect(of(two, name: 'x', index: 9, mayBeTitle: true), isNull);
      expect(of(two, name: 'x', isEpisode: true, mayBeTitle: true), isNull);
    });

    test('for an episode the largest says nothing: a pack may hold a film '
        'larger than all of its episodes', () {
      expect(of(pack, isEpisode: true), isNull);
      expect(of(film, isEpisode: true), isNull);
      const season = [('/Show/The Film.mkv', 9000), ...pack];
      expect(of(season, name: 'Show S01', index: 40), 0);
      expect(of(season, name: 'Show S01', index: 40, isEpisode: true), isNull);
      // What names it, and the only one there is, still do.
      expect(of(season, index: 1, isEpisode: true), 1);
      const name = 'Show.S01E02.1080p.WEB.x264-GRP.mkv';
      expect(of(season, name: name, isEpisode: true), 3);
      expect(of([('/F/a.srt', 1), ('/F/b.mkv', 9)], isEpisode: true), 1);
    });

    test('the only video is the one, whatever the link says', () {
      const one = [('/F/a.srt', 1), ('/F/Film (2024).mkv', 10)];
      expect(of(one, name: 'Another.2024.mkv'), 1);
      expect(of(one, index: 7), 1);
    });

    test('the only file is the one, whatever it is', () {
      expect(of([('/Film.xyz', 5)]), 0);
      expect(of([('/Film.xyz', 5)], name: 'Another.mkv', index: 3), 0);
    });

    test('a sample is taken when it is named, or alone', () {
      const free = [('/Free.Sample.2012.mkv', 10), ('/a.nfo', 1)];
      expect(of(free), 0);
      expect(
        of([('/a/sample.mkv', 1), ('/a/film.mkv', 9)], name: 'sample.mkv'),
        0,
      );
      const both = [('/a/Sample/film.mkv', 1), ('/a/film.mkv', 9)];
      expect(of(both, name: 'a/film.mkv'), 1);
      expect(of(both, name: 'film.mkv'), 1, reason: 'both are called so');
    });

    test('one name with two endings tells nobody which', () {
      const twice = [('/Film.mkv', 900), ('/Film.mp4', 10)];
      expect(of(twice, name: 'Film'), isNull);
      expect(of(twice, name: 'Film.mp4'), 1);
    });

    test('one name in two folders is told apart by its folder or the number, '
        'else not', () {
      const seasons = [
        ('/Season 1/01.mkv', 10),
        ('/Season 2/01.mkv', 10),
        ('/Season 2/02.mkv', 10),
      ];
      expect(of(seasons, name: 'Season 2/01.mkv'), 1);
      expect(of(seasons, name: '01.mkv', index: 1), 1);
      expect(of(seasons, name: '01.mkv'), isNull);
      expect(
        of(seasons, name: '01.mkv', index: 2),
        isNull,
        reason: 'the number is of a file with another name',
      );
      const withFilm = [...seasons, ('/Movie.mkv', 900)];
      expect(of(withFilm, name: '01.mkv'), isNull, reason: 'not the film');
      expect(of(withFilm, name: '01.mkv', index: 3), isNull);
      const double = [('/Season 1/01.mkv', 900), ('/Season 2/01.mkv', 10)];
      expect(of(double, name: '01.mkv'), isNull, reason: 'size says nothing');
    });

    test('the .nfo, the cover and the subtitles of a release are called as it '
        'is, and keep nobody from the video', () {
      const release = 'Show.S01.1080p.WEB.x264-GRP';
      for (final ending in ['.nfo', '.jpg', '.srt']) {
        final season = [...pack, ('/$release$ending', 2)];
        expect(of(season, name: release, index: 2), 2, reason: ending);
        expect(of(season, name: release), isNull, reason: ending);
        final one = [('/grp-film.mkv', 900), ('/$release$ending', 2)];
        expect(of(one, name: release), 0, reason: ending);
      }
    });

    test('a film that is packed isn\'t the trailer beside it, nor its '
        'sample', () {
      for (final other in ['/Trailer.mkv', '/Sample/Film.2024.mkv']) {
        final packed = [(other, 20), ('/Film.2024.rar', 900)];
        expect(of(packed, name: 'Film 2024'), isNull, reason: other);
        expect(of(packed, name: 'Film.2024.rar'), isNull, reason: other);
        expect(of(packed, index: 1), isNull, reason: other);
      }
    });

    test('a film in a folder of trailers is one, whatever it is called', () {
      const packed = [
        ('/Trailer/Film.2024.mkv', 60),
        ('/film.rar', 900),
        ('/film.r00', 900),
      ];
      const beside = [('/Trailers/Film.2024.mkv', 60), ('/f.mkv', 900)];
      for (final index in [null, 0]) {
        expect(of(packed, name: 'Film 2024', index: index), isNull);
        expect(of(beside, index: index), 1);
      }
      expect(of(beside, index: 1), 1);
      expect(of([('/Trailer/a.mkv', 5), ('/a.nfo', 1)]), 0, reason: 'alone');
      // A film may be called so.
      expect(of([('/Trailer.Park.mkv', 900), ('/b.mkv', 10)]), 0);
    });

    test('a packed file says nothing where the film lies beside it, or a '
        'larger video', () {
      const beside = [
        ('/Film.2024.mkv', 4000),
        ('/Film.2024.zip', 4100),
        ('/Extras/Interview.mkv', 3000),
      ];
      expect(of(beside, name: 'Film 2024'), 0);
      const covers = [('/grp.mkv', 900), ('/a.mkv', 10), ('/Film.zip', 300)];
      expect(of(covers, name: 'Film'), 0);
      // But its number is the link's word for it, however small it is.
      expect(of(beside, name: 'Film 2024', index: 1), isNull);
      expect(of(covers, index: 2), isNull);
      expect(of(covers.reversed.toList(), index: 0), 2, reason: '0 is no word');
    });

    test('a film in volumes isn\'t its sample, though that is larger than any '
        'one of them', () {
      const volumes = [
        ('/Film/film.r00', 50),
        ('/Film/film.r01', 50),
        ('/Film/film.rar', 50),
        ('/Film/Sample/film-sample.mkv', 60),
      ];
      for (final name in [null, 'film', 'Another title']) {
        for (final index in [null, 0, 2]) {
          expect(of(volumes, name: name, index: index), isNull);
        }
      }
      // A trailer with the film's own name.
      const own = [('/Trailer/Film.2024.mkv', 60), ('/Film.2024.001', 900)];
      for (final index in [null, 0, 1]) {
        expect(of(own, name: 'Film 2024', index: index), isNull);
      }
    });

    test('an episode that is packed isn\'t another one that plays', () {
      const mixed = [('/E1.zip', 300), ('/E2.mkv', 310)];
      expect(of(mixed, name: 'E1'), isNull);
      expect(of(mixed, index: 0), isNull);
      expect(of(mixed, name: 'E2'), 1);
      expect(of(mixed, index: 1), 1);
    });

    test('a number that hits no video is no number: some write 0 for "I don\'t '
        'know"', () {
      const release = [
        ('/Film.2024.nfo', 1),
        ('/Film.2024.mkv', 4000),
        ('/Extras/Interview.mkv', 300),
      ];
      expect(of(release, index: 0), 1);
      expect(of(release, name: 'Film 2024', index: 0), 1);
      expect(of(release, name: 'Another title', index: 0), 1);
      expect(
        of(release, name: 'Film.2024.nfo', index: 0),
        isNull,
        reason: 'the name says it too',
      );
      expect(of(pack, index: 1), isNull, reason: 'size tells no episode');
      expect(of(pack, name: 'Show S01E02 1080p WEB x264-GRP', index: 1), 2);
    });

    test('nor is 0 one where the link says something else, or the film is '
        'clearly another file', () {
      expect(of(pack, name: 'Show S01E03 1080p WEB x264-GRP', index: 0), 4);
      expect(of(pack, index: 0), 0, reason: 'nothing speaks against it');
      const sample = [('/Film-sample.mkv', 50), ('/Film.mkv', 90)];
      expect(of(sample, index: 0), 1);
      expect(of([('/Film-sample.mkv', 50), ('/a.nfo', 1)], index: 0), 0);
      const extras = [('/Extras/Interview.mkv', 300), ('/Film.mkv', 4000)];
      expect(of(extras, index: 0), 1);
      expect(of(extras.reversed.toList(), index: 1), 1, reason: 'a word');
    });

    test('the number is surer than a title, and a file\'s own name surer than '
        'both', () {
      const films = [('/Rocky.mkv', 10), ('/Rocky II.mkv', 10)];
      expect(of(films, name: 'Rocky'), 0);
      expect(of(films, name: 'Rocky', index: 1), 1);
      expect(of(films, name: 'Rocky.mkv', index: 1), 0);
    });

    test('a file without an ending, in a folder with a dot in its name', () {
      const odd = [('/Film.2024/film', 1), ('/Film.2024/Film 2024.mkv', 5)];
      expect(of(odd, name: 'film 2024'), 1);
    });

    test('a link that names a file which is no video gets no other, nor one '
        'whose number is of a file larger than every video', () {
      const odd = [('/Film.xyz', 900), ('/Sample.mkv', 20), ('/c.txt', 1)];
      expect(of(odd, name: 'Film.xyz'), isNull);
      expect(of(odd, name: 'c.txt'), isNull);
      expect(of(odd, index: 0), isNull);
      expect(of(odd), 1, reason: 'the only video, and the link says nothing');
    });

    test('a disc and old containers are videos too', () {
      for (final path in [
        '/BDMV/STREAM/00001.m2ts', '/a.WMV', '/a.mpg', '/a.rmvb', '/a.iso', //
        '/a.vob', '/a.3gp',
      ]) {
        final files = [('/Trailer.mp4', 1), (path, 5)];
        expect(of(files, name: path.split('/').last), 1, reason: path);
      }
    });
  });

  _test('a failure is in the log by its type', () {
    _asking(
      DebridProvider.realDebrid,
      [
        // A 503 is read, since it can say why.
        _json({'error': 'down'}, status: 500),
      ],
      (ask) {
        ask.settle();
        expect(ask.answer, isA<DebridNothing>());
        expect(
          talker.history.single.message,
          'Debrid: a magnet could not be resolved (ExtensionFailed)',
        );
      },
    );
  });

  group('what a refusal means', () {
    const account = DebridWhy.account;
    const busy = DebridWhy.busy;

    test('of Real-Debrid, by its number, whatever the status', () {
      const known = {
        account: [8, 9, 10, 11, 12, 13, 14, 15, 18, 20, 21, 22, 23, 36],
        busy: [-1, 5, 19, 25, 34],
      };
      for (var code = -1; code < 60; code++) {
        final why = [
          for (final MapEntry(key: why, value: codes) in known.entries)
            if (codes.contains(code)) why,
        ].firstOrNull;
        for (final status in [200, 401, 403, 429, 503]) {
          final answer = {'error': 'any', 'error_code': code};
          expect(whyRealDebridRefused(answer, status), why, reason: '$code');
        }
      }
    });

    test('of Real-Debrid without a number, by the status', () {
      for (final (status, why) in [
        (401, account),
        (403, account),
        (404, null),
        (429, busy),
        (503, busy),
        (null, null),
      ]) {
        expect(whyRealDebridRefused(const {'error': 'any'}, status), why);
      }
      // The page of somebody in between says nothing of the account.
      expect(whyRealDebridRefused('<html>', 403), busy);
    });

    test('of AllDebrid, by its word, for all of an answer and for one magnet '
        'in it', () {
      for (final (word, why) in [
        for (final it in [
          'AUTH_MISSING_APIKEY',
          'AUTH_BAD_APIKEY',
          'AUTH_USER_BANNED',
          'AUTH_BLOCKED',
          'ACCOUNT_INVALID',
          'MAGNET_MUST_BE_PREMIUM',
          'MUST_BE_PREMIUM',
          'FREE_TRIAL_LIMIT_REACHED',
          'MAGNET_TOO_MANY_ACTIVE',
          'MAGNET_TOO_MANY',
          'LINK_HOST_LIMIT_REACHED',
          'LINK_TOO_MANY_DOWNLOADS',
          'NO_SERVER',
          'MAGNET_NO_SERVER',
        ])
          (it, account),
        for (final it in [
          'MAINTENANCE',
          'GENERIC',
          'LINK_HOST_FULL',
          'LINK_HOST_UNAVAILABLE',
          'LINK_TEMPORARY_UNAVAILABLE',
        ])
          (it, busy),
        ('MAGNET_INVALID_URI', null),
        ('LINK_DOWN', null),
        ('A_NEW_ONE', null),
      ]) {
        final error = {
          'error': {'code': word, 'message': 'any'},
        };
        for (final answer in [
          {'status': 'error', ...error},
          {
            'status': 'success',
            'data': {
              'magnets': [error],
            },
          },
          {
            'status': 'success',
            'data': {'magnets': error},
          },
        ]) {
          expect(whyAllDebridRefused(answer, 200), why, reason: word);
        }
      }
      for (final (status, why) in [
        (200, null),
        (401, account),
        (429, busy),
        (502, busy),
      ]) {
        expect(whyAllDebridRefused('<html>', status), why);
      }
    });
  });
}
