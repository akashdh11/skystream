/// How Settings asks each subtitle service whether it takes a key or a
/// sign-in: with what the search sends, and by the answers each is known to
/// give (plan 6E's research, section I).
library;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;
import 'package:skystream/common/accounts/service_check.dart';
import 'package:skystream/features/player/data/subtitle_providers.dart';
import 'package:skystream/features/player/data/subtitle_service_checks.dart';
import 'package:skystream/features/player/domain/entity/subtitle_model.dart'
    show SubtitleProvider;

const _key = 'fixture-key';
const _name = 'fixture-name';
const _mail = 'someone@fixture.test';
const _word = 'fixture-word';

/// A film's subtitle, as OpenSubtitles lists it.
const _found = {
  'data': [
    {
      'id': '1',
      'attributes': {
        'release': 'A film',
        'language': 'en',
        'hearing_impaired': false,
        'files': [
          {'file_id': 11},
        ],
      },
    },
  ],
};

ScriptedAnswer _json(Object body, [int status = 200]) =>
    ScriptedAnswer.json(body, status: status);

/// The app's version, as Settings shows it.
const _version = '3.0.0 +42';

void main() {
  late ScriptedAdapter net;
  late PlayerSubtitleServiceChecks checks;

  setUp(() {
    net = ScriptedAdapter();
    checks = PlayerSubtitleServiceChecks(
      Dio()..httpClientAdapter = net,
      appVersion: _version,
    );
  });

  /// What a request says besides what it asks for.
  Map<String, Object?> headers(RequestOptions sent) => {
    for (final MapEntry(:key, :value) in sent.headers.entries)
      key.toLowerCase(): value,
  };

  /// The first request of a search with [service].
  Future<RequestOptions> firstOf(SubtitleProvider Function(Dio) service) async {
    final searched = ScriptedAdapter();
    await service(Dio()..httpClientAdapter = searched)
        .search(query: 'A film', language: 'en')
        .then<void>((_) {}, onError: (_) {});
    return searched.calls.first;
  }

  test('each is told which version of the app asks', () async {
    for (final check in [
      () => checks.openSubtitles(key: _key, username: '', password: ''),
      () => checks.openSubtitles(key: _key, username: _name, password: _word),
      () => checks.subDl(_key),
      () => checks.subSource(_key),
    ]) {
      final before = net.calls.length;
      net.enqueue(_json(const <String, Object>{}, 403));
      await check();
      expect(net.calls, hasLength(before + 1));
      expect(headers(net.calls.last)['user-agent'], 'SkyStream v3.0.0');
    }
  });

  group('OpenSubtitles', () {
    test('signs in where there is a name and a password, as the search '
        'does', () async {
      net.enqueue(_json({'token': 'fixture-session'}));
      final check = await checks.openSubtitles(
        key: _key,
        username: _name,
        password: _word,
      );
      expect(check, isA<ServiceAccepted>());
      final sent = net.calls.single;
      expect(sent.uri.path, '/api/v1/login');
      expect(sent.data, {'username': _name, 'password': _word});
      final search = await firstOf(
        (dio) => OpenSubtitlesProvider(
          dio,
          appVersion: _version,
          apiKey: _key,
          username: _name,
          password: _word,
        ),
      );
      expect(sent.uri, search.uri);
      expect(sent.data, search.data);
      expect(headers(sent), headers(search));
    });

    test('is asked for a film where there is a key alone, because its list of '
        'languages takes any', () async {
      net.enqueue(_json(_found));
      final check = await checks.openSubtitles(
        key: _key,
        username: '',
        password: '',
      );
      expect(check, isA<ServiceAccepted>());
      final sent = net.calls.single;
      expect(sent.uri.path, '/api/v1/subtitles');
      expect(headers(sent)['api-key'], _key);
      final search = await firstOf(
        (dio) => OpenSubtitlesProvider(dio, appVersion: _version, apiKey: _key),
      );
      expect(sent.uri.path, search.uri.path);
      expect(headers(sent), headers(search));
    });

    test('a name without its password is not a sign-in', () async {
      net.enqueue(_json(_found));
      await checks.openSubtitles(key: _key, username: _name, password: '');
      expect(net.calls.single.uri.path, '/api/v1/subtitles');
    });

    test('says no to a key with a 403 and to a sign-in with a 401', () async {
      for (final (status, why) in [
        (403, ServiceRefusal.key),
        (401, ServiceRefusal.signIn),
      ]) {
        net.enqueue(
          _json({'message': 'You cannot consume this service'}, status),
        );
        final check = await checks.openSubtitles(
          key: _key,
          username: _name,
          password: _word,
        );
        expect('$check', 'ServiceRefused(${why.name})');
      }
    });

    test(
      'blames nobody when it is the key of the app that it does not take',
      () async {
        net.enqueue(_json({'message': 'You cannot consume this service'}, 403));
        final check = await checks.openSubtitles(
          key: '',
          username: _name,
          password: _word,
        );
        expect('$check', 'ServiceNotChecked(unreadable, null)');
      },
    );

    test('has no key of its own in a build without one', () {
      expect(checks.openSubtitlesBuiltIn, isFalse);
    });
  });

  group('SubDL', () {
    test('is asked for a film with the key where the search puts it', () async {
      net.enqueue(_json({'status': true, 'subtitles': <Object>[]}));
      expect(await checks.subDl(_key), isA<ServiceAccepted>());
      final sent = net.calls.single;
      final search = await firstOf(
        (dio) => SubDLProvider(dio, appVersion: _version, apiKey: _key),
      );
      expect(sent.uri.host, search.uri.host);
      expect(sent.uri.path, search.uri.path);
      expect(sent.uri.queryParameters['api_key'], _key);
      expect(search.uri.queryParameters['api_key'], _key);
      expect(headers(sent), headers(search));
    });

    test('says no to a key with a 403', () async {
      net.enqueue(_json({'status': false, 'error': 'not_authorized'}, 403));
      expect('${await checks.subDl(_key)}', 'ServiceRefused(key)');
    });

    test('hands out the key of an account', () async {
      net
        ..enqueue(_json({'token': 'fixture-session'}))
        ..enqueue(_json({'api_key': _key}));
      final (:key, :check) = await checks.fetchSubDlKey(
        email: _mail,
        password: _word,
      );
      expect(key, _key);
      expect(check, isA<ServiceAccepted>());
      expect(net.calls.first.data, {'email': _mail, 'password': _word});
      expect(net.calls, hasLength(2));
    });

    test('tells a wrong sign-in from an account without a key, and both from '
        'no answer', () async {
      for (final (answers, means) in [
        (
          [
            _json({'error': 'Wrong'}, 401),
          ],
          'ServiceRefused(signIn)',
        ),
        // It may say so with a 200.
        (
          [
            _json({'error': 'Wrong'}),
          ],
          'ServiceRefused(signIn)',
        ),
        (
          [
            _json({'token': 'fixture-session'}),
            _json({'api_key': null}),
          ],
          'ServiceRefused(noKey)',
        ),
        (
          [
            _json({'token': 'fixture-session'}),
            _json({'error': 'Sorry'}, 500),
          ],
          'ServiceNotChecked(unreadable, null)',
        ),
        // The sign-in was taken, so this no isn't about it.
        (
          [
            _json({'token': 'fixture-session'}),
            _json({'error': 'Wrong'}, 403),
          ],
          'ServiceNotChecked(unreadable, null)',
        ),
        (
          [ScriptedAnswer.error(DioExceptionType.connectionError)],
          'ServiceNotChecked(noAnswer, null)',
        ),
        (
          [
            _json({'token': 'fixture-session'}),
            ScriptedAnswer.error(DioExceptionType.connectionError),
          ],
          'ServiceNotChecked(noAnswer, null)',
        ),
      ]) {
        answers.forEach(net.enqueue);
        final (:key, :check) = await checks.fetchSubDlKey(
          email: _mail,
          password: _word,
        );
        expect(key, isNull);
        expect('$check', means);
      }
    });
  });

  group('SubSource', () {
    test('is asked for a film with the key where the search puts it', () async {
      net.enqueue(_json({'data': <Object>[]}));
      expect(await checks.subSource(_key), isA<ServiceAccepted>());
      final sent = net.calls.single;
      final search = await firstOf(
        (dio) => SubSourceProvider(dio, appVersion: _version, apiKey: _key),
      );
      expect(sent.uri.path, search.uri.path);
      expect(headers(sent)['x-api-key'], _key);
      expect(headers(sent), headers(search));
    });

    test('says no to a key with a 401', () async {
      net.enqueue(_json({'error': 'Invalid API key'}, 401));
      expect('${await checks.subSource(_key)}', 'ServiceRefused(key)');
    });
  });
}
