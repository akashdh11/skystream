import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';
import 'package:skystream/features/player/domain/clear_key.dart';

void main() {
  StreamResult s({
    String? key,
    String? kid,
    String? licenseUrl,
    DrmKind? kind,
  }) => StreamResult(
    url: 'https://example.com/a.mpd',
    source: 'live',
    drmKey: key,
    drmKid: kid,
    licenseUrl: licenseUrl,
    drmKind: kind,
  );

  String hex(List<int> b) =>
      b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

  // Made up: the key ID counts up from 248, over 255, to 7, and the key down
  // from 255. So both have a `-` and a `_` in base64url.
  final kidBytes = [for (var i = 0; i < 16; i++) (248 + i) % 256];
  final kid = hex(kidBytes);
  final key = hex([for (var i = 0; i < 16; i++) 255 - i]);

  group('clearKeyFor', () {
    test('reads separate hex kid and key', () {
      final ck = clearKeyFor(s(kid: kid, key: key))!;
      expect(hex(ck.keyId), kid);
      expect(hex(ck.key), key);
    });

    // Several plugins pack both halves into one field.
    test('splits a combined kid:key value', () {
      final ck = clearKeyFor(s(key: '$kid:$key'))!;
      expect(hex(ck.keyId), kid);
      expect(hex(ck.key), key);
    });

    // A KID is often written in UUID form in manifests.
    test('tolerates a hyphenated UUID kid', () {
      final uuid = [
        for (final (from, to) in [
          (0, 8),
          (8, 12),
          (12, 16),
          (16, 20),
          (20, 32),
        ])
          kid.substring(from, to),
      ].join('-').toUpperCase();
      final ck = clearKeyFor(s(kid: uuid, key: key))!;
      expect(hex(ck.keyId), kid);
    });

    test('accepts base64url, which W3C JWK sources emit', () {
      final base64Kid = base64Url.encode(kidBytes).replaceAll('=', '');
      final ck = clearKeyFor(s(kid: base64Kid, key: key))!;
      expect(hex(ck.keyId), kid);
    });

    test('is null when there is no key at all', () {
      expect(clearKeyFor(s()), isNull);
      expect(clearKeyFor(s(kid: kid)), isNull);
    });

    // This one stays synchronous, so a key that lives on a licence server is
    // out of its reach - fetchClearKeys is what goes and asks.
    test('is null for licence-server DRM', () {
      expect(clearKeyFor(s(licenseUrl: 'https://drm.example/lic')), isNull);
    });

    // A wrong-length key would decrypt to noise rather than fail, so it must
    // be rejected here.
    test('rejects a value that is not 16 bytes', () {
      expect(clearKeyFor(s(kid: kid, key: 'abcd')), isNull);
      expect(clearKeyFor(s(kid: kid, key: '${key}ff')), isNull);
    });

    test('rejects non-hex rubbish', () {
      expect(clearKeyFor(s(kid: kid, key: 'z' * 32)), isNull);
    });
  });

  group('drmObstacleFor', () {
    test('is null when the stream is not encrypted', () {
      expect(drmObstacleFor(s()), isNull);
    });

    test('is null when we hold a usable ClearKey', () {
      expect(drmObstacleFor(s(kid: kid, key: key)), isNull);
    });

    // A channel whose playlist names a licence server and no key. The old path
    // labelled this "ClearKey", POSTed to it, and got 405 - so naming the
    // scheme is what stops the next person chasing a phantom bug.
    test('names Widevine from the licence server URL', () {
      expect(
        drmObstacleFor(
          s(
            licenseUrl:
                'https://drm.example/licenseServer/widevine/v1/y/license',
          ),
        ),
        DrmObstacle.widevine,
      );
    });

    test('names PlayReady', () {
      expect(
        drmObstacleFor(s(licenseUrl: 'https://x/playready/license')),
        DrmObstacle.playready,
      );
    });

    test('falls back to a generic licence server', () {
      expect(
        drmObstacleFor(s(licenseUrl: 'https://x/lic')),
        DrmObstacle.licenceServer,
      );
    });

    test('reports unknown when encrypted with no usable key and no server', () {
      expect(drmObstacleFor(s(kid: kid)), DrmObstacle.unknown);
    });

    // CloudStream says it, and most licence servers' addresses don't.
    test('believes what the link says of itself before the address', () {
      for (final (kind, address, obstacle) in const [
        (DrmKind.widevine, 'https://x/lic', DrmObstacle.widevine),
        (DrmKind.widevine, 'https://x/playready', DrmObstacle.widevine),
        (DrmKind.widevine, null, DrmObstacle.widevine),
        (DrmKind.playready, 'https://x/lic', DrmObstacle.playready),
        (DrmKind.playready, 'https://x/widevine', DrmObstacle.playready),
        (DrmKind.playready, null, DrmObstacle.playready),
        (DrmKind.clearKey, 'https://x/lic', DrmObstacle.licenceServer),
        (DrmKind.clearKey, 'https://x/widevine', DrmObstacle.licenceServer),
        // It may play for all that: the engine will tell.
        (DrmKind.clearKey, null, null),
      ]) {
        expect(
          drmObstacleFor(s(kind: kind, licenseUrl: address)),
          obstacle,
          reason: '${kind.name} at $address',
        );
      }
    });

    test(
      'is null for a link with usable keys of its own, whatever it says',
      () {
        final other = '1a' * 16;
        for (final kind in [null, ...DrmKind.values]) {
          for (final link in [
            s(kid: kid, key: key, kind: kind),
            s(kid: kid, key: key, kind: kind, licenseUrl: 'https://x/widevine'),
            s(key: '$kid:$key,$other:$key', kind: kind),
          ]) {
            expect(drmObstacleFor(link), isNull, reason: '$kind');
          }
        }
        expect(
          drmObstacleFor(s(kid: kid, key: 'zz', kind: DrmKind.widevine)),
          DrmObstacle.widevine,
          reason: 'nobody can use that key',
        );
      },
    );

    test('every obstacle has a non-empty explanation', () {
      for (final o in DrmObstacle.values) {
        expect(describeDrmObstacle(AppLocalizationsEn(), o), isNotEmpty);
      }
    });
  });

  group('clearKeysFor', () {
    // Made up: two IDs, each with its key.
    final (id1, key1) = ('1a' * 16, 'a1' * 16);
    final (id2, key2) = ('2b' * 16, 'b2' * 16);
    final both = {id1: key1, id2: key2};

    String base64Of(String hex) => base64Url
        .encode([
          for (var i = 0; i < hex.length; i += 2)
            int.parse(hex.substring(i, i + 2), radix: 16),
        ])
        .replaceAll('=', '');

    String uuidOf(String hex) => [
      hex.substring(0, 8),
      hex.substring(8, 12),
      hex.substring(12, 16),
      hex.substring(16, 20),
      hex.substring(20),
    ].join('-');

    // What plays with one key today has to go on playing with that key.
    test('takes what clearKeyFor takes, the same way', () {
      for (final stream in [
        s(kid: id1, key: key1),
        s(kid: uuidOf(id1), key: key1.toUpperCase()),
        s(kid: base64Of(id1), key: base64Of(key1)),
        s(key: '$id1:$key1'),
        s(key: ' $id1 : $key1 '),
        // The ID the stream names wins over the pair's.
        s(kid: id1, key: '$id2:$key1'),
      ]) {
        final one = clearKeyFor(stream)!;
        expect({hex(one.keyId): hex(one.key)}, {id1: key1});
        expect(clearKeysFor(stream), {id1: key1});
      }
    });

    test('reads several kid:key pairs, however they are set apart', () {
      for (final text in [
        '$id1:$key1,$id2:$key2',
        '$id1:$key1; $id2:$key2;',
        '$id1:$key1\n$id2:$key2\n',
        '${uuidOf(id1)} : ${key1.toUpperCase()} , $id2: $key2',
      ]) {
        expect(clearKeysFor(s(key: text)), both);
      }
    });

    test('reads a JWK Set and a plain object of IDs and keys', () {
      final set = jsonEncode({
        'keys': [
          {'kty': 'oct', 'kid': base64Of(id1), 'k': base64Of(key1)},
          {'kid': id2, 'key': key2},
        ],
        'type': 'temporary',
      });
      expect(clearKeysFor(s(key: set)), both);
      expect(clearKeysFor(s(key: jsonEncode(both))), both);
    });

    // A wrong key decrypts to noise, so nothing is guessed.
    test('refuses the lot when one of several cannot be read', () {
      for (final text in [
        '$id1:$key1,$id2:short',
        '$id1:$key1,$key2',
        jsonEncode({id1: key1, id2: 7}),
        jsonEncode({
          'keys': [
            {'kid': id1, 'k': key1},
            {'k': key2},
          ],
        }),
      ]) {
        expect(clearKeysFor(s(key: text)), isEmpty);
      }
    });

    test('is empty when there is no key, or no ID to go with it', () {
      for (final stream in [
        s(),
        s(kid: id1),
        s(key: ' '),
        s(key: '{}'),
        s(key: key1),
        s(licenseUrl: 'https://x/lic'),
      ]) {
        expect(clearKeysFor(stream), isEmpty);
      }
    });

    // The answer is one, and nothing says which.
    test('leaves clearKeyFor as it was: it takes none of several', () {
      expect(clearKeyFor(s(key: '$id1:$key1,$id2:$key2')), isNull);
    });
  });
}
