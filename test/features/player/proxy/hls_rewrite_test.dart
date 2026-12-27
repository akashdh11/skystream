import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/proxy/hls_rewrite.dart';
import 'package:skystream/features/player/data/proxy/proxy_addresses.dart';
import 'package:skystream/features/player/domain/written_uri.dart';

final _base = Uri.parse('https://cdn.test/live/index.m3u8?tok=1');

/// The start of every address of the session below.
const _prefix = 'http://127.0.0.1:4000/s/T/1';

String? _session(Uri upstream, {required bool segment}) =>
    sessionAddress(port: 4000, token: 'T', sessionId: '1', upstream: upstream);

String? _sessionText(String absolute) => sessionAddressOfText(
  port: 4000,
  token: 'T',
  sessionId: '1',
  absolute: absolute,
);

String _rewrite(String playlist, {Uri? base}) => rewriteHls(
  playlist,
  base: base ?? _base,
  through: _session,
  throughText: _sessionText,
);

String _declined(String playlist) => rewriteHls(
  playlist,
  base: Uri.parse('https://cdn.test/live/index.m3u8'),
  through: (_, {required segment}) => null,
  throughText: (_) => null,
);

void main() {
  test('every address goes through, resolved against the base', () {
    const input =
        '#EXTM3U\n'
        '# made by x\n'
        '#EXT-X-TARGETDURATION:6\n'
        '#EXT-X-KEY:METHOD=AES-128,URI="key.bin",IV=0x01\n'
        '#EXT-X-MAP:URI="init.mp4"\n'
        '#EXTINF:6.0,\n'
        'seg10.ts\n'
        '#EXTINF:6.0,\n'
        '/abs/seg11.ts?x=2\n'
        '#EXTINF:6.0,\n'
        'https://other.test/seg12.ts\n'
        '#EXTINF:6.0,\n'
        'my film/seg 13.ts\n'
        '#EXT-X-KEY:METHOD=SAMPLE-AES,URI="skd://license"\n';
    expect(
      _rewrite(input),
      '#EXTM3U\n'
      '# made by x\n'
      '#EXT-X-TARGETDURATION:6\n'
      '#EXT-X-KEY:METHOD=AES-128,URI="$_prefix/https/cdn.test/443/live/key.bin",IV=0x01\n'
      '#EXT-X-MAP:URI="$_prefix/https/cdn.test/443/live/init.mp4"\n'
      '#EXTINF:6.0,\n'
      '$_prefix/https/cdn.test/443/live/seg10.ts\n'
      '#EXTINF:6.0,\n'
      '$_prefix/https/cdn.test/443/abs/seg11.ts?x=2\n'
      '#EXTINF:6.0,\n'
      '$_prefix/https/other.test/443/seg12.ts\n'
      '#EXTINF:6.0,\n'
      '$_prefix/https/cdn.test/443/live/my%20film/seg%2013.ts\n'
      '#EXT-X-KEY:METHOD=SAMPLE-AES,URI="skd://license"\n',
    );
  });

  test('a master playlist: variants, renditions and I-frame lists', () {
    const input =
        '#EXTM3U\n'
        '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="en",URI="audio/en.m3u8"\n'
        '#EXT-X-I-FRAME-STREAM-INF:BANDWIDTH=100,URI="iframes.m3u8"\n'
        '#EXT-X-STREAM-INF:BANDWIDTH=2000,AUDIO="a"\n'
        'video/hd.m3u8\n';
    final out = _rewrite(input);
    expect(
      out,
      contains('URI="$_prefix/https/cdn.test/443/live/audio/en.m3u8"'),
    );
    expect(
      out,
      contains('URI="$_prefix/https/cdn.test/443/live/iframes.m3u8"'),
    );
    expect(out, contains('\n$_prefix/https/cdn.test/443/live/video/hd.m3u8\n'));
    expect(out, contains('GROUP-ID="a",NAME="en"'));
  });

  test('every other tag that names an address, and one that names two', () {
    const input =
        '#EXTM3U\n'
        '#EXT-X-SESSION-KEY:METHOD=AES-128,URI="https://keys.test/k1?t=9"\n'
        '#EXT-X-PART:DURATION=0.33,URI="part7.1.mp4",INDEPENDENT=YES\n'
        '#EXT-X-PRELOAD-HINT:TYPE=PART,URI="part7.2.mp4"\n'
        '#EXT-X-RENDITION-REPORT:URI="../low/index.m3u8",LAST-MSN=7\n'
        '#EXT-X-MADE-UP:URI="a.bin",OTHER-URI="b.bin",NAME="c"\n';
    expect(
      _rewrite(input),
      '#EXTM3U\n'
      '#EXT-X-SESSION-KEY:METHOD=AES-128,URI="$_prefix/https/keys.test/443/k1?t=9"\n'
      '#EXT-X-PART:DURATION=0.33,URI="$_prefix/https/cdn.test/443/live/part7.1.mp4",INDEPENDENT=YES\n'
      '#EXT-X-PRELOAD-HINT:TYPE=PART,URI="$_prefix/https/cdn.test/443/live/part7.2.mp4"\n'
      '#EXT-X-RENDITION-REPORT:URI="$_prefix/https/cdn.test/443/low/index.m3u8",LAST-MSN=7\n'
      '#EXT-X-MADE-UP:URI="$_prefix/https/cdn.test/443/live/a.bin",'
      'OTHER-URI="$_prefix/https/cdn.test/443/live/b.bin",NAME="c"\n',
    );
  });

  test('line endings and blank lines are kept', () {
    const input = '#EXTM3U\r\n\r\n#EXTINF:6,\r\nseg0.ts\r\n';
    expect(
      _rewrite(input),
      '#EXTM3U\r\n\r\n#EXTINF:6,\r\n$_prefix/https/cdn.test/443/live/seg0.ts\r\n',
    );
    // The last line may have no end of its own.
    expect(
      _rewrite('#EXTINF:6,\r\n \t seg0.ts \t'),
      '#EXTINF:6,\r\n$_prefix/https/cdn.test/443/live/seg0.ts',
    );
    expect(
      _rewrite('#EXTINF:6,\r\nseg0.ts\r'),
      '#EXTINF:6,\r\n$_prefix/https/cdn.test/443/live/seg0.ts\r',
    );
  });

  test('a tag after a byte order mark or an indent is still a tag', () {
    expect(
      _rewrite('\u{FEFF}#EXTM3U\n \t#EXT-X-MAP:URI="init.mp4"\n'),
      '\u{FEFF}#EXTM3U\n'
      ' \t#EXT-X-MAP:URI="$_prefix/https/cdn.test/443/live/init.mp4"\n',
    );
  });

  test('the callback is told which addresses are segment lines', () {
    final kinds = <String, bool>{};
    rewriteHls(
      '#EXTM3U\n#EXT-X-MAP:URI="init.mp4"\n#EXTINF:6,\nseg0.ts\n',
      base: _base,
      through: (absolute, {required segment}) {
        kinds[absolute.pathSegments.last] = segment;
        return null;
      },
    );
    expect(kinds, {'init.mp4': false, 'seg0.ts': true});
  });

  test('what the callback declines, an empty URI and a bad address stay as '
      'written', () {
    const input =
        '#EXTM3U\n#EXT-X-KEY:METHOD=NONE,URI=""\n#EXTINF:6,\nseg0.ts\n'
        '#EXTINF:6,\nhttp://[bad\n';
    expect(_declined(input), input);
    expect(
      _rewrite(input),
      '#EXTM3U\n#EXT-X-KEY:METHOD=NONE,URI=""\n#EXTINF:6,\n'
      '$_prefix/https/cdn.test/443/live/seg0.ts\n#EXTINF:6,\nhttp://[bad\n',
    );
  });

  test('an address the proxy could never ask for stays as written', () {
    for (final address in [
      'data:text/plain;base64,AAAA',
      'rtmp://cdn.test:1935/live',
      'https:seg0.ts',
      'https:///seg0.ts',
      'http://cdn.test:port/seg0.ts',
      'http://cdn.test:0/seg0.ts',
      'http://cdn.test:65536/seg0.ts',
      // Dart reads such a port only when somebody asks for it, and throws
      // then.
      'http://cdn.test:99999999999999999999/seg0.ts',
      ':seg0.ts',
      '12:30.ts',
    ]) {
      final input = '#EXTM3U\n#EXT-X-MAP:URI="$address"\n$address\n';
      expect(_rewrite(input), input, reason: address);
    }
  });

  // A CDN that signs an address's text answers another spelling with 403. The
  // proxy marks such an address with a `~`, and escapes every `%` in it.
  test('an address keeps its escapes as the site wrote them', () {
    const marked = '$_prefix/https~/cdn.test/443';
    expect(
      _rewrite(
        '#EXTM3U\n'
        '#EXT-X-DEFINE:NAME="t",VALUE="exp=9~acl=%2f*"\n'
        '#EXT-X-KEY:METHOD=AES-128,URI="k%2fey.bin?u=%7e"\n'
        '#EXTINF:6,\n'
        'a%2fb/%7ec.ts?d=%2F\n'
        '#EXTINF:6,\n'
        '/seg1.ts?hdnts={\$t}\n',
      ),
      '#EXTM3U\n'
      '#EXT-X-DEFINE:NAME="t",VALUE="exp=9~acl=%2f*"\n'
      '#EXT-X-KEY:METHOD=AES-128,URI="$marked/live/k%25%252fey.bin?u=%25%257e"\n'
      '#EXTINF:6,\n'
      '$marked/live/a%25%252fb/%25%257ec.ts?d=%25%252F\n'
      '#EXTINF:6,\n'
      '$marked/seg1.ts?hdnts=exp=9~acl=%25%252f*\n',
    );
    // Those of the playlist's own address are in every relative one.
    expect(
      _rewrite(
        'seg0.ts',
        base: parseAsWritten('https://cdn.test/acl=%2f*/index.m3u8'),
      ),
      '$marked/acl=%25%252f*/seg0.ts',
    );
  });

  // The draft of RFC 8216bis: 4.3, 4.4.2.3 and 6.3.1.
  group('variables:', () {
    const live = '$_prefix/https/cdn.test/443/live';

    test('what the playlist defines is filled in', () {
      const definitions =
          '#EXTM3U\n'
          '#EXT-X-DEFINE:NAME="tok",VALUE="a/b+c=|"\n'
          '#EXT-X-DEFINE:VALUE="https://cdn2.test/NAME=", NAME="Dir_2-x"\n';
      expect(
        _rewrite(
          '$definitions'
          '#EXT-X-KEY:METHOD=AES-128,URI="{\$Dir_2-x}/k.bin?t={\$tok}",IV=0x01\n'
          '#EXTINF:6,\n'
          '{\$Dir_2-x}/seg0.ts\n'
          '#EXTINF:6,\n'
          'https://other.test/seg1.ts?t={\$tok}&u=1\n'
          '#EXTINF:6,\n'
          ' seg2.ts?t={\$tok}\r\n',
        ),
        '$definitions'
        '#EXT-X-KEY:METHOD=AES-128,URI="$_prefix/https/cdn2.test/443/NAME=/k.bin?t=a/b+c=%7C",IV=0x01\n'
        '#EXTINF:6,\n'
        '$_prefix/https/cdn2.test/443/NAME=/seg0.ts\n'
        '#EXTINF:6,\n'
        '$_prefix/https/other.test/443/seg1.ts?t=a/b+c=%7C&u=1\n'
        '#EXTINF:6,\n'
        '$live/seg2.ts?t=a/b+c=%7C\r\n',
      );
    });

    // The player looks for the parameter in the address that it asked for,
    // which is the proxy's.
    test('a QUERYPARAM comes from the address of the playlist, and goes out '
        'as a VALUE', () {
      expect(
        _rewrite(
          '#EXTM3U\n'
          '#EXT-X-DEFINE:QUERYPARAM="hdnts"\r\n'
          '#EXT-X-STREAM-INF:BANDWIDTH=2000\n'
          'https://cdn2.test/hd.m3u8?hdnts={\$hdnts}\n',
          base: parseAsWritten(
            'https://cdn.test/live/index.m3u8'
            '?x=1&hdnts=exp%3D9~acl%3D%2f*+%2B&hdnts=2',
          ),
        ),
        '#EXTM3U\n'
        '#EXT-X-DEFINE:NAME="hdnts",VALUE="exp=9~acl=/*++"\r\n'
        '#EXT-X-STREAM-INF:BANDWIDTH=2000\n'
        '$_prefix/https/cdn2.test/443/hd.m3u8?hdnts=exp=9~acl=/*++\n',
      );
    });

    // The player would look for it in the proxy's address, which holds the
    // proxy's token. AVPlayer and ExoPlayer refuse an empty VALUE.
    test('a QUERYPARAM that no VALUE can hold goes out as a comment', () {
      for (final (query, value) in [
        ('', r'{$tok}'),
        ('?token=1', r'{$tok}'),
        ('?tok', r'{$tok}'),
        ('?tok=%FF', r'{$tok}'),
        ('?tok=', ''),
        ('?tok=a%22b', 'a%22b'),
        ('?tok=a%0Ab', 'a%0Ab'),
      ]) {
        expect(
          _rewrite(
            '#EXTM3U\n#EXT-X-DEFINE:QUERYPARAM="tok"\n#EXTINF:6,\n'
            'seg0.ts?t={\$tok}\n',
            base: Uri.parse('https://cdn.test/live/index.m3u8$query'),
          ),
          '#EXTM3U\n# EXT-X-DEFINE:QUERYPARAM="tok"\n#EXTINF:6,\n'
          '$live/seg0.ts?t=$value\n',
          reason: query,
        );
      }
    });

    // Each but the last three was read by AVPlayer or by ExoPlayer's parser:
    // `t` is where a plugin's address has the token.
    test('no player finds a QUERYPARAM, however it is written', () {
      for (final line in [
        '#EXT-X-DEFINE:QUERYPARAM="t"',
        '#EXT-X-DEFINE: QUERYPARAM="t"',
        '#EXT-X-DEFINE:QUERYPARAM = "t"',
        '#EXT-X-DEFINE :QUERYPARAM="t"',
        '#EXT-X-DEFINE QUERYPARAM="t"',
        '#EXT-X-DEFINE:QUERYPARAM="a",QUERYPARAM="t"',
        '#EXT-X-DEFINE:QUERYPARAM="t",QUERYPARAM="a"',
        ' \t#EXT-X-DEFINE:QUERYPARAM="t"',
        // ExoPlayer takes these away, `trimLeft` doesn't.
        '\x00#EXT-X-DEFINE:QUERYPARAM="t"',
        ' \x01\x1f #EXT-X-DEFINE:QUERYPARAM="t"',
        '# made by x\r#EXT-X-DEFINE:QUERYPARAM="t"',
        '#EXT-X-DEFINE:NAME="x",VALUE="1",QUERYPARAM="t"',
        '#EXT-X-DEFINE:QUERYPARAM="{\$x}"',
        '#EXT-X-DEFINE:QUERYPARAM=t',
      ]) {
        for (final end in ['\n', '\r\n', '\r']) {
          final input = '#EXTM3U$end$line${end}https://{\$t}.test/{\$a}.ts$end';
          final base = Uri.parse('https://cdn.test/live/index.m3u8?a=1');
          // A plugin's address takes over what it can't proxy as it is written.
          for (final out in [_rewrite(input, base: base), _declined(input)]) {
            for (final got in out.split(RegExp('[\r\n]'))) {
              if (!got.contains('QUERYPARAM')) continue;
              expect(
                got.replaceFirst(RegExp(r'^[\x00-\x20]+'), ''),
                startsWith('# EXT-X-DEFINE'),
                reason: line,
              );
            }
          }
        }
      }
    });

    test('one that only the player knows keeps its place in the address', () {
      for (final (written, expected) in [
        (
          r'https://cdn2.test/seg0.ts?t={$tok}&u=1',
          '$_prefix/https/cdn2.test/443/seg0.ts?t={\$tok}&u=1',
        ),
        (r'seg{$n}.ts?t={$tok}', '$live/seg{\$n}.ts?t={\$tok}'),
        (
          r'../{$Dir_2-x}/seg 0.ts',
          '$_prefix/https/cdn.test/443/{\$Dir_2-x}/seg%200.ts',
        ),
        (r'/{$n}.ts', '$_prefix/https/cdn.test/443/{\$n}.ts'),
        (r'//cdn2.test/{$n}.ts', '$_prefix/https/cdn2.test/443/{\$n}.ts'),
        (r'?part={$n}', '$live/index.m3u8?part={\$n}'),
      ]) {
        final input =
            '#EXTM3U\n#EXT-X-DEFINE:IMPORT="tok"\n'
            '#EXT-X-MAP:URI="$written"\n#EXTINF:6,\n$written\n';
        expect(
          _rewrite(input),
          input.replaceAll(written, expected),
          reason: written,
        );
        // Nobody to hand such an address to.
        expect(
          rewriteHls(input, base: _base, through: _session),
          input,
          reason: written,
        );
      }
    });

    test('where the player has to fill in the server, the address stays as '
        'written', () {
      for (final address in [
        r'{$dir}/seg0.ts',
        r'{$scheme}://cdn.test/seg0.ts',
        r'http{$s}://cdn.test/seg0.ts',
        r'https://{$host}/seg0.ts',
        r'//cdn{$n}.test/seg0.ts',
        r'https://cdn.test:{$port}/seg0.ts',
        r'https://cdn.test{$path}',
        r'https://{$user}@cdn.test/seg0.ts',
      ]) {
        final input = '#EXTM3U\n#EXT-X-MAP:URI="$address"\n$address\n';
        expect(_rewrite(input), input, reason: address);
      }
    });

    test('a definition counts from its line on, also in the next one', () {
      expect(
        _rewrite(
          '#EXTM3U\n'
          'seg0.ts?a={\$a}\n'
          '#EXT-X-DEFINE:NAME="a",VALUE="1"\n'
          '#EXT-X-DEFINE:NAME="b",VALUE="{\$a}{\$c}"\n'
          '#EXT-X-DEFINE:NAME="c",VALUE="3"\n'
          'seg1.ts?a={\$a}&A={\$A}\n'
          'seg2.ts?b={\$b}\n',
        ),
        '#EXTM3U\n'
        '$live/seg0.ts?a={\$a}\n'
        '#EXT-X-DEFINE:NAME="a",VALUE="1"\n'
        '#EXT-X-DEFINE:NAME="b",VALUE="{\$a}{\$c}"\n'
        '#EXT-X-DEFINE:NAME="c",VALUE="3"\n'
        '$live/seg1.ts?a=1&A={\$A}\n'
        '$live/seg2.ts?b=1{\$c}\n',
      );
    });
  });

  // Both players ask such a server which hosts to use, and take the one it
  // names for the playlist's addresses, which are the proxy's here.
  test('no player finds a steering server, however it is written', () {
    const steering = '#EXT-X-CONTENT-STEERING';
    for (final line in [
      '$steering:SERVER-URI="https://steer.test/s",PATHWAY-ID="A"',
      '$steering :SERVER-URI="s"',
      ' \t$steering:SERVER-URI="s"',
      '\x00$steering:SERVER-URI="s"',
      '# made by x\r$steering:SERVER-URI="s"',
      '# x\x0b$steering:SERVER-URI="s"\x0b$steering:SERVER-URI="s"',
      '$steering:SERVER-URI="s"#EXT-X-DEFINE:QUERYPARAM="t"',
    ]) {
      for (final end in ['\n', '\r\n', '\r']) {
        final input = '#EXTM3U$end$line${end}v.m3u8$end';
        for (final out in [_rewrite(input), _declined(input), safeHls(input)]) {
          expect(out, contains('# EXT-X-CONTENT-STEERING'), reason: line);
          expect(out, isNot(contains(steering)), reason: line);
          expect(out, isNot(contains('#EXT-X-DEFINE')), reason: line);
        }
      }
    }
  });

  test('a playlist that the proxy holds goes out as it is, but for what could '
      'give its address away', () {
    const plain =
        '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="k"\n#EXTINF:6,\n{\$a}/s.ts';
    expect(safeHls(plain), same(plain));
    expect(
      safeHls('$plain\n#EXT-X-DEFINE:QUERYPARAM="t"'),
      '$plain\n# EXT-X-DEFINE:QUERYPARAM="t"',
    );
  });

  // `play.php` led to another folder.
  test('a playlist found by a redirect resolves against where it was', () {
    expect(
      rewriteHls(
        '#EXTM3U\n#EXTINF:6,\nseg1.ts\n#EXTINF:6,\n../seg2.ts\n'
        '#EXTINF:6,\n?part=3\n#EXTINF:6,\n//cdn2.test/seg4.ts\n',
        base: Uri.parse('https://cdn.test:8443/real/path/list.php?sig=1'),
        through: _session,
      ),
      '#EXTM3U\n#EXTINF:6,\n$_prefix/https/cdn.test/8443/real/path/seg1.ts\n'
      '#EXTINF:6,\n$_prefix/https/cdn.test/8443/real/seg2.ts\n'
      '#EXTINF:6,\n$_prefix/https/cdn.test/8443/real/path/list.php?part=3\n'
      '#EXTINF:6,\n$_prefix/https/cdn2.test/443/seg4.ts\n',
    );
  });

  test('byte ranges are kept', () {
    const input =
        '#EXTM3U\n#EXT-X-VERSION:4\n'
        '#EXT-X-MAP:URI="main.mp4",BYTERANGE="720@0"\n'
        '#EXTINF:6,\n#EXT-X-BYTERANGE:500000@720\nmain.mp4\n'
        '#EXTINF:6,\n#EXT-X-BYTERANGE:400000\nmain.mp4\n';
    expect(
      _rewrite(input),
      input.replaceAll('main.mp4', '$_prefix/https/cdn.test/443/live/main.mp4'),
    );
  });

  test('a playlist whose addresses all stay comes back byte for byte', () {
    const input =
        '\u{FEFF}#EXTM3U\r\n'
        '\n'
        '  \t\r\n'
        '#EXTINF:-1 tvg-name="Ünï",மின்னல் URI="\n'
        '  #EXT-X-KEY:METHOD=AES-128,URI=" k.bin ",IV=0x01  \r\n'
        '#EXT-X-KEY:METHOD=AES-128,URI="unclosed\n'
        '  seg 0.ts?a=1&b=%zz \r\n'
        '#a comment\n'
        '#\n'
        'https://other.test/seg1.ts\r\r\n'
        'last.ts';
    expect(_declined(input), input);
    expect(_declined(''), '');
    expect(_declined('\n'), '\n');
  });

  test('a playlist may be cut anywhere', () {
    const input =
        '\u{FEFF}#EXTM3U\r\n#EXT-X-KEY:METHOD=AES-128,URI="k.bin",IV=0x01\r\n'
        '#EXTINF:6,\r\nhttps://other.test:8443/seg0.ts?a=%20b\r\n'
        '#EXTINF:6,\nhttp://[::1]:80/seg1.ts\n#EXTINF:6,\nseg2.ts\n';
    final whole = _rewrite(input).split('\n');
    for (var n = 0; n <= input.length; n++) {
      final cut = _rewrite(input.substring(0, n)).split('\n');
      // Every line that came whole is there as it should be.
      expect(
        cut.take(cut.length - 1),
        whole.take(cut.length - 1),
        reason: 'cut after $n',
      );
    }
  });

  test('a lone carriage return ends a line', () {
    expect(
      _rewrite('#EXTM3U\r#EXTINF:6,\rseg0.ts\r\n#EXTINF:6,\nseg1.ts\r'),
      '#EXTM3U\r#EXTINF:6,\r$_prefix/https/cdn.test/443/live/seg0.ts\r\n'
      '#EXTINF:6,\n$_prefix/https/cdn.test/443/live/seg1.ts\r',
    );
  });

  // The rest of the rules on any text at all: nothing throws, a line stays a
  // line, and what the callback declines stays byte for byte.
  test('no text makes it throw', () {
    const pieces = [
      '#EXTM3U', '#EXTINF:6,', '#EXT-X-KEY:METHOD=AES-128,', 'URI="', '"', //
      '\n', '\r\n', '\r', '\n\n', ' ', '\t', ',', '#', '\u{FEFF}', '\u0000',
      'http://', 'https:', 'HTTP://', 'skd://', '//', '/', '../', '?', '&',
      '=', ':', ':99999999999999999999', ':80', '@', '[', ']', '[::1]', '%',
      '%4', '%zz', '%41', r'{$x}', '{', '}', '<', '>', '|', r'\', "'", 'é',
      'மி', '\ud800', '\udc00', 'cdn.test', 'seg0.ts', 'a', '0', '.', '..',
      '\n#EXT-X-DEFINE:', 'NAME="x"', 'VALUE="', 'QUERYPARAM="tok"', r'{$tok}',
      '\n#EXT-X-DEFINE:NAME="x",VALUE="https://cdn.test/{\$tok}"\n',
    ];
    final random = Random(5);
    for (var i = 0; i < 20000; i++) {
      final text = [
        for (var n = random.nextInt(14); n >= 0; n--)
          pieces[random.nextInt(pieces.length)],
      ].join();
      final String out;
      try {
        out = _rewrite(text);
        // But for a QUERYPARAM, which is never left to the player.
        final declined = text.replaceAll('QUERYPARAM', 'IMPORT');
        expect(_declined(declined), declined);
      } on Object catch (error) {
        fail('$error, on "$text"');
      }
      for (final end in ['\n', '\r']) {
        expect(
          end.allMatches(out).length,
          end.allMatches(text).length,
          reason: text,
        );
      }
    }
  });

  // A weak TV gets a live playlist every few seconds, and the proxy reads
  // up to 8 MiB of one. Anything that went back over the text for each line
  // would take minutes here.
  group('a very long text is gone through once:', () {
    /// Fails when [rewritten] takes longer than a busy Mac explains.
    String timed(String Function() rewritten) {
      final watch = Stopwatch()..start();
      final out = rewritten();
      expect(watch.elapsed, lessThan(const Duration(seconds: 30)));
      return out;
    }

    /// Fails when [out] isn't [input], and doesn't print the megabytes. What
    /// would have the player read its own address is a comment by then.
    void expectSame(String out, String input, String reason) {
      final same = input.replaceAll('#EXT-X-DEFINE:QU', '# EXT-X-DEFINE:QU');
      expect(out == same, isTrue, reason: reason);
    }

    test('a playlist of 200,000 lines', () {
      const segments = 100000;
      final input = StringBuffer('#EXTM3U\n');
      for (var i = 0; i < segments; i++) {
        input.write('#EXTINF:6.000,\nseg$i.ts?token=0123456789abcdef\n');
      }
      final out = timed(() => _rewrite('$input'));
      expect('$_prefix/'.allMatches(out), hasLength(segments));
      expect(
        out,
        endsWith(
          '\n#EXTINF:6.000,\n$_prefix/https/cdn.test/443/live'
          '/seg${segments - 1}.ts?token=0123456789abcdef\n',
        ),
      );
    });

    // Each address below takes on the whole length of the playlist's own.
    test('a playlist that would grow without end is refused', () {
      final base = Uri.parse('https://cdn.test/${'x' * 10000}/index.m3u8');
      for (final input in [
        '#EXTM3U\n${'a\n' * 4000}',
        '#EXTM3U\n#EXT-X-MADE-UP:${'URI="a",' * 4000}\n',
      ]) {
        expect(
          () => timed(() => _rewrite(input, base: base)),
          throwsFormatException,
        );
      }
    });

    test('variables that would grow without end are not even filled in', () {
      final value = 'x' * 1000000;
      final doubled = [
        for (var i = 1; i <= 6; i++)
          '#EXT-X-DEFINE:NAME="a$i",VALUE="{\$a${i - 1}}{\$a${i - 1}}"\n',
      ].join();
      for (final addresses in [
        '{\$a0}' * 40,
        '{\$a0}\n' * 40,
        '$doubled{\$a6}',
      ]) {
        final input = '#EXT-X-DEFINE:NAME="a0",VALUE="$value"\n$addresses\n';
        var longest = 0;
        expect(
          () => timed(
            () => rewriteHls(
              input,
              base: _base,
              through: (absolute, {required segment}) {
                longest = max(longest, '$absolute'.length);
                return null;
              },
            ),
          ),
          throwsFormatException,
          reason: addresses.substring(0, 20),
        );
        expect(longest, lessThan(2 * value.length));
      }
    });

    test('tags that open and never close', () {
      for (final piece in [
        'URI="', '#URI="a" ', '#', '#\n', ' ', '\r', '%', r'{$a', r'{$a}', //
        '\n#EXT-X-DEFINE:NAME="', '\n#EXT-X-DEFINE:QUERYPARAM="a',
      ]) {
        final input = '#EXTM3U\n#${piece * (4000000 ~/ piece.length)}';
        expectSame(timed(() => _declined(input)), input, piece);
      }
    });

    // Where a pattern sets no limit to what it takes in, it runs out of stack.
    test('a name or an address of megabytes', () {
      for (final start in [
        r'{$',
        '#EXT-X-DEFINE:',
        '#EXT-X-DEFINE:NAME="',
        '#EXT-X-DEFINE:QUERYPARAM="',
        '#EXT-X-KEY:URI="',
        '#EXT-X-KEY:URI="{\$',
      ]) {
        final input = '$start${'A' * (8 << 20)}';
        expectSame(timed(() => _declined(input)), input, start);
      }
    });
  });
}
