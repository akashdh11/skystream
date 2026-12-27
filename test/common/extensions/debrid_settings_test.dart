// Plan 6G (Task 6G-5; R14 to R16): the debrid setup. A code is tried before it
// is kept, and only a clear no stops it; closing the form ends the check, and
// nothing is written after it; a change that is stopped, or that a full disk
// ends, leaves debrid off or as it was; the mark, and who asks the secure store;
// and a code that stops working is told.
//
// The store and the disk are in memory, and count what is written to them, so a
// test can stop the app, or fill the disk, at each write. The app's own
// AppSecrets lies over them. No real service is asked. Every code here is made
// up, and no failure's text may show one: a test asks with a bool, and names
// the place.
library;

import 'dart:async';
import 'dart:convert' show utf8;

import 'package:connectivity_plus/connectivity_plus.dart'
    show ConnectivityResult;
import 'package:dio/dio.dart' show Dio, DioExceptionType;
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sky_data/sky_data.dart'
    show
        AppSecrets,
        PrefKeys,
        Preferences,
        SecretCopies,
        SecureKeys,
        SecureStore,
        V2Importer;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, LaneLimits, LaneScheduler;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider, secureStoreProvider;
import 'package:skystream/common/extensions/debrid_service.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/stremio_play.dart'
    show debridLinkAgain;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/common/net/offline_probe.dart'
    show OfflineProbe, offlineProbeProvider;
import 'package:skystream/common/profiles/last_restore.dart' show LastRestore;
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../support/kept_restore.dart';

/// Two codes, plainly made up.
final _code = 'made-up-' * 3;
final _other = 'also-made-up-' * 2;

/// The secret that AllDebrid sends of its own, made up too.
final _mailed = 'made-up-mailed-' * 2;

const _rd = DebridProvider.realDebrid;
const _ad = DebridProvider.allDebrid;
const _tb = DebridProvider.torBox;

/// A mail address, as an account of TorBox is called: nothing of it is cut.
const _mail = 'ann.lee+films@example.co.uk';
const _magnet = 'magnet:?xt=urn:btih:0123';

/// A setup as the three entries have it.
typedef _Setup = ({DebridProvider service, String code, String? name});

/// A test under fake time, all of it.
void _test(String what, void Function(FakeAsync time) body) =>
    test(what, () => fakeAsync(body));

final class _Full implements Exception {
  const _Full();
}

/// What stays on a device when the app ends: the secure store and the
/// settings on the disk. Each write to either has a number, from 1.
final class _Device {
  /// One with [setup] in the store, and [mark] in the settings. On one that
  /// [refuses], the platform's store refuses every call, so everything lies in
  /// plain copies. On one where [v2Waits], v2's data hasn't been brought in.
  _Device({
    this.refuses = false,
    bool v2Waits = false,
    _Setup? setup,
    String? mark,
  }) {
    final entries = {
      if (setup != null) ...{
        SecureKeys.debridProvider: setup.service.id,
        SecureKeys.debridApiKey: setup.code,
        SecureKeys.debridUsername: ?setup.name,
      },
    };
    if (!refuses) store.entries.addAll(entries);
    disk = _Disk(this, {
      if (refuses) ...entries,
      PrefKeys.debridMark.name: ?mark,
      if (!v2Waits) PrefKeys.v2ImportVersion.name: V2Importer.version,
    });
  }

  final bool refuses;
  late final _Store store = _Store(this);
  late final _Disk disk;

  int writes = 0;

  /// The last write before the app is killed: the next ones never end.
  int? stopsAfter;

  /// Whether the disk is full at a write.
  bool Function(int write) isFull = (_) => false;

  Future<void> write() {
    final write = ++writes;
    if (stopsAfter case final last? when write > last) {
      return Completer<void>().future;
    }
    return isFull(write) ? Future.error(const _Full()) : Future.value();
  }

  /// Nothing is stopped or full any more.
  void mend() {
    writes = 0;
    stopsAfter = null;
    isFull = (_) => false;
  }
}

/// The platform's secure store.
final class _Store implements SecureStore {
  _Store(this._device);

  final _Device _device;
  final Map<String, String> entries = {};

  /// How often it was asked for something, or to do something.
  int asked = 0;

  /// Whether it won't say what it holds, as a locked key ring.
  bool isLocked = false;

  /// Whether it says that it holds nothing, whatever it holds: a store that
  /// takes a file it couldn't open for an empty one.
  bool isBlind = false;

  /// What a read waits for, when it is given.
  Future<void>? gate;

  Future<void> _refusal() async {
    asked++;
    if (_device.refuses) throw const _Full();
  }

  @override
  Future<String?> read(String key) async {
    await _refusal();
    if (gate case final gate?) await gate;
    if (isLocked) throw const _Full();
    if (isBlind) return null;
    return entries[key];
  }

  @override
  Future<void> write(String key, String value) async {
    await _refusal();
    await _device.write();
    entries[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    await _refusal();
    await _device.write();
    entries.remove(key);
  }
}

/// The settings on the disk.
base class _Disk extends InMemorySharedPreferencesAsync {
  _Disk(this._device, Map<String, Object> entries)
    : super.withData(Map.of(entries));

  final _Device _device;

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) async {
    await _device.write();
    return super.setString(key, value, options);
  }

  @override
  Future<bool> clear(
    ClearPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async {
    await _device.write();
    return super.clear(parameters, options);
  }
}

/// One launch of the app on a device.
final class _App {
  _App(this.time, this.device, {bool offline = false}) {
    SharedPreferencesAsyncPlatform.instance = device.disk;
    prefs = now(Preferences.open());
    container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(prefs),
        secureStoreProvider.overrideWithValue(secrets),
        extensionSchedulerProvider.overrideWithValue(_scheduler),
        skyDioProvider.overrideWithValue(Dio()..httpClientAdapter = api),
        offlineProbeProvider.overrideWithValue(
          OfflineProbe(
            check: () async => [
              offline ? ConnectivityResult.none : ConnectivityResult.wifi,
            ],
            hasAddress: () async => false,
          ),
        ),
      ],
    );
  }

  final FakeAsync time;
  final _Device device;
  final ScriptedAdapter api = ScriptedAdapter();
  final LaneScheduler _scheduler = LaneScheduler(
    limits: const LaneLimits(js: 1, cloudstream: 1, http: 4),
  );
  late final Preferences prefs;
  late final AppSecrets secrets = AppSecrets(
    store: device.store,
    copies: SecretCopies.among(prefs),
  );
  late final ProviderContainer container;

  void end() {
    container.dispose();
    unawaited(_scheduler.close());
    time.elapse(const Duration(minutes: 1));
  }

  DebridSettings get settings =>
      container.read(debridSettingsProvider.notifier);

  DebridStanding get standing => container.read(debridStandingProvider);

  /// What [answer] is, without any time passing.
  T now<T>(Future<T> answer) {
    T? value;
    var isHere = false;
    unawaited(
      answer.then((it) {
        value = it;
        isHere = true;
      }),
    );
    time.elapse(Duration.zero);
    expect(isHere, isTrue, reason: 'it is here at once');
    return value as T;
  }

  /// The setup as a play reads it.
  DebridConfig read() => now(container.read(debridSettingsProvider.future));

  /// Saves [setup] once the service has answered [answer], or unchecked
  /// without one.
  DebridSaved save(_Setup setup, [ScriptedAnswer? answer]) {
    if (answer != null) api.enqueue(answer);
    return now(
      settings.save(
        setup.service,
        setup.code,
        unchecked: answer == null,
        scope: CallScope(),
      ),
    );
  }

  /// One play of a torrent that [answers] end.
  Future<DebridAnswer> play(List<ScriptedAnswer> answers) {
    answers.forEach(api.enqueue);
    return container
        .read(debridServiceProvider)
        .unrestrict(_magnet, scope: CallScope());
  }
}

/// Runs [body] in one launch on [device].
T _launch<T>(
  FakeAsync time,
  _Device device,
  T Function(_App app) body, {
  bool offline = false,
}) {
  final app = _App(time, device, offline: offline);
  try {
    return body(app);
  } finally {
    app.end();
  }
}

/// Whether [config] is [setup], or off for null. A bool, since a matcher's text
/// would show the code.
bool _is(DebridConfig config, _Setup? setup) => setup == null
    ? !config.isConfigured
    : config.provider == setup.service &&
          config.apiKey == setup.code &&
          config.username == setup.name;

/// What [saved] was refused for, or null when it was kept.
DebridFault? _faultOf(DebridSaved saved) => switch (saved) {
  DebridNotKept(:final why) => why.fault,
  _ => null,
};

String? _messageOf(DebridSaved saved) => switch (saved) {
  DebridNotKept(:final why) => why.message,
  _ => null,
};

ScriptedAnswer _json(Object body, {int status = 200}) =>
    ScriptedAnswer.json(body, status: status);

/// A web page, as a hotel's network or a bot check puts in between.
ScriptedAnswer _page(int status) => ScriptedAnswer.bytes(
  utf8.encode('<html><title>Sign in</title><p>Welcome</p></html>'),
  status: status,
  headers: {
    'content-type': ['text/html'],
  },
);

/// The answers to a check whose code is good.
ScriptedAnswer _rdUser({String? name = 'tester', String? type = 'premium'}) =>
    _json({'id': 7, 'username': ?name, 'type': ?type});
ScriptedAnswer _adUser({String? name = 'tester', bool? premium, bool? trial}) =>
    _json({
      'status': 'success',
      'data': {
        'user': {'username': ?name, 'isPremium': ?premium, 'isTrial': ?trial},
      },
    });

/// As TorBox tells an account: 0 is its free plan.
ScriptedAnswer _tbUser({String? email = 'ann@mail.test', Object? plan = 2}) =>
    _json({
      'success': true,
      'error': null,
      'detail': 'Successfully retrieved your user information.',
      'data': {'id': 1, 'email': ?email, 'plan': ?plan},
    });

ScriptedAnswer _userOf(_Setup setup) => switch (setup.service) {
  DebridProvider.allDebrid => _adUser(name: setup.name, premium: true),
  DebridProvider.torBox => _tbUser(email: setup.name),
  _ => _rdUser(name: setup.name),
};

ScriptedAnswer _rdError(Object? number, {String? error, int status = 403}) =>
    _json({'error': ?error, 'error_code': ?number}, status: status);
ScriptedAnswer _adError(
  String name, {
  String? message = 'Its own words',
  String? token,
  int status = 200,
}) => _json({
  'status': 'error',
  'error': {'code': name, 'message': ?message, 'token': ?token},
}, status: status);

ScriptedAnswer _tbError(
  String? name, {
  String? detail = 'Its own words',
  int status = 403,
}) => _json({
  'success': false,
  'error': name,
  'detail': ?detail,
  'data': null,
}, status: status);

/// The clear no of [service].
ScriptedAnswer _no(DebridProvider service) => service == _ad
    ? _adError('AUTH_BAD_APIKEY')
    : _rdError(8, error: 'bad_token', status: 401);

/// The answers to a play that end with a link.
List<ScriptedAnswer> _linkFrom(DebridProvider service) => service == _ad
    ? [
        _json({
          'status': 'success',
          'data': {
            'magnets': [
              {'id': 77},
            ],
          },
        }),
        _json({
          'status': 'success',
          'data': {
            'magnets': {
              'id': 77,
              'statusCode': 4,
              'files': [
                {'n': 'Film.mkv', 's': 9, 'l': 'https://ad.test/f/1'},
              ],
            },
          },
        }),
        _json({
          'status': 'success',
          'data': {'link': 'https://cdn.test/ad.mkv'},
        }),
      ]
    : [
        _json({'id': 'T1'}, status: 201),
        _json({
          'status': 'downloaded',
          'files': [
            {'id': 1, 'path': '/Film.mkv', 'bytes': 9, 'selected': 1},
          ],
          'links': ['https://rd.test/d/1'],
        }),
        _json({'download': 'https://cdn.test/rd.mkv'}),
      ];

final _Setup _rdSetup = (service: _rd, code: _code, name: 'tester');
final _Setup _adSetup = (service: _ad, code: _other, name: null);

void main() {
  setUp(() {
    final platform = SharedPreferencesAsyncPlatform.instance;
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = platform);
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
  });

  group('a code is tried before it is kept', () {
    _test('a good one is kept, with the account it is of, and the next launch '
        'knows that without asking the store', (time) {
      for (final (service, answer, name, premium) in [
        (_rd, _rdUser(), 'tester', true),
        (_rd, _rdUser(type: 'free'), 'tester', false),
        (_rd, _rdUser(name: null, type: null), null, null),
        (_ad, _adUser(premium: true, trial: false), 'tester', true),
        (_ad, _adUser(premium: false, trial: true), 'tester', true),
        (_ad, _adUser(premium: false), 'tester', false),
        (_ad, _adUser(name: null), null, null),
        (_tb, _tbUser(), 'ann@mail.test', true),
        (_tb, _tbUser(email: _mail, plan: 0), _mail, false),
        (_tb, _tbUser(email: null, plan: null), null, null),
      ]) {
        final device = _Device();
        final _Setup setup = (service: service, code: _code, name: name);
        final reason = '${service.label}, premium: $premium';
        _launch(time, device, (app) {
          expect(app.save(setup, answer), isA<DebridKept>(), reason: reason);
          expect(app.api.calls, hasLength(1), reason: reason);
          expect(_is(app.read(), setup), isTrue, reason: reason);
          expect(
            app.standing ==
                DebridConnected(service, name: name, premium: premium),
            isTrue,
            reason: reason,
          );
        });
        device.store.asked = 0;
        _launch(time, device, (app) {
          expect(
            app.standing == DebridOn(premium: premium),
            isTrue,
            reason: reason,
          );
          expect(device.store.asked, 0, reason: reason);
          expect(_is(app.read(), setup), isTrue, reason: reason);
        });
      }
    });

    _test('what each service answers to another one: nothing is written, and '
        'the reason is the right one', (time) {
      const said = DebridFault.said;
      const service = DebridFault.service;
      final rows =
          <(String, DebridProvider, ScriptedAnswer, DebridFault, String?)>[
            for (final (number, status, fault, message) in [
              (8, 401, DebridFault.refused, null),
              ('8', 401, DebridFault.refused, null),
              (14, 403, DebridFault.locked, null),
              (22, 403, DebridFault.blocked, null),
              (5, 403, DebridFault.tooMany, null),
              (34, 429, DebridFault.tooMany, null),
              (-1, 500, service, null),
              (25, 503, service, null),
              (9, 403, said, 'its_words'),
              (15, 403, said, 'its_words'),
              (99, 400, said, 'its_words'),
              // A 401 without the number is no clear no.
              (null, 401, said, 'its_words'),
              (null, 502, service, null),
            ])
              (
                'Real-Debrid $number, HTTP $status',
                _rd,
                _rdError(number, error: 'its_words', status: status),
                fault,
                message,
              ),
            ('Real-Debrid without words', _rd, _rdError(99), said, '99'),
            for (final (name, status, fault, message) in [
              ('AUTH_BAD_APIKEY', 200, DebridFault.refused, null),
              ('AUTH_BAD_APIKEY', 401, DebridFault.refused, null),
              ('AUTH_USER_BANNED', 200, DebridFault.locked, null),
              ('NO_SERVER', 200, DebridFault.blocked, null),
              ('AUTH_BLOCKED', 200, DebridFault.blocked, null),
              ('MAINTENANCE', 200, service, null),
              ('GENERIC', 200, service, null),
              ('AUTH_MISSING_APIKEY', 401, said, 'Its own words'),
              ('SOMETHING_NEW', 200, said, 'Its own words'),
              ('SOMETHING_NEW', 503, service, null),
            ])
              (
                'AllDebrid $name, HTTP $status',
                _ad,
                _adError(name, status: status),
                fault,
                message,
              ),
            for (final (name, status, fault, message) in [
              ('BAD_TOKEN', 401, DebridFault.refused, null),
              ('RATE_LIMIT_EXCEEDED', 429, DebridFault.tooMany, null),
              ('AUTH_ERROR', 403, DebridFault.refused, null),
              ('AUTH_ERROR', 500, service, null),
              ('AUTH_UNAVAILABLE', 503, service, null),
              ('DATABASE_ERROR', 500, service, null),
              ('UNKNOWN_ERROR', 500, service, null),
              // Its words for these are better than a guess of ours.
              ('NO_AUTH', 401, said, 'Its own words'),
              ('PLAN_RESTRICTED_FEATURE', 403, said, 'Its own words'),
              ('SOMETHING_NEW', 400, said, 'Its own words'),
            ])
              (
                'TorBox $name, HTTP $status',
                _tb,
                _tbError(name, status: status),
                fault,
                message,
              ),
            (
              'TorBox without words',
              _tb,
              _tbError('NEW', detail: null),
              said,
              'NEW',
            ),
            for (final provider in [_rd, _ad, _tb]) ...[
              (provider.label, provider, _page(429), DebridFault.tooMany, null),
              (provider.label, provider, _page(503), service, null),
              for (final answer in [
                _page(200),
                _page(401),
                _json(const [1]),
                _json(const {'hello': 'there'}),
                ScriptedAnswer.bytes(const []),
              ])
                (
                  provider.label,
                  provider,
                  answer,
                  DebridFault.unreadable,
                  null,
                ),
            ],
          ];
      for (final (at, (what, provider, answer, fault, message))
          in rows.indexed) {
        final device = _Device(mark: 'off');
        _launch(time, device, (app) {
          final saved = app.save((
            service: provider,
            code: _code,
            name: null,
          ), answer);
          final reason = 'row $at, $what';
          expect(_faultOf(saved), fault, reason: reason);
          expect(_messageOf(saved), message, reason: reason);
          expect(device.writes, 0, reason: reason);
          expect(app.standing, isA<DebridOff>(), reason: reason);
        });
      }
    });

    _test('no answer in eight seconds, none at all, and a device without a '
        'connection', (time) {
      _launch(time, _Device(), (app) {
        app.api.enqueue(ScriptedAnswer.hold(Completer()));
        DebridSaved? saved;
        unawaited(
          app.settings
              .save(_rd, _code, scope: CallScope())
              .then((it) => saved = it),
        );
        time.elapse(const Duration(milliseconds: 7900));
        expect(saved, isNull);
        time.elapse(const Duration(milliseconds: 100));
        expect(_faultOf(saved!), DebridFault.noAnswer);
        expect(app.api.cancels, 1);
      });
      for (final (offline, fault) in [
        (false, DebridFault.noAnswer),
        (true, DebridFault.offline),
      ]) {
        final device = _Device();
        _launch(time, device, offline: offline, (app) {
          final saved = app.save(
            _rdSetup,
            ScriptedAnswer.error(DioExceptionType.connectionError),
          );
          expect(_faultOf(saved), fault);
          expect(device.store.entries.isEmpty, isTrue, reason: 'the store');
        });
      }
    });

    _test('"Save anyway" asks nobody, and keeps it; one that is kept already '
        'needs no keeping', (time) {
      final device = _Device();
      _launch(time, device, (app) {
        app.save(_rdSetup, _rdUser());
        final other = (service: _ad, code: _other, name: null);
        expect(app.save(other), isA<DebridKept>());
        expect(app.api.calls, hasLength(1), reason: 'the first one alone');
        expect(_is(app.read(), other), isTrue);
        expect(app.standing == const DebridConnected(_ad), isTrue);
        final writes = device.writes;
        expect(app.save(other), isA<DebridKept>());
        expect(device.writes, writes);
      });
      expect(
        device.store.entries.containsKey(SecureKeys.debridUsername),
        isFalse,
        reason: "the first account's name went with its code",
      );
    });

    _test('the words of a service: on one line, without tags, 200 characters '
        'at most, and never with the code', (time) {
      // As it was pasted: with spaces, and a character that nobody sees.
      final typed = ' ${_code.substring(0, 9)} \u200B${_code.substring(9)}\n';
      final long = 'word ' * 90;
      for (final (what, words, shown) in [
        ('as sent', 'No $_code here', 'No … here'),
        ('as typed', 'No$typed.', 'No … .'),
        ('in capitals', 'No ${_code.toUpperCase()}', 'No …'),
        (
          'with a tag in it',
          'No ${_code.substring(0, 5)}<b>${_code.substring(5)}</b>',
          'No …',
        ),
        ('tags and lines', '<p>Go\r\n<b>to</b>\t us</p>', 'Go to us'),
        ('the code past the cut', '$long$_code', long.substring(0, 200)),
        ('the code on the cut', '${'x' * 190}$_code', '${'x' * 190}…'),
      ]) {
        for (final (provider, answer) in [
          (_rd, _rdError(9, error: words)),
          (_ad, _adError('SOMETHING_NEW', message: words)),
          (_tb, _tbError('SOMETHING_NEW', detail: words)),
        ]) {
          _launch(time, _Device(), (app) {
            final saved = app.save((
              service: provider,
              code: typed,
              name: null,
            ), answer);
            final message = _messageOf(saved);
            final reason = '${provider.label}, $what';
            expect(message == null, isFalse, reason: reason);
            expect(message == shown.trim(), isTrue, reason: reason);
            expect(message!.length <= 200, isTrue, reason: reason);
          });
        }
      }
    });

    _test("AllDebrid's new location: its own words, and not the secret that "
        'comes with them', (time) {
      _launch(time, _Device(), (app) {
        final saved = app.save(
          _adSetup,
          _adError(
            'AUTH_BLOCKED',
            message: 'A new location. See the mail for $_mailed',
            token: _mailed,
          ),
        );
        expect(_faultOf(saved), DebridFault.said);
        final message = _messageOf(saved)!;
        expect(message.startsWith('A new location.'), isTrue);
        expect(message.contains(_mailed), isFalse, reason: 'the words');
        expect(_logged().contains(_mailed), isFalse, reason: 'the log');
      });
    });

    _test('a new one stays with the undo of a backup, one that is checked '
        'again does not, and one that is taken out does no more', (time) {
      keepRestore();
      addTearDown(LastRestore.forget);
      Set<String> signedIn() => LastRestore.last.value!.signedIn;
      _launch(time, _Device(setup: _rdSetup), (app) {
        app.api.enqueue(_rdUser());
        app.now(app.settings.save(_rd, null, scope: CallScope()));
        expect(signedIn(), isEmpty);
        app.save(_adSetup, _adUser());
        expect(signedIn(), {SecureKeys.debridApiKey});
        app.now(app.settings.clear());
        expect(signedIn(), isEmpty);
      });
    });

    _test('without a code the one that is kept is checked again', (time) {
      final device = _Device(setup: _rdSetup);
      _launch(time, device, (app) {
        app.api.enqueue(_rdUser(name: 'renamed', type: 'free'));
        final saved = app.now(app.settings.save(_rd, null, scope: CallScope()));
        expect(saved, isA<DebridKept>());
        expect(
          _is(app.read(), (service: _rd, code: _code, name: 'renamed')),
          isTrue,
        );
        // Now the service has had enough of it.
        app.api.enqueue(_no(_rd));
        final refused = app.now(
          app.settings.save(_rd, ' ', scope: CallScope()),
        );
        expect(_faultOf(refused), DebridFault.refused);
        expect(app.standing == const DebridRefused(_rd), isTrue);
        // One service's code never goes to the other.
        final other = app.now(app.settings.save(_ad, null, scope: CallScope()));
        expect(_faultOf(other), DebridFault.noCode);
        expect(app.api.calls, hasLength(2));
        expect(app.standing == const DebridRefused(_rd), isTrue);
      });
    });

    _test('without a code, and with none that is known: why not, and nobody is '
        'asked', (time) {
      for (final (what, device, fault) in [
        ('none is kept', _Device(mark: 'off'), DebridFault.noCode),
        ('nobody knew', _Device(), DebridFault.noCode),
        (
          'the store is locked',
          _Device(setup: _rdSetup, mark: 'on:premium:')..store.isLocked = true,
          DebridFault.keptUnread,
        ),
      ]) {
        for (final unchecked in [false, true]) {
          _launch(time, device, (app) {
            final saved = app.now(
              app.settings.save(
                _rd,
                ' \n',
                unchecked: unchecked,
                scope: CallScope(),
              ),
            );
            expect(_faultOf(saved), fault, reason: what);
            expect(app.api.calls, isEmpty, reason: what);
          });
        }
      }
    });

    _test('a wrong one typed over a good one says nothing of the good one', (
      time,
    ) {
      for (final (service, good) in [(_rd, _rdSetup), (_ad, _adSetup)]) {
        final device = _Device(setup: good, mark: 'on:premium:');
        _launch(time, device, (app) {
          final wrong = (service: service, code: 'mistyped', name: null);
          final reason = service.label;
          expect(
            _faultOf(app.save(wrong, _no(service))),
            DebridFault.refused,
            reason: reason,
          );
          expect(app.standing, isA<DebridConnected>(), reason: reason);
          expect(device.writes, 0, reason: reason);
          expect(_is(app.read(), good), isTrue, reason: reason);
        });
      }
    });

    // People save an unchanged form to see whether their code works.
    _test('the check of the one that is kept leaves it where it lies: a stop or '
        'a full disk at any write costs nothing', (time) {
      for (final (what, name, writes) in [
        ('the same account', 'tester', 1),
        ('another name', 'renamed', 2),
      ]) {
        for (final full in [false, true]) {
          for (var at = 0; at <= writes; at++) {
            final device = _Device(setup: _rdSetup, mark: 'on:free:');
            final reason = '$what, ${full ? 'full at' : 'stopped after'} $at';
            _launch(time, device, (app) {
              app.read();
              device.writes = 0;
              if (full) {
                device.isFull = (write) => write == at;
              } else {
                device.stopsAfter = at;
              }
              app.api.enqueue(_rdUser(name: name));
              DebridSaved? saved;
              app.settings
                  .save(_rd, null, scope: CallScope())
                  .then((it) => saved = it);
              time.elapse(Duration.zero);
              if (full || at == writes) {
                expect(saved, isA<DebridKept>(), reason: reason);
                // One more on a full disk: what the store refuses goes into the
                // plain copy.
                if (!full) expect(device.writes, writes, reason: reason);
                expect(
                  app.standing ==
                      DebridConnected(_rd, name: name, premium: true),
                  isTrue,
                  reason: reason,
                );
              }
            });
            device.mend();
            _launch(time, device, (app) {
              final config = app.read();
              expect(
                _is(config, _rdSetup) ||
                    _is(config, (service: _rd, code: _code, name: name)),
                isTrue,
                reason: '$reason, the next launch',
              );
            });
          }
        }
      }
    });
  });

  group('closing the form', () {
    _test('ends the check, and one that waits for its turn', (time) {
      final device = _Device(setup: _rdSetup);
      _launch(time, device, (app) {
        app.read();
        device.writes = 0;
        final scope = CallScope();
        final outcomes = <DebridSaved>[];
        app.api.enqueue(ScriptedAnswer.hold(Completer()));
        app.settings.save(_ad, _other, scope: scope).then(outcomes.add);
        app.settings.save(_ad, _code, scope: scope).then(outcomes.add);
        time.elapse(const Duration(seconds: 1));
        expect(app.api.calls, hasLength(1), reason: 'one thing at a time');
        scope.cancel();
        time.elapse(Duration.zero);
        expect(outcomes, [isA<DebridSaveStopped>(), isA<DebridSaveStopped>()]);
        expect(app.api.cancels, 1);
        expect(device.writes, 0);
        expect(_is(app.read(), _rdSetup), isTrue);
        expect(app.api.calls, hasLength(1));
        expect(scope.debugChildCount, 0);
      });
    });

    _test('as the check ends: nothing is written, or all of it', (time) {
      final outcomes = <Type>{};
      // Turns of the event loop, and of the microtasks in the last of them: the
      // answer goes through dio, the scheduler and the store in both.
      for (final (turns, after) in [
        for (var turns = 0; turns < 12; turns++)
          for (var after = 0; after < 40; after++) (turns, after),
      ]) {
        final device = _Device(mark: 'off');
        _launch(time, device, (app) {
          final gate = Completer<ScriptedAnswer>();
          final scope = CallScope();
          app.api.enqueue(ScriptedAnswer.hold(gate));
          DebridSaved? saved;
          app.settings.save(_rd, _code, scope: scope).then((it) => saved = it);
          time.elapse(const Duration(seconds: 1));
          Future<void> close() async {
            for (var turn = 0; turn < turns; turn++) {
              await Future<void>(() {});
            }
            for (var micro = 0; micro < after; micro++) {
              await null;
            }
            scope.cancel();
          }

          gate.complete(_rdUser());
          unawaited(close());
          time.elapse(Duration.zero);
          outcomes.add(saved.runtimeType);
          final reason =
              'after $turns turns and $after more: ${saved.runtimeType}';
          if (saved is DebridSaveStopped) {
            expect(device.writes, 0, reason: reason);
          } else {
            expect(saved, isA<DebridKept>(), reason: reason);
            expect(_is(app.read(), _rdSetup), isTrue, reason: reason);
          }
        });
      }
      expect(outcomes, {DebridSaveStopped, DebridKept});
    });
  });

  // The store answered no more when the form was opened. By now it does, and a
  // play is the first to ask it.
  _test('a save waits for the read of a play that began meanwhile', (time) {
    for (final isClosed in [false, true]) {
      final device = _Device(setup: _rdSetup, mark: 'on:premium:');
      device.store.isLocked = true;
      _launch(time, device, (app) {
        final (check, gate) = (Completer<ScriptedAnswer>(), Completer<void>());
        final scope = CallScope();
        app.api.enqueue(ScriptedAnswer.hold(check));
        DebridSaved? saved;
        app.settings.save(_ad, _other, scope: scope).then((it) => saved = it);
        time.elapse(const Duration(seconds: 1));
        expect(app.api.calls, hasLength(1));

        device.store
          ..isLocked = false
          ..gate = gate.future;
        DebridConfig? played;
        app.container
            .read(debridSettingsProvider.future)
            .then((it) => played = it);
        time.elapse(Duration.zero);
        check.complete(_adUser(name: null));
        time.elapse(const Duration(seconds: 1));
        expect(saved, isNull, reason: 'the play still reads');
        expect(device.writes, 0);
        if (isClosed) {
          scope.cancel();
          time.elapse(Duration.zero);
          expect(saved, isA<DebridSaveStopped>());
        }

        device.store.gate = null;
        gate.complete();
        time.elapse(Duration.zero);
        final now = isClosed ? _rdSetup : _adSetup;
        if (isClosed) {
          expect(device.writes, 0);
        } else {
          expect(saved, isA<DebridKept>());
        }
        expect(_is(played!, _rdSetup) || _is(played!, now), isTrue);
        expect(_is(app.read(), now), isTrue);
        expect(
          device.store.entries[SecureKeys.debridProvider] == now.service.id,
          isTrue,
          reason: 'the store',
        );
      });
    }
  });

  group('a change that ends half way', () {
    // From what, to what: another service, another code of the same, none.
    final changes = <(String, _Setup?, String?, _Setup?)>[
      ('nothing to Real-Debrid', null, 'off', _rdSetup),
      ('not known to Real-Debrid', null, null, _rdSetup),
      ('one service to the other', _rdSetup, 'on:premium:', _adSetup),
      (
        'one code to another',
        _rdSetup,
        'on:premium:',
        (service: _rd, code: _other, name: 'somebody'),
      ),
      ('switched off', _rdSetup, 'on:premium:', null),
    ];

    /// Whether the mark says "not set up" though the app still has a code. One
    /// whose deletion the store owes (an empty plain copy) isn't one: the app
    /// has it no more.
    bool hidesACode(_App app) =>
        DebridMark.of(app.prefs)?.setUp == false &&
        // Where the store refuses, a read without a copy fails: no code either.
        app.now(
          app.secrets
              .read(SecureKeys.debridApiKey)
              .then((code) => (code ?? '').isNotEmpty, onError: (_) => false),
        );

    /// Has [app] make the change to [to], and gives what came of it, or null
    /// while it hasn't ended.
    DebridSaved? change(FakeAsync time, _App app, _Setup? to) {
      DebridSaved? saved;
      if (to == null) {
        app.settings.clear().then((it) => saved = it);
      } else {
        app.api.enqueue(_userOf(to));
        app.settings
            .save(to.service, to.code, scope: CallScope())
            .then((it) => saved = it);
      }
      time.elapse(Duration.zero);
      return saved;
    }

    for (final refuses in [false, true]) {
      final where = refuses ? 'in plain copies' : 'in the secure store';

      _test('stopped after each write, $where: the next launch has the old '
          'setup, or none, or all of the new one', (time) {
        for (final (what, from, mark, to) in changes) {
          var last = 0;
          for (var stop = 0; ; stop++) {
            expect(stop, lessThan(30), reason: what);
            final device = _Device(refuses: refuses, setup: from, mark: mark);
            final ended = _launch(time, device, (app) {
              app.read();
              device
                ..writes = 0
                ..stopsAfter = stop;
              final saved = change(time, app, to);
              if (saved == null) {
                // A play right now: the old setup, never a mixture.
                expect(
                  _is(app.read(), from) || _is(app.read(), to),
                  isTrue,
                  reason: '$what, a play after write $stop',
                );
              }
              return saved != null;
            });
            device.mend();
            _launch(time, device, (app) {
              final reason = '$what, stopped after write $stop';
              expect(hidesACode(app), isFalse, reason: reason);
              final config = app.read();
              final isNew = _is(config, to);
              expect(
                isNew || _is(config, from) || _is(config, null),
                isTrue,
                reason: reason,
              );
              if (ended) expect(isNew, isTrue, reason: '$what, not stopped');
            });
            last = stop;
            if (ended) break;
          }
          expect(last, greaterThan(3), reason: '$what: it was stopped');
        }
      });

      for (final forGood in [true, false]) {
        final how = forGood ? 'from then on' : 'for that one';
        _test('a disk that is full at each write, $how, $where: the old setup, '
            'or none, here and in the next launch', (time) {
          for (final (what, from, mark, to) in changes) {
            for (var full = 1; ; full++) {
              expect(full, lessThan(30), reason: what);
              final device = _Device(refuses: refuses, setup: from, mark: mark);
              final reason = '$what, full at write $full';
              final (wasFull, kept) = _launch(time, device, (app) {
                app.read();
                device
                  ..writes = 0
                  ..isFull = (write) => forGood ? write >= full : write == full;
                final saved = change(time, app, to)!;
                final wasFull = device.writes >= full;
                final config = app.read();
                if (saved is DebridKept) {
                  expect(_is(config, to), isTrue, reason: reason);
                } else {
                  expect(
                    _faultOf(saved),
                    DebridFault.unwritable,
                    reason: reason,
                  );
                  expect(
                    _is(config, from) || _is(config, null),
                    isTrue,
                    reason: reason,
                  );
                  // For one moment only: everything is as it was.
                  if (!forGood) {
                    expect(_is(config, from), isTrue, reason: reason);
                  }
                }
                // What a page says is what a play gets.
                expect(
                  app.standing is DebridConnected,
                  config.isConfigured,
                  reason: reason,
                );
                return (wasFull, saved is DebridKept);
              });
              device.mend();
              _launch(time, device, (app) {
                expect(hidesACode(app), isFalse, reason: reason);
                final config = app.read();
                expect(
                  _is(config, null) || _is(config, kept ? to : from),
                  isTrue,
                  reason: '$reason, the next launch',
                );
                if (kept) expect(_is(config, to), isTrue, reason: reason);
              });
              if (!wasFull) break;
            }
          }
        });
      }
    }

    _test('a store that refuses everything: the code is kept in a plain copy, '
        'which is no failure', (time) {
      final device = _Device(refuses: true);
      _launch(time, device, (app) {
        expect(app.save(_rdSetup, _rdUser()), isA<DebridKept>());
        expect(app.secrets.unprotected, isTrue);
      });
      _launch(time, device, (app) {
        expect(_is(app.read(), _rdSetup), isTrue);
        expect(app.now(app.settings.clear()), isA<DebridKept>());
        expect(_is(app.read(), null), isTrue);
      });
      _launch(time, device, (app) => expect(_is(app.read(), null), isTrue));
    });
  });

  group('who asks the secure store', () {
    _test('nobody, when the mark says that there is no setup', (time) {
      final device = _Device(mark: 'off');
      _launch(time, device, (app) {
        expect(app.standing, isA<DebridOff>());
        expect(_is(app.read(), null), isTrue);
        expect(app.now(app.play([])), isA<DebridNothing>());
        expect(app.now(app.settings.clear()), isA<DebridKept>());
        expect(device.store.asked, 0);
        expect(app.api.calls, isEmpty);
      });
    });

    _test('not a page that shows how debrid stands', (time) {
      for (final (mark, standing) in [
        (null, const DebridNotKnown()),
        ('nonsense', const DebridNotKnown()),
        ('off', const DebridOff()),
        ('on::', const DebridOn()),
        ('on:free:1766500000000', const DebridOn(premium: false)),
      ]) {
        final device = _Device(setup: _rdSetup, mark: mark);
        _launch(time, device, (app) {
          final seen = <DebridStanding>[];
          app.container.listen(
            debridStandingProvider,
            (_, now) => seen.add(now),
            fireImmediately: true,
          );
          time.elapse(const Duration(minutes: 1));
          expect(seen.length == 1 && seen.single == standing, isTrue);
          expect(device.store.asked, 0, reason: 'the mark says "$mark"');
        });
      }
    });

    _test('the first play when nobody knows yet, as after v2; then the mark '
        'does', (time) {
      final withV2 = _Device(setup: _rdSetup);
      _launch(time, withV2, (app) {
        expect(_is(app.read(), _rdSetup), isTrue);
        expect(
          app.standing == const DebridConnected(_rd, name: 'tester'),
          isTrue,
        );
      });
      _launch(time, withV2, (app) {
        expect(app.standing == const DebridOn(), isTrue);
      });

      final without = _Device();
      _launch(time, without, (app) {
        expect(_is(app.read(), null), isTrue);
        expect(app.standing, isA<DebridOff>());
      });
      without.store.asked = 0;
      _launch(time, without, (app) => app.read());
      expect(without.store.asked, 0);
    });

    _test('nothing is marked as off while v2\'s data waits, for its setup is '
        'found once that is here', (time) {
      final device = _Device(v2Waits: true);
      _launch(time, device, (app) {
        expect(_is(app.read(), null), isTrue);
        expect(app.standing, isA<DebridOff>());
        expect(app.prefs.peek(PrefKeys.debridMark), isNull);

        // The import, in the next launch.
        app.now(app.prefs.set(PrefKeys.v2ImportVersion, V2Importer.version));
      });
      device.store.entries.addAll(_Device(setup: _rdSetup).store.entries);
      _launch(time, device, (app) {
        expect(_is(app.read(), _rdSetup), isTrue);
        expect(app.prefs.peek(PrefKeys.debridMark), startsWith('on:'));
      });
    });

    _test('a mark that is wrong is put right, and never says "not set up" over '
        'a code', (time) {
      // The settings came to a new phone, the code didn't. The first empty
      // answer only takes the mark away.
      final moved = _Device(mark: 'on:premium:');
      for (final mark in [null, 'off']) {
        _launch(time, moved, (app) {
          expect(_is(app.read(), null), isTrue);
          expect(app.standing, isA<DebridOff>());
          expect(app.prefs.peek(PrefKeys.debridMark), mark);
        });
      }
      // A change was stopped: a code, and no service.
      final half = _Device(setup: _rdSetup);
      half.store.entries.remove(SecureKeys.debridProvider);
      _launch(time, half, (app) {
        expect(_is(app.read(), null), isTrue);
        expect(app.standing, isA<DebridOff>());
        expect(app.prefs.peek(PrefKeys.debridMark), isNull);
      });
    });
  });

  // Windows' does so when somebody else holds its file.
  _test('a store that says "nothing" once over a code: debrid is back in the '
      'next launch, and can be switched off in this one', (time) {
    for (final clears in [false, true]) {
      final device = _Device(setup: _rdSetup, mark: 'on:premium:');
      device.store.isBlind = true;
      _launch(time, device, (app) {
        expect(_is(app.read(), null), isTrue);
        expect(app.prefs.peek(PrefKeys.debridMark), isNull);
        device.store.isBlind = false;
        if (clears) {
          expect(app.now(app.settings.clear()), isA<DebridKept>());
          expect(device.store.entries.isEmpty, isTrue, reason: 'the store');
        }
      });
      _launch(time, device, (app) {
        expect(_is(app.read(), clears ? null : _rdSetup), isTrue);
      });
    }
  });

  group('a store that will not say', () {
    _test('gives debrid off, and the next play asks again, without a restart', (
      time,
    ) {
      const mark = 'on:premium:';
      final device = _Device(setup: _rdSetup, mark: mark);
      _launch(time, device, (app) {
        device.store.isLocked = true;
        expect(_is(app.read(), null), isTrue);
        expect(app.standing == const DebridUnreadable(wasSetUp: true), isTrue);
        expect(app.prefs.peek(PrefKeys.debridMark), mark);
        device.store.isLocked = false;
        expect(_is(app.read(), _rdSetup), isTrue);
        expect(app.standing, isA<DebridConnected>());
        // And that is kept.
        final asked = device.store.asked;
        app.read();
        expect(device.store.asked, asked);
      });
    });

    // On a Linux each ask can open the window for the keyring's password.
    _test('is asked once in a launch where no mark says that there is a setup, '
        'and again by a form', (time) {
      final device = _Device(setup: _rdSetup);
      device.store.isLocked = true;
      _launch(time, device, (app) {
        for (var play = 0; play < 3; play++) {
          expect(app.now(app.play([])), isA<DebridNothing>());
          time.elapse(const Duration(minutes: 5));
        }
        expect(device.store.asked, 1);
        expect(app.standing == const DebridUnreadable(wasSetUp: false), isTrue);
        expect(app.prefs.peek(PrefKeys.debridMark), isNull);

        device.store.isLocked = false;
        expect(_is(app.read(), null), isTrue);
        app.container.invalidate(debridSettingsProvider);
        expect(_is(app.read(), _rdSetup), isTrue);
        expect(app.standing, isA<DebridConnected>());
      });
    });

    _test('is asked once by two at once, and by one play that reads the '
        'settings twice', (time) {
      final device = _Device(setup: _rdSetup);
      device.store.isLocked = true;
      _launch(time, device, (app) {
        final read = [
          app.container.read(debridSettingsProvider.future),
          app.container.read(debridSettingsProvider.future),
        ];
        var isDone = false;
        Future<void> play() async {
          await app.container.read(debridSettingsProvider.future);
          await app.container.read(debridSettingsProvider.future);
          isDone = true;
        }

        unawaited(play());
        app.now(Future.wait(read));
        expect(isDone, isTrue);
        expect(device.store.asked, 1);
      });
    });

    _test('is not asked without end by somebody who watches', (time) {
      final device = _Device(setup: _rdSetup, mark: 'on:premium:');
      device.store.isLocked = true;
      _launch(time, device, (app) {
        final watching = app.container.listen(
          debridSettingsProvider,
          (_, _) {},
        );
        time.elapse(const Duration(minutes: 5));
        expect(device.store.asked, 1);
        watching.close();
        device.store.isLocked = false;
        time.elapse(Duration.zero);
        expect(_is(app.read(), _rdSetup), isTrue);
      });
    });

    _test('takes a new code all the same; a play meanwhile gets none', (time) {
      final device = _Device(setup: _rdSetup, mark: 'on:premium:');
      device.store.isLocked = true;
      _launch(time, device, (app) {
        app.read();
        device
          ..writes = 0
          ..stopsAfter = 2;
        app.api.enqueue(_adUser(name: null));
        app.settings.save(_ad, _other, scope: CallScope()).ignore();
        time.elapse(Duration.zero);
        device.store.isLocked = false;
        final asked = device.store.asked;
        expect(_is(app.read(), null), isTrue);
        expect(device.store.asked, asked, reason: 'not while it is written');
      });
      device
        ..mend()
        ..store.isLocked = true;
      _launch(time, device, (app) {
        app.read();
        expect(app.save(_adSetup, _adUser(name: null)), isA<DebridKept>());
        expect(_is(app.read(), _adSetup), isTrue);
        expect(app.standing, isA<DebridConnected>());
      });
    });
  });

  group('a code that stops working', () {
    _test('is told by the time the play has its answer, once, and the torrent '
        'plays', (time) {
      for (final service in [_rd, _ad]) {
        final _Setup setup = (service: service, code: _code, name: null);
        _launch(time, _Device(setup: setup), (app) {
          app.read();
          final turned = <DebridStanding>[];
          app.container.listen(
            debridStandingProvider,
            (_, now) => turned.add(now),
          );
          for (var play = 0; play < 2; play++) {
            DebridStanding? atTheAnswer;
            final answer = app.now(
              app.play([_no(service)]).then((answer) {
                atTheAnswer = app.standing;
                return answer;
              }),
            );
            expect(answer, isA<DebridNothing>(), reason: service.label);
            expect(
              atTheAnswer == DebridRefused(service),
              isTrue,
              reason: service.label,
            );
          }
          expect(turned, hasLength(1), reason: service.label);
          expect((turned.single as DebridRefused).service.label, service.label);
        });
      }
    });

    _test('is not what anything else means that a service says', (time) {
      for (final (service, answer) in [
        (_rd, _rdError(14)),
        (_rd, _rdError(34, status: 429)),
        (_rd, _rdError(null, error: 'bad_token', status: 401)),
        (_rd, _page(401)),
        (_rd, _page(503)),
        (_ad, _adError('AUTH_BLOCKED')),
        (_ad, _adError('AUTH_USER_BANNED')),
        (_ad, _page(200)),
        (_tb, _tbError('AUTH_ERROR', status: 500)),
        (_tb, _tbError('AUTH_UNAVAILABLE', status: 503)),
      ]) {
        final _Setup setup = (service: service, code: _code, name: null);
        _launch(time, _Device(setup: setup), (app) {
          expect(app.now(app.play([answer])), isA<DebridNothing>());
          expect(app.standing, isA<DebridConnected>());
        });
      }
    });

    _test('says nothing of the code that was saved meanwhile', (time) {
      _launch(time, _Device(setup: _rdSetup), (app) {
        final gate = Completer<ScriptedAnswer>();
        final play = app.play([ScriptedAnswer.hold(gate)]);
        time.elapse(Duration.zero);
        // The very same code: it is the setup that counts.
        expect(app.save(_rdSetup, _rdUser()), isA<DebridKept>());
        gate.complete(_no(_rd));
        expect(app.now(play), isA<DebridNothing>());
        expect(app.standing, isA<DebridConnected>());
      });
    });

    _test('is still told after an answer that takes nothing: a web page, too '
        'many requests, trouble', (time) {
      for (final (service, setup) in [(_rd, _rdSetup), (_ad, _adSetup)]) {
        _launch(time, _Device(setup: setup), (app) {
          app.now(app.play([_no(service)]));
          for (final (at, answer) in [
            _page(200),
            _page(429),
            _page(503),
            _json(const [1]),
            if (service == _rd) _rdError(34, status: 429),
            if (service == _ad) _adError('MAINTENANCE'),
          ].indexed) {
            expect(app.now(app.play([answer])), isA<DebridNothing>());
            expect(
              app.standing == DebridRefused(service),
              isTrue,
              reason: '${service.label}, answer $at',
            );
          }
        });
      }
    });

    _test('works again: a save says so, and a play that the service takes', (
      time,
    ) {
      _launch(time, _Device(setup: _rdSetup, mark: 'on:premium:'), (app) {
        app.now(app.play([_no(_rd)]));
        expect(app.standing, isA<DebridRefused>());
        expect(app.now(app.play(_linkFrom(_rd))), isA<DebridDirect>());
        expect(
          app.standing ==
              const DebridConnected(_rd, name: 'tester', premium: true),
          isTrue,
        );
        app.now(app.play([_no(_rd)]));
        expect(app.standing, isA<DebridRefused>());
        app.save(_adSetup, _adUser(name: null));
        expect(app.standing == const DebridConnected(_ad), isTrue);
        app.now(app.settings.clear());
        expect(app.standing, isA<DebridOff>());
      });
    });

    _test('stays where it is: TorBox words its no like a fault that passes, so '
        'the next play asks with it again', (time) {
      final _Setup setup = (service: _tb, code: _code, name: _mail);
      final device = _Device(setup: setup, mark: 'on:premium:');
      _launch(time, device, (app) {
        app.read();
        final refused = app.now(app.play([_tbError('AUTH_ERROR')]));
        expect(
          refused,
          isA<DebridNothing>().having((it) => it.why, 'why', DebridWhy.signIn),
        );
        expect(app.standing == const DebridRefused(_tb), isTrue);
        expect(_is(app.read(), setup), isTrue);
        final direct = app.now(
          app.play([
            _json({
              'success': true,
              'data': {
                'torrent_id': 7,
                'details': {
                  'id': 7,
                  'download_finished': true,
                  'download_present': true,
                  'files': [
                    {'id': 0, 'name': 'Film.mkv', 'size': 9},
                  ],
                },
              },
            }),
            _json({'success': true, 'data': 'https://cdn.test/tb.mkv'}),
          ]),
        );
        expect(direct, isA<DebridDirect>());
        expect(
          app.standing ==
              const DebridConnected(_tb, name: _mail, premium: true),
          isTrue,
        );
        expect(device.writes, 0, reason: 'nothing deleted, nothing noted');
      });
    });

    _test('a link that ran out in the middle of a film: a clear no is told, '
        'another service is asked once it is the one, and nobody once debrid '
        'is off', (time) {
      _launch(time, _Device(setup: _rdSetup), (app) {
        String? again(List<ScriptedAnswer> answers) {
          answers.forEach(app.api.enqueue);
          return app.now(
            debridLinkAgain(app.container.read, (
              magnet: _magnet,
              filename: 'Film.mkv',
            ), scope: CallScope()),
          );
        }

        expect(again(_linkFrom(_rd)), 'https://cdn.test/rd.mkv');
        expect(again([_no(_rd)]), isNull);
        expect(app.standing == const DebridRefused(_rd), isTrue);

        app.save(_adSetup, _adUser(name: null));
        expect(again(_linkFrom(_ad)), 'https://cdn.test/ad.mkv');
        expect(app.api.calls.last.uri.host, 'api.alldebrid.com');
        // Its own code, and no other: a bool, since the header holds it.
        for (final call in app.api.calls) {
          final header = '${call.headers['Authorization']}';
          final isOther = call.uri.host == 'api.alldebrid.com';
          expect(
            header.contains(isOther ? _other : _code) &&
                !header.contains(isOther ? _code : _other),
            isTrue,
            reason: 'the header to ${call.uri.host}',
          );
        }

        app.now(app.settings.clear());
        final asked = app.api.calls.length;
        expect(again([]), isNull);
        expect(app.api.calls, hasLength(asked));
      });
    });
  });

  _test('the code is in no text that the app makes of any of it', (time) {
    final device = _Device();
    _launch(time, device, (app) {
      final texts = <String, Object?>{};
      texts['a refusal'] = app.save(_rdSetup, _no(_rd));
      texts['its reason'] = (texts['a refusal']! as DebridNotKept).why;
      texts['a save'] = app.save(_rdSetup, _rdUser());
      texts['the setup'] = app.read();
      texts['the provider'] = app.container.read(debridSettingsProvider);
      texts['the keeper'] = app.container.read(debridKeeperProvider);
      texts['how it stands'] = app.standing;
      app.now(app.play([_no(_rd)]));
      texts['a refused one'] = app.standing;
      texts['the mark'] = app.prefs.peek(PrefKeys.debridMark);
      device.isFull = (_) => true;
      texts['a full disk'] = app.now(app.settings.clear());
      texts['the log'] = _logged();
      for (final MapEntry(key: where, value: text) in texts.entries) {
        expect('$text'.contains(_code), isFalse, reason: where);
        expect('$text'.contains('tester'), isFalse, reason: where);
      }
      expect(_logged(), isNotEmpty);
      for (final call in app.api.calls) {
        expect('${call.uri}'.contains(_code), isFalse, reason: 'an address');
      }
      expect(
        DebridMark.of(app.prefs) == null ||
            !'${app.prefs.peek(PrefKeys.debridMark)}'.contains(_rd.id),
        isTrue,
        reason: 'the mark names no service',
      );
    });
  });
}

/// Everything in the log.
String _logged() => [
  for (final data in talker.history)
    '${data.message} ${data.exception} ${data.error}',
].join('\n');
