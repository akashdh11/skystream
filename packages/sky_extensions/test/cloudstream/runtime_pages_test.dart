// The pages a CloudStream plugin's screen shows on the JVM engines, routed by
// the runtime (plan 2F-11, Ruling 2F-74): the `webRequest` ops `page`,
// `navigate`, `closePage` and `eval` go to the app's CloudStreamPages, in
// order; what a page does goes back as `webPage` to the engine that asked,
// and an eval's result as its `webReply`, never to a newer engine; with no
// pages a page request is answered at once; an engine's stop closes its
// pages, and the runtime's close every page (carried from 2F-7). Each test
// runs the client's real worker isolate, with the engine played by the rig
// (cloudstream_rig.dart) and the pages' browsers by v2's fake
// (fake_page_browser.dart).
//
// A page's address, its headers, its scripts, its cookies and its title hold
// [_secret], and every test's log lines are checked for it after the test.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:convert';

import 'package:challenge_browser/challenge_browser.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';

import 'cloudstream_rig.dart';
import 'fake_page_browser.dart';

/// What a value a log line must never carry holds.
const _secret = 'SECRET';

/// A rig whose runtime shows its pages' browsers through [pages] (none when
/// null), on a lane of 2. Its log lines are checked after it closed.
CloudStreamRig _rig([CloudStreamPages? pages]) {
  late final CloudStreamRig rig;
  addTearDown(() {
    for (final line in rig.logs) {
      expect(line.toUpperCase(), isNot(contains(_secret)), reason: line);
    }
  });
  rig = cloudStreamRig(lane: 2, pages: pages);
  return rig;
}

/// The pages of a test: each page it makes is the next of [browsers].
CloudStreamPages _pages(List<FakePageBrowser> browsers) {
  final made = [...browsers];
  final pages = CloudStreamPages(
    create: () async => made.removeAt(0),
    desktop: true,
  );
  addTearDown(pages.dispose);
  return pages;
}

/// The engine's `webRequest` for a page [rid] at node [node] of screen
/// [session], with an answering interface.
Map<String, Object?> _page(int rid, {int session = 2, int node = 9}) => {
  'event': 'webRequest',
  'op': 'page',
  'rid': rid,
  'session': session,
  'node': node,
  'url': 'https://site.test/$_secret-login',
  'headers': {'Referer': 'https://site.test/$_secret-ref'},
  'userAgent': '$_secret-agent/1.0',
  'interfaces': {
    'Bridge': ['signedIn'],
  },
  'answering': {
    'Bridge': ['token'],
  },
};

/// Every `webPage` [engine] was sent, as `rid type`.
List<String> _reports(FakeEngine engine) => [
  for (final request in engine.requests)
    if (request.method == 'webPage')
      '${request.params['rid']} ${request.params['type']}',
];

void main() {
  group('the ops (Ruling 2F-74)', () {
    test(
      'a page opens with the engine\'s agent, scripts and address; what it '
      'does goes back to that engine as webPage, in order; it loads again, '
      'runs a script whose result is the eval\'s webReply, and goes',
      () async {
        final browser = FakePageBrowser()
          ..jar = const [
            (
              name: 'session',
              value: '$_secret-ok',
              domain: '.s',
              secure: false,
            ),
          ];
        final pages = _pages([browser]);
        final rig = _rig(pages);
        await rig.run(() async {
          await rig.loadThroughCall(rig.register('A'));
          rig.engine.emit(_page(4));
          await rig.eventually(() => browser.loads.isNotEmpty);
          expect(browser.agent, '$_secret-agent/1.0');
          expect(browser.loads.single.url, 'https://site.test/$_secret-login');
          expect(browser.loads.single.headers, {
            'Referer': 'https://site.test/$_secret-ref',
          });
          expect(pages.at(2, 9)?.rid, 4);
          expect(browser.holding, isTrue);
          final url = Uri.parse('https://site.test/$_secret-login');
          browser.controller
            ..add(PageStarted(url))
            ..add(const ScriptMessage('{"cs3-js":1,"name":"Bridge","args":[]}'))
            ..add(PageFinished(url));
          await rig.eventually(() => _reports(rig.engine).length == 4);
          expect(_reports(rig.engine), [
            '4 request',
            '4 started',
            '4 message',
            '4 finished',
          ]);
          final started = rig.requestsOf('webPage')[1].params;
          expect(started['url'], 'https://site.test/$_secret-login');
          expect(started['cookies'], [
            {'name': 'session', 'value': '$_secret-ok', 'domain': '.s'},
          ]);
          rig.engine
            ..emit({
              'event': 'webRequest',
              'op': 'navigate',
              'rid': 4,
              'url': 'https://site.test/$_secret-next',
              'headers': {'X': '1'},
            })
            ..emit({
              'event': 'webRequest',
              'op': 'eval',
              'rid': 30,
              'page': 4,
              'script': '$_secret-script',
            });
          final reply = await rig.next('webReply');
          expect(reply.params, {'rid': 30, 'result': '"done"'});
          expect(browser.loads.last.url, 'https://site.test/$_secret-next');
          expect(browser.loads.last.headers, {'X': '1'});
          expect(browser.evaluated, ['$_secret-script']);
          rig.engine.emit({'event': 'webRequest', 'op': 'closePage', 'rid': 4});
          await rig.eventually(() => browser.disposed);
          expect(pages.at(2, 9), isNull);
          expect(
            _reports(rig.engine),
            hasLength(4),
            reason: 'the engine closed it: nothing to tell it',
          );
        });
      },
    );

    test("an answering call's prompt gets the engine's answer to its "
        'webPage, and a page dialog the answer the engine gives', () async {
      final browser = FakePageBrowser();
      final pages = _pages([browser]);
      final rig = _rig(pages);
      await rig.run(() async {
        await rig.loadThroughCall(rig.register('A'));
        rig.pageAnswers
          ..['call'] = {'value': '$_secret-token'}
          ..['dialog'] = {'accept': true, 'text': 'Tester'};
        rig.engine.emit(_page(4));
        await rig.eventually(() => pages.at(2, 9) != null);
        final marker = pages.at(2, 9)!.marker;
        browser.controller
          ..add(
            ScriptMessage(
              jsonEncode({
                'cs3-js': 1,
                'name': 'Bridge',
                'method': 'token',
                'args': const <Object?>[],
                'id': 'd.1',
              }),
            ),
          )
          ..add(
            PageDialog(id: 7, kind: DialogKind.prompt, message: '${marker}d.1'),
          )
          ..add(
            const PageDialog(
              id: 8,
              kind: DialogKind.prompt,
              message: 'Your name?',
            ),
          );
        await rig.eventually(() => browser.answered.length == 2);
        expect(
          browser.answered,
          containsAll([
            (id: 7, accept: true, text: jsonEncode({'v': '$_secret-token'})),
            (id: 8, accept: true, text: 'Tester'),
          ]),
        );
        expect(_reports(rig.engine), ['4 call', '4 dialog']);
      });
    });

    test('with no pages, a page request is answered at once: the page is '
        'closed and an eval gets null, so no plugin thread waits; a load '
        'again and a close need no answer', () async {
      final rig = _rig();
      await rig.run(() async {
        await rig.loadThroughCall(rig.register('A'));
        rig.engine
          ..emit(_page(5))
          ..emit({
            'event': 'webRequest',
            'op': 'navigate',
            'rid': 5,
            'url': 'https://site.test/$_secret-next',
          })
          ..emit({
            'event': 'webRequest',
            'op': 'eval',
            'rid': 6,
            'page': 5,
            'script': '$_secret-script',
          })
          ..emit({'event': 'webRequest', 'op': 'closePage', 'rid': 5});
        expect((await rig.next('webReply')).params, {
          'rid': 6,
          'result': 'null',
        });
        await rig.heardEvents();
        await rig.settle();
        expect(_reports(rig.engine), ['5 closed']);
        expect(rig.requestsOf('webReply'), hasLength(1));
      });
    });
  });

  group("the engine's stop and the runtime's close (carried from 2F-7)", () {
    test("when an engine stops, the pages it asked for close; what was asked "
        'of it then reaches no engine, and a newer engine\'s pages are its own, '
        'whatever their numbers', () async {
      final first = FakePageBrowser();
      final second = FakePageBrowser();
      final pages = _pages([first, second]);
      final rig = _rig(pages);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final old = rig.engine;
        // The engine holds the page's dialog: its answer never comes.
        rig.held.add('webPage');
        old.emit(_page(4));
        await rig.eventually(() => pages.at(2, 9) != null);
        first.controller.add(
          const PageDialog(id: 3, kind: DialogKind.alert, message: 'Held'),
        );
        await rig.eventually(() => _reports(old).isNotEmpty);
        old.die('engine exited with code 1');
        await rig.eventually(() => first.disposed);
        expect(pages.at(2, 9), isNull);
        rig.held.remove('webPage');
        await rig.loadThroughCall(a);
        expect(rig.engine, isNot(same(old)));
        rig.engine.emit(_page(4, node: 10));
        await rig.eventually(() => second.loads.isNotEmpty);
        expect(pages.at(2, 10)?.browser, same(second));
        second.controller.add(PageFinished(Uri.parse('https://site.test/')));
        await rig.eventually(() => _reports(rig.engine).isNotEmpty);
        expect(_reports(rig.engine), ['4 finished']);
        expect(_reports(old), ['4 dialog'], reason: 'nothing more for it');
        expect(second.disposed, isFalse);
      });
    });

    test("a page's failure is its engine's (review Minor 2): once another "
        'engine starts, a screen at the same session and node has none, and '
        "so shows the spinner until its own page opens, as v2's did", () async {
      final pages = CloudStreamPages(
        create: () async => throw StateError('no browser'),
      );
      addTearDown(pages.dispose);
      final rig = _rig(pages);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final old = rig.engine;
        old.emit(_page(4));
        await rig.eventually(() => pages.failedAt(2, 9));
        old.die('engine exited with code 1');
        await rig.eventually(() => rig.reports.isNotEmpty);
        expect(pages.failedAt(2, 9), isTrue, reason: 'nothing started yet');
        var told = 0;
        pages.addListener(() => told++);
        await rig.loadThroughCall(a);
        expect(rig.engine, isNot(same(old)));
        expect(pages.failedAt(2, 9), isFalse);
        expect(pages.at(2, 9), isNull, reason: 'no page there yet');
        expect(told, greaterThan(0), reason: 'the screens hear it');
      });
    });

    test(
      "the runtime's close disposes every page, one being made too",
      () async {
        final first = FakePageBrowser();
        final second = FakePageBrowser();
        final made = Completer<CloudStreamPageBrowser>();
        final queue = <Future<CloudStreamPageBrowser> Function()>[
          () async => first,
          () => made.future,
        ];
        final pages = CloudStreamPages(create: () => queue.removeAt(0)());
        addTearDown(pages.dispose);
        final rig = _rig(pages);
        await rig.run(() async {
          await rig.loadThroughCall(rig.register('A'));
          rig.engine
            ..emit(_page(4))
            ..emit(_page(5, node: 10));
          await rig.eventually(() => pages.at(2, 9) != null);
          final closing = rig.runtime.close();
          made.complete(second);
          await closing;
          expect(first.disposed && second.disposed, isTrue);
          expect(pages.at(2, 9), isNull);
          expect(pages.at(2, 10), isNull);
        });
      },
    );
  });

  test("the link's lines name the op and the error's type alone: a page "
      'request it cannot read, and one that fails', () async {
    final pages = CloudStreamPages(
      create: () async => throw StateError('$_secret-no-browser'),
    );
    addTearDown(pages.dispose);
    final rig = _rig(pages);
    await rig.run(() async {
      await rig.loadThroughCall(rig.register('A'));
      rig.failing['webPage'] = (
        'java.lang.IllegalStateException',
        'https://site.test/$_secret-page',
      );
      rig.engine
        ..emit({'event': 'webRequest', 'op': 'page', 'url': '$_secret-url'})
        ..emit(_page(4));
      await rig.eventually(() => rig.requestsOf('webPage').isNotEmpty);
      await rig.settle();
      expect(
        rig.logs.where((line) => line.contains('cannot read')),
        hasLength(1),
      );
      expect(
        rig.logs.where(
          (line) => line.contains(
            'a page request (page) failed (java.lang.IllegalStateException)',
          ),
        ),
        hasLength(1),
      );
    });
  });
}
