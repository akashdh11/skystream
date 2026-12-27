// From a link through its lists to a stream's parts (plan 5D, R1 to R6).
import 'dart:io';

import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

const _type = 'application/vnd.apple.mpegurl';

/// A list of lists with two pictures and sound in three languages.
const _main = '''
#EXTM3U
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="Hindi",LANGUAGE="hi",DEFAULT=YES,URI="hi.m3u8"
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="English",LANGUAGE="en",URI="en.m3u8"
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="Tamil",LANGUAGE="ta",URI="ta.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=900000,AVERAGE-BANDWIDTH=700000,RESOLUTION=1920x1080,AUDIO="a"
high.m3u8?t=1
#EXT-X-STREAM-INF:BANDWIDTH=300000,RESOLUTION=1280x720,AUDIO="a"
low.m3u8
''';

String _media(String name, {int count = 3}) => [
  '#EXTM3U',
  for (var k = 0; k < count; k++) ...['#EXTINF:4,', '$name$k.ts'],
  '#EXT-X-ENDLIST',
].join('\n');

void main() {
  late FilmServer server;
  late Asker asker;

  setUp(() async {
    server = await FilmServer.start();
    asker = Asker(HttpClient()..autoUncompress = false);
    server.at('/main.m3u8', [const SendText(_main, type: _type)]);
    for (final name in ['high', 'low', 'hi', 'en', 'ta']) {
      server.at('/$name.m3u8', [SendText(_media(name), type: _type)]);
    }
  });
  tearDown(() async {
    asker.close();
    await server.close();
  });

  Future<StreamLook> look({
    StreamWish wish = const StreamWish(),
    SiteRules? rules,
    String? text,
    StopSign? stop,
    bool inCompany = false,
  }) => StreamLists(asker).look(
    SiteLink(
      '${server.address('/main.m3u8')}',
      site: '127.0.0.1',
      rules: rules,
    ),
    wish,
    mark: 'a mark',
    text: text,
    stop: stop,
    inCompany: inCompany,
  );

  Future<StreamParts> found({
    StreamWish wish = const StreamWish(),
    SiteRules? rules,
    String? text,
  }) async {
    final it = await look(wish: wish, rules: rules, text: text);
    expect(it, isA<StreamFound>());
    return (it as StreamFound).parts;
  }

  List<String> asked() => [for (final it in server.requests) it.path]..sort();

  test(
    'picture and sound are chosen by the wish, and their lists read',
    () async {
      final parts = await found(
        wish: const StreamWish(atMost: 720, languages: ['ta', 'en']),
      );
      expect(asked(), ['/hi.m3u8', '/low.m3u8', '/main.m3u8', '/ta.m3u8']);
      expect(parts.link, 'a mark');
      expect(parts.picture.parts, hasLength(3));
      expect(parts.picture.parts.last.address, server.address('/low2.ts'));
      expect([for (final it in parts.sounds) it.language], ['tam', 'hin']);
      expect(parts.bandwidth, 300000);
      expect(parts.isMp4, isFalse);
    },
  );

  test("a size that this device can't show isn't asked for", () async {
    server.at('/main.m3u8', [
      SendText(
        _main.replaceFirst('1920x1080,', '1920x1080,CODECS="hvc1.2.4.L120",'),
        type: _type,
      ),
    ]);
    await found(wish: const StreamWish(showsAtMost: {'hvc1': 720}));
    expect(asked(), contains('/low.m3u8'));
    expect(asked(), isNot(contains('/high.m3u8')));
  });

  group('with room for so many bytes', () {
    // Twelve seconds: 1,050,000 bytes of the high one, 450,000 of the low one.
    test('the best picture that fits is taken', () async {
      final parts = await found(wish: const StreamWish(room: 1050000));
      expect(parts.picture.parts.first.address, server.address('/high0.ts'));
      expect(asked().where((it) => it == '/high.m3u8'), hasLength(1));
    });

    test('the next lower one is, when the best does not fit', () async {
      final parts = await found(
        wish: const StreamWish(room: 1049999, languages: ['ta']),
      );
      expect(parts.picture.parts.first.address, server.address('/low0.ts'));
      expect(parts.bandwidth, 300000);
      expect([for (final it in parts.sounds) it.language], ['tam', 'hin']);
      expect(asked(), [
        '/hi.m3u8',
        '/high.m3u8',
        '/low.m3u8',
        '/main.m3u8',
        '/ta.m3u8',
      ], reason: 'the sounds are those of both, and asked for once');
    });

    test('the smallest is, when none fits: whoever asked says that there is '
        'no room', () async {
      final parts = await found(wish: const StreamWish(room: 0));
      expect(parts.bandwidth, 300000);
    });

    test('the height that the link names stays', () async {
      final parts = await found(wish: const StreamWish(named: 1080, room: 0));
      expect(parts.bandwidth, 700000);
    });

    test('one that says nothing of its size is taken as it is', () async {
      server.at('/main.m3u8', [
        const SendText(
          '#EXTM3U\n'
          '#EXT-X-STREAM-INF:RESOLUTION=1920x1080\nhigh.m3u8\n'
          '#EXT-X-STREAM-INF:RESOLUTION=1280x720\nlow.m3u8\n',
          type: _type,
        ),
      ]);
      var parts = await found(wish: const StreamWish(room: 0));
      expect(parts.picture.parts.first.address, server.address('/high0.ts'));
      server.at('/main.m3u8', [SendText(_media('p'), type: _type)]);
      parts = await found(wish: const StreamWish(room: 0));
      expect(parts.picture.parts, hasLength(3));
    });

    test('a smaller one that is gone is not hidden behind the larger '
        'one', () async {
      server.at('/low.m3u8', const [SendStatus(404)]);
      final it = await look(wish: const StreamWish(room: 0));
      expect(it, isA<StreamNotRead>());
    });
  });

  test('the average says more of the size than the most', () async {
    expect((await found()).bandwidth, 700000);
  });

  test('without the rules of an extension no address takes over a query; with '
      'them those of its hosts do', () async {
    expect((await found()).picture.parts.first.address.hasQuery, isFalse);
    final parts = await found(rules: const SiteRules());
    expect(parts.picture.parts.first.address.query, 't=1');
  });

  test('a list of parts is a stream by itself', () async {
    server.at('/main.m3u8', [SendText(_media('p'), type: _type)]);
    final parts = await found();
    expect(parts.sounds, isEmpty);
    expect(parts.bandwidth, isNull);
  });

  test(
    'the names in a list count from the address that has answered',
    () async {
      server
        ..at('/main.m3u8', [
          SendElsewhere('${server.address('/deep/down/main.m3u8')}'),
        ])
        ..at('/deep/down/main.m3u8', [SendText(_media('p'), type: _type)]);
      final parts = await found();
      expect(
        parts.picture.parts.first.address,
        server.address('/deep/down/p0.ts'),
      );
    },
  );

  test('a list that an extension has written is asked of nobody', () async {
    final parts = await found(text: _media('http://films.example/p'));
    expect(server.requests, isEmpty);
    expect(parts.picture.parts.first.address.host, 'films.example');
  });

  test('one part that is a whole film is that film, but not a stretch of one, '
      'a locked one, or one with sound beside it', () async {
    Future<StreamLook> of(String list) {
      server.at('/main.m3u8', [SendText(list, type: _type)]);
      return look();
    }

    final film = await of(_media('film', count: 1));
    expect(film, isA<StreamIsFilm>());
    expect(
      (film as StreamIsFilm).link.address,
      '${server.address('/film0.ts')}',
    );
    for (final more in [
      '#EXT-X-BYTERANGE:1000@0',
      '#EXT-X-KEY:METHOD=AES-128,URI="key"',
      '#EXT-X-MAP:URI="head.mp4"',
    ]) {
      final list = _media(
        'film',
        count: 1,
      ).replaceFirst('#EXTINF', '$more\n#EXTINF');
      expect(await of(list), isA<StreamFound>(), reason: more);
    }
    server.at('/low.m3u8', [SendText(_media('film', count: 1))]);
    expect(await look(wish: const StreamWish(atMost: 720)), isA<StreamFound>());
  });

  test('what can not be saved says why', () async {
    final stream = SmallStream();
    for (final (list, why) in [
      (_media('p').replaceFirst('\n#EXT-X-ENDLIST', ''), HlsRefusal.live),
      (
        _media('p').replaceFirst(
          '#EXTINF',
          '#EXT-X-KEY:METHOD=SAMPLE-AES,URI="skd://a"\n#EXTINF',
        ),
        HlsRefusal.protected,
      ),
      ('<MPD xmlns="urn:mpeg:dash:schema:mpd:2011"></MPD>', null),
      ('#EXTM3U\n', null),
      (stream.main.replaceFirst('picture.m3u8', 'main.m3u8'), null),
    ]) {
      server.at('/main.m3u8', [SendText(list, type: _type)]);
      final it = await look();
      expect(it, isA<StreamRefused>(), reason: list);
      expect((it as StreamRefused).why, why, reason: list);
    }
  });

  test('sound that ends long before the picture is no silent film', () async {
    server
      ..at('/high.m3u8', [SendText(_media('high', count: 40), type: _type)])
      ..at('/hi.m3u8', [SendText(_media('hi', count: 10), type: _type)]);
    expect(await look(), isA<StreamRefused>());
    server.at('/hi.m3u8', [SendText(_media('hi', count: 38), type: _type)]);
    expect(await look(), isA<StreamFound>());
  });

  test('sound that nobody can ask for is no silent film', () async {
    Future<StreamLook> of(String address) {
      server.at('/main.m3u8', [
        SendText(
          _main.replaceAll(RegExp('URI="[a-z]+.m3u8"'), 'URI="$address"'),
          type: _type,
        ),
      ]);
      return look();
    }

    expect(await of('ftp://films.example/a.m3u8'), isA<StreamRefused>());
    expect(asked(), ['/main.m3u8']);
    expect(await of('hi.m3u8'), isA<StreamFound>());
  });

  test('a list that can not be read says what a film would', () async {
    Future<Verdict> verdict(
      List<ServerStep> steps, {
      bool inCompany = false,
    }) async {
      server.at('/high.m3u8', steps);
      return (await look(inCompany: inCompany) as StreamNotRead).verdict;
    }

    expect(await verdict([const SendStatus(410)]), isA<Refused>());
    final beside = await verdict([const SendStatus(403)], inCompany: true);
    expect((beside as Refused).inCompany, isTrue);
    expect(await verdict([SendText.botCheck()]), isA<BotCheck>());
    final busy = await verdict([const SendStatus(503, retryAfter: '9')]);
    expect((busy as TryAgain).after, const Duration(seconds: 9));
    // Over http such a page can be a hotel's.
    final page = await verdict([const SendText.page()]);
    expect((page as TryAgain).why, TryAgainReason.signIn);

    // A film at the link itself is that, and no list.
    server.at('/main.m3u8', [SendFilm(SeedFilm(1, 9000))]);
    expect((await look() as StreamNotRead).verdict, isA<TheFilm>());
  });

  test('a stop ends it at once', () async {
    server.at('/en.m3u8', [const SaysNothing()]);
    server.at('/hi.m3u8', [const SaysNothing()]);
    final stop = StopSign();
    final looking = look(stop: stop);
    while (server.requests.length < 3) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    stop.give();
    expect(await looking, isA<StreamNotRead>());
  });

  test('nothing of it shows an address', () async {
    final parts = await found();
    for (final it in [
      StreamFound(parts),
      parts,
      const SiteRules(mirrors: ['a.b']),
    ]) {
      expect('$it', isNot(contains('127.0.0.1')));
      expect('$it', isNot(contains('a.b')));
    }
  });
}
