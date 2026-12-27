import 'dart:async';
import 'dart:convert';
import 'dart:io'
    show HttpServer, InternetAddress, ServerSocket, SocketException;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_net/sky_net.dart' show SkyHttpConfig, createSkyDio;
import 'package:skystream/core/network/clearance/clearance_interceptor.dart'
    show ClearanceExtra;
import 'package:skystream/core/network/link_probe_service.dart';

ResponseBody _html(String body) => ResponseBody.fromString(
  body,
  200,
  headers: {
    Headers.contentTypeHeader: ['text/html; charset=UTF-8'],
  },
);

/// A server for [LinkProbeService.test]: it answers each request as [answer]
/// says, late or never if it likes, and knows which ones were hung up on.
class _Server implements HttpClientAdapter {
  _Server(this.answer);

  final FutureOr<ResponseBody> Function(RequestOptions options) answer;
  final List<RequestOptions> requests = <RequestOptions>[];

  /// How many requests were ended by their sender.
  int hungUp = 0;

  /// How many of them were by the time each one was sent.
  final hungUpBefore = <int>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    hungUpBefore.add(hungUp);
    unawaited(cancelFuture?.then((_) => hungUp++));
    return answer(options);
  }

  @override
  void close({bool force = false}) {}
}

/// An answer of [status] that says [text], of [type], with [headers].
ResponseBody _says(
  String text, {
  int status = 200,
  String? type,
  Map<String, String> headers = const {},
}) => ResponseBody.fromString(
  text,
  status,
  headers: {
    Headers.contentTypeHeader: [?type],
    for (final MapEntry(:key, :value) in headers.entries) key: [value],
  },
);

/// The first kilobyte of [text], as a server that keeps to a range sends it.
ResponseBody _part(String text, {String? type, String? size}) => _says(
  text.length > 1024 ? text.substring(0, 1024) : text,
  status: 206,
  type: type,
  headers: {'content-range': 'bytes 0-1023/${size ?? text.length}'},
);

/// A master playlist of one picture for each of [sizes], `1920x800` say.
String _master(List<String> sizes) => [
  '#EXTM3U',
  for (final size in sizes) ...[
    '#EXT-X-STREAM-INF:BANDWIDTH=1000,RESOLUTION=$size',
    '$size.m3u8',
  ],
  '',
].join('\n');

void main() {
  group('reading a master playlist', () {
    test('lists each variant with its height and bandwidth, in order', () {
      const master =
          '#EXTM3U\r\n'
          '#EXT-X-STREAM-INF:BANDWIDTH=6221600,RESOLUTION=1920x1080,NAME="1080"\r\n'
          'fhd.m3u8\r\n'
          '#EXT-X-STREAM-INF:BANDWIDTH=836280,RESOLUTION=848x480\r\n'
          'hq.m3u8\r\n'
          '#EXT-X-STREAM-INF:BANDWIDTH=246440\r\n'
          'ld.m3u8\r\n';

      final variants = hlsVariantsOf(master);

      expect([for (final v in variants) v.height], [1080, 480, null]);
      expect(
        [for (final v in variants) v.bandwidth],
        [6221600, 836280, 246440],
      );
    });

    test(
      'an I-frame playlist is no variant, and a media playlist has none',
      () {
        expect(
          hlsVariantsOf(
            '#EXTM3U\n'
            '#EXT-X-I-FRAME-STREAM-INF:BANDWIDTH=186522,RESOLUTION=1920x1080,'
            'URI="iframe.m3u8"\n',
          ),
          isEmpty,
        );
        expect(
          hlsVariantsOf('#EXTM3U\n#EXTINF:10,\na.ts\n#EXT-X-ENDLIST\n'),
          isEmpty,
        );
      },
    );

    test("reads a variant's BANDWIDTH, not its AVERAGE-BANDWIDTH", () {
      // Apple's advanced examples write the average first.
      const master =
          '#EXTM3U\n'
          '#EXT-X-STREAM-INF:AVERAGE-BANDWIDTH=2168183,BANDWIDTH=2177116,'
          'RESOLUTION=1280x720\n'
          'v720.m3u8\n';
      expect(hlsVariantsOf(master).single.bandwidth, 2177116);
    });
  });

  group('reading a DASH manifest', () {
    test('lists each video Representation with its height and bandwidth, '
        'and nothing from audio or thumbnails', () {
      const mpd = '''
<?xml version="1.0" encoding="utf-8"?>
<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" type="dynamic">
  <Period id="0" start="PT0S">
    <AdaptationSet id="0" contentType="video" maxHeight="1080" segmentAlignment="true">
      <SegmentTemplate media="chunk-\$RepresentationID\$-\$Number\$.m4s"/>
      <Representation id="0" mimeType="video/mp4" codecs="avc1.640028" bandwidth="6000000" width="1920" height="1080"/>
      <Representation id="1" mimeType="video/mp4" codecs="avc1.64001f" bandwidth="3000000" width="1280" height="720">
        <BaseURL>hd/</BaseURL>
      </Representation>
      <Representation id="2" mimeType="video/mp4" bandwidth="1200000" width="854" height="480"></Representation>
    </AdaptationSet>
    <AdaptationSet id="1" contentType="audio" mimeType="audio/mp4" lang="en">
      <Representation id="3" bandwidth="128000" audioSamplingRate="48000"/>
    </AdaptationSet>
    <AdaptationSet id="2" contentType="image" mimeType="image/jpeg">
      <Representation id="thumbs" bandwidth="12000" width="320" height="180"/>
    </AdaptationSet>
  </Period>
</MPD>
''';

      final variants = dashVideoSetsOf(mpd).single;

      expect([for (final v in variants) v.height], [1080, 720, 480]);
      expect(
        [for (final v in variants) v.bandwidth],
        [6000000, 3000000, 1200000],
      );
    });

    test("a Representation takes its set's height and type when it names "
        'none, in single quotes too, across periods', () {
      const mpd = '''
<MPD>
  <Period id='ad'>
    <AdaptationSet mimeType='video/mp4' height='540' width='960'>
      <Representation id='a' bandwidth='900000'/>
    </AdaptationSet>
  </Period>
  <Period id='main'>
    <AdaptationSet contentType='video'>
      <Representation id='b' mimeType='video/mp4' bandwidth='5000000' height='1080'/>
    </AdaptationSet>
  </Period>
</MPD>
''';

      expect(
        [
          for (final set in dashVideoSetsOf(mpd))
            [for (final v in set) v.height],
        ],
        [
          [540],
          [1080],
        ],
      );
    });

    test('a trick-play set is no set to watch, and a commentary is one', () {
      const mpd = '''
<MPD>
  <Period>
    <AdaptationSet id="1" mimeType="video/mp4">
      <Representation id="v1" bandwidth="5000000" height="1080"/>
    </AdaptationSet>
    <AdaptationSet id="2" mimeType="video/mp4">
      <EssentialProperty schemeIdUri="http://dashif.org/guidelines/trickmode" value="1"/>
      <Representation id="t" bandwidth="100000" height="234"/>
    </AdaptationSet>
    <AdaptationSet id="3" mimeType="video/mp4">
      <Role schemeIdUri="urn:mpeg:dash:role:2011" value="commentary"/>
      <Representation id="c" bandwidth="900000" height="540"/>
    </AdaptationSet>
    <AdaptationSet id="4" mimeType="video/mp4">
      <Role schemeIdUri="urn:mpeg:dash:role:2011" value="main"/>
      <Representation id="m" bandwidth="2000000" height="720"/>
    </AdaptationSet>
  </Period>
</MPD>
''';

      expect(
        [
          for (final set in dashVideoSetsOf(mpd))
            [for (final v in set) v.height],
        ],
        [
          [1080],
          [540],
          [720],
        ],
      );
    });

    test('a manifest with no video, and an HLS playlist, list none', () {
      expect(
        dashVideoSetsOf(
          '<MPD><Period><AdaptationSet mimeType="audio/mp4">'
          '<Representation id="a" bandwidth="128000"/>'
          '</AdaptationSet></Period></MPD>',
        ),
        isEmpty,
      );
      expect(
        dashVideoSetsOf(
          '#EXTM3U\n'
          '#EXT-X-STREAM-INF:BANDWIDTH=1,RESOLUTION=1280x720\na.m3u8\n',
        ),
        isEmpty,
      );
    });
  });

  group('a test of a link in a list', () {
    /// The answer to a test of [url], and what the test left behind.
    Future<LinkTestResult> tested(
      _Server server, {
      String url = 'https://cdn.test/film',
      Map<String, String>? headers,
    }) async {
      final scope = CallScope();
      final result = await LinkProbeService(Dio()..httpClientAdapter = server)
          .test(url, headers: headers, scope: scope);
      expect(scope.debugChildCount, 0, reason: 'the list keeps nothing of it');
      await pumpEventQueue();
      expect(
        server.hungUp,
        server.requests.length,
        reason: 'every connection is closed',
      );
      return result;
    }

    test('that sends the part it is asked for works, and is as big as it '
        'says; a video\'s own bytes are not waited for', () async {
      final server = _Server(
        (_) => ResponseBody(
          StreamController<Uint8List>().stream,
          206,
          headers: {
            Headers.contentTypeHeader: ['video/x-matroska'],
            Headers.contentLengthHeader: ['1024'],
            'content-range': ['bytes 0-1023/4294967296'],
          },
        ),
      );
      expect(
        await tested(server, headers: {'Referer': 'https://site.test/'}),
        const LinkTestResult(LinkTestOutcome.works, bytes: 4294967296),
      );
      final request = server.requests.single;
      expect(request.method, 'GET');
      expect(request.headers['Range'], 'bytes=0-1023');
      expect(request.headers['Referer'], 'https://site.test/');
      expect(request.extra[ClearanceExtra.linkTest], isTrue);
    });

    test('closes its connection, with the app\'s own client and a real '
        'server that would send on', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final closed = Completer<void>();
      server.listen((socket) {
        socket.listen(
          (_) => socket.write(
            'HTTP/1.1 200 OK\r\n'
            'Content-Type: video/mp4\r\n'
            'Content-Length: 9000000\r\n\r\n'
            'its first bytes',
          ),
          onError: (_) {},
          onDone: closed.complete,
        );
      });
      final dio = createSkyDio(SkyHttpConfig.v2Compatible)
        // Its limit between two parts of a body would close it as well, later.
        ..options.receiveTimeout = null;
      addTearDown(() => dio.close(force: true));
      expect(
        await LinkProbeService(dio)
            .test('http://127.0.0.1:${server.port}/film', scope: CallScope()),
        const LinkTestResult(LinkTestOutcome.unseekable, bytes: 9000000),
      );
      await closed.future;
    });

    test('goes on where its server sends it, as the player does: with the '
        'link\'s own headers at every stop, and done with each answer before '
        'the next is asked for', () async {
      const next = {
        'https://cdn.test/film': 'https://next.test/a/b',
        'https://next.test/a/b': '../film.mkv?t=1',
      };
      final server = _Server(
        (options) => switch (next['${options.uri}']) {
          final stop? => _says('', status: 302, headers: {'location': stop}),
          null => _part('film', type: 'video/mp4'),
        },
      );
      const own = {'Referer': 'https://site.test/', 'User-Agent': 'Own/1'};
      expect(
        await tested(server, headers: own),
        const LinkTestResult(LinkTestOutcome.works, bytes: 4),
      );
      expect(server.requests.map((request) => '${request.uri}'), [
        ...next.keys,
        'https://next.test/film.mkv?t=1',
      ]);
      for (final RequestOptions(:headers, :followRedirects)
          in server.requests) {
        expect(headers['Referer'], own['Referer']);
        expect(headers['User-Agent'], own['User-Agent']);
        expect(headers['Range'], 'bytes=0-1023');
        expect(
          followRedirects,
          isFalse,
          reason: 'dart:io goes on with an agent of its own',
        );
      }
      expect(server.hungUpBefore, [0, 1, 2]);
    });

    test('keeps the link\'s agent on its way, with the app\'s own client and '
        'a real server', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final agents = <String?>[];
      server.listen((request) {
        agents.add(request.headers.value('user-agent'));
        final response = request.response;
        if (request.uri.path == '/film') {
          response
            ..statusCode = 302
            ..headers.set('location', '/moved');
        } else {
          response
            ..headers.set('content-type', 'video/mp4')
            ..contentLength = 4
            ..write('film');
        }
        response.close().ignore();
      });
      final dio = createSkyDio(SkyHttpConfig.v2Compatible);
      addTearDown(() => dio.close(force: true));
      final result = await LinkProbeService(dio).test(
        'http://127.0.0.1:${server.port}/film',
        headers: {'User-Agent': 'Own/1'},
        scope: CallScope(),
      );
      expect(
        result,
        const LinkTestResult(LinkTestOutcome.unseekable, bytes: 4),
      );
      expect(agents, ['Own/1', 'Own/1']);
    });

    test('goes on five times at the most, however it is sent; an answer that '
        'sends it nowhere is refused with its number', () async {
      const ways = [301, 302, 303, 307, 308];
      late final _Server five;
      five = _Server((_) {
        final stop = five.requests.length - 1;
        return stop < ways.length
            ? _says('', status: ways[stop], headers: {'location': 'next'})
            : _part('film', type: 'video/mp4');
      });
      expect((await tested(five)).outcome, LinkTestOutcome.works);
      expect(five.requests, hasLength(6));

      for (final (status, headers, asked) in [
        (302, {'location': 'again'}, 6),
        (302, const <String, String>{}, 1),
        (304, {'location': 'next'}, 1),
      ]) {
        final server = _Server(
          (_) => _says('', status: status, headers: headers),
        );
        expect(
          await tested(server),
          LinkTestResult(LinkTestOutcome.refused, status: status),
        );
        expect(server.requests, hasLength(asked));
      }
    });

    group('that its server sends to another site', () {
      /// What proves who asks, in the ways a provider writes it: nobody knows
      /// all the names, so anything that no browser sends may be one.
      const proofs = {
        'Cookie': 'sid=own',
        'authorization': 'Basic own',
        'X-Api-Key': 'own',
        'X-Session-Token': 'own',
        'X-Jwt': 'own',
        'Ticket': 'own',
      };
      const others = {
        'Referer': 'https://site.test/',
        'Origin': 'https://site.test',
        'User-Agent': 'Own/1',
        'accept-language': 'kn',
        'Sec-Fetch-Mode': 'cors',
      };

      /// Which stops of a test of [ways]' first address were asked with
      /// [proofs], each way leading to the next; its last answers [end].
      Future<(LinkTestResult, List<bool>)> sent(
        List<String> ways,
        FutureOr<ResponseBody> Function(RequestOptions options) end, {
        Map<String, String> headers = const {...proofs, ...others},
      }) async {
        final stops = [for (final way in ways) '${Uri.parse(way)}'];
        final server = _Server((options) {
          final next = stops.indexOf('${options.uri}') + 1;
          return next < ways.length
              ? _says('', status: 302, headers: {'location': ways[next]})
              : end(options);
        });
        final result = await tested(server, url: ways.first, headers: headers);
        final had = <bool>[];
        for (final request in server.requests) {
          expect(stops, contains('${request.uri}'));
          for (final MapEntry(:key, :value) in others.entries) {
            expect(request.headers[key], value, reason: 'the player sends it');
          }
          final count = proofs.keys.where(request.headers.containsKey).length;
          expect(
            count,
            anyOf(0, proofs.length),
            reason: 'all of them, or none',
          );
          had.add(count > 0);
        }
        return (result, had);
      }

      ResponseBody film(RequestOptions options) =>
          _part('film', type: 'video/mp4');

      test('goes there without what proves who asks, which its own site alone '
          'gets, and so does every stop after it', () async {
        for (final (ways, had) in [
          (['https://a.test/film', 'https://a.test/moved'], [true, true]),
          (['https://a.test/film', 'https://A.test:443/moved'], [true, true]),
          // Its own site, and a safer way there.
          (['http://a.test/film', 'https://a.test/film'], [true, true]),
          (['https://a.test/film', 'http://a.test/film'], [true, false]),
          (['https://a.test/film', 'https://a.test:8443/film'], [true, false]),
          (['http://a.test:8080/film', 'https://a.test/film'], [true, false]),
          (['https://a.test/film', 'https://cdn.a.test/film'], [true, false]),
          (['https://a.test/film', 'https://nota.test/film'], [true, false]),
          // Back at its own site, but where another one chose to send it.
          (
            ['https://a.test/film', 'https://b.test/', 'https://a.test/delete'],
            [true, false, false],
          ),
        ]) {
          final (result, stops) = await sent(ways, film);
          expect(result.outcome, LinkTestOutcome.works);
          expect(stops, had, reason: '$ways');
        }
      });

      test('tells it which site its page is on, and nothing more of that '
          'page', () async {
        for (final (page, told) in [
          ('https://site.test/watch/1?token=own', 'https://site.test/'),
          ('https://own:own@site.test/', 'https://site.test/'),
          ('http://site.test:81/#own', 'http://site.test:81/'),
          ('https://site.test', 'https://site.test'),
          ('site.test/watch?token=own', null),
        ]) {
          final server = _Server(
            (options) => options.uri.host == 'a.test'
                ? _says('', status: 302, headers: {'location': '//b.test/film'})
                : _says('', status: 404),
          );
          final result = await tested(
            server,
            url: 'https://a.test/film',
            headers: {'referer': page},
          );
          final [own, other] = server.requests;
          expect(own.headers['referer'], page);
          expect(other.headers['referer'], told, reason: page);
          expect(
            result.outcome,
            page == told ? LinkTestOutcome.refused : LinkTestOutcome.untested,
            reason: page,
          );
        }
      });

      test('is asked for whole there without it too, and from its own site '
          'with it once more when a part is refused', () async {
        const ways = ['https://a.test/list', 'https://b.test/list'];
        final long = _master([
          for (var i = 0; i < 40; i++) '640x360',
          '1920x1080',
        ]);
        final (list, stops) = await sent(
          ways,
          (options) =>
              options.headers['Range'] == null ? _says(long) : _part(long),
        );
        expect(list.height, 1080);
        expect(stops, [true, false, false]);

        final (whole, again) = await sent(
          ways,
          (options) => options.headers['Range'] == null
              ? _says('film', type: 'video/mp4')
              : _says('', status: 403),
        );
        expect(whole.outcome, LinkTestOutcome.unseekable);
        expect(again, [true, false, true, false]);
      });

      test('is untested when that site then answers with nothing to play, for '
          'the player tells it who asks', () async {
        const ways = ['https://a.test/film', 'https://b.test/film'];
        const untested = LinkTestResult(LinkTestOutcome.untested);
        LinkTestResult refused(int status) =>
            LinkTestResult(LinkTestOutcome.refused, status: status);
        for (final (answer, result, plain) in [
          (() => _says('', status: 401), untested, refused(401)),
          (() => _says('', status: 403), untested, refused(403)),
          (
            () => _html('<html><title>Sign in</title>'),
            untested,
            const LinkTestResult(LinkTestOutcome.notVideo),
          ),
          (() => _says('', status: 400), untested, refused(400)),
          (() => _says('', status: 404), untested, refused(404)),
          (() => _says('', status: 410), untested, refused(410)),
          // Back to the start, to sign in there.
          (
            () => _says('', status: 302, headers: {'location': ways.first}),
            untested,
            refused(302),
          ),
        ]) {
          expect((await sent(ways, (_) => answer())).$1, result);
          expect(
            (await sent(ways, (_) => answer(), headers: others)).$1,
            plain,
            reason: 'nothing was kept back',
          );
        }
      });

      test('is refused with its number when that is no web address, and '
          'nothing is asked there', () async {
        for (final way in [
          'file:///etc/hosts',
          'intent://a.test/#Intent;end',
          'javascript:0',
          'rtmp://b.test/live',
        ]) {
          final (result, stops) = await sent([
            'https://a.test/film',
            way,
          ], film);
          expect(
            result,
            const LinkTestResult(LinkTestOutcome.refused, status: 302),
            reason: way,
          );
          expect(stops, [true]);
        }
      });
    });

    test('whose server refuses a part of it is asked for once more, without a '
        'range and from the link\'s own address, and goes by that '
        'answer', () async {
      for (final status in [400, 403, 405, 416, 501]) {
        // Its site signs a new address at each visit.
        var visits = 0;
        final server = _Server(
          (options) => options.uri.host == 'cdn.test'
              ? _says(
                  '',
                  status: 302,
                  headers: {'location': 'https://files.test/${++visits}'},
                )
              : options.headers['Range'] == null
              ? _says('film', type: 'video/mp4', headers: {'accept-ranges': ''})
              : _says('no ranges', status: status),
        );
        const site = 'https://site.test/';
        expect(
          await tested(server, headers: {'Referer': site}),
          const LinkTestResult(LinkTestOutcome.unseekable),
          reason: '$status',
        );
        expect(
          [
            for (final RequestOptions(:uri, :headers) in server.requests)
              ('$uri', headers['Range'], headers['Referer']),
          ],
          [
            ('https://cdn.test/film', 'bytes=0-1023', site),
            ('https://files.test/1', 'bytes=0-1023', site),
            ('https://cdn.test/film', null, site),
            ('https://files.test/2', null, site),
          ],
        );
        expect(server.hungUpBefore, [0, 1, 2, 3]);
      }
    });

    test('that is refused both ways says what the second answer says; no other '
        'refusal is asked twice', () async {
      LinkTestResult refused(int status) =>
          LinkTestResult(LinkTestOutcome.refused, status: status);
      const untested = LinkTestResult(LinkTestOutcome.untested);
      for (final (second, result) in [
        (() => _says('', status: 403), refused(403)),
        (() => _says('', status: 404), refused(404)),
        (() => _says('', status: 501), untested),
        (
          () => _says('', status: 403, headers: {'cf-mitigated': 'challenge'}),
          untested,
        ),
        (() => _html('<html>'), const LinkTestResult(LinkTestOutcome.notVideo)),
      ]) {
        final server = _Server(
          (options) => options.headers['Range'] == null
              ? second()
              : _says('no ranges', status: 416),
        );
        expect(await tested(server), result);
        expect(server.requests, hasLength(2));
      }
      for (final status in [401, 404, 410]) {
        final server = _Server((_) => _says('', status: status));
        expect(await tested(server), refused(status));
        expect(server.requests, hasLength(1));
      }
    });

    test('whose headers name a range or an agent is asked with those alone, '
        'however they are written, and nothing sent names the app', () async {
      final server = _Server((_) => _part('film', type: 'video/mp4'));
      await tested(
        server,
        headers: {'range': 'bytes=5-', 'user-agent': 'Own/1'},
      );
      final sent = server.requests.single.headers;
      expect((sent['Range'], sent['User-Agent']), ('bytes=5-', 'Own/1'));
      expect('$sent'.toLowerCase(), isNot(contains('skystream')));
    });

    test('whose size its server does not know has none: the length of the '
        'part it sent is no size', () async {
      final server = _Server(
        (_) => _says(
          'x' * 1024,
          status: 206,
          type: 'application/octet-stream',
          headers: {
            'content-length': '1024',
            'content-range': 'bytes 0-1023/*',
          },
        ),
      );
      expect(await tested(server), const LinkTestResult(LinkTestOutcome.works));
    });

    test('that calls a playlist a video and sends it whole has no trouble '
        'seeking', () async {
      for (final (body, type, height) in [
        (_master(['1920x800', '1280x532']), 'video/mp2t', 1080),
        ('\uFEFF\n#EXTM3U\n#EXT-X-VERSION:3\n', 'video/mp2t', null),
        ('<?xml version="1.0"?>\n<MPD type="static">', 'video/mp4', null),
      ]) {
        expect(
          await tested(_Server((_) => _says(body, type: type))),
          LinkTestResult(LinkTestOutcome.works, height: height),
          reason: body,
        );
      }
    });

    test('that sends a video whole is one, whatever becomes of its '
        'bytes', () async {
      for (final body in [
        Stream.value(Uint8List.fromList(utf8.encode('#film, all of it'))),
        const Stream<Uint8List>.empty(),
        Stream<Uint8List>.error(const SocketException('gone')),
      ]) {
        expect(
          await tested(
            _Server(
              (_) => ResponseBody(
                body,
                200,
                headers: {
                  Headers.contentTypeHeader: ['video/mp4'],
                  Headers.contentLengthHeader: ['9000000'],
                },
              ),
            ),
          ),
          const LinkTestResult(LinkTestOutcome.unseekable, bytes: 9000000),
        );
      }
    });

    // Read to its end it would be the whole file in memory: 18 GB for the film
    // this was found on.
    test('that sends the whole file whatever it is asked can only be played '
        'from its start, unless it says otherwise, and is not read past its '
        'first kilobyte; a web page is not read past its head', () async {
      const file = 'application/octet-stream';
      for (final (type, says, result) in [
        (
          file,
          'none',
          const LinkTestResult(LinkTestOutcome.unseekable, bytes: 9000000),
        ),
        (
          file,
          'bytes',
          const LinkTestResult(LinkTestOutcome.works, bytes: 9000000),
        ),
        ('text/html', 'none', const LinkTestResult(LinkTestOutcome.notVideo)),
      ]) {
        var sent = 0;
        var closed = false;
        Stream<Uint8List> long() async* {
          try {
            for (; sent < 1000; sent++) {
              yield Uint8List(4096)..setAll(0, utf8.encode('<html>'));
              await Future<void>.delayed(Duration.zero);
            }
          } finally {
            closed = true;
          }
        }

        final server = _Server(
          (_) => ResponseBody(
            long(),
            200,
            headers: {
              Headers.contentTypeHeader: [type],
              Headers.contentLengthHeader: ['9000000'],
              'accept-ranges': [says],
            },
          ),
        );
        expect(await tested(server), result);
        expect(closed, isTrue);
        expect(sent, lessThan(30), reason: 'it hung up at the start');
      }
    });

    // PodCloud's 10Gbps buttons answer 200 with a link generator: a page whose
    // script sends a browser on to the file. The player fails on one.
    test('that answers with a web page is no video, even at the address of a '
        'playlist; a playlist sent as one is', () async {
      final page = _Server(
        (_) => _html('<!DOCTYPE html><html><title>Link Generator</title>'),
      );
      for (final url in ['https://a.test/?id=1', 'https://a.test/live.m3u8']) {
        expect(
          await tested(page, url: url),
          const LinkTestResult(LinkTestOutcome.notVideo),
        );
      }
      final playlist = _Server((_) => _html('#EXTM3U\n#EXTINF:10,\na.ts\n'));
      expect(
        await tested(playlist),
        const LinkTestResult(LinkTestOutcome.works),
      );
    });

    test('that gives out a ZIP, RAR or 7z file is no video, whether its server '
        'sends parts of it or all', () async {
      for (final start in ['PK\x03\x04', 'Rar!\x1a\x07', "7z\xbc\xaf'\x1c"]) {
        for (final sendsParts in [true, false]) {
          final server = _Server(
            (_) => ResponseBody.fromBytes(
              latin1.encode('$start and the rest of it'),
              sendsParts ? 206 : 200,
              headers: {
                Headers.contentTypeHeader: ['application/octet-stream'],
                if (sendsParts) 'content-range': ['bytes 0-1023/9000000'],
              },
            ),
          );
          expect(
            await tested(server),
            const LinkTestResult(LinkTestOutcome.notVideo),
          );
        }
      }
    });

    test('behind a check a person may pass is untested, and so is one whose '
        'server is busy, as the player has it; one its site blocks, or has no '
        'more, is refused with its number', () async {
      const untested = LinkTestResult(LinkTestOutcome.untested);
      LinkTestResult refused(int status) =>
          LinkTestResult(LinkTestOutcome.refused, status: status);
      final padding = '<!-- ${'x' * 3000} -->';
      for (final (answer, result, asked) in [
        (
          () => _says('', status: 403, headers: {'cf-mitigated': 'challenge'}),
          untested,
          1,
        ),
        // Only its page tells it, past the first kilobyte.
        (
          () => _says(
            '$padding<title>Just a moment...</title>',
            status: 403,
            headers: {'server': 'cloudflare'},
          ),
          untested,
          1,
        ),
        // Anubis' answers 200.
        (
          () =>
              _html('<html>$padding<link href="/.within.website/x/xess.css">'),
          untested,
          1,
        ),
        for (final busy in [408, 429, 500, 502, 503, 504])
          (() => _says('', status: busy), untested, 1),
        (
          () => _says(
            '<title>Attention Required! | Cloudflare</title>',
            status: 403,
            headers: {'server': 'cloudflare'},
          ),
          refused(403),
          2,
        ),
        (() => _says('Not found', status: 404), refused(404), 1),
      ]) {
        final server = _Server((_) => answer());
        expect(await tested(server), result);
        expect(server.requests, hasLength(asked));
      }
    });

    test('whose server can\'t be reached says so, and none of the error\'s '
        'own words, which can hold the address', () async {
      const url = 'https://cdn.test/made-up-key/film';
      for (final (type, outcome) in [
        (DioExceptionType.connectionError, LinkTestOutcome.unreachable),
        (DioExceptionType.badCertificate, LinkTestOutcome.unreachable),
        (DioExceptionType.unknown, LinkTestOutcome.unreachable),
        (DioExceptionType.connectionTimeout, LinkTestOutcome.timedOut),
        (DioExceptionType.sendTimeout, LinkTestOutcome.timedOut),
        (DioExceptionType.receiveTimeout, LinkTestOutcome.timedOut),
      ]) {
        final result = await tested(
          _Server(
            (options) => throw DioException(
              requestOptions: options,
              type: type,
              message: 'Failed host lookup for $url',
            ),
          ),
          url: url,
        );
        expect(result, LinkTestResult(outcome));
        expect('$result', isNot(contains('made-up-key')));
      }
      expect(
        await tested(
          _Server((_) => ResponseBody(Stream.error('hung up on $url'), 200)),
          url: url,
        ),
        const LinkTestResult(LinkTestOutcome.unreachable),
      );
    });

    test('ends at 8 s when its host falls silent, from the first or later on, '
        'and leaves no timer', () {
      final silence = Completer<ResponseBody>().future;
      for (final (answer, outcome) in [
        ((RequestOptions _) => silence, LinkTestOutcome.timedOut),
        (
          (RequestOptions _) => Future.delayed(
            const Duration(seconds: 6),
            () => ResponseBody(StreamController<Uint8List>().stream, 200),
          ),
          LinkTestOutcome.timedOut,
        ),
        // It is known to play by then: only its picture's height is not.
        (
          (RequestOptions options) => options.headers['Range'] == null
              ? silence
              : Future.value(
                  _part(_master([for (var i = 0; i < 60; i++) '640x360'])),
                ),
          LinkTestOutcome.works,
        ),
      ]) {
        fakeAsync((async) {
          final server = _Server(answer);
          final scope = CallScope();
          LinkTestResult? result;
          unawaited(
            LinkProbeService(Dio()..httpClientAdapter = server)
                .test('https://slow.test/a', scope: scope)
                .then((answer) => result = answer),
          );
          async.elapse(const Duration(milliseconds: 7999));
          expect(result, isNull);
          async.elapse(const Duration(milliseconds: 1));
          expect(result, LinkTestResult(outcome));
          expect(server.hungUp, server.requests.length);
          expect(scope.debugChildCount, 0);
          expect(async.pendingTimers, isEmpty);
        });
      }
    });

    test('has its 8 s for all of its way, and goes no further once they are '
        'over or its list is closed', () {
      for (final closes in [false, true]) {
        fakeAsync((async) {
          final server = _Server(
            (_) => Future.delayed(
              const Duration(seconds: 3),
              () => _says('', status: 302, headers: {'location': 'next'}),
            ),
          );
          final scope = CallScope();
          LinkTestResult? result;
          unawaited(
            LinkProbeService(Dio()..httpClientAdapter = server)
                .test('https://far.test/a', scope: scope)
                .then((answer) => result = answer),
          );
          async.elapse(const Duration(milliseconds: 7999));
          expect(result, isNull);
          expect(server.requests, hasLength(3));
          closes
              ? scope.cancel()
              : async.elapse(const Duration(milliseconds: 1));
          async.flushMicrotasks();
          expect(
            result?.outcome,
            closes ? LinkTestOutcome.untested : LinkTestOutcome.timedOut,
          );
          async.elapse(const Duration(minutes: 1));
          expect(server.requests, hasLength(3));
          expect(server.hungUp, 3);
          expect(async.pendingTimers, isEmpty);
        });
      }
    });

    test('leaves no connection open, however close its end comes to an '
        'answer that has it ask again', () {
      final long = _master([for (var i = 0; i < 60; i++) '640x360']);
      ResponseBody film() => _says('film', type: 'video/mp4');
      for (final (why, ranged, whole) in [
        (
          'it is sent on',
          () => _says('', status: 302, headers: {'location': 'next'}),
          film,
        ),
        (
          'a part is refused, with a page that may be a check',
          () => _says('<p>', status: 403, headers: {'server': 'cloudflare'}),
          film,
        ),
        ('its playlist is long', () => _part(long), () => _says(long)),
      ]) {
        // An answer is through a client's hands within a few microtasks: the
        // list is closed at each of them.
        for (var at = 0; at < 40; at++) {
          fakeAsync((async) {
            final scope = CallScope();
            final server = _Server(
              (options) =>
                  options.headers['Range'] == null ? whole() : ranged(),
            );
            final dio = Dio()..httpClientAdapter = server;
            dio.interceptors.add(
              InterceptorsWrapper(
                onResponse: (response, handler) {
                  handler.next(response);
                  var left = at;
                  void close() =>
                      left-- == 0 ? scope.cancel() : scheduleMicrotask(close);
                  close();
                },
              ),
            );
            unawaited(
              LinkProbeService(dio).test('https://far.test/a', scope: scope),
            );
            async.elapse(const Duration(seconds: 10));
            final reason = '$why, closed at $at';
            expect(server.hungUp, server.requests.length, reason: reason);
            expect(server.requests.length, lessThan(3), reason: reason);
          });
        }
      }
    });

    test('ends as its list is closed, and one asked for after that asks '
        'nothing', () {
      fakeAsync((async) {
        final server = _Server((_) => Completer<ResponseBody>().future);
        final service = LinkProbeService(Dio()..httpClientAdapter = server);
        final scope = CallScope();
        final results = <LinkTestResult>[];
        void test() => unawaited(
          service.test('https://a.test/', scope: scope).then(results.add),
        );
        test();
        async.elapse(Duration.zero);
        expect(server.requests, hasLength(1));
        scope.cancel();
        async.flushMicrotasks();
        const untested = LinkTestResult(LinkTestOutcome.untested);
        expect(results, [untested]);
        expect(server.hungUp, 1);

        test();
        async.elapse(Duration.zero);
        expect(results, [untested, untested]);
        expect(server.requests, hasLength(1));
        expect(async.pendingTimers, isEmpty);
      });
    });

    group('of a playlist', () {
      test('has the height of its best picture, which goes by its width as '
          'well: a film without its black bars is as good as one with '
          'them', () async {
        for (final (sizes, height) in [
          (['1920x800'], 1080),
          (['1916x796'], 1080),
          (['3840x1600', '1920x800'], 2160),
          (['1280x534', '640x266'], 720),
          (['2048x858'], 1080),
          (['1440x1080'], 1080),
          (['2560x1440'], 1440),
          (['720x576'], 576),
          (['854x480', '1280x720', '426x240'], 720),
          (['426x240'], 240),
        ]) {
          expect(
            await tested(_Server((_) => _part(_master(sizes)))),
            LinkTestResult(LinkTestOutcome.works, height: height),
            reason: '$sizes',
          );
        }
        // One that names no size says nothing, and nor does one of segments.
        for (final text in [
          '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\na.m3u8\n',
          '#EXTM3U\n#EXTINF:10,\na.ts\n#EXT-X-ENDLIST\n',
        ]) {
          expect(
            await tested(_Server((_) => _part(text))),
            const LinkTestResult(LinkTestOutcome.works),
          );
        }
      });

      test('is asked for whole when its first kilobyte does not hold it, and '
          'not when that shows its segments, nor when it is DASH', () async {
        final long = _master([
          for (var i = 0; i < 40; i++) '640x360',
          '1920x1080',
        ]);
        for (final size in [null, '*']) {
          final server = _Server(
            (options) => options.headers['Range'] == null
                ? _says(long)
                : _part(long, size: size),
          );
          expect((await tested(server)).height, 1080);
          expect(server.requests, hasLength(2));
        }

        for (final text in [
          '#EXTM3U\n${'#EXTINF:10,\na.ts\n' * 300}',
          '<?xml version="1.0"?>\n<MPD>${'<Period></Period>' * 300}</MPD>',
        ]) {
          final server = _Server((_) => _part(text));
          expect(
            await tested(server),
            const LinkTestResult(LinkTestOutcome.works),
          );
          expect(server.requests, hasLength(1));
        }
      });

      test('is asked for whole where its first answer came from', () async {
        final long = _master([
          for (var i = 0; i < 40; i++) '640x360',
          '1920x1080',
        ]);
        final server = _Server(
          (options) => options.uri.host == 'cdn.test'
              ? _says(
                  '',
                  status: 302,
                  headers: {'location': 'https://signed.test/once'},
                )
              : options.headers['Range'] == null
              ? _says(long)
              : _part(long),
        );
        const site = 'https://site.test/';
        expect((await tested(server, headers: {'Referer': site})).height, 1080);
        expect(server.requests.map((request) => '${request.uri}'), [
          'https://cdn.test/film',
          'https://signed.test/once',
          'https://signed.test/once',
        ]);
        expect(server.requests.last.headers['Referer'], site);
        expect(server.hungUpBefore, [0, 1, 2]);
      });

      test('works though its second answer fails', () async {
        final server = _Server(
          (options) => options.headers['Range'] == null
              ? throw DioException(requestOptions: options)
              : _part(_master([for (var i = 0; i < 60; i++) '640x360'])),
        );
        expect(
          await tested(server),
          const LinkTestResult(LinkTestOutcome.works),
        );
      });

      test('sent whole at once is read on from there, as far as 64 KB, and a '
          'line that is cut there names nothing', () async {
        final line = _master(['640x360']).split('\n')[1];
        // The last line of the first 64 KB is cut after `1920x1`.
        const cut = '#EXT-X-STREAM-INF:BANDWIDTH=1000,RESOLUTION=1920x1';
        final start = '#EXTM3U\n$line\na.m3u8\n';
        final pad = '#${'x' * (64 * 1024 - start.length - cut.length - 2)}\n';
        final text = '$start$pad${cut}080\nb.m3u8\n';
        expect(text.indexOf('1920x1') + 6, 64 * 1024);
        final server = _Server((_) => _says(text));
        expect((await tested(server)).height, 360);
        expect(server.requests, hasLength(1));
      });
    });

    test('is not remembered, whether it failed or not', () async {
      var up = false;
      final server = _Server(
        (_) => up ? _part('film', type: 'video/mp4') : _says('', status: 404),
      );
      final service = LinkProbeService(Dio()..httpClientAdapter = server);
      Future<LinkTestOutcome> test() async =>
          (await service.test('https://a.test/1', scope: CallScope())).outcome;

      expect(await test(), LinkTestOutcome.refused);
      up = true;
      expect(await test(), LinkTestOutcome.works);
      expect(await test(), LinkTestOutcome.works);
      expect(server.requests, hasLength(3));
    });
  });

  test('a height reads as the source lists label it', () {
    expect(resolutionLabelFor(2160), '4K');
    expect(resolutionLabelFor(1440), '2K');
    expect(resolutionLabelFor(1080), '1080p');
    expect(resolutionLabelFor(288), '288p');
  });
}
