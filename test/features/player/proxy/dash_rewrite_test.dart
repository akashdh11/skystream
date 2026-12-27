import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/proxy/dash_rewrite.dart';
import 'package:skystream/features/player/data/proxy/proxy_addresses.dart';
import 'package:skystream/features/player/domain/written_uri.dart';

/// The start of every address of the session below.
const _prefix = 'http://127.0.0.1:4000/s/T/1';

String _through(Uri upstream) =>
    sessionAddress(port: 4000, token: 'T', sessionId: '1', upstream: upstream);

String? _throughText(String absolute) => sessionAddressOfText(
  port: 4000,
  token: 'T',
  sessionId: '1',
  absolute: absolute,
);

String _rewrite(String manifest, String base) => rewriteDash(
  manifest,
  base: parseAsWritten(base)!,
  through: _through,
  throughText: _throughText,
);

/// [inside] as the only child of an MPD that has a `BaseURL` already, so that
/// nothing is added to it.
String _mpd(String inside) =>
    '<MPD><BaseURL>https://cdn.test/v/</BaseURL>$inside</MPD>';

/// What becomes of [inside] there.
String _inside(String inside) {
  final out = _rewrite(_mpd(inside), 'https://cdn.test/x/m.mpd');
  const start = '<MPD><BaseURL>$_prefix/https/cdn.test/443/v/</BaseURL>';
  expect(out, startsWith(start));
  expect(out, endsWith('</MPD>'));
  return out.substring(start.length, out.length - '</MPD>'.length);
}

/// The `BaseURL`s of a rewritten manifest, in order.
List<String> _baseUrls(String manifest) => [
  for (final match in RegExp('<BaseURL>([^<]*)</BaseURL>').allMatches(manifest))
    match[1]!.replaceAll('&amp;', '&'),
];

const _template = '''
<?xml version="1.0" encoding="UTF-8"?>
<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" type="static" mediaPresentationDuration="PT60S">
  <BaseURL>media/</BaseURL>
  <Period id="p0">
    <AdaptationSet mimeType="video/mp4" codecs="avc1.640028">
      <SegmentTemplate initialization="v-\$RepresentationID\$-init.mp4" media="v-\$RepresentationID\$-\$Number\$.m4s" duration="4" startNumber="1"/>
      <Representation id="720" height="720" bandwidth="2500000"/>
    </AdaptationSet>
  </Period>
</MPD>
''';

const _live = '''
<?xml version="1.0" encoding="UTF-8"?>
<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" type="dynamic" minimumUpdatePeriod="PT4S">
  <Period id="p0" start="PT0S">
    <AdaptationSet mimeType="video/mp4">
      <SegmentTemplate timescale="1000" initialization="p0-init.mp4" media="p0-\$Time\$.m4s">
        <SegmentTimeline><S t="0" d="4000" r="14"/></SegmentTimeline>
      </SegmentTemplate>
      <Representation id="v" height="1080" bandwidth="6000000"/>
    </AdaptationSet>
  </Period>
</MPD>
''';

const _segmentBase = '''
<?xml version="1.0" encoding="UTF-8"?>
<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" xmlns:cenc="urn:mpeg:cenc:2013" type="static">
  <Period>
    <AdaptationSet mimeType="video/mp4">
      <ContentProtection schemeIdUri="urn:mpeg:dash:mp4protection:2011" value="cenc" cenc:default_KID="10000000-1000-1000-1000-100000000001"/>
      <Representation id="v" height="1080" bandwidth="5000000">
        <BaseURL>video.mp4</BaseURL>
        <SegmentBase indexRange="800-1200"><Initialization range="0-799"/></SegmentBase>
      </Representation>
    </AdaptationSet>
    <AdaptationSet mimeType="audio/mp4">
      <Representation id="a" bandwidth="128000">
        <BaseURL>audio.mp4</BaseURL>
        <SegmentBase indexRange="700-1000"><Initialization range="0-699"/></SegmentBase>
      </Representation>
    </AdaptationSet>
  </Period>
</MPD>
''';

/// As a live channel really sent it: attributes on lines of their own, and a
/// query on each template.
const _channel = '''
<MPD type="dynamic" minimumUpdatePeriod="PT2S">
  <Period>
    <AdaptationSet mimeType="video/mp4">
      <Representation id="11" bandwidth="1499968">
        <SegmentTemplate timescale="25000"
          media="Channel_index_video_11_0_\$Number\$.mp4?m=1732249790"
          initialization="Channel_index_video_11_0_init.mp4?m=1732249790"
          startNumber="11329051"/>
      </Representation>
    </AdaptationSet>
  </Period>
</MPD>''';

void main() {
  test('a relative BaseURL becomes its proxy address, and templates stay '
      'relative', () {
    final out = _rewrite(_template, 'https://cdn.test/v/m.mpd');
    const base = '<BaseURL>$_prefix/https/cdn.test/443/v/media/</BaseURL>';
    expect(out, contains(base));
    expect(out, contains(r'media="v-$RepresentationID$-$Number$.m4s"'));
    expect(out, contains(r'initialization="v-$RepresentationID$-init.mp4"'));
    expect(
      '<BaseURL>'.allMatches(out),
      hasLength(1),
      reason: 'it has one already',
    );
    // Everything else is kept byte for byte.
    expect(out.replaceFirst(base, '<BaseURL>media/</BaseURL>'), _template);
  });

  test('a manifest with no BaseURL gets one for its own folder', () {
    final out = _rewrite(_live, 'https://cdn.test/live/m.mpd?t=9');
    expect(
      out,
      matches(
        RegExp(
          r'<MPD[^>]*>\n  <BaseURL>http://127\.0\.0\.1:4000/s/T/1/https/cdn\.test/443/live/</BaseURL>\n  <Period',
        ),
      ),
    );
    expect(out, contains(r'media="p0-$Time$.m4s"'));
    // Nothing else is new.
    const added = '\n  <BaseURL>$_prefix/https/cdn.test/443/live/</BaseURL>';
    expect(out.replaceFirst(added, ''), _live);
  });

  test("each Representation's BaseURL is resolved against the level "
      'above', () {
    final out = _rewrite(_segmentBase, 'https://cdn.test/a/m.mpd');
    expect(
      out,
      contains('<BaseURL>$_prefix/https/cdn.test/443/a/video.mp4</BaseURL>'),
    );
    expect(
      out,
      contains('<BaseURL>$_prefix/https/cdn.test/443/a/audio.mp4</BaseURL>'),
    );
    expect(out, contains('indexRange="800-1200"'));
    expect(
      out,
      contains('cenc:default_KID="10000000-1000-1000-1000-100000000001"'),
    );
  });

  test('nested BaseURLs resolve in order', () {
    const input =
        '<MPD><BaseURL>https://a.test/root/</BaseURL>'
        '<Period><BaseURL>p1/</BaseURL>'
        '<AdaptationSet><Representation id="v" bandwidth="1">'
        '<BaseURL>video/</BaseURL>'
        '</Representation></AdaptationSet></Period></MPD>';
    expect(_baseUrls(_rewrite(input, 'https://cdn.test/m.mpd')), [
      '$_prefix/https/a.test/443/root/',
      '$_prefix/https/a.test/443/root/p1/',
      '$_prefix/https/a.test/443/root/p1/video/',
    ]);
  });

  test('a level that names another host is what the levels below it resolve '
      'against, and nothing beside it', () {
    const input =
        '<MPD><BaseURL>https://cdn.test/movie/</BaseURL>'
        '<Period><BaseURL>period1/</BaseURL>'
        '<AdaptationSet><BaseURL>https://video.test/hd/</BaseURL>'
        '<Representation id="v1"><BaseURL>rep1/</BaseURL></Representation>'
        '<Representation id="v2"><BaseURL>../rep2/</BaseURL></Representation>'
        '</AdaptationSet>'
        '<AdaptationSet><Representation id="a1"><BaseURL>audio/</BaseURL>'
        '</Representation></AdaptationSet></Period></MPD>';
    expect(_baseUrls(_rewrite(input, 'https://x.test/m.mpd')), [
      '$_prefix/https/cdn.test/443/movie/',
      '$_prefix/https/cdn.test/443/movie/period1/',
      '$_prefix/https/video.test/443/hd/',
      '$_prefix/https/video.test/443/hd/rep1/',
      '$_prefix/https/video.test/443/rep2/',
      '$_prefix/https/cdn.test/443/movie/period1/audio/',
    ]);
  });

  // Several BaseURLs at one level name the same thing on several servers.
  test('BaseURLs beside each other are each resolved against the level above, '
      'and the first is the one for the levels below', () {
    const input =
        '<MPD><BaseURL serviceLocation="A">a/</BaseURL>'
        '<BaseURL serviceLocation="B">b/</BaseURL>'
        '<BaseURL>https://c.test/</BaseURL>'
        '<Period><AdaptationSet><Representation id="v">'
        '<BaseURL>video.mp4</BaseURL>'
        '</Representation></AdaptationSet></Period></MPD>';
    expect(
      _rewrite(input, 'https://cdn.test/v/m.mpd'),
      '<MPD><BaseURL serviceLocation="A">$_prefix/https/cdn.test/443/v/a/</BaseURL>'
      '<BaseURL serviceLocation="B">$_prefix/https/cdn.test/443/v/b/</BaseURL>'
      '<BaseURL>$_prefix/https/c.test/443/</BaseURL>'
      '<Period><AdaptationSet><Representation id="v">'
      '<BaseURL>$_prefix/https/cdn.test/443/v/a/video.mp4</BaseURL>'
      '</Representation></AdaptationSet></Period></MPD>',
    );
  });

  test('an absolute template keeps its tokens and its width', () {
    const input =
        '<MPD><Period><AdaptationSet>'
        r'<SegmentTemplate media="https://cdn2.test/v/$RepresentationID$/seg-$Number%05d$.m4s?a=1&amp;b=2" '
        r"initialization='https://cdn2.test/v/$RepresentationID$/init.mp4'/>"
        '</AdaptationSet></Period></MPD>';
    final out = _rewrite(input, 'https://cdn.test/v/m.mpd');
    expect(
      out,
      contains(
        'media="$_prefix/https/cdn2.test/443/v/\$RepresentationID\$/seg-\$Number%05d\$.m4s?a=1&amp;b=2"',
      ),
    );
    expect(
      out,
      contains(
        "initialization='$_prefix/https/cdn2.test/443/v/\$RepresentationID\$/init.mp4'",
      ),
    );
  });

  test('segment lists and a Location', () {
    const input =
        '<MPD><Location>https://cdn.test/v/m.mpd?fresh=1</Location>'
        '<Period><AdaptationSet>'
        '<Representation id="v" bandwidth="1"><SegmentList>'
        '<Initialization sourceURL="init.mp4"/>'
        '<SegmentURL media="https://cdn.test/v/s1.m4s" mediaRange="0-99"/>'
        '<SegmentURL media="s2.m4s"/>'
        '</SegmentList></Representation></AdaptationSet></Period></MPD>';
    final out = _rewrite(input, 'https://cdn.test/v/m.mpd');
    expect(
      out,
      contains(
        '<Location>$_prefix/https/cdn.test/443/v/m.mpd?fresh=1</Location>',
      ),
    );
    expect(
      out,
      contains(
        '<SegmentURL media="$_prefix/https/cdn.test/443/v/s1.m4s" mediaRange="0-99"/>',
      ),
    );
    expect(out, contains('<Initialization sourceURL="init.mp4"/>'));
    expect(out, contains('<SegmentURL media="s2.m4s"/>'));
  });

  test('every attribute that holds an address, on every element that has '
      'one', () {
    const address = 'https://cdn2.test/x';
    const proxied = '$_prefix/https/cdn2.test/443/x';
    const input =
        '<SegmentTemplate media="$address" initialization="$address" '
        'index="$address" bitstreamSwitching="$address" duration="4"/>'
        '<SegmentURL media="$address" index="$address" indexRange="0-9"/>'
        '<Initialization sourceURL="$address" range="0-9"/>'
        '<RepresentationIndex sourceURL="$address"/>'
        '<BitstreamSwitching sourceURL="$address"></BitstreamSwitching>';
    expect(_inside(input), input.replaceAll(address, proxied));
    // The same names anywhere else, and other names, are no addresses.
    const others =
        '<AdaptationSet bitstreamSwitching="true" media="$address"/>'
        '<SegmentTemplate x:media="$address" data-media="$address" '
        'mediaRange="$address" title=\'a media="$address" b\'/>'
        '<ContentProtection><Laurl>$address</Laurl></ContentProtection>'
        '<UTCTiming schemeIdUri="urn:mpeg:dash:utc:http-iso:2014" value="$address"/>';
    expect(_inside(others), others);
  });

  test('a Location is relative to the manifest, never to its BaseURL', () {
    expect(
      _rewrite(
        '<MPD><BaseURL>https://media.test/v/</BaseURL>'
            '<Location>fresh.mpd</Location></MPD>',
        'https://cdn.test/live/m.mpd?t=1',
      ),
      '<MPD><BaseURL>$_prefix/https/media.test/443/v/</BaseURL>'
      '<Location>$_prefix/https/cdn.test/443/live/fresh.mpd</Location></MPD>',
    );
  });

  // Relative, but to a server and not to a folder: under the proxy's address
  // they would lose the source they belong to.
  test('a template from the root of its server, or with no scheme, is made '
      'absolute', () {
    const input =
        r'<SegmentTemplate media="/abs/$Number$.m4s" initialization="//cdn2.test/$RepresentationID$.mp4?a=1&amp;b=2"/>'
        '<Period><BaseURL>http://plain.test:8080/p/</BaseURL>'
        r'<SegmentTemplate media="/abs/$Number$.m4s" initialization="//cdn2.test/i.mp4"/></Period>';
    expect(
      _inside(input),
      '<SegmentTemplate media="$_prefix/https/cdn.test/443/abs/\$Number\$.m4s" '
      'initialization="$_prefix/https/cdn2.test/443/\$RepresentationID\$.mp4?a=1&amp;b=2"/>'
      '<Period><BaseURL>$_prefix/http/plain.test/8080/p/</BaseURL>'
      '<SegmentTemplate media="$_prefix/http/plain.test/8080/abs/\$Number\$.m4s" '
      'initialization="$_prefix/http/cdn2.test/80/i.mp4"/></Period>',
    );
  });

  // A CDN that signs an address's text answers another spelling with 403. The
  // proxy marks such an address with a `~`, and escapes every `%` in it.
  test('an address keeps its escapes as the site wrote them', () {
    const written = 'cdn2.test/a%2fb/%7ec?d=%2F*';
    const marked =
        '$_prefix/https~/cdn2.test/443/a%25%252fb/%25%257ec?d=%25%252F*';
    const input =
        '<Period><BaseURL>https://$written</BaseURL>'
        '<SegmentTemplate media="https://$written" initialization="//$written"/>'
        '<SegmentURL media="https://$written"/>'
        '<Initialization sourceURL="/a%2fb/%7ec?d=%2F*"/></Period>';
    expect(
      _inside(input),
      '<Period><BaseURL>$marked</BaseURL>'
      '<SegmentTemplate media="$marked" initialization="$marked"/>'
      '<SegmentURL media="$marked"/>'
      '<Initialization sourceURL="$marked"/></Period>',
    );
    // Those of the manifest's own address are in every relative one.
    expect(
      _rewrite('<MPD><Period/></MPD>', 'https://cdn.test/acl=%2f*/m.mpd'),
      '<MPD>\n'
      '  <BaseURL>$_prefix/https~/cdn.test/443/acl=%25%252f*/</BaseURL>'
      '<Period/></MPD>',
    );
    // Around a token, which stays as it is.
    expect(
      _inside(
        r'<SegmentTemplate media="https://cdn2.test/a%2fb/$Number%05d$.m4s"/>',
      ),
      '<SegmentTemplate media="$_prefix/https~/cdn2.test/443/a%25%252fb/\$Number%05d\$.m4s"/>',
    );
  });

  test('comments and other attributes are left alone', () {
    const input =
        '<MPD><!-- <BaseURL>https://old.test/</BaseURL> -->'
        '<BaseURL>https://cdn.test/v/</BaseURL>'
        '<Period><AdaptationSet><Representation id="v" bandwidth="1" mediaStreamStructureId="1">'
        '<SegmentBase indexRange="0-99"/></Representation></AdaptationSet></Period></MPD>';
    final out = _rewrite(input, 'https://cdn.test/v/m.mpd');
    expect(out, contains('<!-- <BaseURL>https://old.test/</BaseURL> -->'));
    expect(out, contains('indexRange="0-99"'));
    expect(out, contains('mediaStreamStructureId="1"'));
  });

  test('an address with an ampersand is written as XML', () {
    const input =
        '<MPD><BaseURL>https://cdn.test/v/?a=1&amp;b=2</BaseURL><Period/></MPD>';
    expect(
      _rewrite(input, 'https://cdn.test/m.mpd'),
      contains('<BaseURL>$_prefix/https/cdn.test/443/v/?a=1&amp;b=2</BaseURL>'),
    );
  });

  test('text that is not a manifest is refused', () {
    for (final text in [
      '',
      ' ',
      '#EXTM3U',
      '<html></html>',
      '<html><MPD></MPD></html>',
      '</Period><MPD></MPD>',
      '</MPD>',
      '<MPD/>',
      '<MPDX></MPDX>',
      '<mpd></mpd>',
      '<![CDATA[<MPD></MPD>]]>',
      '<![CDATA[]]><MPD></MPD>',
      '<!-- <MPD></MPD> -->',
      // Cut, or nested wrongly.
      '<?xml version="1.0"?><MPD><Period><AdaptationSet>',
      '<MPD><Period></MPD>',
      '<MPD><Period></AdaptationSet></MPD>',
      '<MPD><Period></period></MPD>',
      '<MPD><Period/></Period></MPD>',
      '<MPD><BaseURL>https://cdn.test/v/</Location></MPD>',
      '<MPD><BaseURL>https://cdn.test/v/<b>x</b></BaseURL></MPD>',
      '<MPD><BaseURL>https://cdn.test/v/<b/></BaseURL></MPD>',
      '<MPD><Title>a < b</Title></MPD>',
      '<MPD><!-- </MPD>',
      '<MPD><![CDATA[ </MPD>',
      '<MPD><? </MPD>',
      '<MPD a="></MPD>',
      '<MPD><SegmentTemplate media=https://cdn.test/v/1.m4s /></MPD>',
      '<MPD><SegmentTemplate media/></MPD>',
      '<MPD><SegmentTemplate / media="a"/></MPD>',
      // Quotes that open in one place and seem to in another.
      'a="<MPD>" b="<SegmentURL c"=" d>',
      '<MPD><SegmentURL c"=" d></SegmentURL></MPD> " x',
      '<MPD><SegmentURL"a"="b"/></MPD>',
      // What such an entity stands for only the manifest's own DTD can say.
      '<MPD><BaseURL>&cdn;v/</BaseURL></MPD>',
      '<MPD><BaseURL>&#x110000;/</BaseURL></MPD>',
      '<MPD><SegmentURL media="&#99999999999999999999;/"/></MPD>',
      // Deeper than any parser reads.
      '<MPD>${'<a>' * 300}${'</a>' * 300}</MPD>',
    ]) {
      expect(
        () => _rewrite(text, 'https://cdn.test/x'),
        throwsA(
          isA<FormatException>().having(
            (error) => '$error',
            'its text, which may be logged and names nothing',
            'FormatException: Not an MPD that can be rewritten',
          ),
        ),
        reason: text,
      );
    }
  });

  // The addresses that real manifests make.
  group('the segments a player asks for', () {
    /// What a player makes of [reference] in [out]: resolved against the last
    /// `BaseURL`.
    String asked(String out, String reference) =>
        '${Uri.parse(_baseUrls(out).last).resolve(reference)}';

    test("resolve through the proxy after a redirect, at the manifest's own "
        'folder', () {
      final out = _rewrite(
        _channel,
        'https://edge7.cdn.test/abc123/Channel_index.mpd?sig=1',
      );
      expect(_baseUrls(out), ['$_prefix/https/edge7.cdn.test/443/abc123/']);
      expect(
        asked(out, 'Channel_index_video_11_0_init.mp4?m=1732249790'),
        '$_prefix/https/edge7.cdn.test/443/abc123'
        '/Channel_index_video_11_0_init.mp4?m=1732249790',
      );
      expect(
        out,
        contains(r'media="Channel_index_video_11_0_$Number$.mp4?m=1732249790"'),
      );
    });

    test('keep a number that only their query has', () {
      const template = r'<SegmentTemplate media="seg.m4s?n=$Number$"/>';
      final out = _rewrite(
        '<MPD><Period><AdaptationSet>$template</AdaptationSet></Period></MPD>',
        'https://cdn.test/dash/manifest.mpd',
      );
      expect(out, contains(template));
      expect(
        [for (var n = 1; n <= 3; n++) asked(out, 'seg.m4s?n=$n')],
        [
          for (var n = 1; n <= 3; n++)
            '$_prefix/https/cdn.test/443/dash/seg.m4s?n=$n',
        ],
      );
    });

    test('stay apart when their BaseURLs share a path', () {
      expect(
        _baseUrls(
          _rewrite(
            '<MPD><Period><Representation id="140">'
                '<BaseURL>videoplayback?itag=140&amp;c=1</BaseURL></Representation>'
                '<Representation id="137">'
                '<BaseURL>videoplayback?itag=137&#38;c=1</BaseURL></Representation>'
                '</Period></MPD>',
            'https://cdn.test/yt/manifest.mpd',
          ),
        ),
        [
          '$_prefix/https/cdn.test/443/yt/',
          '$_prefix/https/cdn.test/443/yt/videoplayback?itag=140&c=1',
          '$_prefix/https/cdn.test/443/yt/videoplayback?itag=137&c=1',
        ],
      );
    });

    test('come from the period that names a server of its own', () {
      final out = _rewrite(
        '<MPD><Period><BaseURL>https://cdn2.test/live/</BaseURL>'
            r'<SegmentTemplate media="seg_$Number$.m4s"/></Period></MPD>',
        'https://cdn.test/v/m.mpd',
      );
      expect(_baseUrls(out), [
        '$_prefix/https/cdn.test/443/v/',
        '$_prefix/https/cdn2.test/443/live/',
      ]);
      expect(
        asked(out, 'seg_1.m4s'),
        '$_prefix/https/cdn2.test/443/live/seg_1.m4s',
      );
    });
  });

  group('odd XML:', () {
    const proxied = '$_prefix/https/cdn.test/443/w/?a=1&amp;b=2';

    test('a BaseURL however it is written', () {
      for (final (written, expected) in [
        ('<BaseURL>/w/?a=1&amp;b=2</BaseURL>', '<BaseURL>$proxied</BaseURL>'),
        // An ampersand by itself is no XML, but it can only mean itself.
        ('<BaseURL>/w/?a=1&b=2</BaseURL>', '<BaseURL>$proxied</BaseURL>'),
        (
          '<BaseURL>&#47;w&#x2f;?a=1&#38;b=2</BaseURL>',
          '<BaseURL>$proxied</BaseURL>',
        ),
        (
          '<BaseURL>\r\n\t https://cdn.test/w/?a=1&amp;b=2 \r\n</BaseURL>',
          '<BaseURL>$proxied</BaseURL>',
        ),
        // Inside CDATA an ampersand is written as itself.
        (
          '<BaseURL><![CDATA[https://cdn.test/w/?a=1&b=2]]></BaseURL>',
          '<BaseURL>$proxied</BaseURL>',
        ),
        (
          '<BaseURL>/w/<![CDATA[?a=1&]]>b=2</BaseURL>',
          '<BaseURL>$proxied</BaseURL>',
        ),
        // FFmpeg only sees an address that comes first in its element.
        (
          '<BaseURL> <!-- main --> /w/?a=1<!-- x -->&amp;b=2<?y z?></BaseURL>',
          '<BaseURL>$proxied<!-- main --><!-- x --><?y z?></BaseURL>',
        ),
        (
          '<BaseURL\n  serviceLocation="a>b"\n  byteRange=\'/>\' >/w/?a=1&amp;b=2</BaseURL >',
          '<BaseURL\n  serviceLocation="a>b"\n  byteRange=\'/>\' >$proxied</BaseURL >',
        ),
        // Nothing means the level above, as in any relative address.
        (
          '<BaseURL></BaseURL>',
          '<BaseURL>$_prefix/https/cdn.test/443/v/</BaseURL>',
        ),
        ('<BaseURL/>', '<BaseURL>$_prefix/https/cdn.test/443/v/</BaseURL>'),
        (
          '<BaseURL serviceLocation="a" />',
          '<BaseURL serviceLocation="a" >$_prefix/https/cdn.test/443/v/</BaseURL>',
        ),
        // No address that a proxy could ask for.
        ('<BaseURL>ftp://cdn.test/w/</BaseURL>', null),
        ('<BaseURL>https://[bad/w/</BaseURL>', null),
        ('<BaseURL>https://cdn.test:99999999999999999999/</BaseURL>', null),
      ]) {
        expect(
          _inside('<Period>$written</Period>'),
          '<Period>${expected ?? written}</Period>',
          reason: written,
        );
      }
    });

    test('a template however it is written', () {
      const to = '$_prefix/https/cdn2.test/443';
      for (final (written, expected) in [
        ("media='https://cdn2.test/a'", "media='$to/a'"),
        ('media\n=\n\t"https://cdn2.test/a"', 'media\n=\n\t"$to/a"'),
        ('d="1"\r\nmedia="https://cdn2.test/a"', 'd="1"\r\nmedia="$to/a"'),
        ('media=" https://cdn2.test/a "', 'media="$to/a"'),
        ('media="HTTPS://CDN2.test/a"', 'media="$to/a"'),
        (
          r'media="https://cdn2.test/$Time$?b=&#34;&quot;&apos;&lt;>"',
          'media="$to/\$Time\$?b=&quot;&quot;&apos;&lt;&gt;"',
        ),
        (
          r"media='https://cdn2.test/$Time$?b=&#39;&quot;'",
          "media='$to/\$Time\$?b=&apos;&quot;'",
        ),
        // With no token in it, it is an address: a letter that none may hold
        // is escaped, and dot segments can't climb out of the server.
        (
          'media="https://cdn2.test/../a b?c=&#34;&apos;&amp;d=&lt;>"',
          'media="$to/a%20b?c=%22&apos;&amp;d=%3C%3E"',
        ),
        ('d="1"media="https://cdn2.test/a"d="1"', 'd="1"media="$to/a"d="1"'),
        ('a=">" media="https://cdn2.test/a"', 'a=">" media="$to/a"'),
        ("a='/>' media='https://cdn2.test/a'", "a='/>' media='$to/a'"),
        // Nothing an address could be made of.
        ('media=""', 'media=""'),
        ('media="ftp://cdn2.test/a"', 'media="ftp://cdn2.test/a"'),
        ('media="https://[bad/a"', 'media="https://[bad/a"'),
      ]) {
        for (final end in ['/>', ' />', '></SegmentTemplate>']) {
          expect(
            _inside('<SegmentTemplate $written$end'),
            '<SegmentTemplate $expected$end',
            reason: '$written$end',
          );
        }
      }
    });

    test('what is no element of the manifest is passed over', () {
      const input =
          '<!-- <BaseURL>https://a.test/</BaseURL> <Period> " \' -- > -->'
          '<![CDATA[<BaseURL>https://a.test/</BaseURL> </MPD> " \' ]] > ]>]]>'
          '<?note <BaseURL>https://a.test/</BaseURL> " > ?>'
          '<Title>"it\'s" > https://a.test/ &eacute; &#x1F3AC;</Title>'
          '<Period><!----><![CDATA[]]><??></Period>';
      expect(_inside(input), input);
    });

    test('a prologue, line ends and what follows the manifest stay', () {
      for (final head in [
        '\u{FEFF}<?xml version="1.0"?>\r\n<!-- <MPD> -->\r\n',
        '<!DOCTYPE MPD SYSTEM "a>b.dtd">\r\n',
        '<!DOCTYPE MPD [\r\n<!ENTITY a "]><MPD>">\r\n<!-- ]> " -->\r\n]>\r\n',
        "<!DOCTYPE MPD [<!-- it's <MPD> --><!ELEMENT MPD ANY>]>\r\n",
      ]) {
        const tail = '</MPD>\r\n<!-- cached --><MPD><BaseURL>x</BaseURL> <';
        expect(
          _rewrite(
            '$head<MPD type="static">\r\n<Period/>\r\n$tail',
            'https://cdn.test/v/m.mpd',
          ),
          '$head<MPD type="static">\n'
          '  <BaseURL>$_prefix/https/cdn.test/443/v/</BaseURL>\r\n'
          '<Period/>\r\n$tail',
        );
      }
    });

    test('a manifest whose elements have a prefix gets its BaseURL with '
        'it', () {
      const input =
          '<MPD:MPD xmlns:MPD="urn:mpeg:dash:schema:mpd:2011"><MPD:Period>'
          '<MPD:BaseURL>p/</MPD:BaseURL>'
          '<MPD:SegmentTemplate media="https://cdn2.test/a"/>'
          '</MPD:Period></MPD:MPD>';
      expect(
        _rewrite(input, 'https://cdn.test/v/m.mpd'),
        '<MPD:MPD xmlns:MPD="urn:mpeg:dash:schema:mpd:2011">\n'
        '  <MPD:BaseURL>$_prefix/https/cdn.test/443/v/</MPD:BaseURL>'
        '<MPD:Period>'
        '<MPD:BaseURL>$_prefix/https/cdn.test/443/v/p/</MPD:BaseURL>'
        '<MPD:SegmentTemplate media="$_prefix/https/cdn2.test/443/a"/>'
        '</MPD:Period></MPD:MPD>',
      );
    });

    test('a BaseURL that leads nowhere does not stand in for one that '
        'does', () {
      expect(
        _rewrite(
          '<MPD><BaseURL>ftp://cdn.test/</BaseURL><Period/></MPD>',
          'https://cdn.test',
        ),
        '<MPD>\n  <BaseURL>$_prefix/https/cdn.test/443/</BaseURL>'
        '<BaseURL>ftp://cdn.test/</BaseURL><Period/></MPD>',
      );
    });
  });

  test('a manifest whose addresses all stay comes back byte for byte', () {
    const input =
        '\u{FEFF}<?xml version=\'1.0\'?>\r\n<!DOCTYPE MPD [ <!ENTITY a "b"> ]>\n'
        '<MPD\ttype = "static"\r\n  xmlns:cenc=\'urn:mpeg:cenc:2013\' >\r\n'
        '  <BaseURL serviceLocation="A" >\r\n  https://cdn.test/v/?a=1&#38;b=2\t</BaseURL >\r\n'
        '  <BaseURL><!-- B --><![CDATA[https://cdn2.test/v/?a=1&b=2]]></BaseURL>\n'
        '  <Location>https://cdn.test/m.mpd</Location>\n\n'
        '  <Period><!-- <BaseURL> --><AdaptationSet lang="தமிழ்">\n'
        '    <ContentProtection cenc:default_KID=\'10000000-1000\'/>\n'
        '    <SegmentTemplate media=\'https://cdn.test/&quot;\$Number\$&#x22;.m4s\' index="i.m4s"/>\n'
        '    <SegmentURL\tmedia = "https://cdn.test/a&apos;b"></SegmentURL>\n'
        '  </AdaptationSet></Period>\n</MPD>\n\n<!-- end -->';
    expect(
      rewriteDash(
        input,
        base: Uri.parse('https://cdn.test/v/m.mpd'),
        through: (absolute) => '$absolute',
        throughText: (absolute) => absolute,
      ),
      input,
    );
  });

  test('a manifest that was cut anywhere is refused', () {
    for (final manifest in [_template, _segmentBase, _channel]) {
      final end = manifest.indexOf('</MPD>') + '</MPD>'.length;
      final whole = _rewrite(manifest, 'https://cdn.test/v/m.mpd');
      for (var n = 0; n <= manifest.length; n++) {
        final cut = manifest.substring(0, n);
        if (n < end) {
          expect(
            () => _rewrite(cut, 'https://cdn.test/v/m.mpd'),
            throwsFormatException,
            reason: 'cut after $n',
          );
        } else {
          expect(
            _rewrite(cut, 'https://cdn.test/v/m.mpd'),
            whole.substring(0, whole.length - (manifest.length - n)),
          );
        }
      }
    }
  });

  // Whatever is broken in a manifest, either it is refused, or its first
  // `BaseURL`, where every relative address starts, leads to the proxy.
  test('no text makes it throw anything else', () {
    const pieces = [
      '<', '>', '/>', '</', '"', "'", '=', '&', ';', '&amp;', '&#', '&#x', //
      '&#x110000;', '&#xD800;', '&x;', '<!--', '-->', '<![CDATA[', ']]>', '<?',
      '?>', '<!', '[', ']', ' ', '\n', '\r', '\t', '\u0000', '\ud800', 'மி',
      '<MPD>', '</MPD>', '<BaseURL>', '</BaseURL>', '<BaseURL/>', '<x:',
      '<Location>', '</Location>', '<Period>', '</Period>', '<SegmentURL ',
      ' media="', ' media=', 'https://', 'http://', '//', '/', '..', ':', '?',
      'https://a.test:99999999999999999999/', 'https://[', '%', r'$Number$',
    ];
    final proxied = RegExp('^${RegExp.escape(_prefix)}/https?~?/[^/]*/[0-9]+/');
    final random = Random(5);
    var refused = 0;
    var rewritten = 0;
    for (final manifest in [_template, _live, _segmentBase, _channel]) {
      for (var i = 0; i < 3000; i++) {
        var text = manifest;
        for (var n = random.nextInt(3); n >= 0; n--) {
          final from = random.nextInt(text.length + 1);
          final to = min(text.length, from + random.nextInt(12));
          text = text.replaceRange(
            from,
            to,
            pieces[random.nextInt(pieces.length)],
          );
        }
        final String out;
        try {
          out = _rewrite(text, 'https://cdn.test/v/m.mpd');
        } on FormatException {
          refused++;
          continue;
        } on Object catch (error) {
          fail('$error, on\n$text');
        }
        rewritten++;
        final own = _baseUrls(out).first;
        expect(own, matches(proxied), reason: text);
      }
    }
    // Neither side of it is empty.
    expect(refused, greaterThan(1000));
    expect(rewritten, greaterThan(1000));
  });

  // A weak TV gets a live manifest every few seconds, and the proxy reads up
  // to 8 MiB of one. Anything that went back over the text for each line, or
  // for each address, would take minutes here.
  group('a very long text is gone through once:', () {
    /// Fails when [action] takes longer than a busy Mac explains, also when it
    /// throws in the end.
    T timed<T>(T Function() action) {
      final watch = Stopwatch()..start();
      try {
        return action();
      } finally {
        expect(watch.elapsed, lessThan(const Duration(seconds: 30)));
      }
    }

    test('a timeline of 100,000 lines', () {
      final lines = [
        for (var i = 0; i < 100000; i++) '<S t="${i * 4000}" d="4000"/>\n',
      ].join();
      final input = _live.replaceFirst('<S t="0" d="4000" r="14"/>', lines);
      expect(input, contains(lines));
      final out = timed(() => _rewrite(input, 'https://cdn.test/v/m.mpd'));
      expect(
        out.replaceFirst(
          '\n  <BaseURL>$_prefix/https/cdn.test/443/v/</BaseURL>',
          '',
        ),
        input,
      );
    });

    test('a list of 50,000 segments, each with a full address', () {
      const segments = 50000;
      final list = [
        for (var i = 0; i < segments; i++)
          '<SegmentURL media="https://cdn2.test/v/seg$i.m4s?a=1&amp;b=2"/>\n',
      ].join();
      final out = timed(() => _inside('<SegmentList>\n$list</SegmentList>'));
      expect(
        out,
        '<SegmentList>\n'
        '${list.replaceAll('https://cdn2.test', '$_prefix/https/cdn2.test/443')}'
        '</SegmentList>',
      );
    });

    // Each address below takes on the length of the first.
    test('a text that would grow without end is refused before it has', () {
      final long = 'x' * 100000;
      for (final inside in [
        '<BaseURL>https://cdn.test/$long/</BaseURL>'
            '${'<AdaptationSet><BaseURL>a/</BaseURL></AdaptationSet>' * 400}',
        '<BaseURL>https://$long.test/</BaseURL>'
            '<SegmentURL ${'media="/a" ' * 400}/>',
      ]) {
        var made = 0;
        expect(
          () => timed(
            () => rewriteDash(
              _mpd('<Period>$inside</Period>'),
              base: Uri.parse('https://cdn.test/v/m.mpd'),
              through: (absolute) {
                made++;
                return _through(absolute);
              },
              throughText: (absolute) {
                made++;
                return _throughText(absolute);
              },
            ),
          ),
          throwsFormatException,
        );
        expect(made, lessThan(400));
      }
    });

    // Where a pattern sets no limit to what it takes in, it runs out of stack.
    test('a number or a name of megabytes', () {
      for (final start in ['&#', '&#x', '&a']) {
        for (final end in ['', ';']) {
          final address = '$start${'1' * (8 << 20)}$end';
          final input = '<Period><SegmentURL media="$address"/></Period>';
          expect(timed(() => _inside(input)) == input, isTrue, reason: start);
        }
      }
    });

    test('what opens and never closes', () {
      for (final (start, piece) in [
        ('', '<'),
        ('', '<!--'),
        ('', '<!DOCTYPE MPD ['),
        ('<MPD>', '<'),
        ('<MPD>', '<!--'),
        ('<MPD>', '<![CDATA['),
        ('<MPD>', '<?'),
        ('<MPD>', '<a '),
        ('<MPD>', '<a "'),
        ('<MPD>', '<a>'),
        ('<MPD>', '<BaseURL>'),
        ('<MPD><BaseURL>', '&'),
        ('<MPD><BaseURL>', '&#1'),
        ('<MPD><BaseURL>', '<!-- -->x'),
        ('<MPD><SegmentURL ', 'media '),
        ('<MPD><SegmentURL ', 'media="" '),
        ('<MPD>', '<SegmentURL media="">'),
        ('<MPD>', '<SegmentURL media="'),
      ]) {
        final text = '$start${piece * (1000000 ~/ piece.length)}';
        expect(
          () => timed(() => _rewrite(text, 'https://cdn.test/v/m.mpd')),
          throwsFormatException,
          reason: '$start$piece…',
        );
      }
    });
  });
}
