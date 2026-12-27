import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';

void main() {
  final storedAt = DateTime.utc(2026, 3, 1, 12);
  final expiresAt = DateTime.utc(2026, 3, 1, 13);
  const aMoment = Duration(milliseconds: 1);

  CachedResponse response({
    String? etag,
    String? lastModified,
    Uint8List? body,
  }) => CachedResponse(
    statusCode: 200,
    headers: const {
      'content-type': ['application/json'],
    },
    body: body ?? Uint8List.fromList([1, 2, 3]),
    storedAt: storedAt,
    expiresAt: expiresAt,
    etag: etag,
    lastModified: lastModified,
  );

  group('CachedResponse.isFresh', () {
    test('is true until expiresAt', () {
      final r = response();
      expect(r.isFresh(storedAt), isTrue);
      expect(r.isFresh(expiresAt.subtract(aMoment)), isTrue);
    });
    test(
      'is false from expiresAt on: a response that expires now is stale',
      () {
        final r = response();
        expect(r.isFresh(expiresAt), isFalse);
        expect(r.isFresh(expiresAt.add(aMoment)), isFalse);
      },
    );
    test('compares instants, whatever the time zone flag says', () {
      final r = response();
      expect(r.isFresh(expiresAt.subtract(aMoment).toLocal()), isTrue);
      expect(r.isFresh(expiresAt.toLocal()), isFalse);
    });
    // Plan 3A's final fix wave (the final review's M4): a response stored
    // while the clock ran ahead, read once it is set right, would otherwise
    // stay fresh for as long as the clock was ahead.
    test('is false before storedAt: a clock set back past it makes the '
        'response stale', () {
      final r = response();
      expect(r.isFresh(storedAt.subtract(aMoment)), isFalse);
      expect(r.isFresh(storedAt.subtract(const Duration(days: 182))), isFalse);
      expect(r.isFresh(storedAt.subtract(aMoment).toLocal()), isFalse);
      expect(r.isFresh(storedAt.toLocal()), isTrue);
    });
  });

  group('CachedResponse.canRevalidate', () {
    test('is true with an etag', () {
      expect(response(etag: '"v1"').canRevalidate, isTrue);
    });
    test('is true with a lastModified', () {
      expect(
        response(lastModified: 'Wed, 21 Oct 2015 07:28:00 GMT').canRevalidate,
        isTrue,
      );
    });
    test('is true with both', () {
      expect(
        response(
          etag: '"v1"',
          lastModified: 'Wed, 21 Oct 2015 07:28:00 GMT',
        ).canRevalidate,
        isTrue,
      );
    });
    test('is false with neither', () {
      expect(response().canRevalidate, isFalse);
    });
  });

  group('CachedResponse.sizeBytes', () {
    test('is the length of the body', () {
      expect(response(body: Uint8List(0)).sizeBytes, 0);
      expect(response().sizeBytes, 3);
      expect(response(body: Uint8List(1024 * 1024)).sizeBytes, 1024 * 1024);
    });
  });

  group('CachedResponse.copyWith', () {
    final original = response(
      etag: '"v1"',
      lastModified: 'Wed, 21 Oct 2015 07:28:00 GMT',
    );

    test('replaces expiresAt and keeps every other field', () {
      final later = expiresAt.add(const Duration(hours: 2));
      final copy = original.copyWith(expiresAt: later);
      expect(copy.expiresAt, later);
      expect(copy.statusCode, 200);
      expect(copy.headers, original.headers);
      expect(copy.body, original.body);
      expect(copy.storedAt, storedAt);
      expect(copy.etag, '"v1"');
      expect(copy.lastModified, 'Wed, 21 Oct 2015 07:28:00 GMT');
    });
    test('replaces storedAt and keeps every other field', () {
      final later = storedAt.add(const Duration(hours: 2));
      final copy = original.copyWith(storedAt: later);
      expect(copy.storedAt, later);
      expect(copy.expiresAt, expiresAt);
      expect(copy.statusCode, 200);
      expect(copy.headers, original.headers);
      expect(copy.body, original.body);
      expect(copy.etag, '"v1"');
      expect(copy.lastModified, 'Wed, 21 Oct 2015 07:28:00 GMT');
    });
    test('replaces the headers and keeps every other field', () {
      final merged = {
        'content-type': ['application/json'],
        'age': ['12'],
      };
      final copy = original.copyWith(headers: merged);
      expect(copy.headers, merged);
      expect(copy.expiresAt, expiresAt);
      expect(copy.etag, '"v1"');
      expect(copy.body, original.body);
    });
    test('replaces the validators', () {
      final copy = original.copyWith(
        etag: '"v2"',
        lastModified: 'Thu, 22 Oct 2015 07:28:00 GMT',
      );
      expect(copy.etag, '"v2"');
      expect(copy.lastModified, 'Thu, 22 Oct 2015 07:28:00 GMT');
      expect(copy.expiresAt, expiresAt);
    });
    test('can add a validator the response did not have', () {
      final copy = response().copyWith(etag: '"v1"');
      expect(copy.etag, '"v1"');
      expect(copy.lastModified, isNull);
      expect(copy.canRevalidate, isTrue);
    });
    test('given nothing, copies every field', () {
      final copy = original.copyWith();
      expect(copy.statusCode, original.statusCode);
      expect(copy.headers, original.headers);
      expect(copy.body, original.body);
      expect(copy.storedAt, original.storedAt);
      expect(copy.expiresAt, original.expiresAt);
      expect(copy.etag, original.etag);
      expect(copy.lastModified, original.lastModified);
    });
    test('leaves the original as it was', () {
      original.copyWith(
        expiresAt: expiresAt.add(const Duration(days: 1)),
        headers: const {},
        etag: '"v9"',
        lastModified: 'x',
      );
      expect(original.expiresAt, expiresAt);
      expect(original.headers, {
        'content-type': ['application/json'],
      });
      expect(original.etag, '"v1"');
      expect(original.lastModified, 'Wed, 21 Oct 2015 07:28:00 GMT');
    });
  });
}
