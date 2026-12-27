// What the player reads itself, a playlist and a subtitle file, on servers of
// this Mac: what goes out to them, and what is made of their answers.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart'
    show DohProvider, DohResolver, DohSettings;
import 'package:sky_test/sky_test.dart' show TestDohServer;
import 'package:skystream/features/player/application/playlist_fetch.dart';
import 'package:skystream/features/player/application/side_car_fetch.dart';
import 'package:skystream/features/player/data/source_reader.dart';
import 'package:skystream/features/player/domain/written_uri.dart';

import '../proxy/raw_origin.dart';

const _playlist = '#EXTM3U\n#EXT-X-TARGETDURATION:4\n#EXTINF:4,\n1.ts\n';
const _subtitle = 'WEBVTT\n\n00:01.000 --> 00:02.000\nHello\n';

void main() {
  late DohResolver names;
  late SourceReader reader;

  /// By host, what its site's bot check has earned.
  late Map<String, ({String cookie, String agent})> cleared;

  setUp(() {
    names = DohResolver();
    cleared = {};
    reader = SourceReader(
      names: () => names,
      clearance: (to, headers) => switch (cleared['${to.host}:${to.port}']) {
        null => headers,
        (:final cookie, :final agent) => {
          'User-Agent': agent,
          ...headers,
          'Cookie': [?headers['Cookie'], cookie].join('; '),
        },
      },
    );
    addTearDown(() {
      reader.close();
      names.close();
    });
  });

  Future<RawOrigin> serve(
    FutureOr<void> Function(RawRequest request) handler,
  ) async {
    final origin = await RawOrigin.start(handler);
    addTearDown(origin.close);
    return origin;
  }

  void answer(RawRequest request, String body) => request.answer([
    'HTTP/1.1 200 OK',
    'Content-Length: ${utf8.encode(body).length}',
  ], body);

  void redirect(
    RawRequest request,
    String to, [
    List<String> more = const [],
  ]) => request.answer([
    'HTTP/1.1 302 Found',
    'Location: $to',
    ...more,
    'Content-Length: 0',
  ]);

  Future<String?> playlist(
    String url, [
    Map<String, String> headers = const {},
  ]) => fetchPlaylistText(reader, parseAsWritten(url)!, headers);

  Future<String?> subtitle(
    String url, [
    Map<String, String> headers = const {},
  ]) async {
    final bytes = await fetchSideCar(reader, parseAsWritten(url)!, headers);
    return bytes == null ? null : utf8.decode(bytes);
  }

  // Each of the two readers, with a file it takes.
  for (final (name, read, file) in [
    ('a playlist', playlist, _playlist),
    ('a subtitle file', subtitle, _subtitle),
  ]) {
    group('$name:', () {
      test('its address goes out as the site wrote it', () async {
        final origin = await serve((request) => answer(request, file));
        expect(await read(origin.url('/a%2fb/%7eme?acl=%2f*&t=%7E')), file);
        expect(origin.seen.single.target, '/a%2fb/%7eme?acl=%2f*&t=%7E');
      });

      test('a redirect to another server keeps the cookie and leaves the '
          'sign-in at home', () async {
        final cdn = await serve((request) => answer(request, file));
        final origin = await serve(
          (request) => redirect(request, cdn.url('/f?acl=%2f*')),
        );
        expect(
          await read(origin.url('/f'), {
            'Authorization': 'Bearer home',
            'Cookie': 'seen=1',
            'Referer': 'https://site.test/',
          }),
          file,
        );
        expect(origin.seen.single.named('authorization'), hasLength(1));
        final there = cdn.seen.single;
        expect(there.target, '/f?acl=%2f*');
        expect(there.named('cookie'), ['Cookie: seen=1']);
        expect(there.named('referer'), hasLength(1));
        expect(there.named('authorization'), isEmpty);
      });

      test('a host that only the DNS service knows is found', () async {
        final service = await TestDohServer.start(
          zone: {'media.test': '127.0.0.1'},
        );
        addTearDown(service.close);
        final origin = await serve((request) => answer(request, file));
        names.apply(
          DohSettings(
            enabled: true,
            provider: DohProvider.custom,
            customUrl: '${service.endpoint}',
          ),
        );
        expect(await read('http://media.test:${origin.port}/f'), file);
        expect(origin.seen, hasLength(1));
      });

      test('an error page is none', () async {
        final origin = await serve(
          (request) => request.answer([
            'HTTP/1.1 404 Not Found',
            'Content-Length: ${file.length}',
          ], file),
        );
        expect(await read(origin.url('/f')), isNull);
      });

      test('one that breaks off is none', () async {
        final origin = await serve((request) {
          request
            ..answer(['HTTP/1.1 200 OK', 'Content-Length: 9999'], file)
            ..hangUp();
        });
        expect(await read(origin.url('/f')), isNull);
      });

      test('one that runs on for ever is hung up', () async {
        final origin = await serve((request) {
          request.answer(['HTTP/1.1 200 OK'], file);
          return request.drip(List.filled(2 << 20, 0x20));
        });
        expect(await read(origin.url('/f')), isNull);
        await origin.seen.single.gone;
      });
    });
  }

  test('a film at the address of a playlist is hung up', () async {
    final origin = await serve((request) {
      request.answer(['HTTP/1.1 200 OK', 'Content-Length: 900000000']);
      return request.drip(List.filled(64, 0));
    });
    expect(await playlist(origin.url('/f')), isNull);
    await origin.seen.single.gone;
  });

  test('a packed one is asked for, and unpacked', () async {
    final packed = gzip.encode(utf8.encode(_playlist));
    final origin = await serve(
      (request) => request
        ..answer([
          'HTTP/1.1 200 OK',
          'Content-Encoding: gzip',
          'Content-Length: ${packed.length}',
        ])
        ..send(packed),
    );
    // A source's own word on it could bring one that nobody here unpacks.
    expect(
      await playlist(origin.url('/f'), {'accept-encoding': 'br'}),
      _playlist,
    );
    expect(origin.seen.single.named('accept-encoding'), [
      'Accept-Encoding: gzip',
    ]);
  });

  test(
    "another server gets its own site's clearance, with its agent",
    () async {
      final cdn = await serve((request) => answer(request, _playlist));
      final origin = await serve((request) => redirect(request, cdn.url('/f')));
      cleared['127.0.0.1:${cdn.port}'] = (cookie: 'pass=cdn', agent: 'Browser');
      await playlist(origin.url('/f'), {
        'User-Agent': 'Plugin',
        'Cookie': 'a=1',
      });
      expect(origin.seen.single.named('user-agent'), ['User-Agent: Plugin']);
      expect(origin.seen.single.named('cookie'), ['Cookie: a=1']);
      expect(cdn.seen.single.named('user-agent'), ['User-Agent: Browser']);
      expect(cdn.seen.single.named('cookie'), ['Cookie: a=1; pass=cdn']);
    },
  );

  test("the asked address keeps the agent that the engine has there", () async {
    final origin = await serve((request) => answer(request, _playlist));
    cleared['127.0.0.1:${origin.port}'] = (cookie: 'pass=1', agent: 'Browser');
    await playlist(origin.url('/f'), {'User-Agent': 'Plugin'});
    expect(origin.seen.single.named('user-agent'), ['User-Agent: Plugin']);
    expect(origin.seen.single.named('cookie'), ['Cookie: pass=1']);
  });

  test('a cookie that a redirect sets comes back', () async {
    final origin = await serve(
      (request) => request.named('cookie').isEmpty
          ? redirect(request, '/f', ['Set-Cookie: seen=1; Path=/'])
          : answer(request, _playlist),
    );
    expect(await playlist(origin.url('/f')), _playlist);
  });

  test('a change of the DNS holds from the next request', () async {
    // The second blocks the host, and then nobody else is asked for it.
    Future<DohSettings> serviceWith(String address) async {
      final service = await TestDohServer.start(zone: {'media.test': address});
      addTearDown(service.close);
      return DohSettings(
        enabled: true,
        provider: DohProvider.custom,
        customUrl: '${service.endpoint}',
      );
    }

    final origin = await serve((request) => answer(request, _playlist));
    final url = 'http://media.test:${origin.port}/f';
    names.apply(await serviceWith('127.0.0.1'));
    expect(await playlist(url), _playlist);
    expect(await playlist(url), _playlist);
    expect(origin.connections, 1, reason: 'one client keeps its connection');
    names.apply(await serviceWith('0.0.0.0'));
    expect(await playlist(url), isNull);
    expect(origin.seen, hasLength(2));
  });

  test(
    'silence ends the wait for an answer, and for the rest of one',
    () async {
      const patience = Duration(milliseconds: 300);
      final silent = await serve((_) {});
      expect(
        await reader.open(
          Uri.parse(silent.url('/f')),
          const {},
          patience: patience,
        ),
        isNull,
      );
      final stuck = await serve(
        (request) => request.answer([
          'HTTP/1.1 200 OK',
          'Content-Length: 9999',
        ], _playlist),
      );
      final body = await reader.open(
        Uri.parse(stuck.url('/f')),
        const {},
        patience: patience,
      );
      await expectLater(body!.drain<void>(), throwsA(isA<TimeoutException>()));
    },
  );

  for (final (what, head) in const [
    ('with a length', ['Content-Length: 9999']),
    ('without one', <String>[]),
  ]) {
    test('it is one reader until the last player closes, which ends what it '
        'reads, a body $what', () async {
      final origin = await serve((request) {
        request.answer(['HTTP/1.1 200 OK', ...head], _playlist);
      });
      final container = ProviderContainer(
        overrides: [
          sourceReaderProvider.overrideWith((ref) {
            ref.onDispose(reader.close);
            return reader;
          }),
        ],
      );
      addTearDown(container.dispose);
      final first = container.listen(sourceReaderProvider, (_, _) {});
      final second = container.listen(sourceReaderProvider, (_, _) {});
      final reading = container.read(playlistTextProvider)(
        Uri.parse(origin.url('/f')),
        const {},
      );
      first.close();
      await container.pump();
      while (origin.seen.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      var gone = false;
      unawaited(origin.seen.single.gone.then((_) => gone = true));
      await container.pump();
      expect(gone, isFalse);
      second.close();
      expect(await reading, isNull);
      await origin.seen.single.gone;
      expect(await playlist(origin.url('/f')), isNull, reason: 'it is closed');
      expect(origin.seen, hasLength(1));
    });
  }
}
