// The ports the app implements for the JS runtime (plan 2D-7), and the capped
// body reader its HTTP port uses (Ruling 2D-25). The cap tests are v2's,
// ported from test/core/extensions/engine/js_engine_http_cap_test.dart (audit
// W24): a body past the cap must be refused without being transferred, since
// the point of the cap is the memory and the transfer.
import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';

void main() {
  const chunk = 512 * 1024;
  const mib = 1024 * 1024;

  group('the 8 MB cap', () {
    test('a request is capped at 8 MiB unless it says otherwise', () {
      final request = ExtensionHttpRequest(
        method: 'GET',
        url: Uri.parse('https://plugin.test/page'),
        headers: const <String, String>{},
      );
      expect(request.maxBytes, 8 * mib);
      expect(kExtensionHttpMaxBytes, 8 * mib);
      expect(kExtensionHttpHeadBytes, 16 * 1024);
      expect(request.retried, isFalse);
    });

    // What SkyStream's bridge and Stremio's fetcher send: they name none of
    // plan 2E's options, so their requests go as they did.
    test('a request follows redirects, refuses a body past its cap, has no '
        'media cap, tells nobody of a check, takes every cookie of the '
        "site's clearance and lets the client imply a type, unless it says "
        'otherwise (Rulings 2E-4, 2E-37 and 2E-40)', () {
      final request = ExtensionHttpRequest(
        method: 'GET',
        url: Uri.parse('https://plugin.test/page'),
        headers: const <String, String>{},
      );
      expect(request.followRedirects, isTrue);
      expect(request.cutAtCap, isFalse);
      expect(request.mediaMaxBytes, isNull);
      expect(request.onCheckWait, isNull);
      expect(request.checkCookiesOnly, isFalse);
      expect(request.impliedContentType, isTrue);
    });

    test('aborts mid-stream once the body passes the cap, leaving the rest of '
        'the transfer unread', () async {
      // 16 MB with no declared length: a chunked video answer.
      final body = _CountedBody(chunkBytes: chunk, chunks: 32);
      await expectLater(
        readCappedBody(body.stream(), maxBytes: 8 * mib),
        throwsA(isA<ExtensionHttpException>()),
      );
      // An 8 MB cap over 512 KB chunks trips on the 17th. Allow slack for the
      // cancel to land, but nothing like the whole 32.
      expect(
        body.emitted,
        lessThan(24),
        reason:
            'the stream must be cancelled, not drained: ${body.emitted} of 32 '
            'chunks were pulled',
      );
      expect(body.emitted, greaterThan(8));
      expect(body.cancelled, isTrue);
    });

    test('refuses an oversized declared length before reading any '
        'body', () async {
      final body = _CountedBody(chunkBytes: chunk, chunks: 32);
      await expectLater(
        readCappedBody(
          body.stream(),
          maxBytes: 8 * mib,
          declaredLength: 20 * mib,
        ),
        throwsA(
          isA<ExtensionHttpException>().having(
            (e) => e.message,
            'message',
            contains('${20 * mib}'),
          ),
        ),
      );
      expect(
        body.emitted,
        0,
        reason:
            'the declared length already said it was too big: no byte of the '
            'body may be pulled',
      );
      expect(body.cancelled, isTrue, reason: 'the connection is hung up');
    });

    test('a body exactly at the cap is delivered', () async {
      final body = _CountedBody(chunkBytes: 8 * mib, chunks: 1);
      final read = await readCappedBody(body.stream(), maxBytes: 8 * mib);
      expect(read.body.materialize().lengthInBytes, 8 * mib);
      expect(read.head, hasLength(16 * 1024));
      expect(read.truncated, isFalse);
    });

    test('the first 16 KiB are kept aside as the head, whatever the chunks, '
        'for the page check (Ruling 2D-28)', () async {
      // Chunks of 10,000 bytes, each of one letter: the head ends inside the
      // second chunk.
      final pieces = <List<int>>[
        for (final letter in 'abc'.codeUnits) List<int>.filled(10000, letter),
      ];
      final read = await readCappedBody(
        Stream.fromIterable(pieces),
        maxBytes: 8 * mib,
      );
      final all = [for (final piece in pieces) ...piece];
      expect(read.head, all.sublist(0, 16 * 1024));
      expect(read.body.materialize().asUint8List(), all);
    });

    test('a declared length at the cap is no refusal', () async {
      final body = _CountedBody(chunkBytes: chunk, chunks: 2);
      final read = await readCappedBody(
        body.stream(),
        maxBytes: 2 * chunk,
        declaredLength: 2 * chunk,
      );
      expect(read.body.materialize().lengthInBytes, 2 * chunk);
    });

    test('a page comes back byte for byte, whatever its chunks', () async {
      const page = '<html><body>café — ok</body></html>';
      final encoded = utf8.encode(page);
      // Split inside the two-byte é and the three-byte dash.
      final pieces = <List<int>>[
        encoded.sublist(0, 16),
        encoded.sublist(16, 25),
        encoded.sublist(25),
      ];
      final read = await readCappedBody(
        Stream.fromIterable(pieces),
        maxBytes: 8 * mib,
      );
      expect(read.body.materialize().asUint8List(), encoded);
      // A body under 16 KiB is its own head.
      expect(read.head, encoded);
    });

    test('an empty body is an empty buffer', () async {
      final read = await readCappedBody(
        const Stream<List<int>>.empty(),
        maxBytes: 8 * mib,
      );
      expect(read.body.materialize().lengthInBytes, 0);
      expect(read.head, isEmpty);
    });

    test('a stream that fails passes its error on', () async {
      final failing = Stream<List<int>>.error(const FormatException('broken'));
      await expectLater(
        readCappedBody(failing, maxBytes: 8 * mib),
        throwsA(isA<FormatException>()),
      );
    });
  });

  // v2's Nuvio `fetch` answered a body past its cap cut, as a success (v2's
  // own nuvio_runtime_parity_test.dart, :344-355): a scraper probing a media
  // address reads its start, where the request would fail here.
  group('a body cut at the cap (Ruling 2E-4)', () {
    test('a body past the cap keeps its first maxBytes bytes, says it was '
        'truncated, and leaves the rest of the transfer unread', () async {
      // 16 MB with no declared length, as in the refusal's test above.
      final body = _CountedBody(chunkBytes: chunk, chunks: 32);
      final read = await readCappedBody(
        body.stream(),
        maxBytes: 8 * mib,
        cut: true,
      );
      expect(read.truncated, isTrue);
      expect(read.body.materialize().lengthInBytes, 8 * mib);
      expect(read.head, hasLength(16 * 1024));
      // The 17th chunk passes the cap: nothing after it is pulled, but for
      // the slack a cancel takes to land.
      expect(
        body.emitted,
        lessThan(24),
        reason: '${body.emitted} of 32 chunks were pulled: it was drained',
      );
      expect(body.cancelled, isTrue);
    });

    test('a chunk that crosses the cap is cut inside it: the body is the '
        "answer's first maxBytes bytes, in order", () async {
      final read = await readCappedBody(
        Stream.fromIterable([
          [for (var i = 0; i < 10; i++) i],
          [for (var i = 10; i < 20; i++) i],
          [for (var i = 20; i < 30; i++) i],
        ]),
        maxBytes: 15,
        cut: true,
      );
      expect(read.truncated, isTrue);
      expect(read.body.materialize().asUint8List(), [
        for (var i = 0; i < 15; i++) i,
      ]);
      expect(read.head, [for (var i = 0; i < 15; i++) i]);
    });

    test('a declared length past the cap is read up to the cap, not '
        'refused', () async {
      final body = _CountedBody(chunkBytes: chunk, chunks: 32);
      final read = await readCappedBody(
        body.stream(),
        maxBytes: 2 * chunk,
        declaredLength: 32 * chunk,
        cut: true,
      );
      expect(read.truncated, isTrue);
      expect(read.body.materialize().lengthInBytes, 2 * chunk);
      expect(body.emitted, lessThan(10));
      expect(body.cancelled, isTrue);
    });

    test('a body at the cap, or under it, comes whole and is not '
        'truncated', () async {
      final at = await readCappedBody(
        _CountedBody(chunkBytes: chunk, chunks: 2).stream(),
        maxBytes: 2 * chunk,
        declaredLength: 2 * chunk,
        cut: true,
      );
      expect(at.truncated, isFalse);
      expect(at.body.materialize().lengthInBytes, 2 * chunk);
      final under = await readCappedBody(
        Stream.value([1, 2, 3]),
        maxBytes: 2 * chunk,
        cut: true,
      );
      expect(under.truncated, isFalse);
      expect(under.body.materialize().asUint8List(), [1, 2, 3]);
      expect(under.head, [1, 2, 3]);
    });
  });

  group('the request and response', () {
    test("print no key of a host's", () {
      final url = Uri.parse('https://a1s2d3f4g5h6j7k8.addon.test/x');
      final request = ExtensionHttpRequest(
        method: 'GET',
        url: url,
        headers: const {},
      );
      final response = ExtensionHttpResponse(
        statusCode: 200,
        headers: const {},
        finalUrl: url,
        body: TransferableTypedData.fromList([Uint8List(0)]),
        head: Uint8List(0),
      );
      const failed = ExtensionHttpException('x', host: 'files.test');
      const cut = 'https://….addon.test)';
      expect('$request' == 'ExtensionHttpRequest(GET $cut', isTrue);
      expect('$response' == 'ExtensionHttpResponse(200, $cut', isTrue);
      expect('$failed', 'ExtensionHttpException: x');
    });

    test('keep what they are given, and print no address', () {
      final request = ExtensionHttpRequest(
        method: 'POST',
        url: Uri.parse('https://user:pw@plugin.test/search?q=secret'),
        headers: const {'Cookie': 'session=abc'},
        body: 'q=secret',
        maxBytes: 1024,
        personWaiting: true,
        retried: true,
        checkSource: 'js:com_a__sub1',
      );
      expect(request.method, 'POST');
      expect(request.headers, {'Cookie': 'session=abc'});
      expect(request.body, 'q=secret');
      expect(request.maxBytes, 1024);
      expect(request.personWaiting, isTrue);
      expect(request.retried, isTrue);
      expect(request.checkSource, 'js:com_a__sub1');
      expect(() => request.headers['x'] = 'y', throwsUnsupportedError);
      final text = request.toString();
      expect(text, contains('POST'));
      expect(text, isNot(contains('secret')));
      expect(text, isNot(contains('session')));
      expect(text, isNot(contains('/search')));

      final response = ExtensionHttpResponse(
        statusCode: 404,
        headers: const {
          'set-cookie': ['a=1', 'b=2'],
        },
        finalUrl: Uri.parse('https://plugin.test/moved?token=secret'),
        body: TransferableTypedData.fromList([Uint8List(3)]),
        head: Uint8List(3),
      );
      expect(response.head, hasLength(3));
      expect(response.statusCode, 404);
      expect(response.headers['set-cookie'], ['a=1', 'b=2']);
      expect(response.toString(), isNot(contains('secret')));
      expect(response.truncated, isFalse);
      final cut = ExtensionHttpResponse(
        statusCode: 200,
        headers: const {},
        finalUrl: Uri.parse('https://plugin.test/video'),
        body: TransferableTypedData.fromList([Uint8List(3)]),
        head: Uint8List(3),
        truncated: true,
      );
      expect(cut.truncated, isTrue);
    });

    // The bridge sends a request once more after a solved page check, marked
    // as the retry (Ruling 2D-27). A copy made field by field there would drop
    // a field added later, so the request copies itself.
    test('copyWith keeps every field it is not given, and changes those it '
        'is', () {
      void hold({required bool waiting}) {}
      void other({required bool waiting}) {}
      final request = ExtensionHttpRequest(
        method: 'POST',
        url: Uri.parse('https://plugin.test/search'),
        headers: const {'Cookie': 'session=abc'},
        body: 'q=1',
        maxBytes: 1024,
        personWaiting: true,
        checkSource: 'js:com_a__sub1',
        timeout: const Duration(seconds: 45),
        followRedirects: false,
        cutAtCap: true,
        mediaMaxBytes: 512,
        onCheckWait: hold,
        checkCookiesOnly: true,
        impliedContentType: false,
      );
      final retry = request.copyWith(retried: true);
      expect(retry.retried, isTrue);
      expect(retry.method, 'POST');
      expect(retry.url, request.url);
      expect(retry.headers, {'Cookie': 'session=abc'});
      expect(retry.body, 'q=1');
      expect(retry.maxBytes, 1024);
      expect(retry.personWaiting, isTrue);
      expect(retry.checkSource, 'js:com_a__sub1');
      expect(retry.timeout, const Duration(seconds: 45));
      expect(retry.followRedirects, isFalse);
      expect(retry.cutAtCap, isTrue);
      expect(retry.mediaMaxBytes, 512);
      expect(retry.onCheckWait, same(hold));
      expect(retry.checkCookiesOnly, isTrue);
      expect(retry.impliedContentType, isFalse);
      final changed = retry.copyWith(
        method: 'GET',
        url: Uri.parse('https://other.test/'),
        headers: const {},
        body: 'q=2',
        maxBytes: 1,
        personWaiting: false,
        checkSource: 'js:com_b',
        retried: false,
        timeout: const Duration(seconds: 5),
        followRedirects: true,
        cutAtCap: false,
        mediaMaxBytes: 64,
        onCheckWait: other,
        checkCookiesOnly: false,
        impliedContentType: true,
      );
      expect(
        [
          changed.method,
          changed.url,
          changed.headers,
          changed.body,
          changed.maxBytes,
          changed.personWaiting,
          changed.checkSource,
          changed.retried,
          changed.timeout,
          changed.followRedirects,
          changed.cutAtCap,
          changed.mediaMaxBytes,
          changed.onCheckWait,
          changed.checkCookiesOnly,
          changed.impliedContentType,
        ],
        [
          'GET',
          Uri.parse('https://other.test/'),
          isEmpty,
          'q=2',
          1,
          false,
          'js:com_b',
          false,
          const Duration(seconds: 5),
          true,
          false,
          64,
          same(other),
          false,
          true,
        ],
      );
    });

    test('an HTTP failure carries its message, and whether the host was '
        'never reached', () {
      const failure = ExtensionHttpException('connection refused');
      expect(failure.message, 'connection refused');
      expect('$failure', 'ExtensionHttpException: connection refused');
      expect(failure.connectionFailed, isFalse);
      const unreached = ExtensionHttpException(
        'DioException [connection error]: SocketException',
        connectionFailed: true,
      );
      expect(unreached.connectionFailed, isTrue);
      expect(
        '$unreached',
        'ExtensionHttpException: '
            'DioException [connection error]: SocketException',
      );
    });

    test('an HTTP failure says why as data, which no text of it tells', () {
      const failure = ExtensionHttpException('connection refused');
      expect(failure.reason, ExtensionHttpReason.other);
      expect(failure.limitBytes, isNull);
      const told = ExtensionHttpException(
        'connection refused',
        reason: ExtensionHttpReason.refused,
      );
      expect(told.reason, ExtensionHttpReason.refused);
      expect('$told', '$failure', reason: 'a plugin reads the same text');
    });

    test(
      'a body over its cap names the cap, whether declared or met',
      () async {
        for (final declared in [null, 5]) {
          await expectLater(
            readCappedBody(
              Stream.value([1, 2, 3, 4, 5]),
              maxBytes: 4,
              declaredLength: declared,
            ),
            throwsA(
              isA<ExtensionHttpException>()
                  .having((e) => e.limitBytes, 'limitBytes', 4)
                  .having(
                    (e) => e.message,
                    'message',
                    startsWith('the response is over the 4-byte limit'),
                  ),
            ),
          );
        }
      },
    );

    // A check cookie is a credential to the site it clears: a log line that
    // prints the clearance must not hand it on.
    test("a site's clearance prints no cookie value", () {
      const clearance = SiteClearance(
        cookies: {'cf_clearance': 'secret-value', '__cf_bm': 'other-secret'},
        userAgent: 'ClearedAgent/1.0',
      );
      expect(clearance.cookies, {
        'cf_clearance': 'secret-value',
        '__cf_bm': 'other-secret',
      });
      expect(clearance.userAgent, 'ClearedAgent/1.0');
      expect('$clearance', isNot(contains('secret')));
      expect(const SiteClearance(cookies: {}).userAgent, isNull);
    });

    test('proxy rules default to nothing', () {
      const rules = ProxyRules();
      expect(rules.mirrorHosts, isEmpty);
      expect(rules.keepCookies, isEmpty);
      expect(rules.referer, isNull);
      const given = ProxyRules(
        mirrorHosts: ['cdn.test'],
        keepCookies: ['hd'],
        referer: 'https://site.test/',
      );
      expect(given.mirrorHosts, ['cdn.test']);
      expect(given.keepCookies, ['hd']);
      expect(given.referer, 'https://site.test/');
    });
  });
}

/// Serves a counted stream, so a test can tell how much of a body the reader
/// pulled.
///
/// Chunks arrive on a timer rather than at once on listen: a real socket does
/// not hand over 20 MB the instant it is listened to, and a fake that does
/// would hide whether the reader hung up early.
final class _CountedBody {
  _CountedBody({required this.chunkBytes, required this.chunks});

  final int chunkBytes;
  final int chunks;
  int emitted = 0;
  bool cancelled = false;

  Stream<List<int>> stream() {
    late final StreamController<List<int>> controller;
    Future<void> pump() async {
      for (var i = 0; i < chunks; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
        if (cancelled) return;
        emitted++;
        // 0x61 is 'a', so the bytes are text of the same length.
        controller.add(Uint8List(chunkBytes)..fillRange(0, chunkBytes, 0x61));
      }
      if (!cancelled) await controller.close();
    }

    controller = StreamController<List<int>>(
      onListen: () => unawaited(pump()),
      onCancel: () => cancelled = true,
    );
    return controller.stream;
  }
}
