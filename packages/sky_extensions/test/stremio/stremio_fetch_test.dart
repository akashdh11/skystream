// The fetcher (plan 2G-4): every add-on request as one call on the `http`
// lane, or inside a walk's; its answer read as Ruling 2G-5 reads it; a large
// body parsed off the UI isolate (Ruling 2G-3); the TTL cache, and shared
// flights that a person-waiting request never joins (Ruling 2G-6).
//
// v2's six checks come from test/core/addons/addon_client_checks_test.dart,
// with the rig's fake port as their transport. Timing cases run under
// fake_async with answers under 16 KiB, which parse in place; the cases off
// the isolate run in real time.
import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show RamClass;
import 'package:sky_extensions/sky_extensions.dart';

import 'stremio_rig.dart';

/// What a parser saw: the isolate it ran on, and the catalog it read.
typedef _CatalogSeen = ({String? isolate, List<StremioMetaPreview>? items});

/// A catalog parser that says where it ran. It is top-level, so it can go
/// to the parse worker.
_CatalogSeen? _catalogWhere(Object? json) =>
    (isolate: Isolate.current.debugName, items: parseStremioCatalog(json));

/// A meta parser that says where it ran.
({String? isolate, StremioMeta? meta})? _metaWhere(Object? json) =>
    (isolate: Isolate.current.debugName, meta: parseStremioMeta(json));

/// A parser that throws, which 2G-2's never do.
Object? _throwing(Object? json) => throw StateError('a parser that throws');

/// A parser whose value cannot come back from the worker: a port.
Object? _portBack(Object? json) => ReceivePort();

/// Every character `String.trimLeft` skips (the VM's `_isTwoByteWhitespace`),
/// which v2 skipped before its `{` or `[` check.
const _dartSpaces = [
  0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0x85, 0xA0, 0x1680, //
  0x2000, 0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008,
  0x2009, 0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF,
];

/// What [future] ended with, once it has, for fake_async cases.
final class _Outcome<T> {
  _Outcome(Future<T> future) {
    future.then<void>(
      (value) {
        this.value = value;
        done = true;
      },
      onError: (Object error) {
        this.error = error;
        done = true;
      },
    );
  }

  T? value;
  Object? error;
  bool done = false;
}

const _onScreen = CallPriority.onScreen;

StremioRequest<List<StremioMetaPreview>> _catalog({
  RigAddon? addon,
  String id = 'top',
  bool forceRefresh = false,
  Duration timeout = const Duration(seconds: 20),
  StremioParser<List<StremioMetaPreview>> parse = parseStremioCatalog,
}) => StremioRequest(
  addon: (addon ?? rigAddon).id,
  kind: StremioAnswerKind.catalog,
  url: (addon ?? rigAddon).resource('catalog', 'movie', id),
  timeout: timeout,
  parse: parse,
  forceRefresh: forceRefresh,
);

StremioRequest<StremioMeta> _meta({
  RigAddon? addon,
  String id = 'tt1',
  bool personWaiting = false,
  Duration timeout = const Duration(seconds: 12),
}) => StremioRequest(
  addon: (addon ?? rigAddon).id,
  kind: StremioAnswerKind.meta,
  url: (addon ?? rigAddon).resource('meta', 'movie', id),
  timeout: timeout,
  parse: parseStremioMeta,
  personWaiting: personWaiting,
);

/// A walk's request, as 2G-6 makes one: a person waiting. A walk forces a
/// refresh only when its caller asks, as here when [forceRefresh] is given.
StremioRequest<List<StremioStream>> _streams({
  RigAddon? addon,
  String id = 'tt1',
  bool personWaiting = true,
  bool forceRefresh = false,
  Duration timeout = const Duration(seconds: 45),
}) => StremioRequest(
  addon: (addon ?? rigAddon).id,
  kind: StremioAnswerKind.stream,
  url: (addon ?? rigAddon).resource('stream', 'movie', id),
  timeout: timeout,
  parse: stremioStreamsParser((addon ?? rigAddon).id, 'Rig'),
  personWaiting: personWaiting,
  forceRefresh: forceRefresh,
);

StremioRequest<StremioManifest> _manifest({RigAddon? addon}) => StremioRequest(
  addon: (addon ?? rigAddon).id,
  kind: StremioAnswerKind.manifest,
  url: Uri.parse((addon ?? rigAddon).manifestUrl),
  timeout: const Duration(seconds: 20),
  parse: parseStremioManifest,
  personWaiting: true,
  waitsOutChecks: true,
  forceRefresh: true,
  maxBytes: kStremioManifestMaxBytes,
);

/// A request of [kind] to [url], read by [parse].
StremioRequest<Object?> _of(
  StremioAnswerKind kind,
  Uri url, {
  StremioParser<Object?> parse = _anything,
}) => StremioRequest<Object?>(
  addon: rigAddon.id,
  kind: kind,
  url: url,
  timeout: const Duration(seconds: 20),
  parse: parse,
);

/// A parser that takes any decoded answer as it is.
Object? _anything(Object? json) => json;

/// Asks [rig]'s fetcher for [request]: a stream inside a walk of its own,
/// under [scope] (Ruling 2G-23), else as a call at [priority].
Future<StremioAnswer<T>> _ask<T>(
  StremioRig rig,
  StremioRequest<T> request, {
  CallScope? scope,
  CallPriority priority = _onScreen,
}) => request.kind == StremioAnswerKind.stream
    ? rig.walk(
        (context) => rig.fetcher.inside(request, context: context),
        scope: scope,
      )
    : rig.fetcher.call(
        request,
        scope: scope ?? CallScope(),
        priority: priority,
      );

/// A port that never answers and never hears a cancel: a socket slow to hang
/// up.
final class _DeafHttp implements ExtensionHttp {
  /// How many requests it was sent.
  int sent = 0;

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) {
    sent++;
    return Completer<ExtensionHttpResponse>().future;
  }
}

/// What [future] ends with: its value, or its error.
Future<Object?> _settled(Future<Object?> future) =>
    future.then<Object?>((value) => value, onError: (Object error) => error);

/// The value [answer] holds, or null when it is absent.
T? _found<T>(StremioAnswer<T> answer) => switch (answer) {
  StremioFound(:final value) => value,
  StremioAbsent() => null,
};

final _isAbsent = isA<StremioAbsent<Object?>>();

/// A Cloudflare page, as v2's test answered it.
FakeStremioAnswer _cloudflare(int status, String body, {bool check = false}) =>
    FakeStremioAnswer.text(
      body,
      status: status,
      headers: {
        'content-type': ['text/html'],
        'server': ['cloudflare'],
        if (check) 'cf-mitigated': ['challenge'],
      },
    );

const _blockPage =
    '<title>Attention Required! | Cloudflare</title> Sorry, you have been blocked';

/// [text], with spaces after it to make [bytes] bytes of UTF-8.
String _padded(String text, int bytes) {
  final length = utf8.encode(text).length;
  expect(length, lessThanOrEqualTo(bytes));
  return text + ' ' * (bytes - length);
}

void main() {
  group("v2's checks", () {
    test("a title's streams and details go with a person waiting, filed "
        "under the add-on's label", () async {
      final rig = stremioRig();
      rig.http
        ..json(rigAddon.resource('stream', 'movie', 'tt1'), {
          'streams': <Object>[],
        })
        ..json(rigAddon.resource('meta', 'movie', 'tt1'), {
          'meta': {'id': 'tt1', 'type': 'movie', 'name': 'One'},
        });
      await _ask(rig, _streams());
      await _ask(rig, _meta(personWaiting: true));
      expect(rig.http.requests, hasLength(2));
      for (final request in rig.http.requests) {
        expect(request.checkSource, 'stremio:addon.invalid');
        expect(request.personWaiting, isTrue);
      }
    });

    test("a catalog goes with nobody waiting, filed under the add-on's "
        'label', () async {
      final rig = stremioRig();
      rig.http.json(rigAddon.resource('catalog', 'movie', 'top'), {
        'metas': <Object>[],
      });
      await _ask(rig, _catalog());
      expect(rig.http.requests.single.checkSource, 'stremio:addon.invalid');
      expect(rig.http.requests.single.personWaiting, isFalse);
    });

    test('a 404 is still "nothing here"', () async {
      final rig = stremioRig();
      rig.http.text(rigAddon.resource('meta', 'movie', 'tt1'), '', status: 404);
      expect(await _ask(rig, _meta()), _isAbsent);
    });

    test('a Cloudflare block page says the connection is blocked, naming '
        'the host', () async {
      final rig = stremioRig();
      rig.http.answer(
        rigAddon.resource('stream', 'movie', 'tt1'),
        _cloudflare(403, _blockPage),
      );
      expect(
        await failureOf(_ask(rig, _streams())),
        isA<ExtensionBlocked>()
            .having((failure) => failure.host, 'host', 'addon.invalid')
            .having(
              (failure) => failure.message,
              'message',
              contains('addon.invalid blocked this connection'),
            ),
      );
    });

    test("a check the app couldn't clear is a check, not a failure, by "
        'header or by body', () async {
      final rig = stremioRig();
      rig.http
        ..answer(
          rigAddon.resource('stream', 'movie', 'tt1'),
          _cloudflare(403, '<title>Just a moment...</title>', check: true),
        )
        ..answer(
          rigAddon.resource('meta', 'movie', 'tt2'),
          _cloudflare(
            503,
            '<title>Just a moment...</title><script '
            'src="/cdn-cgi/challenge-platform/h/b/orchestrate"></script>',
          ),
        );
      expect(
        await failureOf(_ask(rig, _streams())),
        isA<ExtensionNeedsPerson>().having(
          (failure) => failure.host,
          'host',
          'addon.invalid',
        ),
      );
      expect(
        await failureOf(_ask(rig, _meta(id: 'tt2'))),
        isA<ExtensionNeedsPerson>().having(
          (failure) => failure.host,
          'host',
          'addon.invalid',
        ),
      );
    });

    test("a page that isn't JSON, which the clearance doesn't clear, is the "
        'old error when it is no check, and needs the person when it is one '
        '(Ruling 2H-29)', () async {
      final rig = stremioRig();
      rig.http.text(
        rigAddon.resource('stream', 'movie', 'tt1'),
        '<html>Welcome</html>',
        headers: htmlHeaders,
      );
      expect(
        await failureOf(_ask(rig, _streams())),
        failedWith('the add-on answered something that is not JSON'),
      );
      final check = rig.clearance.pageChecks.single;
      // The site's root, not the address asked (the final review's M4).
      expect(check.url, Uri.parse('https://addon.invalid/'));
      expect(check.statusCode, 200);
      expect(check.body, '<html>Welcome</html>');
      expect(check.personWaiting, isTrue);
      expect(check.checkSource, 'stremio:addon.invalid');
      expect(rig.http.requests, hasLength(1));

      // A check (Anubis'), not cleared in the background or dismissed: only
      // the person can pass it, at the host the page came from.
      final needsPerson = isA<ExtensionNeedsPerson>()
          .having((failure) => failure.host, 'host', 'addon.invalid')
          .having((failure) => failure.extension, 'add-on', rigAddon.id);
      rig.http.text(
        rigAddon.resource('meta', 'movie', 'tt1'),
        '<script src="/.within.website/x/a.mjs"></script>',
        headers: htmlHeaders,
      );
      expect(await failureOf(_ask(rig, _meta())), needsPerson);
      expect(rig.http.requests, hasLength(2));

      // So is a check still standing after the clearance cleared it and the
      // request went once more.
      rig.clearance.clears = true;
      rig.http.text(
        rigAddon.resource('meta', 'movie', 'tt2'),
        '<script src="/.within.website/x/a.mjs"></script>',
        headers: htmlHeaders,
      );
      expect(await failureOf(_ask(rig, _meta(id: 'tt2'))), needsPerson);
      expect(rig.http.requests.skip(2).map((request) => request.retried), [
        false,
        true,
      ]);
    });
  });

  group('the request', () {
    test("GET with Accept: application/json, the request's timeout, "
        "personWaiting and maxBytes, and the add-on's label as its check "
        'source', () async {
      final rig = stremioRig();
      await _ask(rig, _manifest());
      await _ask(rig, _catalog(timeout: const Duration(seconds: 12)));
      await _ask(rig, _streams(timeout: const Duration(seconds: 33)));
      final [manifest, catalog, streams] = rig.http.requests;
      for (final request in rig.http.requests) {
        expect(request.method, 'GET');
        expect(request.headers, {'Accept': 'application/json'});
        expect(request.body, isNull);
        expect(request.retried, isFalse);
        expect(request.checkSource, 'stremio:addon.invalid');
      }
      expect(manifest.url, Uri.parse(rigAddon.manifestUrl));
      expect(
        (manifest.timeout, manifest.personWaiting, manifest.maxBytes),
        (const Duration(seconds: 20), true, kStremioManifestMaxBytes),
      );
      expect(catalog.url, rigAddon.resource('catalog', 'movie', 'top'));
      expect(
        (catalog.timeout, catalog.personWaiting, catalog.maxBytes),
        (const Duration(seconds: 12), false, kExtensionHttpMaxBytes),
      );
      expect(
        (streams.timeout, streams.personWaiting),
        (const Duration(seconds: 33), true),
      );
    });

    test("a manifest goes with 1 MiB, every other kind with the port's "
        '8 MiB', () async {
      final rig = stremioRig();
      await _ask(rig, _manifest());
      for (final kind in StremioAnswerKind.values) {
        if (kind == StremioAnswerKind.manifest) continue;
        final url = rigAddon.resource(kind.name, 'movie', 'caps');
        await _ask(
          rig,
          kind == StremioAnswerKind.stream
              ? _streams(id: 'caps')
              : _of(kind, url),
        );
      }
      expect(rig.http.requests.map((request) => request.maxBytes), [
        1024 * 1024,
        for (var i = 1; i < StremioAnswerKind.values.length; i++)
          8 * 1024 * 1024,
      ]);
    });

    // The final review's M3: eight 8 MiB answers parsed at once on a low
    // device could pass spec §7's peak.
    test(
      'every kind but a manifest reads as much of its body as the RAM '
      'class allows: 4 MiB on a low device, 8 on a mid or high one',
      () async {
        for (final (ramClass, bytes) in [
          (RamClass.low, 4 * 1024 * 1024),
          (RamClass.mid, 8 * 1024 * 1024),
          (RamClass.high, 8 * 1024 * 1024),
        ]) {
          final rig = stremioRig(
            limits: StremioCacheLimits.forRamClass(ramClass),
          );
          await _ask(rig, _manifest());
          await _ask(rig, _catalog());
          await _ask(rig, _meta());
          await _ask(rig, _streams());
          for (final kind in [
            StremioAnswerKind.subtitles,
            StremioAnswerKind.imdb,
            StremioAnswerKind.directory,
          ]) {
            await _ask(
              rig,
              _of(kind, rigAddon.resource(kind.name, 'movie', 'x')),
            );
          }
          expect(rig.http.requests.map((request) => request.maxBytes), [
            kStremioManifestMaxBytes,
            for (var i = 0; i < 6; i++) bytes,
          ], reason: ramClass.name);
        }
      },
    );

    test('on a low device a body past 4 MiB is refused, typed, with the '
        'request ended', () async {
      final rig = stremioRig(
        limits: StremioCacheLimits.forRamClass(RamClass.low),
      );
      rig.http.answer(
        rigAddon.resource('catalog', 'movie', 'top'),
        FakeStremioAnswer(body: Uint8List(4 * 1024 * 1024 + 1)),
      );
      expect(
        await failureOf(_ask(rig, _catalog())),
        isA<ExtensionNetworkFailed>().having(
          (failure) => failure.message,
          'message',
          contains('over the 4194304-byte limit'),
        ),
      );
      expect(rig.http.sent.single.ended, isTrue);
    });

    test('a body past its cap is refused, typed, with the request ended, '
        'and logged by label', () async {
      final rig = stremioRig();
      final catalogUrl = rigAddon.resource('catalog', 'movie', 'top');
      rig.http
        ..answer(
          catalogUrl,
          FakeStremioAnswer(body: Uint8List(9 * 1024 * 1024)),
        )
        ..answer(
          Uri.parse(rigAddon.manifestUrl),
          FakeStremioAnswer(
            body: Uint8List(1536 * 1024),
            declaredLength: 1536 * 1024,
          ),
        );
      expect(
        await failureOf(_ask(rig, _catalog())),
        isA<ExtensionNetworkFailed>().having(
          (failure) => failure.message,
          'message',
          contains('over the 8388608-byte limit'),
        ),
      );
      expect(
        await failureOf(_ask(rig, _manifest())),
        isA<ExtensionNetworkFailed>().having(
          (failure) => failure.message,
          'message',
          contains('over the 1048576-byte limit'),
        ),
      );
      expect(rig.http.sent.map((one) => (one.ended, one.answered)), [
        (true, false),
        (true, false),
      ]);
      expect(rig.log.warnings, [
        'stremio:addon.invalid: catalog failed (network)',
        'stremio:addon.invalid: manifest failed (network)',
      ]);
    });
  });

  group('off the UI isolate', () {
    test(
      "a 20 KiB catalog is parsed in the worker named 'stremio parse'",
      () async {
        final rig = stremioRig();
        final url = rigAddon.resource('catalog', 'movie', 'top');
        final text = jsonEncode(catalogBody(420));
        expect(
          utf8.encode(text).length,
          inInclusiveRange(20 * 1024, 24 * 1024),
        );
        rig.http.text(url, text, headers: jsonHeaders);
        final seen =
            _found(
                  await _ask(
                    rig,
                    _of(StremioAnswerKind.catalog, url, parse: _catalogWhere),
                  ),
                )!
                as _CatalogSeen;
        expect(seen.isolate, 'stremio parse');
        expect(seen.items, hasLength(420));
      },
    );

    // The construction rule (the final review's Stage 3): a parse that
    // builds what it stores never runs on the calling isolate.
    test('a request whose parse runs in the worker whatever the size, as a '
        "manifest's does, parses a body of a few bytes there", () async {
      final rig = stremioRig();
      final url = rigAddon.resource('catalog', 'movie', 'top');
      final text = jsonEncode(catalogBody(1));
      expect(utf8.encode(text).length, lessThan(1024));
      rig.http.text(url, text, headers: jsonHeaders);
      final seen =
          _found(
                await _ask(
                  rig,
                  StremioRequest<Object?>(
                    addon: rigAddon.id,
                    kind: StremioAnswerKind.catalog,
                    url: url,
                    timeout: const Duration(seconds: 20),
                    parse: _catalogWhere,
                    parseInWorker: true,
                  ),
                ),
              )!
              as _CatalogSeen;
      expect(seen.isolate, 'stremio parse');
      expect(seen.items, hasLength(1));
    });

    test('a 2 KiB catalog is parsed on the calling isolate', () async {
      final rig = stremioRig();
      final url = rigAddon.resource('catalog', 'movie', 'top');
      final text = jsonEncode(catalogBody(40));
      expect(utf8.encode(text).length, inInclusiveRange(1024, 3 * 1024));
      rig.http.text(url, text, headers: jsonHeaders);
      final seen =
          _found(
                await _ask(
                  rig,
                  _of(StremioAnswerKind.catalog, url, parse: _catalogWhere),
                ),
              )!
              as _CatalogSeen;
      expect(seen.isolate, Isolate.current.debugName);
      expect(seen.isolate, isNot('stremio parse'));
      expect(seen.items, hasLength(40));
    });

    test('the line is 16 KiB: a body of 16,383 bytes is read in place, one of '
        '16,384 in the worker', () async {
      final rig = stremioRig();
      final below = rigAddon.resource('catalog', 'movie', 'below');
      final at = rigAddon.resource('catalog', 'movie', 'at');
      final text = jsonEncode(catalogBody(250));
      rig.http
        ..text(
          below,
          _padded(text, kExtensionHttpHeadBytes - 1),
          headers: jsonHeaders,
        )
        ..text(
          at,
          _padded(text, kExtensionHttpHeadBytes),
          headers: jsonHeaders,
        );
      final inPlace =
          _found(
                await _ask(
                  rig,
                  _of(StremioAnswerKind.catalog, below, parse: _catalogWhere),
                ),
              )!
              as _CatalogSeen;
      final away =
          _found(
                await _ask(
                  rig,
                  _of(StremioAnswerKind.catalog, at, parse: _catalogWhere),
                ),
              )!
              as _CatalogSeen;
      expect(inPlace.isolate, Isolate.current.debugName);
      expect(away.isolate, 'stremio parse');
      expect((inPlace.items?.length, away.items?.length), (250, 250));
    });

    test('a 1,500-video meta and a 3,000-item catalog are parsed in the '
        'worker, to their capped lengths', () async {
      final rig = stremioRig();
      final metaUrl = rigAddon.resource('meta', 'series', 'tt9');
      final catalogUrl = rigAddon.resource('catalog', 'movie', 'top');
      rig.http
        ..json(metaUrl, {
          'meta': {
            'id': 'tt9',
            'type': 'series',
            'name': 'A Long Show',
            'videos': [
              for (var i = 0; i < 1500; i++)
                {
                  'id': 'tt9:${i ~/ 100 + 1}:${i % 100 + 1}',
                  'title': 'Episode ${i + 1}',
                  'season': i ~/ 100 + 1,
                  'episode': i % 100 + 1,
                },
            ],
          },
        })
        ..json(catalogUrl, catalogBody(3000));
      final meta =
          _found(
                await _ask(
                  rig,
                  _of(StremioAnswerKind.meta, metaUrl, parse: _metaWhere),
                ),
              )!
              as ({String? isolate, StremioMeta? meta});
      final catalog =
          _found(
                await _ask(
                  rig,
                  _of(
                    StremioAnswerKind.catalog,
                    catalogUrl,
                    parse: _catalogWhere,
                  ),
                ),
              )!
              as _CatalogSeen;
      expect(meta.isolate, 'stremio parse');
      expect(meta.meta!.videos, hasLength(1500));
      expect(catalog.isolate, 'stremio parse');
      expect(catalog.items, hasLength(3000));
    });
  });

  group('reading the answer', () {
    test('malformed JSON is ExtensionFailed, and so is malformed UTF-8, in '
        'place and in the worker', () async {
      final rig = stremioRig();
      final cases = <String, List<int>>{
        'json': utf8.encode('{"metas": ['),
        'utf8': [...utf8.encode('{"metas": ["'), 0xFF, ...utf8.encode('"]}')],
        'large-json': utf8.encode('${jsonEncode(catalogBody(420))}]'),
        'large-utf8': [
          ...utf8.encode(_padded('{"metas": [], "x": "', 20 * 1024)),
          0xC3,
          ...utf8.encode('"}'),
        ],
      };
      for (final MapEntry(key: id, value: body) in cases.entries) {
        rig.http.answer(
          rigAddon.resource('catalog', 'movie', id),
          FakeStremioAnswer(body: body, headers: jsonHeaders),
        );
        expect(
          await failureOf(_ask(rig, _catalog(id: id))),
          failedWith('the add-on answered malformed JSON'),
          reason: id,
        );
      }
    });

    test('a top-level list for a meta is absent', () async {
      final rig = stremioRig();
      rig.http.json(rigAddon.resource('meta', 'movie', 'tt1'), [
        {'id': 'tt1', 'type': 'movie', 'name': 'One'},
      ]);
      expect(await _ask(rig, _meta()), _isAbsent);
    });

    test('an empty body, or one of whitespace alone, is absent', () async {
      final rig = stremioRig();
      rig.http
        ..text(
          rigAddon.resource('catalog', 'movie', 'empty'),
          '',
          headers: jsonHeaders,
        )
        ..text(
          rigAddon.resource('catalog', 'movie', 'blank'),
          ' \n\t\r　',
          headers: htmlHeaders,
        );
      expect(await _ask(rig, _catalog(id: 'empty')), _isAbsent);
      expect(await _ask(rig, _catalog(id: 'blank')), _isAbsent);
      expect(rig.clearance.pageChecks, isEmpty);
    });

    test("past whitespace and byte-order marks, as v2's trimLeft skipped "
        'them, a body that opens with { or [ is JSON', () async {
      // The list is Dart's own, so the skip is v2's.
      expect([
        for (var unit = 0; unit <= 0xFFFF; unit++)
          if ((unit < 0xD800 || unit > 0xDFFF) &&
              String.fromCharCode(unit).trimLeft().isEmpty)
            unit,
      ], _dartSpaces);
      final rig = stremioRig();
      const json = '{"metas":[{"id":"tt1","type":"movie","name":"One"}]}';
      for (final unit in [..._dartSpaces, 0]) {
        final lead = unit == 0
            ? '﻿ ﻿ \n' // marks and spaces, mixed
            : String.fromCharCode(unit);
        final url = rigAddon.resource('catalog', 'movie', 'u$unit');
        rig.http.text(url, '$lead$json', headers: jsonHeaders);
        expect(
          _found(await _ask(rig, _catalog(id: 'u$unit'))),
          hasLength(1),
          reason: 'U+${unit.toRadixString(16)}',
        );
      }
    });

    test('anything else before the { is not JSON: a zero-width space, a '
        'space spelt overlong, a stray byte', () async {
      final rig = stremioRig();
      final json = utf8.encode('{"metas":[]}');
      final leads = <String, List<int>>{
        'zwsp': utf8.encode('​'),
        'mvs': utf8.encode('᠎'),
        'overlong2': [0xC0, 0xA0],
        'overlong3': [0xE0, 0x80, 0xA0],
        'stray': [0x80],
        'cut': [0xE2, 0x80],
      };
      for (final MapEntry(key: id, value: lead) in leads.entries) {
        rig.http.answer(
          rigAddon.resource('catalog', 'movie', id),
          FakeStremioAnswer(body: [...lead, ...json], headers: jsonHeaders),
        );
        expect(
          await failureOf(_ask(rig, _catalog(id: id))),
          failedWith('the add-on answered something that is not JSON'),
          reason: id,
        );
      }
    });

    test('a 2xx that is not JSON, with a JSON type or a status other than '
        '200, is ExtensionFailed with no page check', () async {
      final rig = stremioRig();
      rig.http
        ..text(
          rigAddon.resource('catalog', 'movie', 'typed'),
          '<html></html>',
          headers: jsonHeaders,
        )
        ..text(
          rigAddon.resource('catalog', 'movie', 'status'),
          '<html></html>',
          status: 203,
          headers: htmlHeaders,
        )
        ..text(
          rigAddon.resource('catalog', 'movie', 'scalar'),
          '42',
          headers: jsonHeaders,
        );
      for (final id in ['typed', 'status', 'scalar']) {
        expect(
          await failureOf(_ask(rig, _catalog(id: id))),
          failedWith('the add-on answered something that is not JSON'),
          reason: id,
        );
      }
      expect(rig.clearance.pageChecks, isEmpty);
    });

    test("any other status is triaged; neither a check nor a block is 'HTTP "
        "<status> from <host>'", () async {
      final rig = stremioRig();
      rig.http
        ..text(
          rigAddon.resource('catalog', 'movie', 's500'),
          'oops',
          status: 500,
        )
        ..answer(
          rigAddon.resource('catalog', 'movie', 's403'),
          _cloudflare(403, '<html>Forbidden</html>'),
        )
        ..text(rigAddon.resource('catalog', 'movie', 's302'), '', status: 302)
        ..text(
          rigAddon.resource('catalog', 'movie', 's429'),
          '',
          status: 429,
          headers: {
            'X-Vercel-Mitigated': ['challenge'],
          },
        );
      expect(
        await failureOf(_ask(rig, _catalog(id: 's500'))),
        failedWith('HTTP 500 from addon.invalid'),
      );
      expect(
        await failureOf(_ask(rig, _catalog(id: 's403'))),
        failedWith('HTTP 403 from addon.invalid'),
      );
      expect(
        await failureOf(_ask(rig, _catalog(id: 's302'))),
        failedWith('HTTP 302 from addon.invalid'),
      );
      expect(
        await failureOf(_ask(rig, _catalog(id: 's500'))),
        isA<ExtensionHttpFailed>()
            .having((failure) => failure.status, 'status', 500)
            .having((failure) => failure.host, 'host', 'addon.invalid'),
      );
      expect(
        await failureOf(_ask(rig, _catalog(id: 's429'))),
        isA<ExtensionNeedsPerson>(),
        reason: 'a header of another case still counts',
      );
    });

    test(
      'the host named is where the request ended, after its redirects',
      () async {
        final rig = stremioRig();
        final url = rigAddon.resource('catalog', 'movie', 'top');
        rig.http.answer(
          url,
          FakeStremioAnswer.text(
            _blockPage,
            status: 403,
            headers: {
              'server': ['cloudflare'],
            },
            finalUrl: Uri.parse(
              'https://mirror.invalid/catalog/movie/top.json',
            ),
          ),
        );
        expect(
          (await failureOf(_ask(rig, _catalog()))).message,
          contains('mirror.invalid blocked this connection'),
        );
      },
    );

    test(
      "the port's failure is ExtensionNetworkFailed, with its text",
      () async {
        final rig = stremioRig();
        rig.http.fail(
          rigAddon.resource('catalog', 'movie', 'top'),
          'DioException [connection error]: SocketException',
        );
        expect(
          await failureOf(_ask(rig, _catalog())),
          isA<ExtensionNetworkFailed>().having(
            (failure) => failure.message,
            'message',
            'The network failed: DioException [connection error]: '
                'SocketException',
          ),
        );
      },
    );

    test("a parser that throws is an answer that couldn't be read, in place "
        'or in the worker, and nothing is kept', () async {
      final rig = stremioRig();
      final small = rigAddon.resource('catalog', 'movie', 'small');
      final large = rigAddon.resource('catalog', 'movie', 'large');
      rig.http
        ..json(small, catalogBody(1))
        ..json(large, catalogBody(420));
      for (final url in [small, large, small]) {
        expect(
          await failureOf(
            _ask(rig, _of(StremioAnswerKind.catalog, url, parse: _throwing)),
          ),
          failedWith("the add-on's answer could not be read (StateError)"),
        );
      }
      expect(rig.http.requests, hasLength(3));
      expect(rig.fetcher.debugEntryCount, 0);
      expect(
        rig.log.warnings,
        List.filled(
          3,
          'stremio:addon.invalid: catalog failed (error: StateError)',
        ),
      );
    });

    test(
      "a parse that can't cross to or from its worker is told apart from a "
      'parser that throws, with its type in the failure and the log line',
      () async {
        final rig = stremioRig();
        final port = ReceivePort();
        addTearDown(port.close);
        // It captures a port, which no isolate can be sent.
        List<StremioMetaPreview>? capturing(Object? json) {
          port.sendPort;
          return parseStremioCatalog(json);
        }

        final small = rigAddon.resource('catalog', 'movie', 'small');
        final large = rigAddon.resource('catalog', 'movie', 'large');
        final back = rigAddon.resource('catalog', 'movie', 'back');
        rig.http
          ..json(small, catalogBody(2))
          ..json(large, catalogBody(420))
          ..json(back, catalogBody(420));
        expect(
          _found(await _ask(rig, _catalog(id: 'small', parse: capturing))),
          hasLength(2),
          reason: 'read in place, it never crosses',
        );
        expect(
          await failureOf(_ask(rig, _catalog(id: 'large', parse: capturing))),
          failedWith(
            'the answer could not cross to or from its parse worker '
            '(ArgumentError)',
          ),
        );
        expect(
          await failureOf(
            _ask(rig, _of(StremioAnswerKind.catalog, back, parse: _portBack)),
          ),
          failedWith(
            'the answer could not cross to or from its parse worker '
            '(RemoteError)',
          ),
          reason: 'a value that cannot come back',
        );
        expect(rig.log.warnings, [
          'stremio:addon.invalid: catalog failed (error: ArgumentError)',
          'stremio:addon.invalid: catalog failed (error: RemoteError)',
        ]);
      },
    );

    test('16 KiB of leading whitespace that the head cuts mid-character is '
        'left to the worker, which reads on past it', () async {
      final rig = stremioRig();
      const json = '{"metas":[{"id":"tt1","type":"movie","name":"One"}]}';
      // U+3000 takes three bytes: the head's end falls after its first, or
      // after its second.
      for (final (id, spaces) in [
        ('cut1', kExtensionHttpHeadBytes - 1),
        ('cut2', kExtensionHttpHeadBytes - 2),
      ]) {
        rig.http.text(
          rigAddon.resource('catalog', 'movie', id),
          '${' ' * spaces}\u3000$json',
          headers: jsonHeaders,
        );
        expect(
          _found(await _ask(rig, _catalog(id: id))),
          hasLength(1),
          reason: id,
        );
      }
    });
  });

  group('the page check', () {
    test('a 200 check page the clearance clears is sent once more, marked '
        'retried, and its JSON answer is found', () async {
      final rig = stremioRig();
      final url = rigAddon.resource('meta', 'movie', 'tt1');
      rig.clearance.clears = true;
      rig.http.route(
        url,
        (request) => request.retried
            ? FakeStremioAnswer.json({
                'meta': {'id': 'tt1', 'type': 'movie', 'name': 'One'},
              })
            : FakeStremioAnswer.text(
                '<script src="/.within.website/x/a.mjs"></script>',
                headers: htmlHeaders,
              ),
      );
      final meta = _found(await _ask(rig, _meta(personWaiting: true)));
      expect(meta?.name, 'One');
      final [first, retry] = rig.http.requests;
      expect((first.retried, retry.retried), (false, true));
      expect(retry.personWaiting, isTrue);
      expect(retry.checkSource, 'stremio:addon.invalid');
      expect(retry.timeout, first.timeout);
      final check = rig.clearance.pageChecks.single;
      expect(check.body, '<script src="/.within.website/x/a.mjs"></script>');
      expect(check.headers, htmlHeaders);
      expect(
        (check.personWaiting, check.checkSource),
        (true, 'stremio:addon.invalid'),
      );
    });

    // Plan 4A, Ruling 4A-R7: a check opens by itself only while the request
    // that met it still waits. A call and a walk each have a scope that their
    // time limit cancels too.
    for (final (name, request) in [
      ('call', _meta(personWaiting: true)),
      ('walk', _streams()),
    ]) {
      test("the check asks whether a $name's request still waits: not once "
          'its caller has gone', () async {
        final rig = stremioRig();
        rig.clearance.hold = Completer<bool>();
        rig.http.text(request.url, '<html>check</html>', headers: htmlHeaders);
        final scope = CallScope();
        final gone = _settled(_ask(rig, request, scope: scope));
        await rig.clearance.asked;
        final waits = rig.clearance.pageChecks.single.stillWaiting!;
        expect(waits(), isTrue);
        scope.cancel();
        expect(await gone, isA<ExtensionCancelled>());
        expect(waits(), isFalse);
      });
    }

    // A check that the person works on is no slowness of the add-on's: 90 s
    // in the check sheet must not end an add that has 20 s.
    for (final (name, byPort) in [
      ('the port meets', true),
      ('a 200 page is', false),
    ]) {
      test("the time of a check that $name doesn't count for a person's call, "
          'and the time before and after it does', () {
        fakeAsync((async) {
          for (final late in [false, true]) {
            final rig = stremioRig(clock: async.getClock(DateTime(2026, 12)));
            final passed = rig.clearance.hold = Completer<bool>();
            const wait = Duration(seconds: 9);
            rig.http.route(Uri.parse(rigAddon.manifestUrl), (request) async {
              if (!request.retried) await Future<void>.delayed(wait);
              if (byPort) {
                request.onCheckWait!(waiting: true);
                await passed.future;
                request.onCheckWait!(waiting: false);
              }
              if (byPort || request.retried) {
                await Future<void>.delayed(late ? wait + wait : wait);
                return FakeStremioAnswer.json(rigAddon.manifest);
              }
              return FakeStremioAnswer.text(
                '<html>check</html>',
                headers: htmlHeaders,
              );
            });
            final asked = _Outcome(_ask(rig, _manifest()));
            async.elapse(wait + const Duration(seconds: 90));
            expect(asked.done, isFalse);
            passed.complete(true);
            async.elapse(const Duration(seconds: 20));
            if (late) {
              expect(asked.error, isA<ExtensionTimedOut>());
            } else {
              expect(_found(asked.value!)?.id, isNotEmpty);
            }
            rig.closeIn(async);
          }
        });
      });
    }

    test("the time of a title's details goes on during a check, although a "
        'person waits: the next add-on is asked then', () {
      fakeAsync((async) {
        final rig = stremioRig(clock: async.getClock(DateTime(2026, 12)));
        rig.clearance.hold = Completer<bool>();
        final request = _meta(personWaiting: true);
        rig.http.text(request.url, '<html>check</html>', headers: htmlHeaders);
        final asked = _Outcome(_ask(rig, request));
        async.elapse(request.timeout);
        expect(asked.error, isA<ExtensionTimedOut>());
        expect(rig.http.requests.single.onCheckWait, isNull);
        rig.closeIn(async);
      });
    });

    // The final review's M4: the clearance store keeps the address a check
    // is given, and a resource address can hold the person's key.
    test("the check is given the site's root, never the address asked, which "
        "can hold the person's key; a port stays", () async {
      final rig = stremioRig();
      rig.http.text(
        rigKeyedAddon.resource('catalog', 'movie', 'top'),
        '<html>check</html>',
        headers: htmlHeaders,
      );
      await failureOf(_ask(rig, _catalog(addon: rigKeyedAddon)));
      final check = rig.clearance.pageChecks.single;
      expect(check.url, Uri.parse('https://keyed.invalid/'));
      expect('${check.url}', isNot(contains(rigKey)));

      const ported = RigAddon(
        'https://ported.invalid:8443/$rigKey/manifest.json',
        {
          'id': 'invalid.ported',
          'resources': ['catalog'],
        },
      );
      rig.http.text(
        ported.resource('catalog', 'movie', 'top', extra: {'search': 'x'}),
        '<html>check</html>',
      );
      await failureOf(
        _ask(
          rig,
          _of(
            StremioAnswerKind.catalog,
            ported.resource('catalog', 'movie', 'top', extra: {'search': 'x'}),
          ),
        ),
      );
      expect(
        rig.clearance.pageChecks.last.url,
        Uri.parse('https://ported.invalid:8443/'),
      );
    });

    test(
      'a cleared check sends the request again to the address asked',
      () async {
        final rig = stremioRig();
        rig.clearance.clears = true;
        final url = rigKeyedAddon.resource('catalog', 'movie', 'top');
        rig.http.text(url, '<html>check</html>', headers: htmlHeaders);
        await failureOf(_ask(rig, _catalog(addon: rigKeyedAddon)));
        expect(rig.http.requests.map((request) => request.url), [url, url]);
        expect(
          rig.clearance.pageChecks.single.url,
          Uri.parse('https://keyed.invalid/'),
        );
      },
    );

    test('the check is asked once: a cleared page whose retry is still a page '
        'is the non-JSON error; a page with no type is checked too', () async {
      final rig = stremioRig();
      rig.clearance.clears = true;
      rig.http.text(rigAddon.resource('catalog', 'movie', 'top'), '<html/>');
      expect(
        await failureOf(_ask(rig, _catalog())),
        failedWith('the add-on answered something that is not JSON'),
      );
      expect(rig.http.requests.map((request) => request.retried), [
        false,
        true,
      ]);
      expect(rig.clearance.pageChecks, hasLength(1));
    });

    test("a large page's check reads its first 16 KiB as text", () async {
      final rig = stremioRig();
      final page = '<html>${'x' * (24 * 1024)}</html>';
      rig.http.text(
        rigAddon.resource('catalog', 'movie', 'top'),
        page,
        headers: htmlHeaders,
      );
      expect(
        await failureOf(_ask(rig, _catalog())),
        failedWith('the add-on answered something that is not JSON'),
      );
      expect(
        rig.clearance.pageChecks.single.body,
        page.substring(0, kExtensionHttpHeadBytes),
      );
    });
  });

  group('shared flights', () {
    test(
      'two equal catalog requests make one call, and share one parse',
      () async {
        final rig = stremioRig();
        final url = rigAddon.resource('catalog', 'movie', 'top');
        var parses = 0;
        List<StremioMetaPreview>? counting(Object? json) {
          parses++;
          return parseStremioCatalog(json);
        }

        final release = rig.http.hold(url);
        final first = _ask(rig, _catalog(parse: counting));
        final second = _ask(rig, _catalog(parse: counting));
        await pumpEventQueue();
        expect(rig.http.requests, hasLength(1));
        expect(rig.scheduler.calls, hasLength(1));
        release.complete(FakeStremioAnswer.json(catalogBody(2)));
        final answers = await Future.wait([first, second]);
        expect(parses, 1);
        expect(_found(answers.first), hasLength(2));
        expect(identical(_found(answers.first), _found(answers.last)), isTrue);
      },
    );

    test(
      'a person-waiting meta request never joins a flight nobody waits '
      'on, for the same address, nor the other way round: two calls',
      () async {
        final rig = stremioRig(laneLimit: 2);
        final url = rigAddon.resource('meta', 'movie', 'tt1');
        final release = rig.http.hold(url);
        final answers = [
          // Both on screen, so that only the key keeps them apart.
          _ask(rig, _meta()),
          _ask(rig, _meta(personWaiting: true)),
          // Less urgent, each may join either flight by its priority (Ruling
          // 2G-22): each joins the flight of its own kind.
          _ask(rig, _meta(), priority: CallPriority.background),
          _ask(rig, _meta(personWaiting: true), priority: CallPriority.sources),
        ];
        await pumpEventQueue();
        expect(rig.http.sentTo(url).map((one) => one.request.personWaiting), [
          false,
          true,
        ]);
        expect(rig.scheduler.calls, hasLength(2));
        release.complete(
          FakeStremioAnswer.json({
            'meta': {'id': 'tt1', 'type': 'movie', 'name': 'One'},
          }),
        );
        for (final answer in await Future.wait(answers)) {
          expect(_found(answer)?.name, 'One');
        }
      },
    );

    test(
      "a joiner's cancel ends its own wait at once, and only its own",
      () async {
        final rig = stremioRig();
        final url = rigAddon.resource('catalog', 'movie', 'top');
        final release = rig.http.hold(url);
        final leaving = CallScope();
        final gone = _ask(rig, _catalog(), scope: leaving);
        final staying = _ask(rig, _catalog());
        await pumpEventQueue();
        leaving.cancel();
        expect(
          await failureOf(gone),
          isA<ExtensionCancelled>().having(
            (failure) => failure.extension,
            'extension',
            rigAddon.id,
          ),
        );
        expect(rig.http.sent.single.cancelledWhileHeld, isFalse);
        release.complete(FakeStremioAnswer.json(catalogBody(3)));
        expect(_found(await staying), hasLength(3));
        expect(rig.log.lines, isEmpty);
      },
    );

    test("the flight's request is cancelled only when every joiner has gone; "
        'a request after that makes a flight of its own', () async {
      final rig = stremioRig();
      final url = rigAddon.resource('catalog', 'movie', 'top');
      rig.http.hold(url);
      final first = CallScope();
      final second = CallScope();
      // Each failure is caught from the start: both end before they are
      // read.
      final failures = [
        failureOf(_ask(rig, _catalog(), scope: first)),
        failureOf(_ask(rig, _catalog(), scope: second)),
      ];
      await pumpEventQueue();
      first.cancel();
      await pumpEventQueue();
      expect(rig.http.sent.single.cancelledWhileHeld, isFalse);
      second.cancel();
      await pumpEventQueue();
      expect(rig.http.sent.single.cancelledWhileHeld, isTrue);
      for (final failure in failures) {
        expect(await failure, isA<ExtensionCancelled>());
      }
      rig.http.json(url, catalogBody(1));
      expect(_found(await _ask(rig, _catalog())), hasLength(1));
      expect(rig.http.requests, hasLength(2));
      expect(rig.log.lines, isEmpty, reason: 'a cancel is not logged');
    });

    test(
      "inside: a walk's cancel reaches the held request, and logs nothing",
      () async {
        final rig = stremioRig();
        final url = rigAddon.resource('stream', 'movie', 'tt1');
        rig.http.hold(url);
        final walk = CallScope();
        final answer = failureOf(_ask(rig, _streams(), scope: walk));
        await pumpEventQueue();
        walk.cancel();
        expect(await answer, isA<ExtensionCancelled>());
        await pumpEventQueue();
        expect(rig.http.sent.single.cancelledWhileHeld, isTrue);
        // The port answers the cancel with its own failure, which must find
        // the flight ended: a cancel is no network failure.
        expect(rig.log.lines, isEmpty);
      },
    );

    test("inside waits under a scope narrower than its walk's when given one: "
        "cancelling one request's scope ends that request alone, and the "
        "walk's other request answers", () async {
      final rig = stremioRig();
      final loserUrl = rigAddon.resource('stream', 'movie', 'tt1');
      final winnerUrl = rigAddon.resource('stream', 'movie', 'tt2');
      rig.http.hold(loserUrl);
      final releaseWinner = rig.http.hold(winnerUrl);
      late final CallScope loserScope;
      final loser = Completer<ExtensionFailure>();
      final walk = rig.walk((context) async {
        // Each made under the walk's own scope, as an alias race's are.
        loserScope = CallScope(parent: context.scope);
        final winnerScope = CallScope(parent: context.scope);
        unawaited(
          failureOf(
            rig.fetcher.inside(_streams(), context: context, scope: loserScope),
          ).then(loser.complete),
        );
        return rig.fetcher.inside(
          _streams(id: 'tt2'),
          context: context,
          scope: winnerScope,
        );
      });
      await pumpEventQueue();
      loserScope.cancel();
      await pumpEventQueue();
      expect(rig.http.sentTo(loserUrl).single.cancelledWhileHeld, isTrue);
      expect(rig.http.sentTo(winnerUrl).single.cancelledWhileHeld, isFalse);
      expect(await loser.future, isA<ExtensionCancelled>());
      releaseWinner.complete(
        FakeStremioAnswer.json({
          'streams': [
            {'url': 'https://cdn.invalid/a.mp4', 'name': 'A'},
          ],
        }),
      );
      expect(_found(await walk), hasLength(1));
      expect(rig.log.lines, isEmpty);
    });

    test("when a walk's request loses its last joiner, the next walk's "
        'request makes a flight of its own, even while the port is slow to '
        'hang up', () async {
      final rig = stremioRig();
      final deaf = _DeafHttp();
      final fetcher = StremioFetcher(
        scheduler: rig.scheduler,
        http: deaf,
        clearance: rig.clearance,
        limits: rig.limits,
        log: rig.log.call,
      );
      addTearDown(fetcher.close);
      final first = CallScope();
      final walked = failureOf(
        rig.walk(
          (context) => fetcher.inside(_streams(), context: context),
          scope: first,
        ),
      );
      await pumpEventQueue();
      first.cancel();
      expect(await walked, isA<ExtensionCancelled>());
      await pumpEventQueue();
      unawaited(
        failureOf(
          rig.walk((context) => fetcher.inside(_streams(), context: context)),
        ),
      );
      await pumpEventQueue();
      expect(deaf.sent, 2, reason: 'a flight of its own');
    });

    test('a long-lived caller scope keeps nothing of a request that is over '
        '(as the scheduler keeps nothing, Ruling 2B-7): found, failed, or '
        'shared with a joiner that left', () async {
      final rig = stremioRig();
      final long = CallScope();
      rig.http
        ..json(rigAddon.resource('catalog', 'movie', 'top'), catalogBody(1))
        ..text(
          rigAddon.resource('catalog', 'movie', 'down'),
          'oops',
          status: 500,
        );
      await _ask(rig, _catalog(), scope: long);
      expect(long.debugChildCount, 0, reason: 'after a found answer');
      await failureOf(_ask(rig, _catalog(id: 'down'), scope: long));
      expect(long.debugChildCount, 0, reason: 'after a failure');
      final release = rig.http.hold(
        rigAddon.resource('catalog', 'movie', 'held'),
      );
      final leaving = CallScope();
      final gone = failureOf(_ask(rig, _catalog(id: 'held'), scope: leaving));
      final staying = _ask(rig, _catalog(id: 'held'), scope: long);
      await pumpEventQueue();
      expect(long.debugChildCount, 1, reason: 'while it waits');
      leaving.cancel();
      await gone;
      release.complete(FakeStremioAnswer.json(catalogBody(2)));
      await staying;
      expect(long.debugChildCount, 0, reason: 'after a shared answer');
    });

    test('a flight the scheduler cancels in its queue is not logged', () async {
      final rig = stremioRig();
      rig.http.hold(rigAddon.resource('catalog', 'movie', 'busy'));
      final busy = failureOf(_ask(rig, _catalog(id: 'busy')));
      final queued = failureOf(_ask(rig, _catalog(id: 'queued')));
      await pumpEventQueue();
      await rig.scheduler.close();
      expect(await queued, isA<ExtensionCancelled>());
      rig.fetcher.close();
      expect(await busy, isA<ExtensionCancelled>());
      expect(rig.log.lines, isEmpty);
    });

    test('two kinds at one address are two flights', () async {
      final rig = stremioRig(laneLimit: 2);
      final url = rigAddon.resource(
        'catalog',
        'movie',
        'top',
        extra: {'search': 'dune'},
      );
      final release = rig.http.hold(url);
      final both = [
        _ask(rig, _of(StremioAnswerKind.catalog, url)),
        _ask(rig, _of(StremioAnswerKind.imdb, url)),
      ];
      await pumpEventQueue();
      expect(rig.http.sentTo(url), hasLength(2));
      release.complete(FakeStremioAnswer.json(catalogBody(1)));
      await Future.wait(both);
    });

    test('a call joins a flight of its own priority or a more urgent one, '
        'never a less urgent one (Ruling 2G-22)', () {
      fakeAsync((async) {
        final rig = stremioRig(clock: async.getClock(DateTime(2026, 11, 13)));
        final joined = <(CallPriority, CallPriority), bool>{};
        for (final flight in CallPriority.values) {
          for (final joiner in CallPriority.values) {
            final id = '${flight.name}-${joiner.name}';
            rig.http.hold(rigAddon.resource('catalog', 'movie', id));
            final before = rig.scheduler.calls.length;
            _Outcome(_ask(rig, _catalog(id: id), priority: flight));
            _Outcome(_ask(rig, _catalog(id: id), priority: joiner));
            async.flushMicrotasks();
            joined[(flight, joiner)] = rig.scheduler.calls.length - before == 1;
          }
        }
        const onScreen = CallPriority.onScreen;
        const sources = CallPriority.sources;
        const background = CallPriority.background;
        expect(joined, {
          (onScreen, onScreen): true,
          (onScreen, sources): true,
          (onScreen, background): true,
          (sources, onScreen): false,
          (sources, sources): true,
          (sources, background): true,
          (background, onScreen): false,
          (background, sources): false,
          (background, background): true,
        });
        rig.closeIn(async);
      });
    });

    test('an on-screen request never waits on a background flight for its '
        'address queued behind a held call: it makes a call of its own, '
        'which goes first', () {
      fakeAsync((async) {
        final rig = stremioRig(clock: async.getClock(DateTime(2026, 11, 13)));
        final releaseBusy = rig.http.hold(
          rigAddon.resource('catalog', 'movie', 'busy'),
        );
        rig.http
          ..hold(rigAddon.resource('catalog', 'movie', 'stuck'))
          ..json(rigAddon.resource('catalog', 'movie', 'top'), catalogBody(2));
        const background = CallPriority.background;
        // The lane's one slot, then a call that will hold it for good.
        _Outcome(_ask(rig, _catalog(id: 'busy'), priority: background));
        _Outcome(_ask(rig, _catalog(id: 'stuck'), priority: background));
        final queued = _Outcome(_ask(rig, _catalog(), priority: background));
        final person = _Outcome(_ask(rig, _catalog()));
        async.flushMicrotasks();
        expect(rig.scheduler.calls.map((call) => call.priority), [
          background,
          background,
          background,
          _onScreen,
        ]);
        releaseBusy.complete(FakeStremioAnswer.json(catalogBody(1)));
        async.flushMicrotasks();
        expect(_found(person.value!), hasLength(2));
        expect(queued.done, isFalse, reason: 'behind the held call');
        rig.closeIn(async);
      });
    });

    test('while the scheduler is paused, an on-screen request with a '
        'background flight queued for its address still answers', () {
      fakeAsync((async) {
        final rig = stremioRig(clock: async.getClock(DateTime(2026, 11, 13)));
        final url = rigAddon.resource('catalog', 'movie', 'top');
        rig.http.json(url, catalogBody(2));
        rig.scheduler.pause();
        final queued = _Outcome(
          _ask(rig, _catalog(), priority: CallPriority.background),
        );
        final person = _Outcome(_ask(rig, _catalog()));
        async.flushMicrotasks();
        expect(_found(person.value!), hasLength(2));
        expect(
          queued.done,
          isFalse,
          reason: 'background work waits out a pause',
        );
        rig.scheduler.resume();
        async.flushMicrotasks();
        expect(_found(queued.value!), hasLength(2));
        expect(
          rig.http.sentTo(url),
          hasLength(2),
          reason: 'the duplicate Ruling 2G-22 accepts',
        );
        rig.closeIn(async);
      });
    });

    test('a call joins the most urgent flight it may: a background caller, '
        'with an on-screen and a sources flight for its address, joins the '
        'on-screen one', () {
      fakeAsync((async) {
        final rig = stremioRig(
          laneLimit: 2,
          clock: async.getClock(DateTime(2026, 11, 13)),
        );
        final url = rigAddon.resource('catalog', 'movie', 'top');
        // Each request held on its own, so each flight answers alone.
        final held = <Completer<FakeStremioAnswer>>[];
        rig.http.route(url, (_) {
          final answer = Completer<FakeStremioAnswer>();
          held.add(answer);
          return answer.future;
        });
        _Outcome(_ask(rig, _catalog(), priority: CallPriority.sources));
        _Outcome(_ask(rig, _catalog()));
        async.flushMicrotasks();
        expect(rig.scheduler.calls.map((call) => call.priority), [
          CallPriority.sources,
          _onScreen,
        ]);
        expect(held, hasLength(2));
        final joiner = _Outcome(
          _ask(rig, _catalog(), priority: CallPriority.background),
        );
        async.flushMicrotasks();
        expect(rig.scheduler.calls, hasLength(2), reason: 'it joined one');
        // The on-screen flight's request answers; the sources one stays held.
        held[1].complete(FakeStremioAnswer.json(catalogBody(1)));
        async.flushMicrotasks();
        expect(
          joiner.done,
          isTrue,
          reason: 'it waited on the on-screen flight',
        );
        expect(_found(joiner.value!), hasLength(1));
        rig.closeIn(async);
      });
    });

    test('a request whose parser gives another type than the flight it joins '
        "is an answer that couldn't be read; a kept answer of another type "
        'is not served', () async {
      final rig = stremioRig();
      final url = rigAddon.resource('catalog', 'movie', 'top');
      final release = rig.http.hold(url);
      final text = _ask(
        rig,
        StremioRequest<String>(
          addon: rigAddon.id,
          kind: StremioAnswerKind.catalog,
          url: url,
          timeout: const Duration(seconds: 20),
          parse: (json) => 'text',
        ),
      );
      StremioRequest<int> number() => StremioRequest<int>(
        addon: rigAddon.id,
        kind: StremioAnswerKind.catalog,
        url: url,
        timeout: const Duration(seconds: 20),
        parse: (json) => 7,
      );
      final joined = failureOf(_ask(rig, number()));
      await pumpEventQueue();
      release.complete(FakeStremioAnswer.json(catalogBody(1)));
      expect(_found(await text), 'text');
      expect(
        await joined,
        failedWith("the add-on's answer could not be read (String, not int)"),
      );
      rig.http.json(url, catalogBody(1));
      expect(_found(await _ask(rig, number())), 7);
      expect(rig.http.requests, hasLength(2));
    });
  });

  group('the cache', () {
    test('a fresh answer answers at once, with no call', () async {
      final rig = stremioRig();
      rig.http.json(
        rigAddon.resource('catalog', 'movie', 'top'),
        catalogBody(2),
      );
      final first = _found(await _ask(rig, _catalog()));
      final second = _found(await _ask(rig, _catalog()));
      expect(identical(first, second), isTrue);
      expect(rig.http.requests, hasLength(1));
      expect(rig.scheduler.calls, hasLength(1));
      expect(rig.fetcher.debugEntryCount, 1);
    });

    test('an absent answer is kept, and a failure is not', () async {
      final rig = stremioRig();
      rig.http.text(
        rigAddon.resource('catalog', 'movie', 'down'),
        '',
        status: 500,
      );
      expect(await _ask(rig, _catalog(id: 'gone')), _isAbsent);
      expect(await _ask(rig, _catalog(id: 'gone')), _isAbsent);
      await failureOf(_ask(rig, _catalog(id: 'down')));
      await failureOf(_ask(rig, _catalog(id: 'down')));
      expect(
        rig.http.requests.map((request) => request.url.pathSegments.last),
        ['gone.json', 'down.json', 'down.json'],
      );
    });

    test('absent answers are kept for catalogs, meta, streams, subtitles and '
        'the IMDb lookup, never for a manifest or the directory', () async {
      final rig = stremioRig();
      final sent = <StremioAnswerKind, int>{};
      for (final kind in StremioAnswerKind.values) {
        final before = rig.http.requests.length;
        for (var i = 0; i < 2; i++) {
          final answer = await _ask(rig, switch (kind) {
            StremioAnswerKind.stream => _streams(
              id: 'none',
              forceRefresh: false,
            ),
            StremioAnswerKind.manifest => StremioRequest(
              addon: rigAddon.id,
              kind: kind,
              url: Uri.parse(rigAddon.manifestUrl),
              timeout: const Duration(seconds: 20),
              parse: parseStremioManifest,
            ),
            _ => _of(kind, rigAddon.resource(kind.name, 'movie', 'none')),
          });
          expect(answer, _isAbsent);
        }
        sent[kind] = rig.http.requests.length - before;
      }
      expect(sent, {
        StremioAnswerKind.manifest: 2,
        StremioAnswerKind.catalog: 1,
        StremioAnswerKind.meta: 1,
        StremioAnswerKind.stream: 1,
        StremioAnswerKind.subtitles: 1,
        StremioAnswerKind.imdb: 1,
        StremioAnswerKind.directory: 2,
      });
    });

    test(
      'an add-on that had no streams while nobody waited is asked again',
      () async {
        for (final (id, body) in [
          ('gone', null),
          ('none', '{"streams": []}'),
        ]) {
          for (final waited in [false, true]) {
            final rig = stremioRig();
            if (body != null) {
              rig.http.text(rigAddon.resource('stream', 'movie', id), body);
            }
            await _ask(rig, _streams(id: id, personWaiting: waited));
            await _ask(rig, _streams(id: id));
            expect(
              rig.http.requests.map((request) => request.personWaiting),
              waited ? [true] : [false, true],
              reason: '$id, waited: $waited',
            );
          }
        }
      },
    );

    test(
      'an absent answer weighs 64 bytes, and a found catalog twice its body',
      () async {
        final rig = stremioRig(
          limits: const StremioCacheLimits(entries: 10, bytes: 100),
        );
        rig.http
          ..text(
            rigAddon.resource('catalog', 'movie', 'fits'),
            _padded('{"metas":[]}', 18),
            headers: jsonHeaders,
          )
          ..text(
            rigAddon.resource('catalog', 'movie', 'over'),
            _padded('{"metas":[]}', 19),
            headers: jsonHeaders,
          );
        await _ask(rig, _catalog(id: 'fits'));
        await _ask(rig, _catalog(id: 'none'));
        expect(rig.fetcher.debugEntryCount, 2, reason: '2 x 18 + 64 = 100');
        rig.fetcher.clear();
        await _ask(rig, _catalog(id: 'over'));
        await _ask(rig, _catalog(id: 'none'));
        expect(rig.fetcher.debugEntryCount, 1, reason: '2 x 19 + 64 = 102');
      },
    );

    test('a forced refresh skips the cache, and still joins a flight in '
        'progress', () async {
      final rig = stremioRig();
      final url = rigAddon.resource('catalog', 'movie', 'top');
      rig.http.json(url, catalogBody(1));
      await _ask(rig, _catalog());
      rig.http.json(url, catalogBody(2));
      expect(
        _found(await _ask(rig, _catalog(forceRefresh: true))),
        hasLength(2),
      );
      expect(
        _found(await _ask(rig, _catalog())),
        hasLength(2),
        reason: 'its answer is kept',
      );
      expect(rig.http.requests, hasLength(2));

      // A request that missed the cache has a flight going: a forced one
      // joins it.
      final fresh = rigAddon.resource('catalog', 'movie', 'fresh');
      final release = rig.http.hold(fresh);
      final unforced = _ask(rig, _catalog(id: 'fresh'));
      final forced = _ask(rig, _catalog(id: 'fresh', forceRefresh: true));
      await pumpEventQueue();
      expect(rig.http.sentTo(fresh), hasLength(1));
      release.complete(FakeStremioAnswer.json(catalogBody(3)));
      expect(_found(await unforced), hasLength(3));
      expect(_found(await forced), hasLength(3));
    });

    test("an answer past its kind's time is fetched again", () {
      fakeAsync((async) {
        final rig = stremioRig(clock: async.getClock(DateTime(2026, 11, 13)));
        rig.http.json(
          rigAddon.resource('catalog', 'movie', 'top'),
          catalogBody(1),
        );
        void ask() {
          _Outcome(_ask(rig, _catalog()));
          async.flushMicrotasks();
        }

        ask();
        async.elapse(
          const Duration(minutes: 15) - const Duration(microseconds: 1),
        );
        ask();
        expect(rig.http.requests, hasLength(1));
        async.elapse(const Duration(microseconds: 1));
        ask();
        expect(rig.http.requests, hasLength(2));
        rig.closeIn(async);
      });
    });

    test("inside and call refuse each other's kinds, sending nothing; "
        'inside is asked from a running walk', () async {
      final rig = stremioRig();
      await expectLater(
        rig.fetcher.call(
          _streams(),
          scope: CallScope(),
          priority: CallPriority.sources,
        ),
        throwsArgumentError,
      );
      await rig.walk((context) async {
        for (final kind in StremioAnswerKind.values) {
          if (kind == StremioAnswerKind.stream) continue;
          await expectLater(
            rig.fetcher.inside(
              _of(kind, rigAddon.resource(kind.name, 'movie', 'tt1')),
              context: context,
            ),
            throwsArgumentError,
            reason: kind.name,
          );
        }
      });
      expect(rig.http.requests, isEmpty);
    });

    // The final review's M1: the objects a kept answer holds weigh more than
    // its body, by kind.
    test('a found answer weighs its body times its kind: a stream 4, a meta, a '
        'catalog or subtitles 2, an IMDb lookup or the directory 1', () async {
      for (final (kind, body, times) in [
        (StremioAnswerKind.stream, '{"streams":[]}', 4),
        (StremioAnswerKind.meta, '{"meta":{}}', 2),
        (StremioAnswerKind.catalog, '{"metas":[]}', 2),
        (StremioAnswerKind.subtitles, '{"subtitles":[]}', 2),
        (StremioAnswerKind.imdb, '{"metas":[]}', 1),
        (StremioAnswerKind.directory, '[]', 1),
      ]) {
        final rig = stremioRig(
          limits: const StremioCacheLimits(entries: 10, bytes: 100),
        );
        // A body that weighs the whole bound is kept; one byte more is not.
        for (final (bytes, kept) in [
          (100 ~/ times, 1),
          (100 ~/ times + 1, 0),
        ]) {
          rig.fetcher.clear();
          final id = 'b$bytes';
          final url = rigAddon.resource(kind.name, 'movie', id);
          rig.http.text(url, _padded(body, bytes), headers: jsonHeaders);
          final answer = await _ask(
            rig,
            kind == StremioAnswerKind.stream
                ? _streams(id: id)
                : _of(kind, url),
          );
          expect(answer, isA<StremioFound<Object?>>());
          expect(
            rig.fetcher.debugEntryCount,
            kept,
            reason: '${kind.name}: $bytes bytes',
          );
        }
      }
    });

    // The final review's M2: every fetch of a manifest is a fresh one, so a
    // kept one was never read, and pushed out answers that are.
    test('a manifest is never kept', () async {
      final rig = stremioRig();
      rig.http.json(Uri.parse(rigAddon.manifestUrl), rigAddon.manifest);
      final manifest = _found(await _ask(rig, _manifest()));
      expect(manifest?.id, 'invalid.rig.addon');
      expect(rig.fetcher.debugEntryCount, 0);
      // Asked again with no forced refresh, it goes to the network again.
      await _ask(
        rig,
        StremioRequest(
          addon: rigAddon.id,
          kind: StremioAnswerKind.manifest,
          url: Uri.parse(rigAddon.manifestUrl),
          timeout: const Duration(seconds: 20),
          parse: parseStremioManifest,
        ),
      );
      expect(rig.http.requests, hasLength(2));
      expect(rig.fetcher.debugEntryCount, 0);
    });

    test("invalidate drops an add-on's resource answers; clear drops every "
        'one', () async {
      final rig = stremioRig();
      rig.http
        ..json(rigAddon.resource('catalog', 'movie', 'top'), catalogBody(1))
        ..json(
          rigKeyedAddon.resource('catalog', 'movie', 'top'),
          catalogBody(1),
        )
        ..json(Uri.parse(rigAddon.manifestUrl), rigAddon.manifest);
      await _ask(rig, _catalog());
      await _ask(rig, _catalog(addon: rigKeyedAddon));
      await _ask(rig, _manifest());
      // A manifest is never kept (the final review's M2); the cache's own
      // test keeps one through an invalidate.
      expect(rig.fetcher.debugEntryCount, 2);
      rig.fetcher.invalidate(rigAddon.manifestUrl);
      expect(
        rig.fetcher.debugEntryCount,
        1,
        reason: "the other add-on's catalog stays",
      );
      await _ask(rig, _catalog());
      expect(rig.http.requests, hasLength(4));
      rig.fetcher.clear();
      expect(rig.fetcher.debugEntryCount, 0);
    });
  });

  group('timeouts', () {
    test("a call's timeout is the scheduler's, on the http lane at the "
        "caller's priority", () {
      fakeAsync((async) {
        final rig = stremioRig(clock: async.getClock(DateTime(2026, 11, 13)));
        final url = rigAddon.resource('catalog', 'movie', 'top');
        rig.http.hold(url);
        final outcome = _Outcome(
          _ask(rig, _catalog(), priority: CallPriority.background),
        );
        async.flushMicrotasks();
        final call = rig.scheduler.calls.single;
        expect(
          (call.extension, call.lane, call.priority, call.timeout),
          (
            rigAddon.id,
            ExtensionLane.http,
            CallPriority.background,
            const Duration(seconds: 20),
          ),
        );
        async.elapse(const Duration(seconds: 20));
        expect(
          outcome.error,
          isA<ExtensionTimedOut>().having(
            (failure) => failure.after,
            'after',
            const Duration(seconds: 20),
          ),
        );
        expect(rig.http.sent.single.cancelledWhileHeld, isTrue);
        expect(rig.log.warnings, [
          'stremio:addon.invalid: catalog failed (timeout)',
        ]);
        rig.closeIn(async);
      });
    });

    test('inside times itself: at its timeout every joiner fails timed out, '
        'and the request is cancelled', () {
      fakeAsync((async) {
        final rig = stremioRig(
          laneLimit: 2,
          clock: async.getClock(DateTime(2026, 11, 13)),
        );
        rig.http.hold(rigAddon.resource('stream', 'movie', 'tt1'));
        final request = _streams(timeout: const Duration(seconds: 10));
        final outcomes = [
          _Outcome(_ask(rig, request)),
          _Outcome(_ask(rig, request)),
        ];
        async.elapse(
          const Duration(seconds: 10) - const Duration(microseconds: 1),
        );
        expect(outcomes.map((outcome) => outcome.done), [false, false]);
        async.elapse(const Duration(microseconds: 1));
        for (final outcome in outcomes) {
          expect(
            outcome.error,
            isA<ExtensionTimedOut>()
                .having(
                  (failure) => failure.after,
                  'after',
                  const Duration(seconds: 10),
                )
                .having(
                  (failure) => failure.extension,
                  'extension',
                  rigAddon.id,
                ),
          );
        }
        async.flushMicrotasks();
        expect(rig.http.sent.single.cancelledWhileHeld, isTrue);
        expect(rig.scheduler.calls.map((call) => call.timeout), [
          const Duration(seconds: 55),
          const Duration(seconds: 55),
        ], reason: 'the two walks alone: the request made no call of its own');
        expect(rig.log.warnings, [
          'stremio:addon.invalid: stream failed (timeout)',
        ]);
        rig.closeIn(async);
      });
    });

    test('inside takes no slot of its own: on a one-slot lane, the walk that '
        'holds the slot sends its request at once', () {
      fakeAsync((async) {
        final rig = stremioRig(clock: async.getClock(DateTime(2026, 11, 13)));
        final url = rigAddon.resource('stream', 'movie', 'tt1');
        final release = rig.http.hold(url);
        final walk = _Outcome(_ask(rig, _streams()));
        async.flushMicrotasks();
        expect(rig.http.sentTo(url), hasLength(1), reason: 'sent at once');
        expect(
          (
            rig.scheduler.stats.running(ExtensionLane.http),
            rig.scheduler.stats.queued(ExtensionLane.http),
          ),
          (1, 0),
        );
        expect(rig.scheduler.calls, hasLength(1), reason: 'the walk alone');
        release.complete(
          FakeStremioAnswer.json({
            'streams': [
              {'url': 'https://cdn.invalid/a.mp4', 'name': 'A'},
            ],
          }),
        );
        async.flushMicrotasks();
        expect(walk.value, isA<StremioFound<List<StremioStream>>>());
        rig.closeIn(async);
      });
    });

    test('an inside flight leaves no timer once it has its answer, nor once '
        'close has ended it', () {
      fakeAsync((async) {
        final rig = stremioRig(clock: async.getClock(DateTime(2026, 11, 13)));
        rig.http
          ..json(rigAddon.resource('stream', 'movie', 'tt1'), {
            'streams': <Object>[],
          })
          ..hold(rigAddon.resource('stream', 'movie', 'tt2'));
        final landed = _Outcome(_ask(rig, _streams()));
        async.flushMicrotasks();
        expect(landed.value, isA<StremioFound<List<StremioStream>>>());
        expect(
          async.pendingTimers,
          isEmpty,
          reason: 'the walk and its request',
        );
        final held = _Outcome(_ask(rig, _streams(id: 'tt2')));
        async.flushMicrotasks();
        expect(
          async.pendingTimers,
          hasLength(2),
          reason: "the walk's timeout and its request's",
        );
        rig.fetcher.close();
        async.flushMicrotasks();
        expect(held.error, isA<ExtensionCancelled>());
        expect(async.pendingTimers, isEmpty, reason: 'closed');
        rig.closeIn(async);
      });
    });

    test("a log that throws does no harm: at an inside request's timeout its "
        'joiner fails, and its request is cancelled, all the same', () {
      fakeAsync((async) {
        final clock = async.getClock(DateTime(2026, 11, 13));
        final rig = stremioRig(clock: clock);
        final fetcher = StremioFetcher(
          scheduler: rig.scheduler,
          http: rig.http,
          clearance: rig.clearance,
          limits: rig.limits,
          log: (line, {bool warning = false}) =>
              throw StateError('a log that throws'),
          clock: clock,
        );
        rig.http.hold(rigAddon.resource('stream', 'movie', 'tt1'));
        final walk = _Outcome(
          rig.walk(
            (context) => fetcher.inside(
              _streams(timeout: const Duration(seconds: 10)),
              context: context,
            ),
          ),
        );
        async.elapse(const Duration(seconds: 10));
        expect(walk.error, isA<ExtensionTimedOut>());
        expect(rig.http.sent.single.cancelledWhileHeld, isTrue);
        fetcher.close();
        rig.closeIn(async);
      });
    });
  });

  group('a key in the path', () {
    test('no log line, failure message or check source holds the key: on '
        'success, 404, block, check and failure', () async {
      final rig = stremioRig();
      final keyed = rigKeyedAddon;
      rig.clearance.clears = false;
      rig.http
        ..json(keyed.resource('catalog', 'movie', 'top'), catalogBody(1))
        ..answer(
          keyed.resource('catalog', 'movie', 'block'),
          _cloudflare(403, _blockPage),
        )
        ..answer(
          keyed.resource('catalog', 'movie', 'check'),
          _cloudflare(403, '<title>Just a moment...</title>', check: true),
        )
        ..text(keyed.resource('catalog', 'movie', 'down'), 'oops', status: 500)
        ..text(
          keyed.resource('catalog', 'movie', 'page'),
          '<html/>',
          headers: htmlHeaders,
        )
        ..text(
          keyed.resource('catalog', 'movie', 'junk'),
          '{',
          headers: jsonHeaders,
        )
        ..fail(keyed.resource('catalog', 'movie', 'off'));
      final failures = <ExtensionFailure>[];
      for (final id in [
        'top',
        '404',
        'block',
        'check',
        'down',
        'page',
        'junk',
        'off',
      ]) {
        try {
          await _ask(rig, _catalog(addon: keyed, id: id));
        } on ExtensionFailure catch (failure) {
          failures.add(failure);
        }
      }
      expect(failures.map((failure) => failure.kind), [
        'network',
        'needsPerson',
        'error',
        'error',
        'error',
        'network',
      ]);
      final seen = [
        for (final failure in failures) ...[
          failure.message,
          '$failure',
          failure.extension.label,
        ],
        for (final entry in rig.log.lines) entry.line,
        for (final request in rig.http.requests) ...[
          '${request.checkSource}',
          '$request',
        ],
        for (final check in rig.clearance.pageChecks) '${check.checkSource}',
        '${_catalog(addon: keyed)}',
      ];
      expect(rig.log.warnings, hasLength(6));
      expect(seen, everyElement(isNot(contains(rigKey))));
      expect(
        '${_catalog(addon: keyed)}',
        'StremioRequest(catalog, '
            'stremio:keyed.invalid)',
      );
    });
  });

  group('the log', () {
    test('a failed flight is logged once, by label and kind, never per '
        'joiner; a cancel or an absent answer is not', () async {
      final rig = stremioRig();
      rig.http.text(
        rigAddon.resource('catalog', 'movie', 'down'),
        'oops',
        status: 500,
      );
      await Future.wait([
        failureOf(_ask(rig, _catalog(id: 'down'))),
        failureOf(_ask(rig, _catalog(id: 'down'))),
      ]);
      await _ask(rig, _catalog(id: 'none'));
      expect(rig.log.lines, [
        (line: 'stremio:addon.invalid: catalog failed (error)', warning: true),
      ]);
    });
  });

  group('close', () {
    test('close ends held flights cancelled, cancels their requests, clears '
        'the cache, and refuses every later request', () async {
      final rig = stremioRig(laneLimit: 2);
      rig.http
        ..json(rigAddon.resource('catalog', 'movie', 'top'), catalogBody(1))
        ..hold(rigAddon.resource('meta', 'movie', 'tt1'))
        ..hold(rigAddon.resource('stream', 'movie', 'tt1'));
      await _ask(rig, _catalog());
      final waiting = failureOf(_ask(rig, _meta()));
      final walking = failureOf(_ask(rig, _streams()));
      await pumpEventQueue();
      rig.fetcher.close();
      expect(await waiting, isA<ExtensionCancelled>());
      expect(await walking, isA<ExtensionCancelled>());
      expect(rig.fetcher.debugEntryCount, 0);
      await pumpEventQueue();
      expect(rig.http.sent.skip(1).map((one) => one.cancelledWhileHeld), [
        true,
        true,
      ]);
      expect(
        await failureOf(_ask(rig, _catalog())),
        isA<ExtensionCancelled>().having(
          (failure) => failure.extension,
          'extension',
          rigAddon.id,
        ),
      );
      expect(await failureOf(_ask(rig, _streams())), isA<ExtensionCancelled>());
      expect(rig.http.requests, hasLength(3));
      expect(rig.log.lines, isEmpty);
    });

    test('a request whose scope is already cancelled is refused, sending '
        'nothing', () async {
      final rig = stremioRig();
      final scope = CallScope()..cancel();
      expect(
        await failureOf(_ask(rig, _catalog(), scope: scope)),
        isA<ExtensionCancelled>(),
      );
      // A walk cancelled while it runs: what it asks from then on is refused,
      // under its own scope, and under one not made under it, which inside's
      // doc forbids.
      final walkScope = CallScope();
      final refused = Completer<List<Object?>>();
      unawaited(
        failureOf(
          rig.walk((context) async {
            walkScope.cancel();
            refused.complete([
              await _settled(rig.fetcher.inside(_streams(), context: context)),
              await _settled(
                rig.fetcher.inside(
                  _streams(),
                  context: context,
                  scope: CallScope(),
                ),
              ),
            ]);
            return null;
          }, scope: walkScope),
        ),
      );
      expect(await refused.future, everyElement(isA<ExtensionCancelled>()));
      expect(rig.http.requests, isEmpty);
    });
  });
}
