import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/proxy/manifest_sniff.dart';

const _bom = [0xEF, 0xBB, 0xBF];

ManifestKind _sniff(String text) => sniffManifest(utf8.encode(text));

void main() {
  test('a playlist is known by its first line, after a BOM and blank '
      'lines', () {
    expect(_sniff('#EXTM3U\n#EXT-X-VERSION:3\n'), ManifestKind.hls);
    expect(_sniff('#EXTM3U\n#EXTINF:-1,Für Elise\n'), ManifestKind.hls);
    expect(
      sniffManifest([..._bom, ...utf8.encode('\r\n #EXTM3U\n')]),
      ManifestKind.hls,
    );
  });

  test('a playlist is known after everything that nobody sees, cut anywhere '
      'too', () {
    // Java's white space, which ExoPlayer passes over, and what else is blank.
    const blanks =
        '\t\n\v\f\r\x1c\x1d\x1e\x1f \x01\x7f\x85\u00a0\u1680\u180e\u2000\u2003'
        '\u200b\u2028\u2029\u202f\u205f\u2060\u3000\ufeff';
    for (final blank in blanks.split('')) {
      final head = utf8.encode('$blank#EXTM3U\n');
      final name = 'U+${blank.codeUnitAt(0).toRadixString(16)}';
      expect(sniffManifest(head), ManifestKind.hls, reason: name);
      for (var cut = 0; cut < head.length; cut++) {
        final reason = '$name, $cut bytes';
        expect(couldBeManifest(head.sublist(0, cut)), isTrue, reason: reason);
      }
    }
    expect(_sniff('$blanks$blanks#EXTM3U\n'), ManifestKind.hls);
    // So long as it isn't settled, it may be one.
    for (final open in ['', ' ', blanks, '$blanks#', '$blanks#EXTM3']) {
      expect(endsBeforePlaylist(utf8.encode(open)), isTrue, reason: open);
    }
    for (final settled in ['#EXTM3U', '#EXTM3V', '$blanks#EXTINF', ' G']) {
      final head = utf8.encode(settled);
      expect(endsBeforePlaylist(head), isFalse, reason: settled);
    }
  });

  test('a film is settled by its first bytes', () {
    for (final head in const [
      // MPEG-TS, MP4, Matroska, ADTS, ID3, JPEG, and a disc's image.
      [0x47],
      [0, 0, 0, 0x18, 0x66],
      [0x1A, 0x45],
      [0xFF, 0xF1],
      [0x49, 0x44, 0x33],
      [0xFF, 0xD8],
      [0],
      // Text that begins with a letter of two and of three bytes.
      [0xC3, 0xA9],
      [0xE2, 0x82, 0xAC],
    ]) {
      expect(couldBeManifest(head), isFalse, reason: '$head');
    }
  });

  test('a DASH manifest is known by its root element', () {
    expect(
      _sniff('<MPD xmlns="urn:mpeg:dash:schema:mpd:2011">'),
      ManifestKind.dash,
    );
    expect(
      _sniff('<?xml version="1.0"?>\n<!-- made by x -->\n<MPD type="static">'),
      ManifestKind.dash,
    );
    expect(_sniff('<?xml version="1.0"?><html></html>'), ManifestKind.none);
  });

  test('a DASH manifest is known whatever comes before its root', () {
    for (final text in [
      '<MPD>',
      '<MPD\n\ttype="static">',
      '<MPD/>',
      '\n\n  <MPD type="dynamic">',
      '<mpd:MPD xmlns:mpd="urn:mpeg:dash:schema:mpd:2011">',
      '<!-- one --><!-- two, with a <tag> and -- dashes --> <MPD>',
      '<?xml version="1.0"?><?xml-stylesheet href="x.xsl"?><MPD>',
      '<!DOCTYPE MPD><MPD>',
      '<?xml version="1.0"?>\r\n<!DOCTYPE MPD SYSTEM "mpd.dtd">\r\n<MPD>',
      '<!DOCTYPE MPD [ <!ENTITY cdn "x"> <!-- <html> --> ]><MPD>',
    ]) {
      expect(_sniff(text), ManifestKind.dash, reason: text);
      expect(
        sniffManifest([..._bom, ...utf8.encode(text)]),
        ManifestKind.dash,
        reason: 'after a BOM: $text',
      );
    }
  });

  test('other XML is no manifest, even when it names one', () {
    for (final text in [
      '<?xml version="1.0"?><tt xmlns="http://www.w3.org/ns/ttml">',
      '<?xml version="1.0"?><svg><MPD></MPD></svg>',
      '<!DOCTYPE html><html><body><MPD></body></html>',
      '<!-- <MPD type="static"> --><html>',
      '<?note <MPD> ?><html>',
      '<MPDX>',
      '<XMPD>',
      '<mpd>',
      '<!-- <MPD>',
      '<?xml <MPD>',
      '<>',
      '<',
    ]) {
      expect(_sniff(text), ManifestKind.none, reason: text);
    }
  });

  test('media and pages are neither', () {
    expect(sniffManifest(const [0x47, 0x40, 0x00, 0x10]), ManifestKind.none);
    expect(_sniff('....ftypisom'), ManifestKind.none);
    expect(_sniff('#EXTINF:6,\nseg.ts\n'), ManifestKind.none);
    expect(_sniff('<html><body>blocked</body></html>'), ManifestKind.none);
    expect(sniffManifest(const []), ManifestKind.none);
  });

  test('only a start that could be a manifest is worth reading on', () {
    expect(couldBeManifest(const []), isTrue);
    expect(couldBeManifest(utf8.encode('  \n')), isTrue);
    expect(couldBeManifest(utf8.encode('#EX')), isTrue);
    expect(couldBeManifest(utf8.encode('<?x')), isTrue);
    expect(couldBeManifest(const [0x47, 0x40]), isFalse);
    expect(couldBeManifest(utf8.encode('ID3')), isFalse);
    // A subtitle with a BOM, and bytes that only start like one.
    expect(couldBeManifest([..._bom, ...utf8.encode('WEBVTT')]), isFalse);
    expect(couldBeManifest(const [0xEF, 0x47]), isFalse);
    expect(sniffManifest([0xEF, ...utf8.encode('#EXTM3U')]), ManifestKind.none);
  });

  // An answer comes in pieces of any size, down to a byte.
  test('a manifest that arrives byte by byte is read on until it is '
      'known', () {
    for (final (text, known, kind) in [
      ('\n#EXTM3U\n#EXTINF:6,\nseg.ts\n', '\n#EXTM3U', ManifestKind.hls),
      (
        '<?xml version="1.0"?>\n<!-- a > b -->\n<MPD type="static"></MPD>',
        '<?xml version="1.0"?>\n<!-- a > b -->\n<MPD',
        ManifestKind.dash,
      ),
    ]) {
      final bytes = [..._bom, ...utf8.encode(text)];
      final enough = _bom.length + utf8.encode(known).length;
      for (var n = 0; n <= bytes.length; n++) {
        final head = bytes.sublist(0, n);
        expect(couldBeManifest(head), isTrue, reason: '$kind, $n bytes');
        expect(
          sniffManifest(head),
          n < enough ? ManifestKind.none : kind,
          reason: '$n bytes',
        );
      }
    }
  });
}
