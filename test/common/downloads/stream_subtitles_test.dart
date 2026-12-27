// Plan 5D (Task 5D-7; R5): which of a stream's own subtitles are saved. How each
// becomes a file is in sky_downloads, stream_texts_test.dart.
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/side_files.dart';
import 'package:skystream/common/downloads/stream_subtitles.dart';
import 'package:skystream/features/player/domain/track_language.dart'
    show languageNameOf;

import 'support/download_bench.dart' show BenchSites;

const _type = 'application/vnd.apple.mpegurl';

void main() {
  late FilmServer server;
  late Asker asker;
  final sites = BenchSites();

  setUp(() async {
    server = await FilmServer.start();
    asker = Asker(HttpClient()..autoUncompress = false);
  });
  tearDown(() async {
    asker.close();
    await server.close();
  });

  SavedLink link({List<String> listensIn = const []}) => SavedLink.of(
    StreamResult(url: '${server.address('/s/main.m3u8')}', source: 'Server'),
    siteOf: sites.siteOf,
    isStream: true,
    choice: StreamWish(languages: listensIn),
  )!;

  Future<StreamTracks?> open({
    SavedLink? of,
    String app = 'en',
    String? text,
    CancelToken? cancel,
  }) => AppStreamSubtitles(
    asker: asker,
    sites: sites,
    appLanguage: () => app,
    languageName: languageNameOf,
  ).open(of ?? link(), cancel: cancel ?? CancelToken(), text: text);

  /// A list with a track for each of [tracks]: its name, its code and what else
  /// is said of it.
  void offers(List<(String, String?, String)> tracks) =>
      server.at('/s/main.m3u8', [
        SendText(
          [
            '#EXTM3U',
            for (final (k, (name, code, more)) in tracks.indexed)
              '#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="t",NAME="$name",'
                  '${code == null ? '' : 'LANGUAGE="$code",'}'
                  '${more}URI="t$k.m3u8"',
            '#EXT-X-STREAM-INF:BANDWIDTH=1,SUBTITLES="t"',
            'picture.m3u8',
          ].join('\n'),
          type: _type,
        ),
      ]);

  List<String> labels(StreamTracks? tracks) => [
    for (final it in tracks!.wanted) it.label,
  ];

  test("the app's language comes first, then the one they listen in, then "
      'English, by code or name', () async {
    SmallStream().serve(server);
    offers([
      ('Deutsch', 'de', ''),
      ('English', 'eng', ''),
      ('Tamil', null, ''),
      ('Kannada', 'kn', ''),
    ]);
    final tracks = await open(
      of: link(listensIn: ['ta']),
      app: 'kn',
    );
    expect(labels(tracks), ['Kannada', 'Tamil', 'English', 'Deutsch']);
    final first = tracks!.wanted.first;
    expect((first.lang, first.isList), ('kn', true));
    expect(first.url, '${server.address('/s/t3.m3u8')}');
  });

  test('what is only said in another language is left out where the same '
      'language has all of it; 20 at most, and one without a name by its '
      'language', () async {
    SmallStream().serve(server);
    offers([
      ('English forced', 'en', 'FORCED=YES,'),
      ('English', 'en', ''),
      ('Hindi forced', 'hi', 'FORCED=YES,'),
      ('', 'ta', ''),
    ]);
    expect(labels(await open()), ['English', 'Hindi forced', 'ta']);
    offers([for (var k = 0; k < 30; k++) ('G$k', 'de', '')]);
    expect(labels(await open()), hasLength(kMostSubtitles));
  });

  test('each is read as one file; in a language that nobody asked for only '
      'when it is short', () async {
    final stream = SmallStream(count: 25, texts: ['en', 'de'])..serve(server);
    final tracks = (await open())!;
    final [english, german] = tracks.wanted;
    final text = utf8.decode((await tracks.read(english))!);
    expect(text, startsWith('WEBVTT\n\n00:00:00.100 --> 00:00:00.300\nen 0\n'));
    expect(text, contains('en 24'));
    expect(await tracks.read(german), isNull);
    expect(server.requestsAt('/s/t0-de.vtt'), isEmpty);
    await tracks.close();
    expect(stream.count, 25);
  });

  test('the only one, and the one that the list begins with, are read however '
      'long they are', () async {
    SmallStream(count: 25, texts: ['de']).serve(server);
    var tracks = (await open())!;
    expect(await tracks.read(tracks.wanted.single), isNotNull);
    SmallStream(count: 25, texts: ['de', 'fr']).serve(server);
    server.at('/s/main.m3u8', [
      SendText(
        SmallStream(texts: ['de', 'fr']).main
            .replaceFirst('LANGUAGE="de"', 'LANGUAGE="de",DEFAULT=YES'),
        type: _type,
      ),
    ]);
    tracks = (await open())!;
    final [german, french] = tracks.wanted;
    expect(await tracks.read(german), isNotNull);
    expect(await tracks.read(french), isNull);
  });

  test('one from an earlier reading is known by its name when its address has '
      'changed; one that is gone has no file', () async {
    SmallStream(texts: ['en']).serve(server);
    final tracks = (await open())!;
    const old = WantedSubtitle(
      url: 'https://gone.test/old.m3u8',
      label: 'In en',
      lang: 'en',
      isList: true,
    );
    expect(await tracks.read(old), isNotNull);
    expect(
      await tracks.read(
        const WantedSubtitle(url: 'https://gone.test/x', label: 'Other'),
      ),
      isNull,
    );
  });

  test('one that is not there now throws, and says nothing of where', () async {
    SmallStream(texts: ['en']).serve(server);
    server.at('/s/t1-en.vtt', [const SendStatus(404)]);
    final tracks = (await open())!;
    await expectLater(
      tracks.read(tracks.wanted.single),
      throwsA(
        isA<Exception>().having((it) => '$it', 'text', isNot(contains('/s/'))),
      ),
    );
  });

  test(
    'lists that cannot be read, or are no longer wanted, are none',
    () async {
      server.at('/s/main.m3u8', [const SendStatus(404)]);
      expect(await open(), isNull);
      server.at('/s/main.m3u8', [const SaysNothing()]);
      final cancel = CancelToken();
      final opening = open(cancel: cancel);
      while (server.requestsAt('/s/main.m3u8').length < 2) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      cancel.cancel();
      expect(await opening, isNull);
    },
  );

  test('a list that stands nowhere brings its own along', () async {
    final stream = SmallStream(texts: ['en'])..serve(server);
    final text = stream.main
        .replaceAll('picture.m3u8', '${server.address('/s/picture.m3u8')}')
        .replaceAll('text-en', '${server.address('/s/text-en')}');
    server.at('/s/main.m3u8', [const SendStatus(404)]);
    final tracks = (await open(text: text))!;
    expect(await tracks.read(tracks.wanted.single), isNotNull);
  });
}
