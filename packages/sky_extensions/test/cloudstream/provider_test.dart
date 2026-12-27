// CloudStreamProvider (plan 2F-6, Rulings 2F-35 to 2F-39): one MainAPI's
// calls over the runtime. The engine is played by the rig
// (cloudstream_rig.dart); the parsers run in the client's real worker, which
// the tests show by behaviour: a malformed answer fails with the runtime's
// "could not be read" failure, which only a parser given to `call` produces.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show RamClass;
import 'package:sky_extensions/sky_extensions.dart';

import 'cloudstream_rig.dart';

/// A call's backstop for the engine's [bound]: bound, the hold, the margin.
Duration _backstop(Duration bound) =>
    bound + kCloudStreamHold + kCloudStreamMargin;

Map<String, Object?> _item(String name) => {
  'name': name,
  'url': 'https://site.test/$name',
  'type': 'Movie',
};

Map<String, Object?> _section(String name, [List<String>? items]) => {
  'name': name,
  'items': [
    for (final item in items ?? ['$name-1']) _item(item),
  ],
};

/// Answers the next `mainPage` request with the section it asked for.
Future<FakeRequest> _answerSection(CloudStreamRig rig) async {
  final request = await rig.next('mainPage');
  request.answer({
    'sections': [_section(request.params['section'] as String)],
  });
  return request;
}

Future<String> _failureText(Future<Object?> call) async =>
    (await failureOf(call)).message;

/// Answers [request], a `mainPage` request, with one section named as it
/// asked.
void _answerAsAsked(FakeRequest request) => request.answer({
  'sections': [_section(request.params['section']! as String)],
});

/// The next [count] `mainPage` requests, by the section each asks for.
Future<Map<String, FakeRequest>> _bySection(
  CloudStreamRig rig,
  int count,
) async {
  final requests = <String, FakeRequest>{};
  for (var i = 0; i < count; i++) {
    final request = await rig.next('mainPage');
    requests[request.params['section']! as String] = request;
  }
  return requests;
}

/// The engine's answer when each of [sections] threw: `<name> broke`.
Map<String, List<Object?>> _brokenAnswer(List<String> sections) => {
  'sections': [
    for (final name in sections) {'name': name, 'error': '$name broke'},
  ],
};

/// A part of request [request] whose sections are named [names], in order.
Matcher _part(int request, List<String> names) => isA<CloudStreamHomePart>()
    .having((part) => part.request, 'request', request)
    .having(
      (part) => [for (final section in part.sections) section.name],
      'section names',
      names,
    );

/// An [ExtensionFailed] whose message holds [message].
Matcher _failed(String message) => isA<ExtensionFailed>().having(
  (failure) => failure.message,
  'message',
  contains(message),
);

void main() {
  group('providers() and provider(id)', () {
    test('list each source\'s providers in order without starting the '
        'engine', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A', providers: ['A1', 'A2']);
        final b = rig.register('B', providers: ['B1']);
        rig.register('Extractors', providers: [], extractors: 2);
        final providers = rig.runtime.providers();
        expect(providers.map((p) => p.id), [
          CloudStreamProviderId.format(a, 'A1'),
          CloudStreamProviderId.format(a, 'A2'),
          CloudStreamProviderId.format(b, 'B1'),
        ]);
        expect(providers.map((p) => p.plugin), [a, a, b]);
        expect(providers.map((p) => p.info.name), ['A1', 'A2', 'B1']);
        expect(providers.first.info.mainUrl, 'https://a.test');
        expect(rig.starts, 0);
        expect(rig.requests, isEmpty);
      });
    });

    test('provider(id) finds one by its id, else null', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A', providers: ['A1', 'A2']);
        final found = rig.runtime.provider(
          CloudStreamProviderId.format(a, 'A2'),
        );
        expect(found?.info.name, 'A2');
        expect(found?.plugin, a);
        expect(
          rig.runtime.provider(CloudStreamProviderId.format(a, 'Nope')),
          isNull,
        );
        expect(rig.runtime.provider('cs3:zzzz/Nope/A'), isNull);
        expect(rig.runtime.provider('not-an-id'), isNull);
        expect(rig.starts, 0);
      });
    });

    test('a plugin\'s last load of the session wins over the stored '
        'list', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A', providers: ['Old']);
        // The engine reports a provider the stored list lacks.
        rig.loadedProviders[rig.pathOf(a)] = ['Old', 'New'];
        await rig.loadThroughCall(a);
        expect(rig.runtime.providers().map((p) => p.info.name), ['Old', 'New']);
      });
    });

    test('provider(id) prefers the last load\'s list too', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A', providers: ['Old']);
        rig.loadedProviders[rig.pathOf(a)] = ['Old', 'New'];
        expect(
          rig.runtime.provider(CloudStreamProviderId.format(a, 'New')),
          isNull,
        );
        await rig.loadThroughCall(a);
        expect(
          rig.runtime.provider(CloudStreamProviderId.format(a, 'New'))?.id,
          CloudStreamProviderId.format(a, 'New'),
        );
      });
    });

    test('a removed plugin\'s providers go', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        rig.runtime.unregister(a);
        expect(rig.runtime.providers(), isEmpty);
        expect(
          rig.runtime.provider(CloudStreamProviderId.format(a, 'A')),
          isNull,
        );
      });
    });
  });

  group('search', () {
    test('calls search with the plugin path, the provider and the query, '
        'on screen, bound 60 s; items carry the provider id', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        final provider = rig.runtime.providers().single;
        final result = provider.search('dune', scope: CallScope());
        final request = await rig.next('search');
        expect(request.params, {
          'provider': 'A',
          'query': 'dune',
          'page': 1,
          'plugin': rig.pathOf(a),
        });
        request.answer({
          'items': [_item('One'), _item('Two')],
          'hasNext': true,
        });
        final items = await result;
        expect(items.hasNext, isTrue);
        expect(items.items.map((i) => i.title), ['One', 'Two']);
        expect(items.items.map((i) => i.provider), [provider.id, provider.id]);
        final call = rig.scheduler.calls.single;
        expect(call.priority, CallPriority.onScreen);
        expect(call.lane, ExtensionLane.cloudstream);
        expect(call.extension, a);
        expect(call.timeout, _backstop(const Duration(seconds: 60)));
      });
    });

    test('the caller\'s priority is used', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('A');
        final result = rig.runtime.providers().single.search(
          'q',
          scope: CallScope(),
          priority: CallPriority.sources,
        );
        (await rig.next('search')).answer({'items': <Object?>[]});
        expect((await result).items, isEmpty);
        expect(rig.scheduler.calls.single.priority, CallPriority.sources);
      });
    });

    test('a failure is typed, never an empty list', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('A');
        final call = rig.runtime.providers().single.search(
          'q',
          scope: CallScope(),
        );
        (await rig.next('search')).fail('java.io.IOException', 'site is down');
        final failure = await failureOf(call);
        expect(failure, isA<ExtensionFailed>());
        expect(failure.message, contains('site is down'));
      });
    });

    test('the engine\'s own timeout is typed', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('A');
        final call = rig.runtime.providers().single.search(
          'q',
          scope: CallScope(),
        );
        (await rig.next('search'))
            .fail('java.util.concurrent.TimeoutException', 'search');
        expect(await failureOf(call), isA<ExtensionTimedOut>());
      });
    });

    test('a malformed answer fails as unreadable: the parser ran in the '
        'worker', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('A');
        final call = rig.runtime.providers().single.search(
          'q',
          scope: CallScope(),
        );
        (await rig.next('search')).answer({
          'items': [
            {'name': 5, 'url': 'u'},
          ],
        });
        expect(await _failureText(call), contains('could not be read'));
      });
    });

    test('a remembered failed load fails the call at once, typed', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        rig.loadErrors[rig.pathOf(a)] = ('java.lang.Error', 'bad plugin');
        final provider = rig.runtime.providers().single;
        final first = await failureOf(provider.search('q', scope: CallScope()));
        final again = await failureOf(provider.search('q', scope: CallScope()));
        expect(first, isA<ExtensionFailed>());
        expect(again, isA<ExtensionFailed>());
        expect(rig.requestsOf('search'), isEmpty);
      });
    });
  });

  group('load', () {
    test('calls load, bound 60 s, and finishes the details with the asked '
        'address and this provider\'s id', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        final provider = rig.runtime.providers().single;
        final result = provider.load(
          'https://site.test/asked',
          scope: CallScope(),
        );
        final request = await rig.next('load');
        expect(request.params, {
          'provider': 'A',
          'url': 'https://site.test/asked',
          'plugin': rig.pathOf(a),
        });
        request.answer({
          'name': 'Title',
          'url': 'https://site.test/echoed',
          'type': 'Movie',
          'dataUrl': 'movie-data',
          'recommendations': [
            {..._item('Same'), 'apiName': 'A'},
            {..._item('Other'), 'apiName': 'Elsewhere'},
          ],
        });
        final item = await result;
        expect(item.title, 'Title');
        expect(item.url, 'https://site.test/asked');
        expect(item.provider, provider.id);
        // This provider's recommendation stays and opens with its id; another
        // provider's is dropped.
        expect(item.recommendations!.map((r) => r.title), ['Same']);
        expect(item.recommendations!.single.provider, provider.id);
        final call = rig.scheduler.calls.single;
        expect(call.priority, CallPriority.onScreen);
        expect(
          call.timeout,
          kCloudStreamPersonCeiling,
          reason:
              "a person call's backstop is the runtime's own (Ruling "
              '2F-94)',
        );
      });
    });

    test('a malformed answer fails as unreadable; an error is typed', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('A');
        final provider = rig.runtime.providers().single;
        final bad = provider.load('u', scope: CallScope());
        (await rig.next('load')).answer({'name': 5});
        expect(await _failureText(bad), contains('could not be read'));
        final failing = provider.load('u', scope: CallScope());
        (await rig.next('load')).fail('java.lang.Exception', 'gone');
        expect(await failureOf(failing), isA<ExtensionFailed>());
      });
    });
  });

  group('home', () {
    test('a provider with no main page answers {} with no call', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('A');
        final home = await rig.runtime.providers().single.getHome(
          scope: CallScope(),
        );
        expect(home, isEmpty);
        expect(rig.starts, 0);
        expect(rig.requests, isEmpty);
      });
    });

    test('one call per named section, each with its section, bound 30 s, '
        'on screen; the map keeps the provider\'s order', () async {
      final rig = cloudStreamRig(lane: 4);
      await rig.run(() async {
        final a = rig.register('A', sections: ['S1', 'S2', 'S3']);
        final result = rig.runtime.providers().single.getHome(
          scope: CallScope(),
        );
        final requests = [
          await rig.next('mainPage'),
          await rig.next('mainPage'),
          await rig.next('mainPage'),
        ];
        expect(requests.map((r) => r.params['section']).toSet(), {
          'S1',
          'S2',
          'S3',
        });
        for (final request in requests) {
          expect(request.params['provider'], 'A');
          expect(request.params['plugin'], rig.pathOf(a));
          expect(request.params['page'], 1);
        }
        // Answered in the opposite order to the sections'.
        for (final request in requests.reversed) {
          request.answer({
            'sections': [_section(request.params['section']! as String)],
          });
        }
        final home = await result;
        expect(home.keys, ['S1', 'S2', 'S3']);
        expect(home['S2']!.single.title, 'S2-1');
        expect(home['S2']!.single.provider, isNull);
        for (final call in rig.scheduler.calls) {
          expect(call.priority, CallPriority.onScreen);
          expect(call.timeout, _backstop(const Duration(seconds: 30)));
        }
        expect(rig.scheduler.calls, hasLength(3));
      });
    });

    test('at most four sections are in flight at once', () async {
      final rig = cloudStreamRig(lane: 8);
      await rig.run(() async {
        rig.register('A', sections: [for (var i = 1; i <= 6; i++) 'S$i']);
        final result = rig.runtime.providers().single.getHome(
          scope: CallScope(),
        );
        final first = [for (var i = 0; i < 4; i++) await rig.next('mainPage')];
        await rig.settle();
        expect(rig.requestsOf('mainPage'), hasLength(4));
        first.first.answer({
          'sections': [_section(first.first.params['section']! as String)],
        });
        final fifth = await rig.next('mainPage');
        await rig.settle();
        expect(rig.requestsOf('mainPage'), hasLength(5));
        for (final request in [...first.skip(1), fifth]) {
          request.answer({
            'sections': [_section(request.params['section']! as String)],
          });
        }
        await _answerSection(rig);
        expect((await result).keys, [for (var i = 1; i <= 6; i++) 'S$i']);
      });
    });

    test('a failed or empty section is dropped; the rest answer', () async {
      final rig = cloudStreamRig(lane: 4);
      await rig.run(() async {
        rig.register('A', sections: ['S1', 'S2', 'S3', 'S4']);
        final result = rig.runtime.providers().single.getHome(
          scope: CallScope(),
        );
        for (var i = 0; i < 4; i++) {
          final request = await rig.next('mainPage');
          switch (request.params['section']) {
            case 'S2':
              request.fail('java.io.IOException', 'broke');
            case 'S3':
              request.answer({'sections': <Object?>[]});
            case final String name:
              request.answer({
                'sections': [
                  _section(name),
                  {
                    'name': 'Errored',
                    'error': 'x',
                    'items': [_item('E')],
                  },
                ],
              });
          }
        }
        expect((await result).keys, ['S1', 'S4']);
      });
    });

    test('it throws only when nothing came and something failed: the first '
        'failure in section order, typed', () async {
      final rig = cloudStreamRig(lane: 4);
      await rig.run(() async {
        rig.register('A', sections: ['S1', 'S2']);
        final result = rig.runtime.providers().single.getHome(
          scope: CallScope(),
        );
        final first = await rig.next('mainPage');
        final second = await rig.next('mainPage');
        final bySection = {
          for (final r in [first, second]) r.params['section']: r,
        };
        // S2 fails first; S1's failure comes later, and is the one thrown.
        bySection['S2']!.fail('java.io.IOException', 'second section broke');
        await rig.settle();
        bySection['S1']!.fail('java.io.IOException', 'first section broke');
        final failure = await failureOf(result);
        expect(failure, isA<ExtensionFailed>());
        expect(failure.message, contains('first section broke'));
      });
    });

    test('an error that is no ExtensionFailure is not swallowed', () async {
      final rig = cloudStreamRig(lane: 4);
      await rig.run(() async {
        // A runtime whose scheduler has a bug: the runtime types every
        // failure it maps, so only a bug gets through untyped.
        final runtime = CloudStreamRuntime(
          scheduler: _BuggyScheduler(rig.scheduler),
          startEngine: () => Cs3Client.start(dataDir: '/data/cloudstream'),
          addresses: rig.addresses,
          failures: rig.failures,
          appVersion: kRigAppVersion,
          ramClass: RamClass.low,
        );
        addTearDown(runtime.close);
        runtime.register(rig.source('B', sections: ['S1', 'S2']));
        final result = runtime.providers().single.getHome(scope: CallScope());
        // S2 answers; the bug in S1's call must still not be swallowed.
        unawaited(
          rig
              .next('mainPage')
              .then(
                (request) => request.answer({
                  'sections': [_section('S2')],
                }),
              ),
        );
        await expectLater(result, throwsA(isA<StateError>()));
      });
    });

    test('nothing came and nothing failed is {}', () async {
      final rig = cloudStreamRig(lane: 4);
      await rig.run(() async {
        rig.register('A', sections: ['S1', 'S2']);
        final result = rig.runtime.providers().single.getHome(
          scope: CallScope(),
        );
        for (var i = 0; i < 2; i++) {
          (await rig.next('mainPage')).answer({'sections': <Object?>[]});
        }
        expect(await result, isEmpty);
      });
    });

    test('a failure with something else answered is not thrown', () async {
      final rig = cloudStreamRig(lane: 4);
      await rig.run(() async {
        rig.register('A', sections: ['S1', 'S2']);
        final result = rig.runtime.providers().single.getHome(
          scope: CallScope(),
        );
        final a = await rig.next('mainPage');
        final b = await rig.next('mainPage');
        a.fail('java.io.IOException', 'broke');
        b.answer({
          'sections': [_section(b.params['section']! as String)],
        });
        expect((await result).keys, [b.params['section']]);
      });
    });

    test('a main page with no named sections is one call with no section, '
        'bound 30 s x 12; a nameless section takes the provider\'s name, '
        'a duplicate name keeps both', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A', hasMainPage: true);
        final result = rig.runtime.providers().single.getHome(
          scope: CallScope(),
        );
        final request = await rig.next('mainPage');
        expect(request.params, {
          'provider': 'A',
          'page': 1,
          'plugin': rig.pathOf(a),
        });
        request.answer({
          'sections': [
            {
              'items': [_item('Nameless')],
            },
            _section('Trending', ['T1']),
            _section('Trending', ['T2']),
            _section('Trending', ['T3']),
            _section('New'),
          ],
        });
        final home = await result;
        expect(home.keys, [
          'A',
          'Trending',
          'Trending (2)',
          'Trending (3)',
          'New',
        ]);
        expect(home['Trending (2)']!.single.title, 'T2');
        expect(home['Trending (3)']!.single.title, 'T3');
        final call = rig.scheduler.calls.single;
        expect(call.timeout, _backstop(const Duration(seconds: 360)));
        expect(call.priority, CallPriority.onScreen);
      });
    });

    test('a name repeated across named sections keeps both rows', () async {
      final rig = cloudStreamRig(lane: 4);
      await rig.run(() async {
        rig.register('A', sections: ['S1', 'S2']);
        final result = rig.runtime.providers().single.getHome(
          scope: CallScope(),
        );
        for (var i = 0; i < 2; i++) {
          final request = await rig.next('mainPage');
          request.answer({
            'sections': [
              _section('Popular', [request.params['section']! as String]),
            ],
          });
        }
        final home = await result;
        expect(home.keys, ['Popular', 'Popular (2)']);
      });
    });

    test('a malformed answer fails as unreadable', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('A', hasMainPage: true);
        final result = rig.runtime.providers().single.getHome(
          scope: CallScope(),
        );
        (await rig.next('mainPage')).answer({
          'sections': [
            {
              'name': 5,
              'items': [_item('X')],
            },
          ],
        });
        expect(await _failureText(result), contains('could not be read'));
      });
    });

    test('the caller\'s priority is used for every section', () async {
      final rig = cloudStreamRig(lane: 4);
      await rig.run(() async {
        rig.register('A', sections: ['S1', 'S2']);
        final result = rig.runtime.providers().single.getHome(
          scope: CallScope(),
          priority: CallPriority.background,
        );
        await _answerSection(rig);
        await _answerSection(rig);
        await result;
        for (final call in rig.scheduler.calls) {
          expect(call.priority, CallPriority.background);
          expect(
            call.timeout,
            const Duration(seconds: 30) + kCloudStreamMargin,
          );
        }
      });
    });

    test("homeSections gives each request's part once it and every request "
        "before it have settled, in the provider's order", () async {
      final rig = cloudStreamRig(lane: 4);
      await rig.run(() async {
        rig.register('P', sections: ['S1', 'S2', 'S3']);
        final scope = CallScope();
        final heard = _Heard(
          rig.runtime.providers().single.homeSections(scope: scope),
        );
        final requests = await _bySection(rig, 3);
        _answerAsAsked(requests['S2']!);
        await rig.settle();
        expect(heard.events, isEmpty, reason: 'S1 has not settled');
        _answerAsAsked(requests['S1']!);
        await rig.eventually(() => heard.events.length == 2);
        expect(heard.events, [
          _part(0, ['S1']),
          _part(1, ['S2']),
        ]);
        expect(heard.parts.first.sections.single.items.single.title, 'S1-1');
        await rig.settle();
        expect(heard.closed, isFalse);
        _answerAsAsked(requests['S3']!);
        await rig.eventually(() => heard.closed);
        expect(heard.events, [
          _part(0, ['S1']),
          _part(1, ['S2']),
          _part(2, ['S3']),
        ]);
        // A walk that closes leaves nothing on the scope it was handed.
        expect(scope.isCancelled, isFalse);
        expect(scope.debugChildCount, 0, reason: 'its own child is gone');
      });
    });

    test('a site that bears one section at a time is asked for them one after '
        'the other', () async {
      final rig = cloudStreamRig(lane: 4);
      await rig.run(() async {
        rig.register(
          'P',
          sections: ['S1', 'S2', 'S3'],
          oneSectionAtATime: true,
        );
        final heard = _Heard(
          rig.runtime.providers().single.homeSections(scope: CallScope()),
        );
        for (final section in ['S1', 'S2', 'S3']) {
          final request = await rig.next('mainPage');
          expect(request.params['section'], section);
          await rig.settle();
          expect(rig.scheduler.calls.length, int.parse(section.substring(1)));
          _answerAsAsked(request);
        }
        await rig.eventually(() => heard.closed);
        expect(heard.parts.length, 3);
      });
    });

    test('homeSections ends with its first failure after the parts that '
        'came', () async {
      final rig = cloudStreamRig(lane: 4);
      await rig.run(() async {
        rig.register('P', sections: ['A', 'B', 'C']);
        final provider = rig.runtime.providers().single;
        // B fails first, before A and C answer.
        var heard = _Heard(provider.homeSections(scope: CallScope()));
        var requests = await _bySection(rig, 3);
        requests['B']!.fail('java.io.IOException', 'B broke');
        await rig.settle();
        expect(heard.events, isEmpty);
        _answerAsAsked(requests['A']!);
        _answerAsAsked(requests['C']!);
        await rig.eventually(() => heard.closed);
        expect(heard.events, [
          _part(0, ['A']),
          _part(2, ['C']),
          _failed('B broke'),
        ]);

        // All three fail, the last first: no part, and the first in order.
        heard = _Heard(provider.homeSections(scope: CallScope()));
        requests = await _bySection(rig, 3);
        for (final section in ['C', 'B', 'A']) {
          requests[section]!.fail('java.io.IOException', '$section broke');
          await rig.settle();
        }
        await rig.eventually(() => heard.closed);
        expect(heard.events, [_failed('A broke')]);

        // Every request empty: no part, and the stream closes.
        heard = _Heard(provider.homeSections(scope: CallScope()));
        requests = await _bySection(rig, 3);
        for (final request in requests.values) {
          request.answer({'sections': <Object?>[]});
        }
        await rig.eventually(() => heard.closed);
        expect(heard.events, isEmpty);
      });
    });

    // The engine answers a section that threw, it never fails its call.
    test('a section that failed inside its answer fails its request, and what '
        'came beside it stays', () async {
      final rig = cloudStreamRig(lane: 4);
      await rig.run(() async {
        rig.register('P', sections: ['A', 'B', 'C']);
        final provider = rig.runtime.providers().single;
        var heard = _Heard(provider.homeSections(scope: CallScope()));
        var requests = await _bySection(rig, 3);
        requests['B']!.answer(_brokenAnswer(['B']));
        _answerAsAsked(requests['A']!);
        _answerAsAsked(requests['C']!);
        await rig.eventually(() => heard.closed);
        expect(heard.events, [
          _part(0, ['A']),
          _part(2, ['C']),
          _failed('B broke'),
        ]);

        // The site is down: nothing came, so it is no empty home.
        heard = _Heard(provider.homeSections(scope: CallScope()));
        requests = await _bySection(rig, 3);
        for (final section in ['C', 'B', 'A']) {
          requests[section]!.answer(_brokenAnswer([section]));
          await rig.settle();
        }
        await rig.eventually(() => heard.closed);
        expect(heard.events, [_failed('A broke')]);

        final home = failureOf(provider.getHome(scope: CallScope()));
        requests = await _bySection(rig, 3);
        for (final MapEntry(:key, :value) in requests.entries) {
          value.answer(_brokenAnswer([key]));
        }
        expect(await home, _failed('A broke'));
      });
    });

    test('one answer for all sections keeps those that came, then fails with '
        'the first that did not', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('P', hasMainPage: true);
        final heard = _Heard(
          rig.runtime.providers().single.homeSections(scope: CallScope()),
        );
        (await rig.next('mainPage')).answer({
          'sections': [
            ..._brokenAnswer(['A'])['sections']!,
            {
              'name': 'B',
              'items': [
                {'name': 'B-1', 'url': 'https://p.test/b1'},
              ],
            },
            ..._brokenAnswer(['C'])['sections']!,
          ],
        });
        await rig.eventually(() => heard.closed);
        expect(heard.events, [
          _part(0, ['B']),
          _failed('A broke'),
        ]);
      });
    });

    test("a failed section's reason is told as a failed call's: a time that "
        'ran out as one, a key in an address never', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('P', sections: ['A']);
        final provider = rig.runtime.providers().single;
        Future<ExtensionFailure> failing(String words) async {
          final home = failureOf(provider.getHome(scope: CallScope()));
          (await rig.next('mainPage')).answer({
            'sections': [
              {'name': 'A', 'error': words},
            ],
          });
          return home;
        }

        expect(
          await failing('Timed out waiting for 30000 ms'),
          isA<ExtensionTimedOut>().having(
            (f) => f.after,
            'after',
            const Duration(seconds: 30),
          ),
        );
        final told = await failing(
          'no answer from https://p.test/list?api_key=MADE-UP-0001',
        );
        expect(told, isA<ExtensionFailed>());
        expect(told.message, contains('p.test'));
        expect(told.message, isNot(contains('MADE-UP-0001')));
        expect((await failing('')).message, isNotEmpty);
      });
    });

    test('getHome throws only when nothing came', () async {
      final rig = cloudStreamRig(lane: 4);
      await rig.run(() async {
        rig.register('P', sections: ['A', 'B', 'C']);
        final provider = rig.runtime.providers().single;
        final home = provider.getHome(scope: CallScope());
        var requests = await _bySection(rig, 3);
        requests['B']!.fail('java.io.IOException', 'B broke');
        await rig.settle();
        _answerAsAsked(requests['A']!);
        _answerAsAsked(requests['C']!);
        expect((await home).keys, ['A', 'C']);

        final failing = failureOf(provider.getHome(scope: CallScope()));
        requests = await _bySection(rig, 3);
        for (final section in ['C', 'B', 'A']) {
          requests[section]!.fail('java.io.IOException', '$section broke');
          await rig.settle();
        }
        expect(await failing, _failed('A broke'));
      });
    });

    test('homeSections from a request asks it and every one after it, and '
        'none before', () async {
      final rig = cloudStreamRig(lane: 4);
      await rig.run(() async {
        rig.register('P', sections: ['S1', 'S2', 'S3', 'S4']);
        final heard = _Heard(
          rig.runtime.providers().single.homeSections(
            scope: CallScope(),
            from: 2,
          ),
        );
        final requests = await _bySection(rig, 2);
        await rig.settle();
        expect([
          for (final r in rig.requestsOf('mainPage')) r.params['section'],
        ], unorderedEquals(['S3', 'S4']));
        for (final request in requests.values) {
          _answerAsAsked(request);
        }
        await rig.eventually(() => heard.closed);
        expect(heard.events, [
          _part(2, ['S3']),
          _part(3, ['S4']),
        ]);
        expect(rig.scheduler.calls, hasLength(2));
      });
    });

    test('homeSections names nameless and repeated sections as getHome does, '
        'and a resumed walk names the rest as a whole walk would', () async {
      final rig = cloudStreamRig(lane: 4);
      await rig.run(() async {
        rig.register('P', sections: ['S1', 'S2', 'S3', 'S4']);
        final provider = rig.runtime.providers().single;
        // What each request answers: a nameless section takes the provider's
        // name, and a name given already the next number.
        final answers = {
          'S1': [
            _section('Popular', ['P1']),
          ],
          'S2': [
            {
              'items': [_item('N1')],
            },
            _section('Popular', ['P2']),
          ],
          'S3': [
            _section('Popular', ['P3']),
          ],
          'S4': [
            {
              'items': [_item('N2')],
            },
          ],
        };
        Future<void> answer(int count) async {
          for (var i = 0; i < count; i++) {
            final request = await rig.next('mainPage');
            request.answer({'sections': answers[request.params['section']]});
          }
        }

        final home = provider.getHome(scope: CallScope());
        await answer(4);
        expect((await home).keys, [
          'Popular',
          'P',
          'Popular (2)',
          'Popular (3)',
          'P (2)',
        ]);

        final whole = _Heard(provider.homeSections(scope: CallScope()));
        await answer(4);
        await rig.eventually(() => whole.closed);
        expect(whole.events, [
          _part(0, ['Popular']),
          _part(1, ['P', 'Popular (2)']),
          _part(2, ['Popular (3)']),
          _part(3, ['P (2)']),
        ]);
        expect(whole.parts[1].sections.first.items.single.title, 'N1');
        expect([
          for (final part in whole.parts)
            for (final section in part.sections) section.name,
        ], (await home).keys);

        // Resumed at request 2, with the names parts 0 and 1 gave.
        final resumed = _Heard(
          provider.homeSections(
            scope: CallScope(),
            from: 2,
            taken: {
              for (final part in whole.parts.take(2))
                for (final section in part.sections) section.name,
            },
          ),
        );
        await answer(2);
        await rig.eventually(() => resumed.closed);
        expect(resumed.events, [
          _part(2, ['Popular (3)']),
          _part(3, ['P (2)']),
        ]);
      });
    });

    test('homeSections keeps a row of wide pictures wide, also one it gives '
        'another name', () async {
      final rig = cloudStreamRig(lane: 4);
      await rig.run(() async {
        rig.register('P', sections: ['S1', 'S2']);
        final heard = _Heard(
          rig.runtime.providers().single.homeSections(scope: CallScope()),
        );
        final requests = await _bySection(rig, 2);
        // The second settles first, and is held until the first has.
        requests['S2']!.answer({
          'sections': [
            {..._section('Clips'), 'horizontalImages': true},
          ],
        });
        await rig.settle();
        requests['S1']!.answer({
          'sections': [
            {..._section('Clips'), 'horizontalImages': true},
            {..._section('Films'), 'horizontalImages': false},
          ],
        });
        await rig.eventually(() => heard.closed);
        expect(
          [
            for (final part in heard.parts)
              for (final section in part.sections)
                (section.name, section.widePictures),
          ],
          [('Clips', true), ('Films', false), ('Clips (2)', true)],
        );
      });
    });

    test('homeSections says of each row whether it goes on, also of one it '
        'gives another name', () async {
      final rig = cloudStreamRig(lane: 4);
      await rig.run(() async {
        rig.register('P', sections: ['S1', 'S2']);
        final heard = _Heard(
          rig.runtime.providers().single.homeSections(scope: CallScope()),
        );
        final requests = await _bySection(rig, 2);
        for (final (section, hasNext) in [('S1', false), ('S2', true)]) {
          requests[section]!.answer({
            'sections': [
              {..._section('Clips'), 'hasNext': hasNext},
            ],
          });
        }
        await rig.eventually(() => heard.closed);
        expect(
          [
            for (final part in heard.parts)
              for (final section in part.sections)
                (section.name, section.hasNext),
          ],
          [('Clips', false), ('Clips (2)', true)],
        );
      });
    });

    test("a listener that stops cancels homeSections' calls and only its own "
        'child scope', () async {
      final rig = cloudStreamRig(lane: 4);
      await rig.run(() async {
        rig.register('P', sections: [for (var i = 1; i <= 6; i++) 'S$i']);
        final provider = rig.runtime.providers().single;
        final scope = CallScope();
        final heard = _Heard(provider.homeSections(scope: scope));
        final inFlight = [
          for (var i = 0; i < 4; i++) await rig.next('mainPage'),
        ];
        await heard.subscription.cancel();
        await rig.eventually(() => rig.requestsOf('cancel').length == 4);
        await rig.eventually(() => inFlight.every((r) => r.answered));
        await rig.settle();
        expect(
          rig.requestsOf('mainPage'),
          hasLength(4),
          reason: 'nothing more is asked',
        );
        expect(heard.events, isEmpty);
        expect(scope.isCancelled, isFalse);
        expect(scope.debugChildCount, 0, reason: 'its own child is gone');

        // getHome's walk ends in an error, and its caller's scope lives on.
        final caller = CallScope();
        final home = failureOf(provider.getHome(scope: caller));
        for (var i = 0; i < 6; i++) {
          (await rig.next('mainPage')).fail('java.io.IOException', 'broke');
        }
        expect(await home, _failed('broke'));
        expect(caller.isCancelled, isFalse);
        expect(caller.debugChildCount, 0);
      });
    });
  });

  group('homePage', () {
    test("asks one request for one page, and answers its sections by the "
        "extension's own names", () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('P', sections: ['S1', 'S2']);
        final page = rig.runtime.providers().single.homePage(
          request: 1,
          page: 3,
          scope: CallScope(),
          priority: CallPriority.background,
        );
        final request = await rig.next('mainPage');
        expect(request.params['provider'], 'P');
        expect(request.params['section'], 'S2');
        expect(request.params['page'], 3);
        request.answer({
          'sections': [
            {
              ..._section('Popular', ['P1']),
              'hasNext': true,
              'horizontalImages': true,
            },
            {
              'items': [_item('N1')],
            },
            _section('Popular', ['P2']),
            {'name': 'Empty', 'items': <Object>[]},
          ],
        });
        final sections = await page;
        expect(sections.map((s) => s.name), ['Popular', 'P', 'Popular']);
        expect(sections.map((s) => s.items.single.title), ['P1', 'N1', 'P2']);
        expect(sections.map((s) => s.hasNext), [true, false, false]);
        expect(sections.first.widePictures, isTrue);
        expect(sections.first.items.single.provider, isNull);
        final call = rig.scheduler.calls.single;
        expect(call.priority, CallPriority.background);
        expect(call.timeout, const Duration(seconds: 30) + kCloudStreamMargin);
      });
    });

    test('request 0 of a home with no named section asks for all of '
        'it', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('P', hasMainPage: true);
        final page = rig.runtime.providers().single.homePage(
          request: 0,
          page: 2,
          scope: CallScope(),
        );
        final request = await rig.next('mainPage');
        expect(request.params, isNot(contains('section')));
        expect(request.params['page'], 2);
        request.answer({
          'sections': [_section('New')],
        });
        expect((await page).single.name, 'New');
      });
    });

    test('a request the provider does not have answers nothing, with no '
        'call', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('P', sections: ['S1']);
        rig.register('Q');
        for (final (id, request) in [('P', 1), ('Q', 0)]) {
          final provider = rig.runtime.providers().singleWhere(
            (provider) => provider.info.name == id,
          );
          expect(
            await provider.homePage(
              request: request,
              page: 1,
              scope: CallScope(),
            ),
            isEmpty,
            reason: '$id $request',
          );
        }
        expect(rig.scheduler.calls, isEmpty);
        final provider = rig.runtime.providers().first;
        for (final (request, page) in [(-1, 1), (0, 0)]) {
          await expectLater(
            provider.homePage(request: request, page: page, scope: CallScope()),
            throwsRangeError,
          );
        }
      });
    });

    test('a failure is typed, and one inside the answer counts only when no '
        'section came', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('P', hasMainPage: true);
        final provider = rig.runtime.providers().single;
        Future<List<CloudStreamHomeSection>> ask() =>
            provider.homePage(request: 0, page: 2, scope: CallScope());

        var page = ask();
        (await rig.next('mainPage')).answer({
          'sections': [
            ..._brokenAnswer(['A'])['sections']!,
            _section('B'),
          ],
        });
        expect((await page).map((s) => s.name), ['B']);

        page = ask();
        (await rig.next('mainPage')).answer(_brokenAnswer(['A', 'B']));
        expect(await failureOf(page), _failed('A broke'));

        page = ask();
        (await rig.next('mainPage')).fail('java.io.IOException', 'All broke');
        expect(await failureOf(page), _failed('All broke'));
      });
    });
  });

  group('loadStreams', () {
    test('a torrent token answers one torrent stream with no engine '
        'call', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('A');
        final provider = rig.runtime.providers().single;
        final links = await provider.loadStreams(
          CloudStreamTokens.torrent('magnet:?xt=urn:btih:abc'),
          scope: CallScope(),
        );
        expect(links.screenTookPlay, isFalse);
        final stream = links.streams.single;
        expect(stream.url, 'magnet:?xt=urn:btih:abc');
        expect(stream.source, 'Torrent');
        expect(stream.providerName, 'A');
        expect(rig.starts, 0);
        expect(rig.requests, isEmpty);
        expect(rig.scheduler.calls, isEmpty);
      });
    });

    test('prepareLinks runs before loadLinks, which carries the token\'s '
        'data and 30,000 ms, on the sources priority', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        final x = rig.register('X', providers: [], extractors: 1);
        final result = rig.runtime.providers().single.loadStreams(
          CloudStreamTokens.episode('episode-data'),
          scope: CallScope(),
        );
        final request = await rig.next('loadLinks');
        request.answer({
          'links': [
            {
              'url': 'https://cdn.test/v.mp4',
              'name': 'Server',
              'quality': 1080,
            },
          ],
        });
        final links = await result;
        expect(request.params, {
          'provider': 'A',
          'data': 'episode-data',
          'timeoutMs': 30000,
          'plugin': rig.pathOf(a),
        });
        final loadX = rig.requests.indexWhere(
          (r) => r.method == 'loadPlugin' && r.path == rig.pathOf(x),
        );
        final loadLinks = rig.requests.indexOf(request);
        expect(loadX, greaterThanOrEqualTo(0));
        expect(loadX, lessThan(loadLinks));
        expect(links.streams.single.url, 'https://cdn.test/v.mp4');
        expect(links.streams.single.providerName, 'A');
        final call = rig.scheduler.calls.single;
        expect(call.priority, CallPriority.sources);
        expect(
          call.timeout,
          kCloudStreamPersonCeiling,
          reason:
              "a person call's backstop is the runtime's own (Ruling "
              '2F-94)',
        );
      });
    });

    test('a cancel while the extractor-only plugins load ends it at once, as '
        'ExtensionCancelled; the load goes on, and no loadLinks is sent '
        '(Ruling 2F-96)', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        final e = rig.register('E', providers: const [], extractors: 2);
        rig.heldLoads.add(rig.pathOf(e));
        final scope = CallScope();
        var ended = false;
        final links = failureOf(
          rig.runtime
              .providers()
              .single
              .loadStreams(CloudStreamTokens.episode('data'), scope: scope)
              .whenComplete(() => ended = true),
        );
        final load = await rig.next('loadPlugin', path: rig.pathOf(e));
        scope.cancel();
        await rig.eventually(() => ended, within: const Duration(seconds: 1));
        expect(
          await links,
          isA<ExtensionCancelled>().having((f) => f.extension, 'plugin', a),
        );
        expect(load.answered, isFalse, reason: 'the load goes on');
        rig.answerLoad(load);
        await rig.settle();
        expect(rig.requestsOf('loadLinks'), isEmpty);
        expect(rig.requestsOf('cancel'), isEmpty);
        expect(rig.scheduler.calls, isEmpty);
        await rig.loadThroughCall(a);
        expect(
          rig.loads.where((path) => path == rig.pathOf(e)),
          hasLength(1),
          reason: 'it loaded, and stays',
        );
      });
    });

    test('a token that is no token goes to the engine as it is', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('A');
        final result = rig.runtime.providers().single.loadStreams(
          '/raw/path',
          scope: CallScope(),
        );
        final request = await rig.next('loadLinks');
        expect(request.params['data'], '/raw/path');
        request.answer({'links': <Object?>[]});
        await result;
      });
    });

    test('subtitles with headers go through proxy, the others keep their '
        'address', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('A');
        final result = rig.runtime.providers().single.loadStreams(
          CloudStreamTokens.episode('d'),
          scope: CallScope(),
        );
        (await rig.next('loadLinks')).answer({
          'links': [
            {'url': 'https://cdn.test/v.m3u8', 'name': 'S'},
            {'url': 'https://cdn.test/w.m3u8', 'name': 'T'},
          ],
          'subtitles': [
            {
              'url': 'https://subs.test/en.vtt',
              'lang': 'English',
              'headers': {'Referer': 'https://subs.test'},
            },
            {'url': 'https://subs.test/fr.vtt', 'lang': 'French'},
            {
              'url': 'https://subs.test/de.vtt',
              'lang': 'German',
              'headers': <String, String>{},
            },
          ],
        });
        final links = await result;
        expect(rig.addresses.proxied, hasLength(1));
        expect(rig.addresses.proxied.single.url, 'https://subs.test/en.vtt');
        expect(rig.addresses.proxied.single.headers, {
          'Referer': 'https://subs.test',
        });
        for (final stream in links.streams) {
          expect(stream.subtitles!.map((s) => s.label), [
            'English',
            'French',
            'German',
          ]);
          expect(stream.subtitles!.map((s) => s.url), [
            startsWith('http://127.0.0.1:9/proxy/'),
            'https://subs.test/fr.vtt',
            'https://subs.test/de.vtt',
          ]);
        }
      });
    });

    test('a subtitle whose proxy fails is left out, with a warning naming '
        'only the provider and the error\'s type', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('A');
        rig.addresses.failure = const FormatException(
          'secret https://subs.test/en.vtt?token=abc',
        );
        final provider = rig.runtime.providers().single;
        final result = provider.loadStreams(
          CloudStreamTokens.episode('d'),
          scope: CallScope(),
        );
        (await rig.next('loadLinks')).answer({
          'links': [
            {'url': 'https://cdn.test/v.mp4', 'name': 'S'},
          ],
          'subtitles': [
            {
              'url': 'https://subs.test/en.vtt?token=abc',
              'lang': 'English',
              'headers': {'Cookie': 'a=b'},
            },
            {'url': 'https://subs.test/fr.vtt', 'lang': 'French'},
          ],
        });
        final links = await result;
        expect(links.streams.single.subtitles!.map((s) => s.label), ['French']);
        final warning = rig.logs.singleWhere((l) => l.contains('subtitle'));
        expect(warning, contains(provider.id));
        expect(warning, contains('FormatException'));
        expect(warning, isNot(contains('token')));
        expect(warning, isNot(contains('secret')));
        expect(warning, isNot(contains('subs.test')));
      });
    });

    test('no links with a full-screen window: the screen took Play, '
        'not a failure', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('A');
        final result = rig.runtime.providers().single.loadStreams(
          CloudStreamTokens.episode('d'),
          scope: CallScope(),
        );
        (await rig.next('loadLinks'))
            .answer({'links': <Object?>[], 'fullScreen': true});
        final links = await result;
        expect(links.streams, isEmpty);
        expect(links.screenTookPlay, isTrue);
      });
    });

    test('no links otherwise is an empty answer, not a failure', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('A');
        final result = rig.runtime.providers().single.loadStreams(
          CloudStreamTokens.episode('d'),
          scope: CallScope(),
        );
        (await rig.next('loadLinks')).answer({'links': <Object?>[]});
        final links = await result;
        expect(links.streams, isEmpty);
        expect(links.screenTookPlay, isFalse);
      });
    });

    test('links with no address are left out, with one warning naming the '
        'provider and the count, never an address', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('A');
        final provider = rig.runtime.providers().single;
        final result = provider.loadStreams(
          CloudStreamTokens.episode('d'),
          scope: CallScope(),
        );
        (await rig.next('loadLinks')).answer({
          'links': [
            {'url': 'https://cdn.test/ok.mp4', 'name': 'Good'},
            {'name': 'broken'},
          ],
        });
        final links = await result;
        expect(links.streams.single.url, 'https://cdn.test/ok.mp4');
        final warning = rig.logs.singleWhere((l) => l.contains(provider.id));
        expect(warning, contains('1 of 2'));
        expect(warning, isNot(contains('cdn.test')));
      });
    });

    test('a malformed answer fails as unreadable; an error is typed', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.register('A');
        final provider = rig.runtime.providers().single;
        final bad = provider.loadStreams(
          CloudStreamTokens.episode('d'),
          scope: CallScope(),
        );
        (await rig.next('loadLinks')).answer({
          'links': [
            {'url': 'https://cdn.test/v.mp4', 'name': 5},
          ],
        });
        expect(await _failureText(bad), contains('could not be read'));
        final failing = provider.loadStreams(
          CloudStreamTokens.episode('d'),
          scope: CallScope(),
        );
        (await rig.next('loadLinks')).fail('java.lang.Exception', 'no server');
        expect(await failureOf(failing), isA<ExtensionFailed>());
      });
    });

    test('a malformed token fails typed, with no engine call', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        final provider = rig.runtime.providers().single;
        for (final token in ['cs3data:***', 'cs3torrent:***']) {
          final failure = await failureOf(
            provider.loadStreams(token, scope: CallScope()),
          );
          expect(failure, isA<ExtensionFailed>());
          expect(failure.extension, a);
          expect(failure.message, "the episode's address could not be read");
        }
        expect(rig.starts, 0);
        expect(rig.requests, isEmpty);
      });
    });
  });
}

/// What a walk of [CloudStreamProvider.homeSections] gave, as it gave it: its
/// parts, then its error, in [events]; and whether it [closed].
final class _Heard {
  _Heard(Stream<CloudStreamHomePart> walk) {
    subscription = walk.listen(
      events.add,
      onError: (Object error) => events.add(error),
      onDone: () => closed = true,
    );
  }

  final events = <Object>[];
  late final StreamSubscription<CloudStreamHomePart> subscription;
  var closed = false;

  List<CloudStreamHomePart> get parts =>
      events.whereType<CloudStreamHomePart>().toList();
}

/// A scheduler that throws a [StateError] for its first call, then runs
/// calls on [_inner].
final class _BuggyScheduler implements ExtensionScheduler {
  _BuggyScheduler(this._inner);

  final ExtensionScheduler _inner;
  var _first = true;

  @override
  Future<T> run<T>(ExtensionCall<T> call) async {
    if (_first) {
      _first = false;
      throw StateError('a bug in the scheduler');
    }
    return _inner.run(call);
  }

  @override
  Stream<CallResult<T>> runAll<T>(Iterable<ExtensionCall<T>> calls) =>
      _inner.runAll(calls);

  @override
  void resize(LaneLimits limits) => _inner.resize(limits);

  @override
  void pause() => _inner.pause();

  @override
  void resume() => _inner.resume();

  @override
  SchedulerStats get stats => _inner.stats;
}
