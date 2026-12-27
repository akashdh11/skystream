// The CloudStream runtime's web port (plan 2F-7, Rulings 2F-41 to 2F-45):
// what a new engine is told before any call, the clearances told again 300 ms
// after a burst of changes and the language at once, the engine's site
// bookkeeping and web requests routed to the port and answered, the check
// source with the port's sites and moves, and log lines that carry no secret.
// Each test runs the client's real worker isolate, with the engine played by
// the rig (cloudstream_rig.dart) and the app's side by [_Web].
//
// Every value a log line must never carry (cookies, agents, header values,
// bodies, addresses' paths and queries) holds [_secret], and every test's log
// lines are checked for it, and for a full address, after the test.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/cloudstream/cloudstream_web_link.dart';

import 'cloudstream_rig.dart';

/// What every value a log line must never carry holds.
const _secret = 'SECRET';

/// An address with more than its host: a path, query or fragment that
/// `redactAndCut` did not cut to `/…`.
final _fullAddress = RegExp(
  r'[a-z][a-z0-9+.\-]*://[^\s/?#]+[/?#](?!…)',
  caseSensitive: false,
);

/// A rig whose runtime has [web] as its port (none when null), on a lane of
/// 3. Its log lines are checked after the rig has closed.
CloudStreamRig _rig([CloudStreamWeb? web]) {
  late final CloudStreamRig rig;
  addTearDown(() => _expectNoSecrets(rig.logs));
  rig = cloudStreamRig(lane: 3, web: web);
  return rig;
}

void _expectNoSecrets(Iterable<String> lines) {
  for (final line in lines) {
    expect(line.toUpperCase(), isNot(contains(_secret)), reason: line);
    expect(line, isNot(matches(_fullAddress)), reason: line);
  }
}

/// A clearance snapshot of one site, [cookie] its clearance's value.
Map<String, Object?> _snapshot(
  String cookie, {
  Map<String, String> moves = const {},
}) => {
  'sites': [
    {
      'site': 'a.test',
      'cookies': {'cf_clearance': '$_secret-$cookie'},
      'userAgent': '$_secret-agent/1.0',
    },
  ],
  'moves': moves,
};

/// The method of each request [engine] was sent, `hello` left out.
List<String> _methods(FakeEngine engine) => [
  for (final request in engine.requests)
    if (request.method != 'hello') request.method,
];

void main() {
  group('what a new engine is told (Ruling 2F-41)', () {
    test('before its first call, it is told the repositories, the language '
        'and the clearances, in that order, each waited for: a call that '
        'comes meanwhile waits too', () async {
      final web = _Web();
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        final b = rig.register('B');
        rig.held.add('setLanguage');
        final first = rig.search(a);
        expect((await rig.next('setRepositories')).params, {
          'repositories': web.repos,
        });
        final language = await rig.next('setLanguage');
        expect(language.params, {'language': 'hi'});
        final second = rig.search(b);
        await rig.settle();
        expect(
          rig.requestsOf('setClearances'),
          isEmpty,
          reason: 'each is waited for',
        );
        expect(rig.loads, isEmpty, reason: 'no call goes before them');
        language.answer({'language': 'hi'});
        expect((await rig.next('setClearances')).params, web.snapshot);
        for (final id in [a, b]) {
          (await rig.next(
            'search',
            path: rig.pathOf(id),
          )).answer({'items': <Object?>[]});
        }
        await Future.wait([first, second]);
        expect(rig.starts, 1);
        expect(_methods(rig.engine).take(3), [
          'setRepositories',
          'setLanguage',
          'setClearances',
        ]);
        expect(_methods(rig.engine).skip(3).toSet(), {'loadPlugin', 'search'});
      });
    });

    test('a send that fails is logged by its label, and the next goes on: '
        "the port's throw, the engine's error, and the 10 s bound; the "
        'start never fails for them', () async {
      final web = _Web()..repositoriesFailure = StateError('$_secret-repos');
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        rig
          ..failing['setLanguage'] = (
            'java.lang.IllegalStateException',
            '$_secret-language',
          )
          ..held.add('setClearances');
        final call = rig.search(a);
        final clearances = await rig.next('setClearances');
        await rig.settle();
        expect(rig.loads, isEmpty);
        await rig.time.advance(const Duration(seconds: 9));
        await rig.settle();
        expect(rig.loads, isEmpty, reason: 'still within its 10 s');
        await rig.time.advance(const Duration(seconds: 1));
        (await rig.next('search')).answer({'items': <Object?>[]});
        expect(await call, {'items': <Object?>[]});
        expect(
          rig.requestsOf('setRepositories'),
          isEmpty,
          reason: 'the port gave none',
        );
        expect(clearances.answered, isFalse);
        for (final label in ['repositories', 'language', 'clearances']) {
          expect(
            rig.logs.where((line) => line.contains(label)),
            hasLength(1),
            reason: label,
          );
        }
        expect(rig.starts, 1);
      });
    });

    test('every engine is told: one started after the first died is told '
        'the values of the moment', () async {
      final web = _Web();
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        rig.engine.die('engine exited with code 1');
        await rig.eventually(() => rig.reports.isNotEmpty);
        web
          ..current = 'kn'
          ..snapshot = _snapshot('second');
        await rig.loadThroughCall(a);
        expect(rig.engines, hasLength(2));
        final second = rig.engines.last;
        expect(_methods(second).take(3), [
          'setRepositories',
          'setLanguage',
          'setClearances',
        ]);
        final told = {
          for (final request in second.requests) request.method: request,
        };
        expect(told['setLanguage']!.params, {'language': 'kn'});
        expect(told['setClearances']!.params, _snapshot('second'));
      });
    });

    test('with no port, a new engine is told nothing, and a web request is '
        'answered with nothing at once', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        expect(_methods(rig.engine), ['loadPlugin', 'search']);
        rig.engine.emit({
          'event': 'webRequest',
          'rid': 4,
          'op': 'solve',
          'url': 'https://a.test/$_secret-path',
        });
        expect((await rig.next('webReply')).params, {'rid': 4});
      });
    });
  });

  group('changes (Ruling 2F-42)', () {
    test('a burst of clearance changes inside 300 ms is told once, with the '
        'latest', () async {
      final web = _Web();
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        expect(rig.requestsOf('setClearances'), hasLength(1));
        web.changeClearances(_snapshot('one'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
        web.changeClearances(_snapshot('two'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
        web.changeClearances(_snapshot('three'));
        await rig.eventually(() => rig.requestsOf('setClearances').length > 1);
        await Future<void>.delayed(const Duration(milliseconds: 400));
        expect(rig.requestsOf('setClearances'), hasLength(2));
        expect(rig.requestsOf('setClearances').last.params, _snapshot('three'));
        web.changeClearances(_snapshot('four'));
        await rig.eventually(() => rig.requestsOf('setClearances').length > 2);
        expect(rig.requestsOf('setClearances').last.params, _snapshot('four'));
      });
    });

    test('a change of language is told at once, each one', () async {
      final web = _Web();
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        web
          ..changeLanguage('kn')
          ..changeLanguage('pt-BR');
        await rig.eventually(() => rig.requestsOf('setLanguage').length == 3);
        expect(
          [for (final r in rig.requestsOf('setLanguage')) r.params],
          [
            {'language': 'hi'},
            {'language': 'kn'},
            {'language': 'pt-BR'},
          ],
        );
      });
    });

    test('a change while no engine runs is told to nobody; the next engine '
        'is told the values of the moment', () async {
      final web = _Web();
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        web
          ..changeClearances(_snapshot('before'))
          ..changeLanguage('kn');
        await Future<void>.delayed(const Duration(milliseconds: 400));
        expect(rig.starts, 0);
        expect(rig.requests, isEmpty);
        await rig.loadThroughCall(a);
        expect(rig.requestsOf('setLanguage').single.params, {'language': 'kn'});
        expect(
          rig.requestsOf('setClearances').single.params,
          _snapshot('before'),
        );
        rig.engine.die('engine exited with code 1');
        await rig.eventually(() => rig.reports.isNotEmpty);
        final first = _methods(rig.engine);
        web
          ..changeClearances(_snapshot('meanwhile'))
          ..changeLanguage('ta');
        await Future<void>.delayed(const Duration(milliseconds: 400));
        expect(_methods(rig.engine), first, reason: 'it died');
        expect(rig.starts, 1);
      });
    });

    test('the runtime listens once, and close lets go', () async {
      final web = _Web();
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        rig.engine.die('engine exited with code 1');
        await rig.eventually(() => rig.reports.isNotEmpty);
        await rig.loadThroughCall(a);
        expect(rig.starts, 2);
        expect(web.clearanceReads, 1);
        expect(web.languageReads, 1);
        expect(web.listened, isTrue);
        web.changeClearances(_snapshot('pending'));
        await rig.runtime.close();
        expect(web.listened, isFalse);
        web.changeLanguage('kn');
        await Future<void>.delayed(const Duration(milliseconds: 400));
        expect(rig.requestsOf('setClearances'), hasLength(2));
        expect(rig.requestsOf('setLanguage'), hasLength(2));
      });
    });
  });

  group('repositories (plan 2H-7, Ruling 2H-15)', () {
    test('repositoriesChanged re-sends to the running engine, and to none '
        'when stopped: it never starts an engine to send', () async {
      final web = _Web();
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        rig.runtime.repositoriesChanged();
        await rig.settle();
        expect(rig.starts, 0, reason: 'no engine is started to tell it');
        expect(rig.requests, isEmpty);
        await rig.loadThroughCall(a);
        expect(rig.requestsOf('setRepositories'), hasLength(1));
        web.repos = [
          {'url': 'https://two.test/$_secret-path/repo.json', 'name': 'Two'},
        ];
        rig.runtime.repositoriesChanged();
        await rig.eventually(
          () => rig.requestsOf('setRepositories').length == 2,
        );
        expect(rig.requestsOf('setRepositories').last.params, {
          'repositories': web.repos,
        });
        rig.engine.die('engine exited with code 1');
        await rig.eventually(() => rig.reports.isNotEmpty);
        rig.runtime.repositoriesChanged();
        await rig.settle();
        expect(rig.requestsOf('setRepositories'), hasLength(2));
        expect(rig.starts, 1, reason: 'still none started to tell it');
        await rig.loadThroughCall(a);
        expect(rig.requestsOf('setRepositories').last.params, {
          'repositories': web.repos,
        }, reason: 'the next engine is told them as it starts');
      });
    });

    test('with no port, repositoriesChanged tells nobody', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        rig.runtime.repositoriesChanged();
        await rig.settle();
        expect(rig.requestsOf('setRepositories'), isEmpty);
      });
    });

    test("a repositoryAdded event surfaces with its plugin's id, and "
        'repositoriesAdded ends at close', () async {
      final rig = _rig(_Web());
      await rig.run(() async {
        final added = <CloudStreamRepositoryAdded>[];
        var ended = false;
        final listening = rig.runtime.repositoriesAdded.listen(
          added.add,
          onDone: () => ended = true,
        );
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        rig.engine
          ..emit({
            'event': 'repositoryAdded',
            'url': 'https://mega.test/$_secret-path/repo.json',
            'name': 'Mega',
            'iconUrl': 'https://mega.test/$_secret-path/icon.png',
            'plugin': rig.pathOf(a),
          })
          ..emit({
            'event': 'repositoryAdded',
            'url': 'https://other.test/$_secret-path/repo.json',
            'plugin': '/data/cloudstream/plugins/elsewhere/Other.cs3',
          })
          ..emit({'event': 'repositoryAdded', 'name': 'No address'});
        await rig.heardEvents();
        await rig.eventually(() => added.length == 2);
        await rig.settle();
        expect(
          [for (final event in added) (event.url, event.name, event.plugin)],
          [
            ('https://mega.test/$_secret-path/repo.json', 'Mega', a),
            ('https://other.test/$_secret-path/repo.json', null, null),
          ],
        );
        await rig.runtime.close();
        await rig.eventually(() => ended);
        await listening.cancel();
      });
    });
  });

  group('events (Ruling 2F-43)', () {
    test('siteMoved, siteMoveDropped and siteBrowserOnly reach the port; one '
        'it fails on is logged, and the next still reaches it', () async {
      final web = _Web();
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        rig.engine
          ..emit({
            'event': 'siteMoved',
            'from': 'https://a.test/$_secret-from',
            'to': 'https://b.test/$_secret-to',
          })
          ..emit({
            'event': 'siteMoveDropped',
            'from': 'https://c.test/$_secret-dropped',
          })
          ..emit({
            'event': 'siteBrowserOnly',
            'url': 'https://d.test/$_secret-page',
          });
        await rig.heardEvents();
        expect(web.moved, [
          ('https://a.test/$_secret-from', 'https://b.test/$_secret-to'),
        ]);
        expect(web.dropped, ['https://c.test/$_secret-dropped']);
        expect(web.browserOnly, ['https://d.test/$_secret-page']);
        web.siteFailure = StateError('$_secret-site');
        rig.engine.emit({
          'event': 'siteBrowserOnly',
          'url': 'https://e.test/$_secret-page',
        });
        await rig.heardEvents();
        expect(rig.logs.where((line) => line.contains('siteBrowserOnly')), [
          isNotEmpty,
        ]);
        web.siteFailure = null;
        rig.engine.emit({
          'event': 'siteMoveDropped',
          'from': 'https://f.test/$_secret-dropped',
        });
        await rig.heardEvents();
        expect(web.dropped, hasLength(2));
      });
    });

    test('a solve and a fetch reach the port with personWaiting and the '
        'check source as v2 had them, and each answer goes back with its rid '
        "as the engine's webReply", () async {
      final web = _Web();
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        final alpha = CloudStreamProviderId.format(a, 'A');
        await rig.loadThroughCall(a);
        final details = rig.search(a, method: 'load');
        final loading = await rig.next('load');
        rig.engine.emit({
          'event': 'webRequest',
          'rid': 7,
          'op': 'solve',
          'url': 'https://www.a.test/$_secret-path',
          'failed': {'cf_clearance': '$_secret-old'},
        });
        final solve = await web.asked(1, rig);
        expect(solve.request['op'], 'solve');
        expect(solve.request['rid'], 7);
        expect(solve.request['failed'], {'cf_clearance': '$_secret-old'});
        expect(solve.personWaiting, isTrue, reason: 'a load is in flight');
        expect(solve.checkSource, alpha);
        expect(solve.onRequest, isNull, reason: 'only a resolve has a page');
        expect(solve.onScript, isNull);
        solve.reply.complete({
          'cookies': {'cf_clearance': '$_secret-new'},
          'userAgent': '$_secret-agent/2.0',
          'earned': true,
        });
        expect((await rig.next('webReply')).params, {
          'rid': 7,
          'cookies': {'cf_clearance': '$_secret-new'},
          'userAgent': '$_secret-agent/2.0',
          'earned': true,
        });
        loading.answer(<String, Object?>{});
        await details;

        final search = rig.search(a);
        final searching = await rig.next('search');
        rig.engine.emit({
          'event': 'webRequest',
          'rid': 8,
          'op': 'fetch',
          'url': 'https://a.test/api?$_secret-query',
          'method': 'POST',
          'headers': {'X-Token': '$_secret-header'},
          'body': '$_secret-body',
        });
        final fetch = await web.asked(2, rig);
        expect(fetch.request['op'], 'fetch');
        expect(fetch.request['body'], '$_secret-body');
        expect(fetch.personWaiting, isFalse, reason: 'only a search runs');
        expect(fetch.checkSource, alpha);
        fetch.reply.complete({
          'status': 200,
          'url': 'https://a.test/api',
          'headers': {'content-type': 'text/html'},
          'body': '$_secret-page',
        });
        expect((await rig.next('webReply')).params, {
          'rid': 8,
          'status': 200,
          'url': 'https://a.test/api',
          'headers': {'content-type': 'text/html'},
          'body': '$_secret-page',
        });
        searching.answer(<String, Object?>{});
        await search;
      });
    });

    // Plan 4A, Ruling 4A-R7: a check opens by itself only while the call that
    // met it still waits. The engine doesn't say whose a request is, so the
    // titles opening as it comes stand for its own.
    test('a solve asks whether a title that was opening as it came still is: '
        'not once the person left it, though they open the next', () async {
      final web = _Web();
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        Future<_Ask> solve(int rid) {
          rig.engine.emit({
            'event': 'webRequest',
            'rid': rid,
            'op': 'solve',
            'url': 'https://www.a.test/',
          });
          return web.asked(rid, rig);
        }

        final searching = rig.search(a);
        final search = await rig.next('search');
        expect((await solve(1)).stillWaiting, isNull, reason: 'nobody waits');
        search.answer(<String, Object?>{});
        await searching;

        final scope = CallScope();
        final left = failureOf(rig.search(a, method: 'load', scope: scope));
        final waits = (await solve(2)).stillWaiting!;
        expect(waits(), isTrue);
        final next = rig.search(a, method: 'load');
        scope.cancel();
        expect(await left, isA<ExtensionCancelled>());
        expect(rig.runtime.personWaiting, isTrue, reason: 'the next one opens');
        expect(waits(), isFalse);
        expect((await solve(3)).stillWaiting!(), isTrue);

        for (final ask in web.asks) {
          ask.reply.complete(const {});
        }
        for (var i = 0; i < 2; i++) {
          (await rig.next('load')).answer(<String, Object?>{});
        }
        await next;
      });
    });

    // Task 4B-10.
    test('a solve asks nobody for links asked for ahead of time, and they '
        'don\'t stand for a person who left', () async {
      final web = _Web();
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        Future<_Ask> solve(int rid) {
          rig.engine.emit({
            'event': 'webRequest',
            'rid': rid,
            'op': 'solve',
            'url': 'https://www.a.test/',
          });
          return web.asked(rid, rig);
        }

        final ahead = rig.search(
          a,
          method: 'loadLinks',
          priority: CallPriority.background,
        );
        final quiet = await rig.next('loadLinks');
        final nobodys = await solve(1);
        expect(nobodys.personWaiting, isFalse);
        expect(nobodys.stillWaiting, isNull);

        final scope = CallScope();
        final left = failureOf(rig.search(a, method: 'load', scope: scope));
        await rig.next('load');
        final waits = (await solve(2)).stillWaiting!;
        expect(waits(), isTrue);
        scope.cancel();
        expect(await left, isA<ExtensionCancelled>());
        expect(waits(), isFalse, reason: 'the quiet call runs on');

        for (final ask in web.asks) {
          ask.reply.complete(const {});
        }
        quiet.answer(<String, Object?>{});
        await ahead;
      });
    });

    test("a resolve hands the engine its page's requests and its script's "
        'results while the page lives, then is answered with nothing once the '
        "app is done with it (the engine's webAnswer)", () async {
      final web = _Web();
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        rig.capturedDone.add('https://cdn.test/master.m3u8');
        rig.engine.emit({
          'event': 'webRequest',
          'rid': 9,
          'op': 'resolve',
          'url': 'https://host.test/embed/$_secret-path',
          'headers': {'Referer': 'https://a.test/$_secret-referer'},
          'script': 'document.title',
          'timeoutMs': 60000,
        });
        final resolve = await web.asked(1, rig);
        expect(resolve.request['script'], 'document.title');
        expect(await resolve.onOpened!(), isTrue, reason: 'it still waits');
        rig.pagesUnwanted = true;
        expect(await resolve.onOpened!(), isFalse, reason: 'it has gone');
        expect(
          [for (final r in rig.requestsOf('webStarted')) r.params],
          [
            {'rid': 9},
            {'rid': 9},
          ],
        );
        expect(
          await resolve.onRequest!('https://host.test/player.js', 'GET'),
          isFalse,
        );
        expect(
          await resolve.onRequest!('https://cdn.test/master.m3u8', null),
          isTrue,
          reason: 'the engine has what it waited for',
        );
        await resolve.onScript!('"Player"');
        expect(rig.requestsOf('webReply'), isEmpty, reason: 'the page lives');
        resolve.reply.complete(const {});
        expect((await rig.next('webReply')).params, {'rid': 9});
        expect(
          [for (final r in rig.requestsOf('webCaptured')) r.params],
          [
            {'rid': 9, 'url': 'https://host.test/player.js', 'method': 'GET'},
            {'rid': 9, 'url': 'https://cdn.test/master.m3u8'},
          ],
        );
        expect(rig.requestsOf('webScript').single.params, {
          'rid': 9,
          'result': '"Player"',
        });
      });
    });

    test("a resolve's callbacks are void once its answer has gone: a request "
        'or a script result its page reports late reaches the engine no '
        'more, and the page is told to close', () async {
      final web = _Web();
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        rig.engine.emit({
          'event': 'webRequest',
          'rid': 12,
          'op': 'resolve',
          'url': 'https://host.test/embed/$_secret-path',
          'headers': <String, Object?>{},
          'timeoutMs': 60000,
        });
        final resolve = await web.asked(1, rig);
        resolve.reply.complete(const {});
        expect((await rig.next('webReply')).params, {'rid': 12});
        expect(await resolve.onOpened!(), isFalse, reason: 'it has ended');
        expect(
          await resolve.onRequest!('https://host.test/late.js', 'GET'),
          isTrue,
          reason: 'the resolve has ended: its page closes',
        );
        await resolve.onScript!('"late"');
        await rig.heardEvents();
        expect(rig.requestsOf('webStarted'), isEmpty);
        expect(rig.requestsOf('webCaptured'), isEmpty);
        expect(rig.requestsOf('webScript'), isEmpty);
      });
    });

    test('an answer whose engine stopped meanwhile goes to no engine, the '
        'next one included; it logs nothing and throws nothing', () async {
      final web = _Web();
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        rig.engine.emit({
          'event': 'webRequest',
          'rid': 13,
          'op': 'solve',
          'url': 'https://a.test/$_secret-path',
        });
        final solve = await web.asked(1, rig);
        rig.engine.die('engine exited with code 1');
        await rig.eventually(() => rig.reports.isNotEmpty);
        await rig.loadThroughCall(a);
        expect(rig.engines, hasLength(2));
        final lines = rig.logs.length;
        solve.reply.complete({
          'cookies': {'cf_clearance': '$_secret-late'},
          'userAgent': '$_secret-agent/1.0',
          'earned': true,
        });
        await rig.settle();
        await rig.heardEvents();
        expect(rig.requestsOf('webReply'), isEmpty);
        expect(rig.logs.skip(lines), isEmpty);
      });
    });

    test('a port that fails still answers the engine at once, with nothing, '
        'so no extension thread waits out its 90 s; the failure is logged by '
        'its op', () async {
      final web = _Web();
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        web.answerFailure = StateError('$_secret-answer');
        rig.engine.emit({
          'event': 'webRequest',
          'rid': 10,
          'op': 'fetch',
          'url': 'https://a.test/$_secret-path',
          'method': 'GET',
          'headers': <String, Object?>{},
        });
        expect((await rig.next('webReply')).params, {'rid': 10});
        expect(rig.logs.where((line) => line.contains('fetch')), hasLength(1));
      });
    });

    test("the page ops are the pages' link's (plan 2F-11, Ruling 2F-74): the "
        'port hears nothing of them and the web link logs none; with no '
        'pages, the page is answered closed and an eval null', () async {
      final web = _Web();
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final ops = {
          'page': {
            'session': 1,
            'node': 2,
            'url': 'https://a.test/$_secret-page',
            'headers': {'Cookie': '$_secret-cookie'},
            'userAgent': '$_secret-agent',
            'interfaces': <String, Object?>{},
          },
          'navigate': {
            'url': 'https://a.test/$_secret-next',
            'headers': <String, Object?>{},
          },
          'closePage': <String, Object?>{},
          'eval': {'page': 11, 'script': '$_secret-script'},
        };
        var rid = 20;
        for (final MapEntry(key: op, value: fields) in ops.entries) {
          rig.engine.emit({
            'event': 'webRequest',
            'rid': rid++,
            'op': op,
            ...fields,
          });
        }
        expect((await rig.next('webReply')).params, {
          'rid': 23,
          'result': 'null',
        });
        await rig.heardEvents();
        expect(web.asks, isEmpty);
        expect(rig.requestsOf('webPage').single.params, {
          'rid': 20,
          'type': 'closed',
        });
        for (final op in ops.keys) {
          expect(
            rig.logs.where((line) => line.contains('($op)')),
            isEmpty,
            reason: op,
          );
        }
        expect(rig.logs.where((line) => line.contains('cannot read')), isEmpty);
      });
    });

    test('an engine that is no longer the current one is not heard', () async {
      final web = _Web();
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final first = rig.engine;
        first.die('engine exited with code 1');
        await rig.eventually(() => rig.reports.isNotEmpty);
        await rig.loadThroughCall(a);
        first
          ..emit({
            'event': 'siteBrowserOnly',
            'url': 'https://a.test/$_secret-old',
          })
          ..emit({
            'event': 'webRequest',
            'rid': 30,
            'op': 'solve',
            'url': 'https://a.test/$_secret-old',
          });
        rig.engine.emit({
          'event': 'siteBrowserOnly',
          'url': 'https://b.test/$_secret-new',
        });
        await rig.heardEvents();
        expect(web.browserOnly, ['https://b.test/$_secret-new']);
        expect(web.asks, isEmpty);
        expect(rig.requestsOf('webReply'), isEmpty);
      });
    });
  });

  group('the check source (Ruling 2F-44)', () {
    test("with a port it is v2's: the provider in flight whose site, by the "
        "port's sites, or a site it moved to by the port's moves, the address "
        'is on; else the only one in flight; else cs3', () async {
      final web = _Web()
        ..snapshot = _snapshot(
          'moves',
          moves: {
            'a.test': 'https://a-new.test',
            'old.b.test': 'https://b-moved.test',
          },
        );
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        final b = rig.register('B');
        final alpha = CloudStreamProviderId.format(a, 'A');
        final beta = CloudStreamProviderId.format(b, 'B');
        await rig.loadThroughCall(a);
        await rig.loadThroughCall(b);
        final one = rig.search(a);
        final searchA = await rig.next('search', path: rig.pathOf(a));
        final two = rig.search(b);
        final searchB = await rig.next('search', path: rig.pathOf(b));
        expect(
          rig.runtime.checkSourceFor('https://cdn.a.test/x'),
          alpha,
          reason: 'the port reads cdn.a.test as a.test',
        );
        expect(
          rig.runtime.checkSourceFor('https://www.a-new.test/x'),
          alpha,
          reason: 'a.test moved there',
        );
        expect(
          rig.runtime.checkSourceFor('https://b-moved.test/x'),
          beta,
          reason: "a host of B's site moved there",
        );
        expect(
          rig.runtime.checkSourceFor('https://elsewhere.test/x'),
          'cs3',
          reason: 'two in flight, neither on its site',
        );
        searchB.answer(<String, Object?>{});
        await two;
        expect(
          rig.runtime.checkSourceFor('https://elsewhere.test/x'),
          alpha,
          reason: 'the only one in flight',
        );
        searchA.answer(<String, Object?>{});
        await one;
        expect(rig.runtime.checkSourceFor('https://a.test/x'), 'cs3');
      });
    });
  });

  group('the engine listeners (Ruling 2F-50)', () {
    test("with an engine up, the runtime's close runs every listener's close, "
        'which stands in for the stop of the engine it shuts: the web link '
        'hears no change, and sends nothing afterwards, not even for a '
        'resolve or a solve still under way', () async {
      final web = _Web();
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        rig.engine
          ..emit({
            'event': 'webRequest',
            'rid': 50,
            'op': 'resolve',
            'url': 'https://host.test/embed/$_secret-path',
            'headers': <String, Object?>{},
            'timeoutMs': 60000,
          })
          ..emit({
            'event': 'webRequest',
            'rid': 51,
            'op': 'solve',
            'url': 'https://a.test/$_secret-path',
          });
        final resolve = await web.asked(1, rig);
        final solve = await web.asked(2, rig);
        final sent = rig.requests.length;
        final closing = rig.runtime.close();
        expect(
          web.listened,
          isFalse,
          reason: "the link's close ran as the runtime's close began",
        );
        // All of it while the engine still runs: its client closes later.
        final lateRequest = resolve.onRequest!(
          'https://host.test/late.js',
          'GET',
        );
        final lateScript = resolve.onScript!('"late"');
        solve.reply.complete({
          'cookies': {'cf_clearance': '$_secret-late'},
          'userAgent': '$_secret-agent/1.0',
          'earned': true,
        });
        resolve.reply.complete(const {});
        web
          ..changeClearances(_snapshot('late'))
          ..changeLanguage('kn');
        await closing;
        expect(await lateRequest, isTrue, reason: 'its page closes');
        await lateScript;
        await Future<void>.delayed(const Duration(milliseconds: 400));
        expect([for (final r in rig.requests.skip(sent)) r.method], isEmpty);
      });
    });

    test('a closed web link sends nothing even to an engine that still runs: '
        'the reply of a request under way at its close goes nowhere', () async {
      // The rig plays the engine; its own runtime, with no port, stays idle.
      final rig = _rig();
      final web = _Web();
      await rig.run(() async {
        final client = await Cs3Client.start(dataDir: '/data/cs3/link');
        addTearDown(client.close);
        final link = CloudStreamWebLink(
          web,
          personWaiting: () => null,
          checkSourceFor: (_) => 'cs3',
        );
        await link.engineStarted(client);
        expect(_methods(rig.engine), [
          'setRepositories',
          'setLanguage',
          'setClearances',
        ]);
        link.onEvent(client, {
          'event': 'webRequest',
          'rid': 60,
          'op': 'solve',
          'url': 'https://a.test/$_secret-path',
        });
        final solve = await web.asked(1, rig);
        await link.close();
        expect(client.isRunning, isTrue);
        solve.reply.complete({
          'cookies': {'cf_clearance': '$_secret-late'},
          'userAgent': '$_secret-agent/1.0',
          'earned': true,
        });
        link.onEvent(client, {
          'event': 'webRequest',
          'rid': 61,
          'op': 'fetch',
          'url': 'https://a.test/$_secret-path',
        });
        await rig.settle();
        expect(_methods(rig.engine), [
          'setRepositories',
          'setLanguage',
          'setClearances',
        ]);
        expect(web.asks, hasLength(1));
      });
    });
  });

  group('logs (Ruling 2F-45)', () {
    test('nothing logged carries a cookie, an agent, a header value, a body '
        'or a full address, from any of the lines the port work logs', () async {
      final web = _Web()
        ..repositoriesFailure = StateError('$_secret-repos https://r.test/p');
      final rig = _rig(web);
      await rig.run(() async {
        final a = rig.register('A');
        rig
          ..failing['setLanguage'] = (
            'java.lang.IllegalStateException',
            'cf_clearance=$_secret-cookie at https://a.test/$_secret-path',
          )
          ..failing['setClearances'] = (
            'com.fasterxml.jackson.core.JsonParseException',
            'Unexpected character in {"cookies":{"cf_clearance":"$_secret-c"}}',
          )
          ..failing['webReply'] = (
            'java.lang.IllegalArgumentException',
            'bad reply {"body":"$_secret-body","userAgent":"$_secret-agent"}',
          );
        await rig.loadThroughCall(a);
        web
          ..siteFailure = StateError('$_secret-site https://s.test/p?q=1')
          ..answerFailure = StateError('$_secret-answer');
        rig.engine
          ..emit({
            'event': 'siteMoved',
            'from': 'https://a.test/$_secret-from',
            'to': 'https://b.test/$_secret-to',
          })
          ..emit({
            'event': 'webRequest',
            'rid': 40,
            'op': 'solve',
            'url': 'https://a.test/$_secret-path?token=$_secret-token',
          })
          ..emit({
            'event': 'webRequest',
            'rid': 41,
            'op': 'page',
            'url': 'https://a.test/$_secret-page',
            'headers': {'Cookie': '$_secret-cookie'},
          });
        await rig.eventually(() => rig.requestsOf('webReply').isNotEmpty);
        web.answerFailure = null;
        rig.engine.emit({
          'event': 'webRequest',
          'rid': 42,
          'op': 'fetch',
          'url': 'https://a.test/$_secret-path',
        });
        final fetch = await web.asked(1, rig);
        fetch.reply.complete({'status': 200, 'body': '$_secret-body'});
        await rig.eventually(() => rig.requestsOf('webReply').length == 2);
        web.changeClearances(_snapshot('changed'));
        await rig.eventually(() => rig.requestsOf('setClearances').length == 2);
        await rig.heardEvents();
        // Each path logged, named by its label: the three sends, the move,
        // the answer that failed, the two replies the engine refused, and the
        // clearances told again. The page op is the pages' link's, which
        // answers it with nothing logged (plan 2F-11).
        for (final (label, count) in [
          ('was not told its repositories', 1),
          ('was not told its language', 1),
          ('was not told the clearances', 2),
          ("the engine's siteMoved was not kept", 1),
          ("the CloudStream engine's solve request was answered with", 1),
          ('asked for a page', 0),
          ('a page request', 0),
          ('was not told the answer to its solve', 1),
          ('was not told the answer to its fetch', 1),
        ]) {
          expect(
            rig.logs.where((line) => line.contains(label)),
            hasLength(count),
            reason: '$label in ${rig.logs}',
          );
        }
        _expectNoSecrets(rig.logs);
      });
    });
  });
}

/// One answer the runtime asked of the port, which the test gives through
/// [reply].
final class _Ask {
  _Ask(
    this.request,
    this.personWaiting,
    this.stillWaiting,
    this.checkSource,
    this.onOpened,
    this.onRequest,
    this.onScript,
  );

  final Map<String, dynamic> request;
  final bool personWaiting;
  final bool Function()? stillWaiting;
  final String checkSource;
  final Future<bool> Function()? onOpened;
  final Future<bool> Function(String url, String? method)? onRequest;
  final Future<void> Function(String result)? onScript;
  final reply = Completer<Map<String, Object?>>();
}

/// The app's side, as the tests play it. Its sites are the last two labels
/// of a host, a stand-in for the Public Suffix List.
final class _Web implements CloudStreamWeb {
  Map<String, Object?> snapshot = _snapshot('first');
  String current = 'hi';
  List<Map<String, Object?>> repos = [
    {'url': 'https://repo.test/$_secret-path/repo.json', 'name': 'Repo'},
  ];

  /// While set, [repositories] fails with it.
  Object? repositoriesFailure;

  /// While set, the bookkeeping methods throw it.
  Object? siteFailure;

  /// While set, [answer] fails with it.
  Object? answerFailure;

  final _clearanceChanges = StreamController<void>.broadcast();
  final _languageChanges = StreamController<String>.broadcast();

  /// How many times each stream was asked for.
  int clearanceReads = 0;
  int languageReads = 0;

  final moved = <(String, String)>[];
  final dropped = <String>[];
  final browserOnly = <String>[];
  final asks = <_Ask>[];

  /// Whether anything listens to its changes.
  bool get listened =>
      _clearanceChanges.hasListener || _languageChanges.hasListener;

  void changeClearances(Map<String, Object?> next) {
    snapshot = next;
    _clearanceChanges.add(null);
  }

  void changeLanguage(String next) {
    current = next;
    _languageChanges.add(next);
  }

  /// The [count]th answer asked of it, once it has been.
  Future<_Ask> asked(int count, CloudStreamRig rig) async {
    await rig.eventually(() => asks.length >= count);
    return asks[count - 1];
  }

  @override
  Map<String, Object?> clearances() => snapshot;

  @override
  Stream<void> get clearancesChanged {
    clearanceReads++;
    return _clearanceChanges.stream;
  }

  @override
  void siteMoved(String from, String to) {
    if (siteFailure case final failure?) throw failure;
    moved.add((from, to));
  }

  @override
  void siteMoveDropped(String from) {
    if (siteFailure case final failure?) throw failure;
    dropped.add(from);
  }

  @override
  void siteBrowserOnly(String url) {
    if (siteFailure case final failure?) throw failure;
    browserOnly.add(url);
  }

  @override
  String siteOf(String url) {
    final labels = (Uri.tryParse(url)?.host ?? '').toLowerCase().split('.');
    return labels.length <= 2
        ? labels.join('.')
        : labels.sublist(labels.length - 2).join('.');
  }

  @override
  Future<Map<String, Object?>> answer(
    Map<String, dynamic> request, {
    required bool personWaiting,
    required String checkSource,
    bool Function()? stillWaiting,
    Future<bool> Function()? onOpened,
    Future<bool> Function(String url, String? method)? onRequest,
    Future<void> Function(String result)? onScript,
  }) async {
    if (answerFailure case final failure?) throw failure;
    final ask = _Ask(
      request,
      personWaiting,
      stillWaiting,
      checkSource,
      onOpened,
      onRequest,
      onScript,
    );
    asks.add(ask);
    return ask.reply.future;
  }

  @override
  String get language => current;

  @override
  Stream<String> get languageChanges {
    languageReads++;
    return _languageChanges.stream;
  }

  @override
  Future<List<Map<String, Object?>>> repositories() async {
    if (repositoriesFailure case final failure?) throw failure;
    return repos;
  }
}
