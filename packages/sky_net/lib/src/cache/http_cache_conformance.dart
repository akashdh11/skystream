import 'dart:convert';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:collection/collection.dart';

import 'http_cache_store.dart';

const String _roundTrip = 'write then read';
const String _replace = 'second write replaces';
const String _unknown = 'unknown key reads null';
const String _pruning = 'prune keeps the newest';
const String _largeBody = 'large body round trip';

const DeepCollectionEquality _deepEquality = DeepCollectionEquality();

/// Runs the checks every [HttpCacheStore] must pass. The first check a store
/// fails throws a [StateError] whose message reads
/// `<check name>: <what differed>`.
///
/// [create] makes the store to test. It is called once for each check and must
/// return a new, empty store every time, so that every check starts from
/// nothing. The checks run in this order:
///
/// - `write then read`: responses written under different keys read back with
///   the same status, headers, body bytes, `etag`, `lastModified`, `storedAt`
///   and `expiresAt`. A missing validator stays null, and an empty body stays
///   an empty body.
/// - `second write replaces`: a second write to a key replaces the first
///   whole, and leaves the other keys as they were.
/// - `unknown key reads null`: a key that was never written reads null,
///   including keys that only look like one that was.
/// - `prune keeps the newest`: `prune(maxEntries: n)` leaves exactly the `n`
///   responses with the newest `storedAt`, however they were written, and
///   leaves them intact. The responses expire in an order that is neither the
///   order they were stored in nor its reverse, so a store that goes by
///   `expiresAt` fails whichever way it sorts. A prune with room to spare
///   removes nothing, and a `maxEntries` of 0 or less removes everything: a
///   negative number does not mean "no limit".
/// - `large body round trip`: a 1 MiB body reads back byte for byte.
///
/// Times are compared as instants, to the millisecond: a store may hand back
/// UTC or local `DateTime`s, but it must not round them.
///
/// The checks write times near the current `clock`, and every `expiresAt` is
/// still in the future. A store whose own rules drop responses long past their
/// expiry therefore keeps what the checks write.
///
/// An error that the store itself throws is not caught.
Future<void> checkHttpCacheStoreConformance(
  HttpCacheStore Function() create,
) async {
  final base = _baseTime();
  await _writeThenRead(create(), base);
  await _secondWriteReplaces(create(), base);
  await _unknownKeyReadsNull(create(), base);
  await _pruneKeepsTheNewest(create(), base);
  await _largeBodyRoundTrips(create(), base);
}

Future<void> _writeThenRead(HttpCacheStore store, DateTime base) async {
  // Each case is a key, a name for failure messages and a response. Together
  // they cover every field with a value and without one.
  final cases = <(String, String, CachedResponse)>[
    (
      'GET https://api.example.com/3/movie/550?language=en-US\nen-US',
      'the response with every field',
      _response(
        headers: {
          'content-type': ['application/json; charset=utf-8'],
          'cache-control': ['public, max-age=3600'],
          'last-modified': ['Wed, 21 Oct 2015 07:28:00 GMT'],
          'set-cookie': ['a=1; Path=/', 'b=2; Path=/; HttpOnly'],
          'x-title': ['Am\u00e9lie "Poulain", 2001'],
          'x-empty': [''],
        },
        body: [for (var i = 0; i < 256; i++) i],
        storedAt: base,
        ttl: const Duration(hours: 12),
        etag: 'W/"33a64df551425fcc55e4d42a148795d9f25f89d4"',
        lastModified: 'Wed, 21 Oct 2015 07:28:00 GMT',
      ),
    ),
    (
      'GET https://api.example.com/3/trending/all/day',
      'the response with only an etag',
      _response(
        headers: {
          'content-type': ['application/json'],
        },
        body: '{"results":[]}'.codeUnits,
        storedAt: base.add(const Duration(minutes: 1)),
        etag: '"abc123"',
      ),
    ),
    (
      'GET https://api.example.com/3/genre/movie/list',
      'the response with only a lastModified',
      _response(
        statusCode: 404,
        headers: {
          'content-type': ['text/plain'],
          'content-length': ['9'],
        },
        body: 'not found'.codeUnits,
        storedAt: base.add(const Duration(minutes: 2)),
        lastModified: 'Thu, 01 Jan 2026 00:00:00 GMT',
      ),
    ),
    (
      'GET https://api.example.com/3/configuration',
      'the response with no headers, body or validators',
      _response(
        statusCode: 204,
        storedAt: base.add(const Duration(minutes: 3)),
      ),
    ),
  ];
  for (final (key, _, response) in cases) {
    await store.write(key, response);
  }
  for (final (key, name, response) in cases) {
    _expectSame(_roundTrip, name, response, await store.read(key));
  }
}

Future<void> _secondWriteReplaces(HttpCacheStore store, DateTime base) async {
  const key = 'GET https://api.example.com/3/movie/550';
  const neighbour = 'GET https://api.example.com/3/movie/551';
  final bystander = _response(
    headers: {
      'content-type': ['text/plain'],
    },
    body: [4, 5, 6],
    storedAt: base,
    etag: '"other"',
  );
  final first = _response(
    headers: {
      'content-type': ['application/json'],
      'x-first-only': ['1'],
    },
    body: [1, 2, 3, 4, 5, 6, 7, 8],
    storedAt: base,
    etag: '"v1"',
    lastModified: 'Wed, 21 Oct 2015 07:28:00 GMT',
  );
  // Shares nothing with the first: not a header, not a validator, not a byte.
  final second = _response(
    statusCode: 203,
    headers: {
      'content-type': ['text/html'],
    },
    body: [9, 9],
    storedAt: base.add(const Duration(minutes: 1)),
    ttl: const Duration(days: 2),
  );
  await store.write(neighbour, bystander);
  await store.write(key, first);
  await store.write(key, second);
  _expectSame(_replace, 'the second response', second, await store.read(key));
  _expectSame(
    _replace,
    'the response under the neighbouring key',
    bystander,
    await store.read(neighbour),
  );
}

Future<void> _unknownKeyReadsNull(HttpCacheStore store, DateTime base) async {
  const stored = 'GET https://api.example.com/3/movie/550';
  Future<void> expectNothingUnder(String key) async {
    if (await store.read(key) != null) {
      _fail(
        _unknown,
        'read(${_show(key)}) returned a response, but that key was never '
        'written',
      );
    }
  }

  await expectNothingUnder(stored);
  await store.write(stored, _response(storedAt: base));
  // Keys that differ from the stored one in case, by a missing or an extra
  // character, or by a language line.
  for (final key in [
    stored.toUpperCase(),
    stored.substring(0, stored.length - 1),
    '$stored\nen-US',
  ]) {
    await expectNothingUnder(key);
  }
}

Future<void> _pruneKeepsTheNewest(HttpCacheStore store, DateTime base) async {
  // Minutes after the base time at which each response was stored. They are
  // written in this order, which is not the order of storedAt, so that a store
  // that goes by the order of the writes keeps the wrong ones.
  const minutes = {'a': 3, 'b': 0, 'c': 4, 'd': 1, 'e': 2};
  // Days each response lives. With the minutes, the responses expire, from the
  // first to the last, as e, d, c, a, b: neither the order they were stored in
  // (b, d, e, a, c) nor its reverse. A store that goes by expiresAt therefore
  // keeps the wrong ones, whether it keeps the ones that expire last or the
  // ones that expire first. Even e, the first to expire, is about 23 hours
  // ahead of the current time, far from any rule that drops responses a week
  // past their expiry.
  const days = {'a': 4, 'b': 5, 'c': 3, 'd': 2, 'e': 1};
  String keyOf(String name) => 'GET https://api.example.com/3/movie/$name';
  final written = {
    for (final MapEntry(key: name, value: minute) in minutes.entries)
      name: _response(
        headers: {
          'x-name': [name],
        },
        body: [minute],
        storedAt: base.add(Duration(minutes: minute)),
        ttl: Duration(days: days[name]!),
      ),
  };
  Future<void> writeAll() async {
    for (final MapEntry(key: name, value: response) in written.entries) {
      await store.write(keyOf(name), response);
    }
  }

  // Prunes, then checks that the responses named in `left`, and no others,
  // remain, intact.
  Future<void> pruneAndExpect(int maxEntries, String left) async {
    await store.prune(maxEntries: maxEntries);
    for (final name in minutes.keys) {
      final found = await store.read(keyOf(name));
      final label = "the response '$name' after prune(maxEntries: $maxEntries)";
      if (left.contains(name)) {
        _expectSame(_pruning, label, written[name]!, found);
      } else if (found != null) {
        _fail(_pruning, '$label was still there');
      }
    }
  }

  await writeAll();
  // Each step prunes, then names the responses that must be left: the newest
  // `maxEntries` by storedAt, which are c (4), a (3), e (2), d (1) and b (0).
  // The steps include room to spare, an exact fit and an empty result.
  const steps = <(int, String)>[
    (10, 'abcde'),
    (5, 'abcde'),
    (2, 'ac'),
    (2, 'ac'),
    (1, 'c'),
    (0, ''),
  ];
  for (final (maxEntries, left) in steps) {
    await pruneAndExpect(maxEntries, left);
  }

  // A negative maxEntries empties the store too: it does not mean "no limit",
  // as a SQLite `LIMIT -1` does. The last step left the store empty, which
  // would hide that, so fill it again first.
  await writeAll();
  await pruneAndExpect(-1, '');
}

Future<void> _largeBodyRoundTrips(HttpCacheStore store, DateTime base) async {
  const size = 1024 * 1024;
  // Bytes from a linear congruential generator: every value turns up, and no
  // stretch repeats, so a store that cuts, pads or reorders the body shows.
  final body = Uint8List(size);
  var state = 1;
  for (var i = 0; i < size; i++) {
    state = (state * 1664525 + 1013904223) & 0xFFFFFFFF;
    body[i] = state >> 24;
  }
  const key = 'GET https://image.example.com/t/p/original/poster.jpg';
  final response = _response(
    headers: {
      'content-type': ['image/jpeg'],
    },
    body: body,
    storedAt: base,
    etag: '"poster"',
  );
  await store.write(key, response);
  _expectSame(
    _largeBody,
    'the 1 MiB response',
    response,
    await store.read(key),
  );
}

/// The instant the checks count their times from: about an hour ago.
///
/// It is relative to the current clock, not a fixed date, so that no response
/// the checks write is long past its expiry. Its fraction of a second is fixed
/// at .789, so that a store that keeps only whole seconds loses something.
DateTime _baseTime() {
  final seconds = clock.now().millisecondsSinceEpoch ~/ 1000;
  return DateTime.fromMillisecondsSinceEpoch(
    seconds * 1000 + 789,
    isUtc: true,
  ).subtract(const Duration(hours: 1));
}

CachedResponse _response({
  required DateTime storedAt,
  int statusCode = 200,
  Map<String, List<String>> headers = const {},
  List<int> body = const [],
  Duration ttl = const Duration(days: 1),
  String? etag,
  String? lastModified,
}) => CachedResponse(
  statusCode: statusCode,
  headers: headers,
  body: Uint8List.fromList(body),
  storedAt: storedAt,
  expiresAt: storedAt.add(ttl),
  etag: etag,
  lastModified: lastModified,
);

/// Throws unless [actual] is a response with the same fields as [expected].
/// [name] says in the message which response it is.
void _expectSame(
  String check,
  String name,
  CachedResponse expected,
  CachedResponse? actual,
) {
  if (actual == null) _fail(check, '$name read back as null');
  if (actual.statusCode != expected.statusCode) {
    _fail(
      check,
      '$name: statusCode: expected ${expected.statusCode}, '
      'got ${actual.statusCode}',
    );
  }
  if (!_deepEquality.equals(expected.headers, actual.headers)) {
    _fail(
      check,
      '$name: headers: expected ${expected.headers}, got ${actual.headers}',
    );
  }
  _expectSameBody(check, name, expected.body, actual.body);
  if (actual.etag != expected.etag) {
    _fail(
      check,
      '$name: etag: expected ${_show(expected.etag)}, '
      'got ${_show(actual.etag)}',
    );
  }
  if (actual.lastModified != expected.lastModified) {
    _fail(
      check,
      '$name: lastModified: expected ${_show(expected.lastModified)}, '
      'got ${_show(actual.lastModified)}',
    );
  }
  _expectSameInstant(
    check,
    name,
    'storedAt',
    expected.storedAt,
    actual.storedAt,
  );
  _expectSameInstant(
    check,
    name,
    'expiresAt',
    expected.expiresAt,
    actual.expiresAt,
  );
}

void _expectSameBody(
  String check,
  String name,
  Uint8List expected,
  Uint8List actual,
) {
  if (actual.length != expected.length) {
    _fail(
      check,
      '$name: body: expected ${expected.length} bytes, got ${actual.length}',
    );
  }
  for (var i = 0; i < expected.length; i++) {
    if (actual[i] != expected[i]) {
      _fail(
        check,
        '$name: body: byte $i: expected ${expected[i]}, got ${actual[i]}',
      );
    }
  }
}

void _expectSameInstant(
  String check,
  String name,
  String field,
  DateTime expected,
  DateTime actual,
) {
  if (!actual.isAtSameMomentAs(expected)) {
    _fail(
      check,
      '$name: $field: expected ${expected.toIso8601String()}, '
      'got ${actual.toIso8601String()}',
    );
  }
}

/// [text] as a quoted string with its quotes and line breaks escaped, or
/// `null` for null.
String _show(String? text) => text == null ? 'null' : jsonEncode(text);

Never _fail(String check, String what) => throw StateError('$check: $what');
