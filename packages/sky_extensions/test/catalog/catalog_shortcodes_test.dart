// SkyStream's shortcodes (plan 2H-6, Ruling 2H-17): v2's
// `RepositoryService.resolveShortcode` and `resolveShortLink`, ported as
// `CatalogShortcodes`, over the `http` lane, with v2's searches of a
// shortener's page as linear scans (`catalogShortLinkTarget`).
//
// Ported from v2's test/core/extensions/repository_service_test.dart: its
// shortcode resolution and redirect-target cases, kept as they are, with the
// shortener's host made synthetic. Nothing compares the page's searches with
// v2's own regexes any more.
@Timeout(Duration(seconds: 120))
library;

import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/catalog/catalog_shortcodes.dart'
    show debugShortLinkPageReadOn;
import 'package:sky_net/sky_net.dart' show kDefaultBrowserUserAgent;
import 'package:sky_test/thread_time.dart';

import 'catalog_rig.dart';

/// A shortener of the test's own, on a synthetic host.
const _base = 'http://s.test:8080';

/// What a test's shortener answers at [path]: a 302 to [location].
FakeAnswer _redirect(String location, {int status = 302}) => FakeAnswer(
  status: status,
  headers: {
    'location': [location],
  },
);

/// A 200 HTML page holding [html].
FakeAnswer _page(String html) => FakeAnswer.text(html, headers: htmlHeaders);

/// What [future] failed with. One that answers fails the test.
Future<Object> _caught(Future<Object?> future) async {
  try {
    await future;
  } on Object catch (error) {
    return error;
  }
  fail('it answered');
}

/// The best of five runs of [run], in milliseconds.
int _bestOfFive(void Function() run) {
  var best = 1 << 30;
  for (var i = 0; i < 5; i++) {
    final used = threadTime(run).inMilliseconds;
    if (used < best) best = used;
  }
  return best;
}

void main() {
  late CatalogRig rig;
  late CatalogShortcodes shortcodes;

  setUp(() {
    rig = catalogRig();
    shortcodes = CatalogShortcodes(http: rig.http, scheduler: rig.scheduler);
    rig.http
      ..answer(
        Uri.parse('$_base/redirect'),
        _redirect('https://repo.test/repo.json'),
      )
      ..answer(
        Uri.parse('$_base/meta'),
        _page(
          '<html><head><meta http-equiv="refresh" '
          'content="0;url=https://repo.test/meta.json"></head></html>',
        ),
      )
      ..answer(
        Uri.parse('$_base/js'),
        _page(
          "<html><script>window.location = "
          "'https://repo.test/js.json';</script></html>",
        ),
      )
      ..answer(Uri.parse('$_base/dead'), _redirect('https://cutt.ly/404'))
      ..answer(Uri.parse('$_base/relative'), _redirect('/repo.json'))
      ..answer(
        Uri.parse('$_base/meta-relative'),
        _page(
          '<html><head><meta http-equiv="refresh" '
          'content="0;url=/meta.json"></head></html>',
        ),
      )
      ..answer(
        Uri.parse('$_base/js-relative'),
        _page("<html><script>window.location = '/js.json';</script></html>"),
      )
      ..answer(
        Uri.parse('$_base/plain'),
        _redirect('http://repo.test/plain.json'),
      )
      ..answer(Uri.parse('$_base/scheme'), _redirect('javascript:alert(1)'))
      ..answer(Uri.parse('$_base/empty-location'), _redirect(''))
      ..answer(Uri.parse('$_base/hash-location'), _redirect('#'))
      ..answer(Uri.parse('$_base/no-host'), _redirect('http:foo'))
      ..answer(
        Uri.parse('$_base/meta-hash'),
        _page(
          '<html><head><meta http-equiv="refresh" '
          'content="0;url=#"></head></html>',
        ),
      )
      ..answer(
        Uri.parse('$_base/js-query'),
        _page("<script>location.href = '?lang=en';</script>"),
      )
      ..answer(Uri.parse('$_base/missing'), FakeAnswer(status: 404))
      ..answer(Uri.parse('$_base/gone'), FakeAnswer(status: 410))
      ..answer(Uri.parse('$_base/busy'), FakeAnswer(status: 429))
      ..answer(Uri.parse('$_base/broken'), FakeAnswer(status: 503));
  });

  Future<String?> follow(String path, {CallScope? scope}) => shortcodes.follow(
    '$_base$path',
    priority: CallPriority.background,
    scope: scope ?? CallScope(),
  );

  group("shortcode resolution (v2's repository_service_test.dart)", () {
    test('follows a redirect header', () async {
      expect(await follow('/redirect'), 'https://repo.test/repo.json');
    });

    test('follows a meta refresh page', () async {
      expect(await follow('/meta'), 'https://repo.test/meta.json');
    });

    test('follows a javascript redirect page', () async {
      expect(await follow('/js'), 'https://repo.test/js.json');
    });

    test('treats the shortener 404 page as "no such code"', () async {
      expect(await follow('/dead'), isNull);
      expect(await follow('/missing'), isNull);
      expect(await follow('/gone'), isNull);
    });

    test('a shortener turning the lookup away is not "no such code"', () async {
      final busy = await _caught(follow('/busy'));
      expect(busy, isA<CatalogUnreachable>());
      expect(
        (busy as CatalogUnreachable).message,
        contains('too many lookups'),
      );
      expect(busy.subject, 'skystream:s.test');
      expect(await _caught(follow('/broken')), isA<CatalogUnreachable>());
    });

    test('recognises the shortener dead ends', () {
      String? target(String url) => catalogShortLinkTarget(
        '$_base/x',
        '<meta http-equiv="refresh" content="0;url=$url">',
      );
      expect(target('https://cutt.ly/404'), isNull);
      expect(target('https://cutt.ly/'), isNull);
      expect(target('https://cutt.ly'), isNull);
      expect(target('https://py.md/404'), isNull);
      expect(target('https://py.md'), isNull);
      expect(target('https://site.test/x.json'), 'https://site.test/x.json');
    });

    test('unescapes html entities in a redirect target', () {
      expect(
        catalogShortLinkTarget(
          '$_base/x',
          '<meta http-equiv="refresh" '
              'content="0;url=https://e.test/a.json?x=1&amp;y=2">',
        ),
        'https://e.test/a.json?x=1&y=2',
      );
    });
  });

  // Read against the short link that answered, as a browser would, and never
  // left on plain http: a repository's address decides which code the app
  // installs and runs.
  group('a redirect target', () {
    String local(String path) => 'https://s.test:8080$path';

    test('in a relative Location is read against the short link', () async {
      expect(await follow('/relative'), local('/repo.json'));
    });

    test('in a relative meta refresh is read the same way', () async {
      expect(await follow('/meta-relative'), local('/meta.json'));
    });

    test('in a relative javascript redirect is read the same way', () async {
      expect(await follow('/js-relative'), local('/js.json'));
    });

    test('on plain http is taken over https', () async {
      expect(await follow('/plain'), 'https://repo.test/plain.json');
    });

    test('that is not a web address leads nowhere', () async {
      expect(await follow('/scheme'), isNull);
    });

    for (final (path, kind) in <(String, String)>[
      ('/empty-location', 'an empty Location'),
      ('/hash-location', 'a fragment-only Location'),
      ('/meta-hash', 'a fragment-only meta refresh'),
      ('/js-query', 'a query-only javascript redirect'),
      ('/no-host', 'a Location with a scheme and no host'),
    ]) {
      test('in $kind leads nowhere', () async {
        expect(await follow(path), isNull);
      });
    }

    test('back at the short link lets the next spelling be tried', () async {
      final found = await shortcodes.find(
        ['$_base/hash-location', '$_base/redirect'],
        priority: CallPriority.background,
        scope: CallScope(),
      );
      expect(found.url, 'https://repo.test/repo.json');
      expect(found.shortLink, '$_base/redirect');
    });
  });

  group('a lookup', () {
    test('sends no redirect-following GET with the browser agent, on the '
        'http lane, at its priority and under its scope', () async {
      final scope = CallScope();
      await shortcodes.follow(
        '$_base/redirect',
        priority: CallPriority.onScreen,
        scope: scope,
      );

      final sent = rig.http.sent.single;
      expect(sent.request.method, 'GET');
      expect(sent.request.followRedirects, isFalse);
      expect(sent.request.headers['User-Agent'], kDefaultBrowserUserAgent);
      expect(sent.request.maxBytes, 64 * 1024);
      expect(sent.request.cutAtCap, isTrue);
      expect(sent.request.personWaiting, isTrue);
      expect(sent.request.checkSource, 'skystream:s.test');
      final call = rig.scheduler.calls.single;
      expect(call.lane, ExtensionLane.http);
      expect(call.priority, CallPriority.onScreen);
      expect(call.extension.label, 'skystream:s.test');
      expect(call.scope, same(scope));
    });

    test('has 40 s with a person waiting, for a bot check to ask them, else '
        '30 s', () async {
      for (final (priority, seconds) in [
        (CallPriority.onScreen, 40),
        (CallPriority.background, 30),
      ]) {
        await shortcodes.follow(
          '$_base/redirect',
          priority: priority,
          scope: CallScope(),
        );
        final timeout = Duration(seconds: seconds);
        expect(rig.scheduler.calls.last.timeout, timeout);
        expect(rig.http.requests.last.timeout, timeout);
      }
    });

    test("the time of a check doesn't count while a person waits, and does "
        'when nobody does', () {
      for (final priority in [CallPriority.onScreen, CallPriority.background]) {
        fakeAsync((time) {
          final url = Uri.parse('$_base/checked');
          rig.http.route(url, (request) async {
            request.onCheckWait?.call(waiting: true);
            await Future<void>.delayed(const Duration(seconds: 90));
            request.onCheckWait?.call(waiting: false);
            return FakeAnswer(
              status: 302,
              headers: {
                'location': ['https://repo.test/repo.json'],
              },
            );
          });
          Object? came;
          shortcodes
              .follow('$url', priority: priority, scope: CallScope())
              .then<void>(
                (target) => came = target,
                onError: (Object error) => came = error,
              );
          time.elapse(const Duration(seconds: 100));
          expect(
            came,
            priority == CallPriority.background
                ? isA<CatalogUnreachable>()
                : 'https://repo.test/repo.json',
          );
        });
      }
    });

    test(
      'reads a page cut at 64 KiB, and finds a target in what it read',
      () async {
        final page =
            '<meta http-equiv="refresh" content="0;url=https://repo.test/'
            'early.json">${'x' * (70 * 1024)}';
        rig.http.answer(Uri.parse('$_base/long'), _page(page));
        expect(await follow('/long'), 'https://repo.test/early.json');
        expect(rig.http.sentTo(Uri.parse('$_base/long')).single.cut, isTrue);
      },
    );

    test('a cancel is never a catalog error', () async {
      final hold = rig.http.hold(Uri.parse('$_base/held'));
      final scope = CallScope();
      final pending = _caught(follow('/held', scope: scope));
      await hold.reached;
      scope.cancel();
      expect(await pending, isA<ExtensionCancelled>());
    });

    test('find stops at a cancel, and tries no other spelling', () async {
      final scope = CallScope()..cancel();
      final error = await _caught(
        shortcodes.find(
          ['$_base/redirect', '$_base/meta'],
          priority: CallPriority.background,
          scope: scope,
        ),
      );
      expect(error, isA<ExtensionCancelled>());
      expect(rig.http.sent, isEmpty);
    });

    test('find with no spelling that exists says so, typed', () async {
      final error = await _caught(
        shortcodes.find(
          ['$_base/missing', '$_base/gone'],
          priority: CallPriority.background,
          scope: CallScope(),
        ),
      );
      expect(error, isA<CatalogNotARepository>());
      expect((error as CatalogNotARepository).subject, 'skystream:s.test');
      expect(error.fault.code, CatalogFaultCode.unknownCode);
    });

    test('find that met a shortener turning it away says it could not reach '
        'the shortener, after trying every spelling', () async {
      final error = await _caught(
        shortcodes.find(
          ['$_base/busy', '$_base/missing'],
          priority: CallPriority.background,
          scope: CallScope(),
        ),
      );
      expect(error, isA<CatalogUnreachable>());
      expect(
        (error as CatalogUnreachable).fault.code,
        CatalogFaultCode.codeServiceBusy,
      );
      expect(rig.http.requests.map((r) => '${r.url}'), [
        '$_base/busy',
        '$_base/missing',
      ]);
    });

    test('a lookup the network failed says why, and at which host', () async {
      const key = 'a1s2d3f4g5h6j7k8';
      for (final (reason, code) in [
        (ExtensionHttpReason.noHost, CatalogFaultCode.noHost),
        (ExtensionHttpReason.refused, CatalogFaultCode.noConnection),
        (ExtensionHttpReason.timeout, CatalogFaultCode.timeout),
        (ExtensionHttpReason.insecure, CatalogFaultCode.insecure),
      ]) {
        for (final (at, host) in [
          (null, 's.test'),
          ('files.test', 'files.test'),
          ('$key.files.test', '….files.test'),
        ]) {
          rig.http.route(
            Uri.parse('$_base/fails'),
            (_) => throw ExtensionHttpException(
              'DioException [connection error]: SocketException',
              reason: reason,
              host: at,
            ),
          );
          final error = await _caught(follow('/fails')) as CatalogError;
          expect(error, isA<CatalogUnreachable>());
          expect((error.fault.code, error.fault.host == host), (code, true));
          expect(error.stored.contains(key), isFalse);
        }
      }
    });

    test('find that met two failures throws the last', () async {
      rig.http.answer(
        Uri.parse('http://t.test:8080/down'),
        FakeAnswer(status: 503),
      );
      final error = await _caught(
        shortcodes.find(
          ['$_base/busy', 'http://t.test:8080/down'],
          priority: CallPriority.background,
          scope: CallScope(),
        ),
      );
      expect(error, isA<CatalogUnreachable>());
      expect((error as CatalogUnreachable).subject, 'skystream:t.test');
    });

    test('find runs each lookup through the step it is given', () async {
      final looked = <int>[];
      final found = await shortcodes.find(
        ['$_base/missing', '$_base/redirect'],
        priority: CallPriority.background,
        scope: CallScope(),
        each: (lookup) async {
          looked.add(rig.http.sent.length);
          final target = await lookup();
          looked.add(rig.http.sent.length);
          return target;
        },
      );
      expect(found.url, 'https://repo.test/repo.json');
      expect(looked, [0, 1, 1, 2], reason: 'one lookup inside each step');
    });

    test('a page of 16 KiB or more is decoded and searched off the UI '
        'isolate, and answers the same', () async {
      final page =
          '${'<p>${'y' * 100}</p>' * 200}'
          '<meta http-equiv="refresh" content="0;url=https://repo.test/'
          'far.json">';
      expect(utf8.encode(page).length, greaterThan(16 * 1024));
      rig.http.answer(Uri.parse('$_base/far'), _page(page));
      expect(await follow('/far'), 'https://repo.test/far.json');
      expect(debugShortLinkPageReadOn, 'short link page');
      expect(await follow('/meta'), 'https://repo.test/meta.json');
      expect(debugShortLinkPageReadOn, isNot('short link page'));
    });
  });

  // v2's regexes are greedy: the first <meta tag that matches wins, and within
  // it the last http-equiv refresh that still lets the rest match, then the
  // last such content=", then the last url= in that value; the location
  // searches take the first assignment that matches.
  group("the page's searches answer as v2's regexes", () {
    const link = 'https://cutt.ly/sky-x';
    String? target(String page) => catalogShortLinkTarget(link, page);

    // JavaScript's \s: [\t\n\v\f\r \u00a0\u1680\u2000-\u200a\u2028\u2029
    // \u202f\u205f\u3000\ufeff], around a location's `=`, where no trim
    // hides it.
    test("a space is JavaScript's \\s, every member and nothing else", () {
      const js = 'https://repo.test/js.json';
      String page(int unit) {
        final space = String.fromCharCode(unit);
        return "<script>location$space=$space'$js'</script>";
      }

      for (final unit in [
        0x09,
        0x0A,
        0x0B,
        0x0C,
        0x0D,
        0x20,
        0xA0,
        0x1680,
        for (var u = 0x2000; u <= 0x200A; u++) u,
        0x2028,
        0x2029,
        0x202F,
        0x205F,
        0x3000,
        0xFEFF,
      ]) {
        expect(target(page(unit)), js, reason: 'U+${unit.toRadixString(16)}');
      }
      for (final unit in [0x08, 0x1C, 0x1F, 0x85, 0x180E, 0x200B, 0x2060]) {
        expect(
          target(page(unit)),
          isNull,
          reason: 'U+${unit.toRadixString(16)}',
        );
      }
    });

    // v2's regexes fold ASCII letters alone, as a non-unicode
    // case-insensitive RegExp does: `ſ`, `ı` and `İ` are no `s` or `i`.
    test("case is read as v2's regexes read it: ASCII letters alone", () {
      const meta = 'https://repo.test/meta.json';
      String page(String equiv, String refresh) =>
          '<meta $equiv="$refresh" content="0;url=$meta">';

      expect(target(page('HTTP-EQUIV', 'REFRESH')), meta);
      expect(target(page('Http-Equiv', 'Refresh')), meta);
      for (final (equiv, refresh) in [
        ('http-equ\u0131v', 'refresh'),
        ('http-equ\u0130v', 'refresh'),
        ('HTTP-EQU\u0131V', 'REFRESH'),
        ('http-equiv', 'refre\u017Fh'),
        ('HTTP-EQUIV', 'REFRE\u017FH'),
      ]) {
        expect(target(page(equiv, refresh)), isNull, reason: '$equiv $refresh');
      }
    });

    test('a meta tag in any case, quoted or not', () {
      expect(
        target('<META HTTP-EQUIV=REFRESH CONTENT="0; URL=https://a.test/x">'),
        'https://a.test/x',
      );
      expect(
        target('<meta http-equiv="Refresh" content="0;url=https://a.test/y">'),
        'https://a.test/y',
      );
    });

    test('the first tag that matches wins, not the first tag', () {
      expect(
        target(
          '<meta name="x"><meta http-equiv=refresh content="url=https://a.test/'
          '1"><meta http-equiv=refresh content="url=https://a.test/2">',
        ),
        'https://a.test/1',
      );
    });

    test('within a tag, the last content= and the last url= in its value', () {
      expect(
        target(
          '<meta http-equiv=refresh content="url=https://a.test/1" '
          'content="0;url=https://a.test/2;url=https://a.test/3">',
        ),
        'https://a.test/3',
      );
    });

    test('a content value may hold >, and its url= after it counts', () {
      expect(
        target(
          '<meta http-equiv=refresh content="0;a>b;url=https://a.test/z"><p>',
        ),
        'https://a.test/z',
      );
    });

    test('a content= after the tag has closed does not count', () {
      expect(
        target(
          '<meta http-equiv=refresh><b content="0;url=https://a.test/no">',
        ),
        isNull,
      );
    });

    test('a refresh must come before the content it goes with', () {
      expect(
        target('<meta content="0;url=https://a.test/no" http-equiv=refresh>'),
        isNull,
      );
    });

    test('an unfollowable meta target falls to the location searches', () {
      expect(
        target(
          '<meta http-equiv=refresh content="0;url=javascript:x">'
          "<script>location = 'https://a.test/js'</script>",
        ),
        'https://a.test/js',
      );
    });

    test('a location in either quote, with window. and .href, spaced or '
        'not', () {
      expect(
        target('window.location.href="https://a.test/1"'),
        'https://a.test/1',
      );
      expect(target("location =  'https://a.test/2'"), 'https://a.test/2');
      expect(target('LOCATION\t=\n"https://a.test/3"'), 'https://a.test/3');
    });

    test('a double-quoted location wins over a single-quoted one before '
        'it', () {
      expect(
        target("location='https://a.test/s'; location=\"https://a.test/d\""),
        'https://a.test/d',
      );
    });

    test('an empty location value does not match', () {
      expect(
        target('location=""; location="https://a.test/n"'),
        'https://a.test/n',
      );
    });

    test('an empty page leads nowhere', () {
      expect(target(''), isNull);
    });
  });

  group('each search over fetched text is linear', () {
    const link = 'https://cutt.ly/sky-x';

    test('64 KiB of "<meta http-equiv=refresh " repeated', () {
      final page = '<meta http-equiv=refresh ' * (64 * 1024 ~/ 25);
      final ms = _bestOfFive(() => catalogShortLinkTarget(link, page));
      expect(ms, lessThan(200));
    });

    test('64 KiB of "location=" repeated', () {
      final page = 'location=' * (64 * 1024 ~/ 9);
      final ms = _bestOfFive(() => catalogShortLinkTarget(link, page));
      expect(ms, lessThan(200));
    });

    test('64 KiB of content values that never close', () {
      final page =
          '<meta http-equiv=refresh content="${'url=' * (64 * 1024 ~/ 4)}';
      final ms = _bestOfFive(() => catalogShortLinkTarget(link, page));
      expect(ms, lessThan(200));
    });

    test('64 KiB of unclosed meta tags with refreshes and contents', () {
      final page =
          '<meta http-equiv=refresh content="url=" ' * (64 * 1024 ~/ 40);
      final ms = _bestOfFive(() => catalogShortLinkTarget(link, page));
      expect(ms, lessThan(200));
    });
  });
}
