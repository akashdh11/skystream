// The subtitle tracks of a stream, each as one file (plan 5D, R5).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

import '../support/aes_lock.dart';

const _list = 'application/vnd.apple.mpegurl';

void main() {
  late FilmServer server;
  late Asker asker;
  final open = <StreamTexts>[];

  setUp(() async {
    server = await FilmServer.start();
    asker = Asker(HttpClient()..autoUncompress = false);
  });
  tearDown(() async {
    for (final texts in open) {
      await texts.leave();
    }
    open.clear();
    asker.close();
    await server.close();
  });

  SiteLink link() =>
      SiteLink('${server.address('/s/main.m3u8')}', site: '127.0.0.1');

  /// The readers of [stream]'s subtitles, and their tracks.
  Future<(StreamTexts, List<HlsTrack>)> of(
    SmallStream stream, {
    bool isServed = false,
    int partsMost = 20,
    int bytesMost = 5 * 1024 * 1024,
  }) async {
    if (!isServed) stream.serve(server);
    final look = await StreamLists(
      asker,
    ).look(link(), const StreamWish(), mark: 'm') as StreamFound;
    final texts = StreamTexts(
      asker,
      link(),
      picture: look.parts.picture,
      limits: const EngineLimits(cutPause: Duration(milliseconds: 5)),
      partsMost: partsMost,
      bytesMost: bytesMost,
    );
    open.add(texts);
    return (texts, look.subtitles);
  }

  String textIn(Fetched<Uint8List> fetched) {
    expect(fetched, isA<Came<Uint8List>>());
    return utf8.decode((fetched as Came<Uint8List>).it);
  }

  /// What [_text] has for the parts [these] of [language].
  String lines(String language, Iterable<int> these) => [
    'WEBVTT\n',
    for (final k in these)
      '\n00:00:0${(k * 0.4 + 0.1).toStringAsFixed(3)} --> '
          '00:00:0${(k * 0.4 + 0.3).toStringAsFixed(3)}\n$language $k\n',
  ].join();

  for (final isMp4 in [false, true]) {
    for (final isLocked in [false, true]) {
      for (final inOneFile in [false, true]) {
        test('each track becomes a file with the times of the film, whatever '
            'its clock says, also after a break ('
            '${isMp4 ? 'mp4' : 'TS'}${isLocked ? ', locked' : ''}'
            '${inOneFile ? ', in one file' : ''})', () async {
          final (texts, tracks) = await of(
            SmallStream(
              isMp4: isMp4,
              lock: isLocked
                  ? aesLock(Uint8List.fromList(List.generate(16, (k) => k)))
                  : null,
              inOneFile: inOneFile,
              clock: 100,
              breaksAt: {2, 5},
              texts: ['en', 'hi'],
            ),
          );
          expect([for (final it in tracks) it.name], ['In en', 'In hi']);
          expect([for (final it in tracks) it.language], ['en', 'hi']);
          final files = await Future.wait([
            for (final it in tracks) texts.read(it.address!),
          ]);
          expect(textIn(files.first), lines('en', Iterable.generate(6)));
          expect(textIn(files.last), lines('hi', Iterable.generate(6)));
          // Three beginnings of the picture, each once for both.
          final asked = server.requests.where((it) {
            final name = it.path.split('/').last;
            return name.startsWith(RegExp(r'p\d|all'));
          });
          expect(asked, hasLength(3));
        });
      }
    }
  }

  test('two things at a time are asked for, however many there are', () async {
    final valve = Valve();
    const stream = 9;
    final it = SmallStream(count: stream, texts: ['en', 'hi']);
    it.serve(server);
    for (final language in it.texts) {
      for (var k = 0; k < stream; k++) {
        server.at('/s/t$k-$language.vtt', [
          sendBytes(utf8.encode(it.text(language, k)), valve: valve.next),
        ]);
      }
    }
    final (texts, tracks) = await of(it, isServed: true);
    final files = [for (final it in tracks) texts.read(it.address!)];
    int asked() =>
        server.requests.where((it) => it.path.endsWith('.vtt')).length;
    while (asked() < 2) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(asked(), 2);
    valve.open();
    for (final file in await Future.wait(files)) {
      expect(file, isA<Came<Uint8List>>());
    }
  });

  test(
    'a track in many parts is only fetched when it is wanted at any length',
    () async {
      final (texts, tracks) = await of(
        SmallStream(texts: ['en']),
        partsMost: 5,
      );
      final address = tracks.single.address!;
      expect(await texts.read(address, anyLength: false), isA<CameTooLarge>());
      expect(server.requests.where((it) => it.path.endsWith('.vtt')), isEmpty);
      expect(await texts.read(address), isA<Came<Uint8List>>());
    },
  );

  test('a part that is gone: the file is missing, or has a hole where that is '
      'allowed and small enough', () async {
    final stream = SmallStream(count: 12, texts: ['en'])..serve(server);
    server.at('/s/t3-en.vtt', [const SendStatus(404)]);
    final (texts, tracks) = await of(stream, isServed: true);
    final address = tracks.single.address!;
    final missing = await texts.read(address);
    expect((missing as NotCame).verdict, isA<Refused>());
    expect(
      textIn(await texts.read(address, canLack: true)),
      isNot(contains('en 3\n')),
    );
    // A page in the place of a second one.
    server.at('/s/t4-en.vtt', [const SendText.page()]);
    expect(await texts.read(address, canLack: true), isA<NotCame>());
  });

  test('a line that is cut is tried again', () async {
    final stream = SmallStream(texts: ['en'])..serve(server);
    server.at('/s/t1-en.vtt', [
      HangsUp(when: Asked.first()),
      SendText(stream.text('en', 1), type: 'text/vtt'),
    ]);
    final (texts, tracks) = await of(stream, isServed: true);
    expect(
      textIn(await texts.read(tracks.single.address!)),
      lines('en', Iterable.generate(6)),
    );
  });

  test('parts in which nobody speaks can be empty', () async {
    final stream = SmallStream(texts: ['en'])..serve(server);
    server
      ..at('/s/t1-en.vtt', [const SendText('', type: 'text/vtt')])
      ..at('/s/t2-en.vtt', [const SendText('WEBVTT\n\n', type: 'text/vtt')]);
    final (texts, tracks) = await of(stream, isServed: true);
    expect(
      textIn(await texts.read(tracks.single.address!)),
      lines('en', [0, 3, 4, 5]),
    );
  });

  test('the clock of a picture that is not there is guessed', () async {
    final stream = SmallStream(clock: 10, texts: ['en'])..serve(server);
    server.at('/s/p0.ts', [const SendStatus(404)]);
    final (texts, tracks) = await of(stream, isServed: true);
    expect(
      textIn(await texts.read(tracks.single.address!)),
      lines('en', Iterable.generate(6)),
    );
  });

  test('a file in the place of a list, and one of another kind in a list of '
      'one, come as they are', () async {
    const file = '1\n00:00:01,000 --> 00:00:02,000\nHello\n';
    final stream = SmallStream(texts: ['en'])..serve(server);
    server
      ..at('/s/text-en.m3u8', [const SendText(file, type: 'text/plain')])
      ..at('/s/one.srt', [const SendText(file, type: 'text/plain')])
      ..at('/s/one.m3u8', [
        const SendText('#EXTM3U\n#EXTINF:9,\none.srt\n', type: _list),
      ]);
    final (texts, tracks) = await of(stream, isServed: true);
    expect(textIn(await texts.read(tracks.single.address!)), file);
    expect(textIn(await texts.read(server.address('/s/one.m3u8'))), file);
  });

  test('parts that are stretches of one file fetch it once', () async {
    final stream = SmallStream(count: 3, texts: ['en'])..serve(server);
    final all = [for (var k = 0; k < 3; k++) stream.text('en', k)];
    var at = 0;
    server
      ..at('/s/all.vtt', [sendBytes(utf8.encode(all.join()), ranges: false)])
      ..at('/s/text-en.m3u8', [
        SendText(
          [
            '#EXTM3U',
            for (final text in all) ...[
              '#EXTINF:0.4,',
              '#EXT-X-BYTERANGE:${text.length}@${(at += text.length) - text.length}',
              'all.vtt',
            ],
            '#EXT-X-ENDLIST',
          ].join('\n'),
          type: _list,
        ),
      ]);
    final (texts, tracks) = await of(stream, isServed: true);
    expect(
      textIn(await texts.read(tracks.single.address!)),
      lines('en', Iterable.generate(3)),
    );
    expect(server.requestsAt('/s/all.vtt'), hasLength(1));
  });

  test('of many files with stretches only the last few are kept', () async {
    final stream = SmallStream(texts: ['en'])..serve(server);
    // Each file has two parts, and the last two go back to the first one.
    const files = [0, 0, 1, 2, 3, 4, 4, 0, 0];
    for (var file = 0; file < 5; file++) {
      server.at('/s/f$file.vtt', [
        sendBytes(utf8.encode('${stream.text('en', 0)}\n' * 2)),
      ]);
    }
    final length = utf8.encode('${stream.text('en', 0)}\n').length;
    server.at('/s/text-en.m3u8', [
      SendText(
        [
          '#EXTM3U',
          for (final (k, file) in files.indexed) ...[
            '#EXTINF:0.4,',
            '#EXT-X-BYTERANGE:$length@${k.isEven ? 0 : length}',
            'f$file.vtt',
          ],
          '#EXT-X-ENDLIST',
        ].join('\n'),
        type: _list,
      ),
    ]);
    final (texts, tracks) = await of(stream, isServed: true);
    expect(await texts.read(tracks.single.address!), isA<Came<Uint8List>>());
    int asked(int file) => server.requestsAt('/s/f$file.vtt').length;
    expect([for (var file = 0; file < 5; file++) asked(file)], [2, 1, 1, 1, 1]);
  });

  test('text in an mp4 is not read, and none of it is asked for', () async {
    final stream = SmallStream(texts: ['en'])..serve(server);
    server.at('/s/text-en.m3u8', [
      SendText(
        stream
            .textList('en')
            .replaceFirst('#EXTINF', '#EXT-X-MAP:URI="t.mp4"\n#EXTINF'),
        type: _list,
      ),
    ]);
    final (texts, tracks) = await of(stream, isServed: true);
    expect(await texts.read(tracks.single.address!), isA<CameDamaged>());
    expect(server.requestsAt('/s/t0-en.vtt'), isEmpty);
  });

  test('what is larger than any subtitle, and a film with nobody in it, are no '
      'file', () async {
    final stream = SmallStream(texts: ['en'])..serve(server);
    final (small, tracks) = await of(stream, isServed: true, bytesMost: 300);
    final address = tracks.single.address!;
    expect(await small.read(address), isA<CameTooLarge>());
    for (var k = 0; k < 6; k++) {
      server.at('/s/t$k-en.vtt', [const SendText('WEBVTT\n', type: 'a/b')]);
    }
    final (texts, _) = await of(stream, isServed: true);
    expect(await texts.read(address), isA<CameDamaged>());
  });

  test('leaving ends it at once', () async {
    final stream = SmallStream(texts: ['en'])..serve(server);
    server.at('/s/t1-en.vtt', [const SaysNothing()]);
    final (texts, tracks) = await of(stream, isServed: true);
    final file = texts.read(tracks.single.address!);
    while (server.requestsAt('/s/t1-en.vtt').isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    await texts.leave();
    expect(await file, isA<NotWanted>());
  });

  test('subtitles that name no picture belong to all, and those of another '
      'one to none', () async {
    Future<List<String>> names(String attribute) async {
      server
        ..at('/s/main.m3u8', [
          SendText('''
#EXTM3U
#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="t",NAME="One",URI="a.m3u8"
#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="u",NAME="Two",URI="b.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=1$attribute
picture.m3u8
''', type: _list),
        ])
        ..at('/s/picture.m3u8', [SendText(SmallStream().list(), type: _list)]);
      final (_, tracks) = await of(SmallStream(), isServed: true);
      return [for (final it in tracks) it.name];
    }

    expect(await names(',SUBTITLES="u"'), ['Two']);
    expect(await names(''), ['One', 'Two']);
  });
}
