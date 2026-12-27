import 'dart:convert';
import 'dart:typed_data';

import 'package:sky_downloads/sky_downloads.dart';
import 'package:test/test.dart';

/// [start], and noise up to a kilobyte.
Uint8List _head(List<int> start) => Uint8List(1024)
  ..fillRange(0, 1024, 0xab)
  ..setAll(0, start);

Uint8List _packets(int step, {int from = 0}) {
  final bytes = _head(const []);
  for (var at = from; at < bytes.length; at += step) {
    bytes[at] = 0x47;
  }
  return bytes;
}

List<int> _box(String name, [String kind = '']) => [
  ...[0, 0, 0, 24],
  ...ascii.encode('$name$kind'),
];

List<int> _ebml(String kind) => [
  ...[0x1a, 0x45, 0xdf, 0xa3, 0xa3, 0x42, 0x86, 0x81, 1],
  ...[0x42, 0x82, 0x80 + kind.length, ...ascii.encode(kind)],
];

final Map<String, Uint8List> _films = {
  '.mp4': _head(_box('ftyp', 'isom')),
  '.m4v': _head(_box('ftyp', 'M4V ')),
  '.mov': _head(_box('ftyp', 'qt  ')),
  '.3gp': _head(_box('ftyp', '3gp5')),
  '.mkv': _head(_ebml('matroska')),
  '.webm': _head(_ebml('webm')),
  '.ts': _packets(188),
  '.m2ts': _packets(192, from: 4),
  '.avi': _head([
    ...ascii.encode('RIFF'),
    ...[1, 2, 3, 4],
    ...ascii.encode('AVI LIST'),
  ]),
  '.flv': _head([...ascii.encode('FLV'), 1, 5]),
  '.ogv': _head(ascii.encode('OggS')),
  '.rm': _head(ascii.encode('.RMF')),
  '.wmv': _head([0x30, 0x26, 0xb2, 0x75, 0x8e, 0x66, 0xcf, 0x11]),
  '.mpg': _head([0, 0, 1, 0xba]),
};

void main() {
  final noise = _head(const []);

  test('the first bytes say it, whatever the site and the address say', () {
    _films.forEach((ending, first) {
      expect(endingByBytes(first), ending);
      expect(
        endingOf(
          first,
          type: ending == '.avi' ? 'video/mp4' : 'video/x-msvideo',
          disposition: 'attachment; filename="film.vob"',
          addresses: [Uri.parse('https://a.example/film.vob')],
        ),
        ending,
      );
    });
    // An MP4 without the usual first box.
    for (final box in ['moov', 'mdat', 'free', 'wide']) {
      expect(endingByBytes(_head(_box(box))), '.mp4', reason: box);
    }
    // One packet's sign is chance.
    expect(endingByBytes(_head([0x47])), isNull);
    expect(endingByBytes(noise), isNull);
  });

  test('too few bytes never do harm, and are no other kind of film', () {
    _films.forEach((ending, first) {
      for (var length = 0; length < first.length; length++) {
        final found = endingByBytes(Uint8List.sublistView(first, 0, length));
        final others = switch (ending) {
          '.mov' || '.m4v' || '.3gp' => '.mp4',
          '.webm' => '.mkv',
          _ => ending,
        };
        expect(found, anyOf(isNull, ending, others), reason: '$ending $length');
      }
    });
  });

  test('then the site says it: by the name it gives, then by the type', () {
    String of({String? type, String? disposition}) => endingOf(
      noise,
      type: type,
      disposition: disposition,
      addresses: [Uri.parse('https://a.example/film.vob')],
    );
    expect(of(type: 'video/x-matroska'), '.mkv');
    expect(of(type: ' Video/WebM ; codecs="vp9"'), '.webm');
    expect(of(type: 'video/mp2t'), '.ts');
    for (final (disposition, ending) in [
      ('attachment; filename="A film.mkv"', '.mkv'),
      ('attachment; filename=film.AVI', '.avi'),
      ('inline; filename="a;b.webm"; size=7', '.webm'),
      ("attachment; filename*=UTF-8''%E0%A4%AB%2Emkv", '.mkv'),
      ("attachment; filename=\"a.mp4\"; filename*=utf-8''b.mkv", '.mkv'),
      // As dart:io hands on letters outside ASCII, and a broken escape.
      ('attachment; filename="\u00e0\u00a4\u00ab.mkv"', '.mkv'),
      ('attachment; filename="100%.mkv"', '.mkv'),
    ]) {
      // More exact than a type that many a script says of everything.
      expect(
        of(type: 'video/mp4', disposition: disposition),
        ending,
        reason: disposition,
      );
    }
    for (final disposition in [
      '',
      'attachment',
      'attachment; filename=',
      'attachment; filename="film"',
      'attachment; filename="film.php"',
    ]) {
      expect(
        of(type: 'video/x-flv', disposition: disposition),
        '.flv',
        reason: disposition,
      );
    }
  });

  test('then the address, the likeliest first, and else it is .mp4', () {
    String of(List<String> addresses, {String? type}) =>
        endingOf(noise, type: type, addresses: addresses.map(Uri.parse));
    expect(of(['https://a.example/x/film.MKV?token=a.avi#b.ts']), '.mkv');
    expect(of(['https://a.example/get', 'https://b.example/f.webm']), '.webm');
    expect(of(['https://a.example/film%2Eavi']), '.avi');
    expect(of(['https://a.example/%E0%A4.avi']), '.avi');
    // Many a site calls every film that.
    expect(
      of(['https://a.example/f.mkv'], type: 'application/octet-stream'),
      '.mkv',
    );
    // What no film is called is nobody's word.
    for (final address in [
      'https://a.example/get.php',
      'https://a.example/film.exe',
      'https://a.example/film.mkv/',
      'https://a.example/film.',
      'https://films.mkv',
      'https://a.example',
    ]) {
      expect(of([address]), '.mp4', reason: address);
    }
    expect(endingOf(const []), '.mp4');
  });
}
