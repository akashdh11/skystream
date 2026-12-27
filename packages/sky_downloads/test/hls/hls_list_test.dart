// Plan 5D, 5D-2: lists as sites write them.
import 'package:sky_downloads/src/hls/hls_list.dart';
import 'package:test/test.dart';

final _base = Uri.parse('https://cdn.example/films/7/list.m3u8?token=sesame');

HlsMedia _parts(String text) => readHls(text, _base) as HlsMedia;
HlsMaster _sizes(String text) => readHls(text, _base) as HlsMaster;
Matcher _throws(HlsFault fault) => throwsA(fault);

void main() {
  group('a film in parts', () {
    test('has them in their order, with their time', () {
      final film = _parts('''
#EXTM3U
#EXT-X-VERSION:3
#EXT-X-TARGETDURATION:6
#EXT-X-MEDIA-SEQUENCE:0
#EXTINF:5.005,
a.ts
#EXTINF:6
/b.ts?x=1
#EXTINF: 0.4 ,The end
http://other.example/c.ts
#EXT-X-ENDLIST
''');
      expect(film.parts.map((part) => '${part.address}'), [
        'https://cdn.example/films/7/a.ts',
        'https://cdn.example/b.ts?x=1',
        'http://other.example/c.ts',
      ]);
      expect(film.length, const Duration(milliseconds: 11405));
      expect(film.isWhole, isTrue);
      expect(film.isKeyFramesOnly, isFalse);
      expect(
        film.parts.every(
          (part) =>
              part.range == null &&
              part.lock == null &&
              part.head == null &&
              !part.isAfterBreak,
        ),
        isTrue,
      );
    });

    test('is read whatever its lines end with, and without its first line', () {
      const text = '#EXTM3U\n#EXTINF:5,\na.ts\n\n  #EXTINF:5,\n b.ts \n';
      for (final written in [
        text,
        text.replaceAll('\n', '\r\n'),
        text.replaceAll('\n', '\r'),
        '\u{feff}$text',
        '\n\n$text',
        text.replaceFirst('#EXTM3U\n', ''),
        text.trimRight(),
      ]) {
        expect(_parts(written).parts, hasLength(2), reason: written);
      }
    });

    test('goes on for ever unless it says that it ends', () {
      const part = '#EXTINF:5,\na.ts\n';
      expect(_parts('#EXTM3U\n$part').isWhole, isFalse);
      expect(
        _parts('#EXTM3U\n#EXT-X-PLAYLIST-TYPE:EVENT\n$part').isWhole,
        isFalse,
      );
      expect(
        _parts('#EXTM3U\n#EXT-X-PLAYLIST-TYPE: vod\n$part').isWhole,
        isTrue,
      );
      // The last line may stand anywhere, and what follows it counts.
      final early = _parts('#EXTM3U\n$part#EXT-X-ENDLIST\n$part');
      expect(early.isWhole, isTrue);
      expect(early.parts, hasLength(2));
    });

    test('says where a break is, but not in front of the first part', () {
      final film = _parts('''
#EXTM3U
#EXT-X-DISCONTINUITY
#EXTINF:5,
a.ts
#EXTINF:5,
b.ts
#EXT-X-DISCONTINUITY
#EXTINF:5,
c.ts
#EXTINF:5,
d.ts
''');
      expect(film.parts.map((part) => part.isAfterBreak), [
        false,
        false,
        true,
        false,
      ]);
    });

    test('leaves out a part that the site says is missing, and keeps its '
        'time', () {
      final film = _parts('''
#EXTM3U
#EXT-X-MEDIA-SEQUENCE:7
#EXT-X-KEY:METHOD=AES-128,URI="key"
#EXTINF:5,
a.ts
#EXT-X-GAP
#EXTINF:5,
b.ts
#EXTINF:5,
c.ts
''');
      expect(film.parts, hasLength(2));
      expect([for (final part in film.parts) part.gap.inSeconds], [0, 5]);
      expect((film.length.inSeconds, film.reach.inSeconds), (10, 15));
      // The clock goes on over what is missing.
      expect(film.parts.last.isAfterBreak, isFalse);
      expect(film.parts.last.lock!.start!.last, 9);
    });

    test('can lie in one file, stretch after stretch', () {
      final film = _parts('''
#EXTM3U
#EXTINF:5,
#EXT-X-BYTERANGE:1000@200
film.mp4
#EXT-X-BYTERANGE:500
#EXTINF:5,
film.mp4
#EXTINF:5,
#EXT-X-BYTERANGE:"70"
other.mp4
#EXTINF:5,
whole.mp4
''');
      expect(film.parts.map((part) => part.range), [
        (from: 200, length: 1000),
        (from: 1200, length: 500),
        (from: 0, length: 70),
        null,
      ]);
      expect(film.parts.every((part) => part.time.inSeconds == 5), isTrue);
    });

    test('with a wrong time still has the part', () {
      final film = _parts('''
#EXTM3U
#EXTINF:-1,
a.ts
#EXTINF:NaN,
b.ts
#EXTINF:1e300,
c.ts
d.ts
#EXTINF:99999.0,
e.ts
''');
      expect(film.parts, hasLength(5));
      expect(film.length, const Duration(seconds: 99999));
    });

    test('of pictures for a seek bar alone is said to be that', () {
      final film = _parts('#EXTM3U\n#EXT-X-I-FRAMES-ONLY\n#EXTINF:5,\na.ts');
      expect(film.isKeyFramesOnly, isTrue);
    });
  });

  group('the header of an mp4', () {
    test('counts for all parts until the next one', () {
      final film = _parts('''
#EXTM3U
#EXT-X-MAP:URI="init.mp4",BYTERANGE="600@0"
#EXTINF:5,
a.m4s
#EXTINF:5,
b.m4s
#EXT-X-DISCONTINUITY
#EXT-X-MAP:URI="more/init.mp4"
#EXTINF:5,
c.m4s
''');
      final [a, b, c] = film.parts;
      expect('${a.head!.address}', 'https://cdn.example/films/7/init.mp4');
      expect(a.head!.range, (from: 0, length: 600));
      expect(b.head, a.head);
      expect(c.head, isNot(a.head));
      expect(c.head!.range, isNull);
    });

    test('is locked with what stood in front of it', () {
      final film = _parts('''
#EXTM3U
#EXT-X-MEDIA-SEQUENCE:3
#EXT-X-MAP:URI="open.mp4"
#EXT-X-KEY:METHOD=AES-128,URI="key",IV=0x0A
#EXTINF:5,
a.m4s
#EXT-X-MAP:URI="locked.mp4"
#EXTINF:5,
b.m4s
''');
      final [a, b] = film.parts;
      expect(a.head!.lock, isNull);
      expect(a.lock!.start!.last, 10);
      expect(b.head!.lock, a.lock);
    });

    test('that is locked without a start has the number of the first part '
        'behind it, and is the same for all of them', () {
      final film = _parts('''
#EXTM3U
#EXT-X-MEDIA-SEQUENCE:3
#EXT-X-KEY:METHOD=AES-128,URI="key"
#EXT-X-MAP:URI="head.mp4"
#EXTINF:5,
a.m4s
#EXTINF:5,
b.m4s
#EXT-X-MAP:URI="head.mp4"
#EXTINF:5,
c.m4s
''');
      final [a, b, c] = film.parts;
      expect(a.head!.lock!.start!.last, 3);
      expect(identical(b.head, a.head), isTrue);
      expect(b.lock!.start!.last, 4);
      expect(c.head!.lock!.start!.last, 5);
    });

    test('without an address is no header', () {
      expect(
        () => _parts('#EXTM3U\n#EXT-X-MAP:BYTERANGE="6"\n#EXTINF:5,\na.m4s'),
        _throws(HlsFault.broken),
      );
    });
  });

  group('a lock', () {
    test('changes, ends, and has the number of the part for its start when '
        'none is given', () {
      final film = _parts('''
#EXTM3U
#EXT-X-MEDIA-SEQUENCE:258
#EXT-X-KEY:METHOD=AES-128,URI="k1?a=1,2",KEYFORMAT="identity"
#EXTINF:5,
a.ts
#EXTINF:5,
b.ts
#EXT-X-KEY: METHOD=AES-128, URI="k2", IV=0X000102030405060708090a0b0c0d0e0f
#EXTINF:5,
c.ts
#EXT-X-KEY:METHOD=NONE
#EXTINF:5,
d.ts
''');
      final [a, b, c, d] = film.parts;
      expect('${a.lock!.key}', 'https://cdn.example/films/7/k1?a=1,2');
      expect(a.lock!.start, [...List.filled(14, 0), 1, 2]);
      expect(b.lock!.start, [...List.filled(14, 0), 1, 3]);
      expect('${c.lock!.key}', 'https://cdn.example/films/7/k2');
      expect(c.lock!.start, List.generate(16, (i) => i));
      expect(d.lock, isNull);
    });

    test('can carry its key itself', () {
      final film = _parts('''
#EXTM3U
#EXT-X-KEY:METHOD=AES-128,URI="data:text/plain;base64,AAECAwQFBgcICQoLDA0ODw=="
#EXTINF:5,
a.ts
''');
      expect(
        film.parts.single.lock!.key!.data!.contentAsBytes(),
        hasLength(16),
      );
    });

    test('that only a shop can open is protected, and so is one that nobody '
        'knows', () {
      for (final lock in [
        'METHOD=SAMPLE-AES,URI="skd://film",KEYFORMAT="com.apple.streamingkeydelivery"',
        'METHOD=SAMPLE-AES-CTR,URI="data:text/plain;base64,AAAA",KEYFORMAT="urn:uuid:edef8ba9-79d6-4ace-a3c8-27dcd51d21ed"',
        'METHOD=SAMPLE-AES,URI="key"',
        'METHOD=AES-256,URI="key"',
        'METHOD=AES-128',
        'URI="key"',
      ]) {
        final film = _parts('#EXTM3U\n#EXT-X-KEY:$lock\n#EXTINF:5,\na.ts');
        expect(film.parts.single.lock!.isOpenable, isFalse, reason: lock);
      }
    });

    test('is read however it is written', () {
      for (final written in [
        'METHOD=AES-128,URI="key"',
        ' method = aes-128 , uri = "key" ,',
        'NOTHING,METHOD=AES-128,URI=key',
        'METHOD="AES-128",URI="key"x,IV=0x1',
        'IV=,METHOD=AES-128,URI="key',
      ]) {
        final film = _parts('#EXTM3U\n#EXT-X-KEY:$written\n#EXTINF:5,\na.ts');
        expect(
          '${film.parts.single.lock!.key}',
          endsWith('/films/7/key'),
          reason: written,
        );
      }
    });

    test('that is offered in two ways is opened in the plain one', () {
      final film = _parts('''
#EXTM3U
#EXT-X-KEY:METHOD=AES-128,URI="skd://film",KEYFORMAT="com.example.shop"
#EXT-X-KEY:METHOD=AES-128,URI="key"
#EXTINF:5,
a.ts
''');
      expect('${film.parts.single.lock!.key}', endsWith('/key'));
    });
  });

  group('a list of sizes', () {
    test('has each with what the list says of it', () {
      final film = _sizes('''
#EXTM3U
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="snd",NAME="Hindi, 5.1",LANGUAGE="hi",DEFAULT=YES,URI="hi.m3u8"
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="snd",NAME="English",LANGUAGE="en",AUTOSELECT=YES
#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="sub",NAME="English",LANGUAGE="en",FORCED=YES,URI="en.m3u8"
#EXT-X-MEDIA:TYPE=CLOSED-CAPTIONS,GROUP-ID="cc",NAME="CC",INSTREAM-ID="CC1"
#EXT-X-STREAM-INF:PROGRAM-ID=1,BANDWIDTH=2500000,RESOLUTION=1280x720,CODECS="avc1.64001f,mp4a.40.2",AUDIO="snd",SUBTITLES="sub"
# somebody's note
720/list.m3u8
#EXT-X-I-FRAME-STREAM-INF:BANDWIDTH=1,URI="frames.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=90000,CODECS="mp4a.40.2"
sound.m3u8
#EXT-X-STREAM-INF:
plain.m3u8
''');
      final [hd, soundOnly, plain] = film.pictures;
      expect('${hd.address}', 'https://cdn.example/films/7/720/list.m3u8');
      expect((hd.width, hd.height, hd.bandwidth), (1280, 720, 2500000));
      expect((hd.sound, hd.subtitles), ('snd', 'sub'));
      expect(hd.codecs, 'avc1.64001f,mp4a.40.2');
      expect(hd.hasPicture, isTrue);
      expect(soundOnly.hasPicture, isFalse);
      expect(plain.hasPicture, isTrue);
      expect((plain.height, plain.bandwidth, plain.codecs), (null, null, null));

      final [hindi, english, words] = film.tracks;
      expect(hindi.name, 'Hindi, 5.1');
      expect((hindi.kind, hindi.language), (HlsTrackKind.sound, 'hi'));
      expect(hindi.isDefault, isTrue);
      expect('${hindi.address}', endsWith('/films/7/hi.m3u8'));
      expect(english.address, isNull);
      expect(words.kind, HlsTrackKind.subtitles);
      expect(words.isForced, isTrue);
    });

    test('says no more bits a second than a film can have', () {
      for (final (said, meant) in [
        ('800000', 800000),
        ('1000000000', 1000000000),
        ('1000000001', null),
        ('99999999999999999', null),
        ('99999999999999999999999', null),
        ('0', null),
        ('-5', null),
        ('fast', null),
      ]) {
        final film = readHls(
          '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=$said,'
          'AVERAGE-BANDWIDTH=$said\na.m3u8',
          Uri.parse('https://cdn.example/main.m3u8'),
        ) as HlsMaster;
        final HlsPicture(:bandwidth, :average) = film.pictures.single;
        expect((bandwidth, average), (meant, meant), reason: said);
      }
    });

    test('says in which sound somebody tells what is seen', () {
      final film = _sizes('''
#EXTM3U
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="snd",NAME="a",URI="a.m3u8",CHARACTERISTICS="public.accessibility.describes-video"
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="snd",NAME="b",URI="b.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=1,AUDIO="snd"
a.m3u8
''');
      expect([for (final it in film.tracks) it.isDescribed], [true, false]);
    });

    test('passes over what leads nowhere, as long as one is left', () {
      final film = _sizes('''
#EXTM3U
#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="sub",NAME="None"
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="snd",NAME="Odd",URI="rtmp://a.example/b"
#EXT-X-MEDIA:TYPE=AUDIO,NAME="No group",URI="a.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=1
ftp://a.example/b
#EXT-X-STREAM-INF:BANDWIDTH=2
b.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=3
''');
      expect(film.pictures.single.bandwidth, 2);
      // Sound without its group is still sound.
      expect(film.tracks.single.name, 'No group');
      expect(
        () => _sizes('#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\nftp://a.b/c'),
        _throws(HlsFault.broken),
      );
    });
  });

  group('what is no list', () {
    test('is said to be none', () {
      for (final text in [
        '',
        '  \n ',
        '<!doctype html>\n#EXTM3U',
        '{"a": 1}',
      ]) {
        expect(() => readHls(text, _base), _throws(HlsFault.noList));
      }
    });

    test('has nothing in it, or a part that leads nowhere', () {
      for (final text in [
        '#EXTM3U',
        '#EXTM3U\n#EXTINF:5,\n#EXT-X-ENDLIST',
        '#EXTM3U\n#EXTINF:5,\na.ts\n#EXTINF:5,\nfile:///etc/passwd',
        '#EXTM3U\n#EXTINF:5,\nhttp://[a.ts',
        '#EXTM3U\n#EXTINF:5,\nhttps:///a.ts',
        '#EXTM3U\n#EXT-X-BYTERANGE:x\n#EXTINF:5,\na.ts',
        '#EXTM3U\n#EXT-X-BYTERANGE:5@-3\n#EXTINF:5,\na.ts',
        '#EXTM3U\n#EXT-X-BYTERANGE:5@9223372036854775807\n#EXTINF:5,\na.ts',
        '#EXTM3U\n#EXT-X-BYTERANGE:9223372036854775807@5\n#EXTINF:5,\na.ts',
        '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="file:///key"\n#EXTINF:5,\na.ts',
      ]) {
        expect(
          () => readHls(text, _base),
          _throws(HlsFault.broken),
          reason: text,
        );
      }
    });

    test('is longer than any film', () {
      String parts(int count) =>
          '#EXTM3U\n${'#EXTINF:5,\na.ts\n' * count}#EXT-X-ENDLIST';
      expect(_parts(parts(hlsPartsMost)).parts, hasLength(hlsPartsMost));
      expect(() => _parts(parts(hlsPartsMost + 1)), _throws(HlsFault.tooLong));
      expect(
        () => readHls('#EXTM3U\n${' ' * hlsBytesMost}', _base),
        _throws(HlsFault.tooLong),
      );
    });

    test('was made to hurt', () {
      const part = '#EXTINF:5,\na.ts\n';
      final watch = Stopwatch()..start();
      // Each of them once took minutes, or gigabytes.
      final longLine = 'a' * (hlsLineMost - 40);
      for (final line in [
        '#EXT-X-KEY:$longLine',
        '#EXT-X-KEY:${'a=,' * 5000}',
      ]) {
        final lines = '$line\n' * (hlsBytesMost ~/ line.length - 1);
        expect(_parts('#EXTM3U\n$lines$part').parts, hasLength(1));
      }
      expect(
        () => _parts('#EXTM3U\n#EXT-X-KEY:${'a' * hlsLineMost}\n$part'),
        _throws(HlsFault.tooLong),
      );
      // One that nobody reads may be as long as it likes.
      expect(
        _parts('#EXTM3U\n#EXT-X-OTHER:${'a' * hlsLineMost}\n$part').parts,
        hasLength(1),
      );
      final locked = _parts(
        '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="${'k' * 9000}"\n'
        '${part * hlsPartsMost}',
      ).parts;
      expect(identical(locked.first.lock!.key, locked.last.lock!.key), isTrue);
      final ways = [
        for (var i = 0; i < 40; i++)
          '#EXT-X-KEY:METHOD=AES-128,URI="k",KEYFORMAT="way $i"',
      ];
      expect(
        () => _parts('#EXTM3U\n${ways.join('\n')}\n$part'),
        _throws(HlsFault.tooLong),
      );
      expect(
        () => readHls(
          '#EXTM3U\n${part * hlsPartsMost}',
          _base.resolve('/${'a' * 8000}/list.m3u8'),
        ),
        _throws(HlsFault.tooLong),
      );
      // An address without a path of its own takes over the list's file name.
      expect(
        () => readHls(
          '#EXTM3U\n${'#EXTINF:5,\n?1\n' * hlsPartsMost}',
          _base.resolve('/${'a' * 8000}'),
        ),
        _throws(HlsFault.tooLong),
      );
      // One that is only a mark takes over its query too.
      final marks = [
        for (var i = 0; i < hlsPartsMost; i++)
          '#EXT-X-KEY:METHOD=AES-128,URI="#$i"\n$part',
      ];
      expect(
        () => readHls(
          '#EXTM3U\n${marks.join()}',
          _base.resolve('/a.m3u8?${'q' * 8000}'),
        ),
        _throws(HlsFault.broken),
      );
      expect(
        () => _sizes(
          '#EXTM3U\n'
          '${'#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="b"\n' * 9000}'
          '#EXT-X-STREAM-INF:BANDWIDTH=1\na.m3u8\n',
        ),
        _throws(HlsFault.tooLong),
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 20)));
    });

    test('has names that would have to be put into its addresses', () {
      expect(
        () => _parts(
          '#EXTM3U\n#EXT-X-DEFINE:NAME="host",VALUE="a.example"\n'
          '#EXTINF:5,\nhttps://{\$host}/a.ts',
        ),
        _throws(HlsFault.broken),
      );
    });
  });

  test('no text shows an address', () {
    final film = _parts('''
#EXTM3U
#EXT-X-MAP:URI="sesame.mp4"
#EXT-X-KEY:METHOD=AES-128,URI="sesame"
#EXTINF:5,
sesame.ts
''');
    final sizes = _sizes('''
#EXTM3U
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="sesame",NAME="sesame",URI="sesame"
#EXT-X-STREAM-INF:BANDWIDTH=1
sesame.m3u8
''');
    final part = film.parts.single;
    for (final it in [
      film,
      part,
      part.head,
      part.lock,
      sizes,
      sizes.pictures.single,
      sizes.tracks.single,
      HlsFault.broken,
    ]) {
      expect('$it', isNot(contains('sesame')));
    }
  });
}
