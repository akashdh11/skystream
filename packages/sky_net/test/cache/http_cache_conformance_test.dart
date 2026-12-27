import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';
import 'package:sky_net/testing.dart';

// The checks are only worth having if a broken store fails them. Each case
// below is a correct store with one thing broken, and must fail the one check
// that owns that thing, with a message that names the check and what differed.

const _writeThenRead = 'write then read';
const _secondWrite = 'second write replaces';
const _unknownKey = 'unknown key reads null';
const _prune = 'prune keeps the newest';
const _largeBody = 'large body round trip';

// A failed comparison reads `<response>: <field>: expected ...`. Matching the
// field with its colons keeps a field name that is also part of a response's
// name, such as the etag in "the response with only an etag", from satisfying
// an assertion about the field.
String _field(String name) => ': $name: expected';

// The start of a mismatch in the bytes of a body, as opposed to in its length.
const _bodyByte = ': body: byte ';

typedef _Change = CachedResponse Function(CachedResponse);

void main() {
  test('a correct store passes: the control for every case below', () async {
    await checkHttpCacheStoreConformance(_Store.new);
  });

  group('a store that changes what it hands back fails $_writeThenRead', () {
    final cases = <(String, _Change, String)>[
      (
        'the status code',
        (r) => _copy(r, statusCode: r.statusCode + 1),
        _field('statusCode'),
      ),
      (
        'all but the first value of a repeated header',
        (r) => _copy(
          r,
          headers: {
            for (final h in r.headers.entries) h.key: h.value.take(1).toList(),
          },
        ),
        _field('headers'),
      ),
      (
        'a header value with commas, split at them',
        (r) => _copy(
          r,
          headers: {
            for (final h in r.headers.entries)
              h.key: [for (final v in h.value) ...v.split(',')],
          },
        ),
        _field('headers'),
      ),
      (
        'the characters of a header value that are not ASCII',
        (r) => _copy(
          r,
          headers: {
            for (final h in r.headers.entries)
              h.key: [
                for (final v in h.value)
                  v.replaceAll(RegExp(r'[^\x00-\x7F]'), '?'),
              ],
          },
        ),
        _field('headers'),
      ),
      (
        'a header whose value is empty',
        (r) => _copy(
          r,
          headers: {
            for (final h in r.headers.entries)
              if (!h.value.contains('')) h.key: h.value,
          },
        ),
        _field('headers'),
      ),
      (
        'the case of header names',
        (r) => _copy(
          r,
          headers: {
            for (final h in r.headers.entries) h.key.toUpperCase(): h.value,
          },
        ),
        _field('headers'),
      ),
      (
        'the last byte of the body',
        (r) =>
            _copy(r, body: r.body.isEmpty ? r.body : _withoutLastByte(r.body)),
        _field('body'),
      ),
      (
        'the first byte of the body',
        (r) => _copy(r, body: r.body.isEmpty ? r.body : _flipFirstByte(r.body)),
        _bodyByte,
      ),
      (
        'every status, as 200',
        (r) => _copy(r, statusCode: 200),
        _field('statusCode'),
      ),
      ('the etag, dropped', (r) => _copy(r, dropEtag: true), _field('etag')),
      (
        'a missing etag, as an empty one',
        (r) => _copy(r, etag: r.etag ?? ''),
        _field('etag'),
      ),
      (
        'the lastModified, dropped',
        (r) => _copy(r, dropLastModified: true),
        _field('lastModified'),
      ),
      (
        'a missing lastModified, as an empty one',
        (r) => _copy(r, lastModified: r.lastModified ?? ''),
        _field('lastModified'),
      ),
      (
        'storedAt, by a millisecond',
        (r) =>
            _copy(r, storedAt: r.storedAt.add(const Duration(milliseconds: 1))),
        _field('storedAt'),
      ),
      (
        'expiresAt, by a millisecond',
        (r) => _copy(
          r,
          expiresAt: r.expiresAt.add(const Duration(milliseconds: 1)),
        ),
        _field('expiresAt'),
      ),
      (
        'the milliseconds of both times',
        (r) => _copy(
          r,
          storedAt: _wholeSeconds(r.storedAt),
          expiresAt: _wholeSeconds(r.expiresAt),
        ),
        _field('storedAt'),
      ),
      (
        'storedAt and expiresAt, swapped',
        (r) => _copy(r, storedAt: r.expiresAt, expiresAt: r.storedAt),
        _field('storedAt'),
      ),
    ];
    for (final (what, change, detail) in cases) {
      test(what, () {
        return _expectFails(
          () => _Changes(change),
          check: _writeThenRead,
          detail: detail,
        );
      });
    }
    test('an empty body, as no entry at all', () {
      return _expectFails(
        _LosesEmptyBodies.new,
        check: _writeThenRead,
        detail:
            'the response with no headers, body or validators '
            'read back as null',
      );
    });
    test('a write that does not stick', () {
      return _expectFails(
        _ForgetsWrites.new,
        check: _writeThenRead,
        detail: ' read back as null',
      );
    });
  });

  test('times come back as the same instants, in UTC or local time', () async {
    await checkHttpCacheStoreConformance(
      () => _Changes(
        (r) => _copy(
          r,
          storedAt: r.storedAt.toLocal(),
          expiresAt: r.expiresAt.toLocal(),
        ),
      ),
    );
  });

  group('a store that mishandles a second write fails $_secondWrite', () {
    test('it merges the validators of the first write into the second', () {
      return _expectFails(
        _KeepsOldValidators.new,
        check: _secondWrite,
        detail: _field('etag'),
      );
    });
    test('it keeps the first write', () {
      return _expectFails(
        _KeepsFirstWrite.new,
        check: _secondWrite,
        detail: _field('statusCode'),
      );
    });
    test('it clears the other keys', () {
      return _expectFails(
        _ClearsOnRewrite.new,
        check: _secondWrite,
        detail: 'the response under the neighbouring key read back as null',
      );
    });
  });

  group('a store that mismatches keys fails $_unknownKey', () {
    test('it answers a key that was never written', () {
      return _expectFails(
        _AnswersAnyKey.new,
        check: _unknownKey,
        detail: 'never written',
      );
    });
    test('it matches a key by its prefix', () {
      return _expectFails(
        _MatchesPrefixes.new,
        check: _unknownKey,
        detail: 'never written',
      );
    });
    test('it ignores the case of a key', () {
      return _expectFails(
        _IgnoresKeyCase.new,
        check: _unknownKey,
        detail: 'never written',
      );
    });
    test('it reads a key only up to its first line', () {
      return _expectFails(
        _ReadsFirstLineOfKey.new,
        check: _unknownKey,
        detail: 'never written',
      );
    });
  });

  group('a store that prunes wrongly fails $_prune', () {
    test('it keeps the oldest entries', () {
      return _expectFails(
        _KeepsOldest.new,
        check: _prune,
        detail: ' read back as null',
      );
    });
    test('it keeps the entries written last, not the newest storedAt', () {
      return _expectFails(
        _KeepsLastWritten.new,
        check: _prune,
        detail: ' read back as null',
      );
    });
    test('it keeps the ones that expire last, not the newest storedAt', () {
      return _expectFails(
        _PrunesByExpiry.new,
        check: _prune,
        detail: ' was still there',
      );
    });
    test('it keeps the ones that expire first, not the newest storedAt', () {
      return _expectFails(
        _PrunesByExpiryInReverse.new,
        check: _prune,
        detail: ' read back as null',
      );
    });
    test('it never prunes', () {
      return _expectFails(
        _NeverPrunes.new,
        check: _prune,
        detail: ' was still there',
      );
    });
    test('it keeps one entry too few', () {
      return _expectFails(
        _KeepsOneTooFew.new,
        check: _prune,
        detail: ' read back as null',
      );
    });
    test('it keeps one entry too many', () {
      return _expectFails(
        _KeepsOneTooMany.new,
        check: _prune,
        detail: ' was still there',
      );
    });
    test('it fails when there is room to spare', () {
      return expectLater(
        checkHttpCacheStoreConformance(_ThrowsWithRoomToSpare.new),
        throwsA(isA<RangeError>()),
      );
    });
    test('it does not empty the store at 0', () {
      return _expectFails(
        _IgnoresZero.new,
        check: _prune,
        detail: 'prune(maxEntries: 0) was still there',
      );
    });
    test('it treats a negative as no limit, as a SQLite LIMIT -1 does', () {
      return _expectFails(
        _TreatsNegativeAsNoLimit.new,
        check: _prune,
        detail: 'prune(maxEntries: -1) was still there',
      );
    });
    test('it damages the entries it keeps', () {
      return _expectFails(
        _DamagesSurvivors.new,
        check: _prune,
        detail: _field('statusCode'),
      );
    });
  });

  group('a store that mishandles a big body fails $_largeBody', () {
    test('it cuts the body at 64 KiB', () {
      return _expectFails(
        _CutsBigBodies.new,
        check: _largeBody,
        detail: _field('body'),
      );
    });
    test('it corrupts one byte deep inside the body', () {
      return _expectFails(
        _CorruptsBigBodies.new,
        check: _largeBody,
        detail: _bodyByte,
      );
    });
  });

  test('an error from the store reaches the caller', () {
    return expectLater(
      checkHttpCacheStoreConformance(_Throws.new),
      throwsA(isA<UnimplementedError>()),
    );
  });
}

Future<void> _expectFails(
  HttpCacheStore Function() create, {
  required String check,
  required String detail,
}) => expectLater(
  checkHttpCacheStoreConformance(create),
  throwsA(
    isA<StateError>().having(
      (e) => e.message,
      'message',
      allOf(startsWith('$check: '), contains(detail)),
    ),
  ),
);

CachedResponse _copy(
  CachedResponse r, {
  int? statusCode,
  Map<String, List<String>>? headers,
  Uint8List? body,
  DateTime? storedAt,
  DateTime? expiresAt,
  String? etag,
  String? lastModified,
  bool dropEtag = false,
  bool dropLastModified = false,
}) => CachedResponse(
  statusCode: statusCode ?? r.statusCode,
  headers: headers ?? r.headers,
  body: body ?? r.body,
  storedAt: storedAt ?? r.storedAt,
  expiresAt: expiresAt ?? r.expiresAt,
  etag: dropEtag ? null : etag ?? r.etag,
  lastModified: dropLastModified ? null : lastModified ?? r.lastModified,
);

int _atLeastZero(int n) => n < 0 ? 0 : n;

Uint8List _withoutLastByte(Uint8List body) =>
    Uint8List.fromList(body.sublist(0, body.length - 1));

Uint8List _flipFirstByte(Uint8List body) =>
    Uint8List.fromList(body)..[0] ^= 0xFF;

DateTime _wholeSeconds(DateTime t) => DateTime.fromMillisecondsSinceEpoch(
  t.millisecondsSinceEpoch ~/ 1000 * 1000,
  isUtc: true,
);

/// A correct store. Each store below extends it and breaks one thing.
class _Store implements HttpCacheStore {
  final Map<String, CachedResponse> entries = {};

  @override
  Future<CachedResponse?> read(String key) async => entries[key];

  @override
  Future<void> write(String key, CachedResponse value) async {
    entries[key] = value;
  }

  @override
  Future<void> prune({required int maxEntries}) async {
    final newestFirst = entries.keys.toList()
      ..sort((a, b) => entries[b]!.storedAt.compareTo(entries[a]!.storedAt));
    for (final key in newestFirst.skip(_atLeastZero(maxEntries))) {
      entries.remove(key);
    }
  }
}

/// Hands back every response with [change] applied.
class _Changes extends _Store {
  _Changes(this.change);

  final _Change change;

  @override
  Future<CachedResponse?> read(String key) async {
    final found = entries[key];
    return found == null ? null : change(found);
  }
}

class _LosesEmptyBodies extends _Store {
  @override
  Future<CachedResponse?> read(String key) async {
    final found = entries[key];
    return found == null || found.body.isEmpty ? null : found;
  }
}

class _ForgetsWrites extends _Store {
  @override
  Future<void> write(String key, CachedResponse value) async {}
}

class _KeepsOldValidators extends _Store {
  @override
  Future<void> write(String key, CachedResponse value) async {
    final old = entries[key];
    entries[key] = old == null
        ? value
        : _copy(
            value,
            etag: value.etag ?? old.etag,
            lastModified: value.lastModified ?? old.lastModified,
          );
  }
}

class _KeepsFirstWrite extends _Store {
  @override
  Future<void> write(String key, CachedResponse value) async {
    entries.putIfAbsent(key, () => value);
  }
}

class _ClearsOnRewrite extends _Store {
  @override
  Future<void> write(String key, CachedResponse value) async {
    if (entries.containsKey(key)) entries.clear();
    entries[key] = value;
  }
}

class _AnswersAnyKey extends _Store {
  @override
  Future<CachedResponse?> read(String key) async =>
      entries[key] ??
      CachedResponse(
        statusCode: 200,
        headers: const {},
        body: Uint8List(0),
        storedAt: DateTime.utc(2026),
        expiresAt: DateTime.utc(2026),
      );
}

class _MatchesPrefixes extends _Store {
  @override
  Future<CachedResponse?> read(String key) async {
    for (final stored in entries.keys) {
      if (stored.startsWith(key)) return entries[stored];
    }
    return null;
  }
}

class _IgnoresKeyCase extends _Store {
  @override
  Future<CachedResponse?> read(String key) => super.read(key.toLowerCase());

  @override
  Future<void> write(String key, CachedResponse value) =>
      super.write(key.toLowerCase(), value);
}

class _ReadsFirstLineOfKey extends _Store {
  String _firstLine(String key) => key.split('\n').first;

  @override
  Future<CachedResponse?> read(String key) => super.read(_firstLine(key));

  @override
  Future<void> write(String key, CachedResponse value) =>
      super.write(_firstLine(key), value);
}

class _KeepsOldest extends _Store {
  @override
  Future<void> prune({required int maxEntries}) async {
    final oldestFirst = entries.keys.toList()
      ..sort((a, b) => entries[a]!.storedAt.compareTo(entries[b]!.storedAt));
    for (final key in oldestFirst.skip(_atLeastZero(maxEntries))) {
      entries.remove(key);
    }
  }
}

class _KeepsLastWritten extends _Store {
  @override
  Future<void> prune({required int maxEntries}) async {
    final inWriteOrder = entries.keys.toList();
    final excess = inWriteOrder.length - _atLeastZero(maxEntries);
    inWriteOrder.take(_atLeastZero(excess)).forEach(entries.remove);
  }
}

/// Prunes by when a response expires: it keeps the ones that expire last, and
/// so removes the ones about to expire first.
class _PrunesByExpiry extends _Store {
  @override
  Future<void> prune({required int maxEntries}) async {
    final lastToExpireFirst = entries.keys.toList()
      ..sort((a, b) => entries[b]!.expiresAt.compareTo(entries[a]!.expiresAt));
    for (final key in lastToExpireFirst.skip(_atLeastZero(maxEntries))) {
      entries.remove(key);
    }
  }
}

/// The mirror of [_PrunesByExpiry]: it keeps the ones that expire first, and
/// so removes the ones that expire last.
class _PrunesByExpiryInReverse extends _Store {
  @override
  Future<void> prune({required int maxEntries}) async {
    final firstToExpireFirst = entries.keys.toList()
      ..sort((a, b) => entries[a]!.expiresAt.compareTo(entries[b]!.expiresAt));
    for (final key in firstToExpireFirst.skip(_atLeastZero(maxEntries))) {
      entries.remove(key);
    }
  }
}

class _NeverPrunes extends _Store {
  @override
  Future<void> prune({required int maxEntries}) async {}
}

class _KeepsOneTooFew extends _Store {
  @override
  Future<void> prune({required int maxEntries}) =>
      super.prune(maxEntries: maxEntries - 1);
}

class _KeepsOneTooMany extends _Store {
  @override
  Future<void> prune({required int maxEntries}) =>
      super.prune(maxEntries: maxEntries + 1);
}

/// Skips the newest [maxEntries] with `sublist`, which throws when there are
/// fewer than that. A negative number is held at 0, so that room to spare is
/// the only thing that makes it throw.
class _ThrowsWithRoomToSpare extends _Store {
  @override
  Future<void> prune({required int maxEntries}) async {
    final newestFirst = entries.keys.toList()
      ..sort((a, b) => entries[b]!.storedAt.compareTo(entries[a]!.storedAt));
    for (final key in newestFirst.sublist(_atLeastZero(maxEntries))) {
      entries.remove(key);
    }
  }
}

/// Treats a negative [maxEntries] as "no limit", as a SQLite `LIMIT -1` does.
class _TreatsNegativeAsNoLimit extends _Store {
  @override
  Future<void> prune({required int maxEntries}) async {
    if (maxEntries < 0) return;
    await super.prune(maxEntries: maxEntries);
  }
}

/// Reads 0 as "no limit". A negative number is still handled.
class _IgnoresZero extends _Store {
  @override
  Future<void> prune({required int maxEntries}) async {
    if (maxEntries == 0) return;
    await super.prune(maxEntries: maxEntries);
  }
}

class _DamagesSurvivors extends _Store {
  @override
  Future<void> prune({required int maxEntries}) async {
    await super.prune(maxEntries: maxEntries);
    for (final key in entries.keys.toList()) {
      entries[key] = _copy(entries[key]!, statusCode: 500);
    }
  }
}

class _CutsBigBodies extends _Store {
  @override
  Future<void> write(String key, CachedResponse value) async {
    const limit = 64 * 1024;
    entries[key] = value.body.length > limit
        ? _copy(value, body: Uint8List.fromList(value.body.sublist(0, limit)))
        : value;
  }
}

class _CorruptsBigBodies extends _Store {
  @override
  Future<CachedResponse?> read(String key) async {
    final found = entries[key];
    if (found == null || found.body.length <= 100000) return found;
    return _copy(found, body: Uint8List.fromList(found.body)..[100000] ^= 1);
  }
}

class _Throws extends _Store {
  @override
  Future<CachedResponse?> read(String key) async =>
      throw UnimplementedError('read');
}
