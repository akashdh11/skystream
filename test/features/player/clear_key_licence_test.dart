import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/features/player/domain/clear_key.dart';

void main() {
  String hex(List<int> b) =>
      b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  String base64Url22(List<int> b) => base64Url.encode(b).replaceAll('=', '');

  // Made up: the key ID counts up from 248, over 255, to 7, and the key down
  // from 255. So both have a `-` and a `_` in base64url. Hex is what the media
  // declares, the base64url forms are what a W3C licence server answers with.
  final kidBytes = [for (var i = 0; i < 16; i++) (248 + i) % 256];
  final keyBytes = [for (var i = 0; i < 16; i++) 255 - i];
  final kidHex = hex(kidBytes);
  final keyHex = hex(keyBytes);
  final kidB64 = base64Url22(kidBytes);
  final keyB64 = base64Url22(keyBytes);
  const otherKidB64 = 'EREREREREREREREREREREQ';
  const licence = 'https://drm.example/clearkey';

  StreamResult s({
    String? kid,
    String? key,
    String? licenseUrl = licence,
    DrmKind? kind,
    Map<String, String>? headers,
  }) => StreamResult(
    url: 'https://cdn.example/a.mpd',
    source: 'live',
    drmKid: kid,
    drmKey: key,
    licenseUrl: licenseUrl,
    drmKind: kind,
    headers: headers,
  );

  /// A licence server that always answers [body], recording what it was asked.
  ({http.Client client, List<http.Request> seen}) server(
    String body, {
    int status = 200,
  }) {
    final seen = <http.Request>[];
    final client = MockClient((request) async {
      seen.add(request);
      return http.Response(body, status);
    });
    return (client: client, seen: seen);
  }

  group('fetchClearKeys and the licence server', () {
    test('reads a W3C JWK Set', () async {
      final srv = server(
        jsonEncode({
          'keys': [
            {'kty': 'oct', 'kid': kidB64, 'k': keyB64},
          ],
          'type': 'temporary',
        }),
      );

      final keys = await fetchClearKeys(s(kid: kidHex), client: srv.client);

      expect(keys, {kidHex: keyHex});
    });

    // The spec's request: a POST of the base64url KIDs we want, unpadded.
    test('asks for the declared KID the way the spec says', () async {
      final srv = server(
        jsonEncode({
          'keys': [
            {'kty': 'oct', 'kid': kidB64, 'k': keyB64},
          ],
        }),
      );

      await fetchClearKeys(s(kid: kidHex), client: srv.client);

      expect(srv.seen, hasLength(1));
      final request = srv.seen.single;
      expect(request.method, 'POST');
      expect(request.url.toString(), licence);
      expect(jsonDecode(request.body), {
        'kids': [kidB64],
        'type': 'temporary',
      });
    });

    // A CDN that ties the signed manifest URL to its requester will 403 a
    // licence fetch that shows up as somebody else.
    test('sends the stream identity with the request', () async {
      final srv = server(
        jsonEncode({
          'keys': [
            {'kid': kidB64, 'k': keyB64},
          ],
        }),
      );

      await fetchClearKeys(
        s(kid: kidHex, headers: const {'Referer': 'https://portal.example/'}),
        client: srv.client,
      );

      final sent = srv.seen.single.headers;
      expect(sent['Referer'], 'https://portal.example/');
      expect(sent['user-agent'], isNotEmpty);
    });

    test('accepts base64url with padding as well as without', () async {
      for (final k in ['$keyB64==', keyB64]) {
        final srv = server(
          jsonEncode({
            'keys': [
              {'kid': '$kidB64==', 'k': k},
            ],
          }),
        );
        final keys = await fetchClearKeys(s(kid: kidHex), client: srv.client);
        expect(keys, {
          kidHex: keyHex,
        }, reason: k == keyB64 ? 'without' : 'with');
      }
    });

    // Plenty of IPTV servers ignore the JWK spelling and answer in hex.
    test('reads a hex keys array', () async {
      final srv = server(
        jsonEncode({
          'keys': [
            {'kid': kidHex, 'key': keyHex},
          ],
        }),
      );

      final keys = await fetchClearKeys(s(kid: kidHex), client: srv.client);
      expect(keys, {kidHex: keyHex});
    });

    test('reads a flat object with no keys array', () async {
      final srv = server(jsonEncode({'kid': kidHex, 'key': keyHex}));
      final keys = await fetchClearKeys(s(kid: kidHex), client: srv.client);
      expect(keys, {kidHex: keyHex});
    });

    test('reads a bare kid:key body that is not JSON at all', () async {
      final srv = server('$kidHex:$keyHex\n');
      final keys = await fetchClearKeys(s(kid: kidHex), client: srv.client);
      expect(keys, {kidHex: keyHex});
    });

    // Nothing but the key, which is only usable because the media declares
    // which KID it belongs to.
    test('reads a bare key when the media declares the KID', () async {
      final srv = server(keyHex);
      final keys = await fetchClearKeys(s(kid: kidHex), client: srv.client);
      expect(keys, {kidHex: keyHex});
    });

    test('has none for a bare key with no KID to pair it with', () async {
      final srv = server(keyHex);
      final keys = await fetchClearKeys(s(), client: srv.client);
      expect(keys, isEmpty);
    });

    // The whole point of the declared KID: a key for other media decrypts to
    // noise rather than failing, so a mismatch has to be refused here.
    test('refuses a key whose KID is not the one the media declares', () async {
      final srv = server(
        jsonEncode({
          'keys': [
            {'kid': otherKidB64, 'k': keyB64},
          ],
        }),
      );

      expect(await fetchClearKeys(s(kid: kidHex), client: srv.client), isEmpty);
    });

    test('picks the matching entry out of a multi-key response', () async {
      final srv = server(
        jsonEncode({
          'keys': [
            {'kid': otherKidB64, 'k': 'EREREREREREREREREREREQ'},
            {'kid': kidB64, 'k': keyB64},
          ],
        }),
      );

      final keys = await fetchClearKeys(s(kid: kidHex), client: srv.client);
      expect(keys[kidHex], keyHex);
    });

    test('has none when the body is not parseable', () async {
      final srv = server('<html>403 Forbidden</html>');
      expect(await fetchClearKeys(s(kid: kidHex), client: srv.client), isEmpty);
    });

    test('has none when the keys array holds nothing usable', () async {
      final srv = server(jsonEncode({'keys': <Object>[]}));
      expect(await fetchClearKeys(s(kid: kidHex), client: srv.client), isEmpty);
    });

    test('has none on an HTTP error', () async {
      final srv = server(
        jsonEncode({
          'keys': [
            {'kid': kidB64, 'k': keyB64},
          ],
        }),
        status: 403,
      );
      expect(await fetchClearKeys(s(kid: kidHex), client: srv.client), isEmpty);
    });

    test('has none when the request throws', () async {
      final client = MockClient((_) => throw const SocketishException());
      expect(await fetchClearKeys(s(kid: kidHex), client: client), isEmpty);
    });

    // A static JSON file behind a CDN is a common "licence server", and it
    // answers 405 to the POST the spec asks for.
    test('falls back to GET when the POST is rejected', () async {
      final seen = <String>[];
      final client = MockClient((request) async {
        seen.add(request.method);
        if (request.method == 'POST') return http.Response('', 405);
        return http.Response(
          jsonEncode({
            'keys': [
              {'kid': kidB64, 'k': keyB64},
            ],
          }),
          200,
        );
      });

      final keys = await fetchClearKeys(s(kid: kidHex), client: client);
      expect(keys, {kidHex: keyHex});
      expect(seen, ['POST', 'GET']);
    });

    // Without a KID there is nothing to POST, so the spec request is skipped.
    test('GETs straight away when the media declares no KID', () async {
      final srv = server(
        jsonEncode({
          'keys': [
            {'kid': kidB64, 'k': keyB64},
          ],
        }),
      );

      final keys = await fetchClearKeys(s(), client: srv.client);
      expect(keys, {kidHex: keyHex});
      expect(srv.seen.single.method, 'GET');
    });

    // A licence server that never answers must cost the configured wait and
    // nothing more - playback cannot sit behind it.
    test('gives up when the server hangs', () async {
      final client = MockClient((_) => Completer<http.Response>().future);

      final watch = Stopwatch()..start();
      final keys = await fetchClearKeys(
        s(kid: kidHex),
        client: client,
        timeout: const Duration(milliseconds: 40),
      );
      watch.stop();

      expect(keys, isEmpty);
      // The GET retry must share the budget rather than double it.
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 400)));
    });

    // As a Widevine one is read.
    test('a licence address that lost its scheme is https', () async {
      final srv = server('{}');
      await fetchClearKeys(
        s(kid: kidHex, licenseUrl: ' //drm.example/get '),
        client: srv.client,
      );
      expect(
        [for (final request in srv.seen) request.url],
        [Uri.parse('https://drm.example/get')],
      );
    });

    test('one that is no web address is asked nothing', () async {
      final srv = server('{}');
      for (final address in [
        'drm.example/get',
        '/get',
        'ftp://drm.example/get',
        'https:///get',
      ]) {
        await fetchClearKeys(
          s(kid: kidHex, licenseUrl: address),
          client: srv.client,
        );
      }
      expect(srv.seen, isEmpty);
    });

    test('never opens a connection for Widevine or PlayReady', () async {
      final client = MockClient(
        (_) async => fail('a CDM licence server must not be contacted'),
      );

      expect(
        await fetchClearKeys(
          s(kid: kidHex, licenseUrl: 'https://drm.example/widevine/license'),
          client: client,
        ),
        isEmpty,
      );
      expect(
        await fetchClearKeys(
          s(kid: kidHex, licenseUrl: 'https://x/playready/rightsmanager.asmx'),
          client: client,
        ),
        isEmpty,
      );
      expect(
        await fetchClearKeys(s(licenseUrl: null), client: client),
        isEmpty,
      );
      expect(
        await fetchClearKeys(s(licenseUrl: 'not a url'), client: client),
        isEmpty,
      );
    });

    // The inline key is the common case and must not cost a round trip.
    test('returns the playlist key without asking anyone', () async {
      final client = MockClient(
        (_) async => fail('an inline ClearKey needs no licence request'),
      );

      final keys = await fetchClearKeys(
        s(kid: kidHex, key: keyHex),
        client: client,
      );
      expect(keys, {kidHex: keyHex});
    });
  });

  group('fetchClearKeys, with several keys', () {
    // Made up: two IDs, each with its key.
    final (id1, key1) = ('1a' * 16, 'a1' * 16);
    final (id2, key2) = ('2b' * 16, 'b2' * 16);
    const none = <String, String>{};
    final first = {id1: key1};
    final second = {id2: key2};
    final both = {...first, ...second};

    String base64Of(String hex) => base64Url
        .encode([
          for (var i = 0; i < hex.length; i += 2)
            int.parse(hex.substring(i, i + 2), radix: 16),
        ])
        .replaceAll('=', '');

    Map<String, Object> entry(String id, String key) => {
      'kty': 'oct',
      'kid': base64Of(id),
      'k': base64Of(key),
    };

    String jwkSet(List<Object> entries) =>
        jsonEncode({'keys': entries, 'type': 'temporary'});

    test("takes the stream's own keys without asking anybody", () async {
      final srv = server(jwkSet([entry(id2, key2)]));
      expect(
        await fetchClearKeys(
          s(kid: id1, key: key1),
          client: srv.client,
        ),
        first,
      );
      expect(
        await fetchClearKeys(
          s(key: '$id1:$key1,$id2:$key2'),
          client: srv.client,
        ),
        both,
      );
      expect(srv.seen, isEmpty);
    });

    // Every shape a server answers in: what comes of it when the media declares
    // the first ID, and when it declares none.
    for (final (name, body, declared, undeclared) in [
      // Sound and picture can have keys of their own.
      (
        'a set with keys for two IDs',
        jwkSet([entry(id2, key2), entry(id1, key1)]),
        both,
        both,
      ),
      (
        'a set whose key has no ID',
        jwkSet([
          {'k': key1},
        ]),
        first,
        none,
      ),
      (
        'a set where only the other key has an ID',
        jwkSet([
          entry(id2, key2),
          {'k': key1},
        ]),
        both,
        second,
      ),
      ('a flat object', jsonEncode({'kid': id1, 'key': key1}), first, first),
      ('a kid:key pair', '$id1:$key1', first, first),
      ('a bare key', key1, first, none),
      (
        'a set with a key for another ID',
        jwkSet([entry(id2, key2)]),
        none,
        second,
      ),
      (
        'a flat object for another ID',
        jsonEncode({'kid': id2, 'key': key2}),
        none,
        second,
      ),
      ('a kid:key pair for another ID', '$id2:$key2', none, second),
      (
        'a set with entries nobody can read',
        jwkSet([
          'rubbish',
          {'kid': id2, 'k': 'short'},
          entry(id1, key1),
        ]),
        first,
        first,
      ),
      (
        'a set with two keys for one ID',
        jwkSet([entry(id1, key1), entry(id1, key2)]),
        first,
        first,
      ),
      ('an empty set', jwkSet([]), none, none),
      ('a web page', '<html>403 Forbidden</html>', none, none),
    ]) {
      test('takes every key of $name', () async {
        for (final (kid, expected) in [(id1, declared), (null, undeclared)]) {
          final stream = s(kid: kid);
          final keys = await fetchClearKeys(
            stream,
            client: server(body).client,
          );
          expect(keys, expected, reason: 'an ID declared: ${kid != null}');
        }
      });
    }

    test('asks no server for a link that says it needs a CDM', () async {
      final srv = server(jwkSet([entry(id1, key1)]));
      for (final kind in [DrmKind.widevine, DrmKind.playready]) {
        expect(
          await fetchClearKeys(
            s(kid: id1, kind: kind),
            client: srv.client,
          ),
          isEmpty,
        );
        expect(srv.seen, isEmpty, reason: kind.name);
      }
      // One that says ClearKey is asked, whatever its address looks like.
      expect(
        await fetchClearKeys(
          s(
            kid: id1,
            licenseUrl: 'https://drm.example/widevine/license',
            kind: DrmKind.clearKey,
          ),
          client: srv.client,
        ),
        {id1: key1},
      );
    });

    test('asks no server that wants a CDM', () async {
      final srv = server(jwkSet([entry(id1, key1)]));
      for (final url in [
        'https://drm.example/widevine/license',
        'https://x/playready/rightsmanager.asmx',
        null,
      ]) {
        expect(
          await fetchClearKeys(
            s(kid: id1, licenseUrl: url),
            client: srv.client,
          ),
          isEmpty,
        );
      }
      expect(srv.seen, isEmpty);
    });

    test('is empty when the server fails', () async {
      final srv = server(jwkSet([entry(id1, key1)]), status: 500);
      expect(await fetchClearKeys(s(kid: id1), client: srv.client), isEmpty);
      expect(srv.seen, isNotEmpty);
    });

    // A type header http can't parse, and one that promises UTF-8 for text
    // that isn't: `Response.body` throws on both.
    test('reads an answer with a wrong type header', () async {
      final body = latin1.encode(
        jsonEncode({
          'keys': [entry(id1, key1)],
          'owner': 'Café',
        }),
      );
      for (final type in ['json', 'application/json;', 'application/json']) {
        final client = MockClient(
          (_) async =>
              http.Response.bytes(body, 200, headers: {'content-type': type}),
        );
        final keys = await fetchClearKeys(s(kid: id1), client: client);
        expect(keys, first, reason: type);
      }
    });
  });
}

/// Stands in for a dead host without dragging `dart:io` into the test.
class SocketishException implements Exception {
  const SocketishException();
}
