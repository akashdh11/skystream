// What GitHub's answers mean, and when the app asks (plan 6F, ruling R14).
import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/updates/release.dart';
import 'package:skystream/common/updates/update_check.dart';
import 'package:version/version.dart';

const String _page = 'https://github.example/releases/v3.1.0';

/// A release as GitHub describes one, tagged [tag].
Map<String, Object?> _json({
  Object? tag = 'v3.1.0',
  Object? page = _page,
  Object? body = '## New',
  Object? assets,
}) => {
  'tag_name': tag,
  'html_url': page,
  'body': body,
  'draft': false,
  'assets':
      assets ??
      [
        {
          'name': 'skystream-linux-x64-3.1.0.deb',
          'browser_download_url': 'https://files.example/a.deb',
          'size': 1234,
          'digest': 'sha256:${'AB' * 32}',
        },
      ],
};

void main() {
  late ScriptedAdapter adapter;
  late Dio dio;

  setUp(() {
    adapter = ScriptedAdapter();
    dio = Dio()..httpClientAdapter = adapter;
  });
  tearDown(() => dio.close());

  Future<UpdateAnswer> ask({String own = '3.0.0'}) =>
      UpdateCheck(dio: dio, own: Version.parse(own)).ask();

  Future<UpdateProblem?> problemOf(ScriptedAnswer answer) async {
    adapter.enqueue(answer);
    return switch (await ask()) {
      NoUpdateAnswer(:final problem) => problem,
      _ => null,
    };
  }

  group('the release', () {
    test('what the app keeps of it', () {
      final release = AppRelease.tryParse(_json())!;
      final file = release.files.single;
      expect(
        [release.tag, release.version, '${release.page}', release.notes],
        ['v3.1.0', Version(3, 1, 0), _page, '## New'],
      );
      expect(
        [file.name, '${file.address}', file.size, file.sha256],
        [
          'skystream-linux-x64-3.1.0.deb',
          'https://files.example/a.deb',
          1234,
          'ab' * 32,
        ],
      );
    });

    test('nothing without a version or a secure page', () {
      expect([
        for (final json in <Object?>[
          null,
          'no',
          const <Object?>[],
          _json(tag: 'nightly'),
          _json(tag: null),
          _json(page: 'http://github.example/a'),
          _json(page: 'javascript:alert(1)'),
          _json(page: null),
        ])
          AppRelease.tryParse(json),
      ], everyElement(isNull));
    });

    test('odd parts cost only themselves', () {
      final release = AppRelease.tryParse(
        _json(
          body: null,
          assets: [
            7,
            {'name': 'no-address.apk'},
            {'name': 'plain.apk', 'browser_download_url': 'http://a.example/a'},
            {
              'name': 'a.apk',
              'browser_download_url': 'https://files.example/a.apk',
              'size': 0,
              'digest': 'md5:12',
            },
          ],
        ),
      )!;
      expect(release.notes, '');
      final file = release.files.single;
      expect([file.name, file.size, file.sha256], ['a.apk', null, null]);
      expect(AppRelease.tryParse(_json(assets: 'none'))!.files, isEmpty);
    });

    test('a tag with a v, without, with a suffix, or that is none', () {
      expect([
        for (final tag in ['v3.1.0', 'V3.1.0', '3.1.0', ' v3.1.0 '])
          versionOfTag(tag),
      ], everyElement(Version(3, 1, 0)));
      expect(versionOfTag('v3.1.0-beta.1')! < Version(3, 1, 0), isTrue);
      expect([versionOfTag('latest'), versionOfTag('')], [null, null]);
    });
  });

  group('the answer', () {
    test('a newer release', () async {
      adapter.enqueue(ScriptedAnswer.json(_json()));
      final answer = await ask() as NewerRelease;
      expect(answer.release.tag, 'v3.1.0');
      final call = adapter.calls.single;
      expect(call.uri, UpdateCheck.address);
      expect(call.headers[Headers.acceptHeader], 'application/vnd.github+json');
      expect(call.headers['X-GitHub-Api-Version'], '2022-11-28');
    });

    test('none: the same version, an older one, the beta of our own', () async {
      for (final tag in ['v3.1.0', 'v3.0.9', 'v3.1.0-beta.2']) {
        adapter.enqueue(ScriptedAnswer.json(_json(tag: tag)));
        expect(await ask(own: '3.1.0'), isA<UpToDate>(), reason: tag);
      }
    });

    test('none: a pre-release, by its tag or by GitHub\'s mark', () async {
      for (final json in [
        _json(tag: 'v3.2.0-beta.1'),
        {..._json(), 'prerelease': true},
      ]) {
        adapter.enqueue(ScriptedAnswer.json(json));
        expect(await ask(), isA<UpToDate>());
      }
    });

    test('a beta hears of the version it was for', () async {
      adapter.enqueue(ScriptedAnswer.json(_json()));
      expect(await ask(own: '3.1.0-beta.2'), isA<NewerRelease>());
    });

    test('too many questions from this network', () async {
      expect([
        await problemOf(ScriptedAnswer.json(const {}, status: 429)),
        await problemOf(
          ScriptedAnswer.json(
            const {},
            status: 403,
            headers: {
              'x-ratelimit-remaining': ['0'],
            },
          ),
        ),
        await problemOf(
          ScriptedAnswer.json(
            const {},
            status: 403,
            headers: {
              'retry-after': ['60'],
            },
          ),
        ),
      ], everyElement(UpdateProblem.tooMany));
    });

    test('a refusal that is no limit, a server in trouble', () async {
      expect([
        await problemOf(ScriptedAnswer.json(const {}, status: 403)),
        await problemOf(ScriptedAnswer.json(const {}, status: 404)),
        await problemOf(ScriptedAnswer.json(const {}, status: 502)),
        await problemOf(ScriptedAnswer.error(DioExceptionType.receiveTimeout)),
        await problemOf(ScriptedAnswer.error(DioExceptionType.badCertificate)),
      ], everyElement(UpdateProblem.noAnswer));
    });

    test('no network', () async {
      expect(
        await problemOf(ScriptedAnswer.error(DioExceptionType.connectionError)),
        UpdateProblem.noNetwork,
      );
    });

    test('a sign-in page of a hotel, broken JSON, another shape', () async {
      expect([
        await problemOf(
          ScriptedAnswer.bytes(
            utf8.encode('<html>Welcome</html>'),
            headers: {
              Headers.contentTypeHeader: ['text/html'],
            },
          ),
        ),
        await problemOf(
          ScriptedAnswer.bytes(
            utf8.encode('{"tag_name": "v3.'),
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          ),
        ),
        await problemOf(ScriptedAnswer.json(const ['v3.1.0'])),
      ], everyElement(UpdateProblem.unreadable));
    });

    test('one that never comes is given up, and let go of', () {
      fakeAsync((async) {
        adapter.enqueue(ScriptedAnswer.hold(Completer()));
        UpdateAnswer? answer;
        unawaited(ask().then((value) => answer = value));
        async.elapse(UpdateCheck.patience - const Duration(seconds: 1));
        expect(answer, isNull);
        async.elapse(const Duration(seconds: 1));
        expect((answer! as NoUpdateAnswer).problem, UpdateProblem.noAnswer);
        expect(adapter.cancels, 1);
      });
    });
  });

  test('the next check comes 20 to 28 hours later, by itself the same after a '
      'restart, and spread over all copies of the app', () {
    final start = DateTime(2026, 12, 22, 9);
    final waits = [
      for (var i = 0; i < 1000; i++)
        nextUpdateCheck(start.add(Duration(milliseconds: 7919 * i)))
            .difference(start.add(Duration(milliseconds: 7919 * i))),
    ];
    expect(
      waits,
      everyElement(
        allOf(
          greaterThanOrEqualTo(const Duration(hours: 20)),
          lessThan(const Duration(hours: 28)),
        ),
      ),
    );
    expect(nextUpdateCheck(start), nextUpdateCheck(start));
    // Each of the eight hours has its part of them.
    for (var hour = 20; hour < 28; hour++) {
      expect(
        waits.where((wait) => wait.inHours == hour).length,
        greaterThan(60),
        reason: 'the $hour. hour',
      );
    }
  });
}
