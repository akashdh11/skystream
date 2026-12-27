import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';

void main() {
  List<int> head(String text) => utf8.encode(text);

  test('only what is called a text, or nothing, may be a web page', () {
    for (final type in [null, '', ' Text/HTML; charset=utf-8', 'text/plain']) {
      expect(mayBeWebPage(type), isTrue, reason: '$type');
    }
    for (final type in ['video/mp4', 'application/octet-stream']) {
      expect(mayBeWebPage(type), isFalse, reason: type);
    }
  });

  test('a web page is told by its first bytes', () {
    for (final page in [
      '<!DOCTYPE html><html>',
      '\ufeff\n  <html lang="en">',
      '<!-- a --> <!-- b\n --><head>',
      '<body>',
    ]) {
      expect(isWebPage('text/html', head(page)), isTrue, reason: page);
      expect(isWebPage(null, head(page)), isTrue, reason: page);
      // A video type is taken at its word.
      expect(isWebPage('video/mp4', head(page)), isFalse, reason: page);
    }
    for (final other in ['#EXTM3U', '{"a":1}', '<htmlx>', '']) {
      expect(isWebPage('text/html', head(other)), isFalse, reason: other);
    }
    // Bytes that are no text at all.
    expect(isWebPage(null, [0, 0, 0, 24, 0xff, 0xfe]), isFalse);
  });

  test(
    'a page of nothing but comments is no web page, and is told at once',
    () {
      // A pattern that tries each way to split them never comes to an end.
      for (final text in ['<!---->' * 2000, '${'<!-- a -->\n' * 1500}film']) {
        final watch = Stopwatch()..start();
        expect(isWebPage(null, head(text)), isFalse);
        expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
      }
      expect(isWebPage(null, head('${'<!-- a -->' * 1500}<html>')), isTrue);
      // A comment that begins like its end, and one that never ends.
      expect(isWebPage(null, head('<!--><html>--><body>')), isTrue);
      expect(isWebPage(null, head('<!-- <html>')), isFalse);
    },
  );

  test('an archive is told by its first bytes', () {
    const archives = {
      'a ZIP': [0x50, 0x4b, 0x03, 0x04],
      'an empty ZIP': [0x50, 0x4b, 0x05, 0x06],
      'a ZIP in parts': [0x50, 0x4b, 0x07, 0x08],
      'a RAR': [0x52, 0x61, 0x72, 0x21, 0x1a, 0x07],
      'a 7z': [0x37, 0x7a, 0xbc, 0xaf, 0x27, 0x1c],
    };
    archives.forEach((what, start) {
      expect(isArchive(start), isTrue, reason: what);
      expect(isArchive([...start, 0xff, 0xfb]), isTrue, reason: what);
      expect(isArchive(start.sublist(1)), isFalse, reason: what);
      expect(isArchive(start.sublist(0, 3)), isFalse, reason: what);
      expect(start.length, lessThanOrEqualTo(kArchiveSniffBytes));
    });
    for (final other in [
      <int>[],
      head('PK is how this film begins'),
      head('Rar'),
      // MP4, and MKV.
      [0, 0, 0, 0x20, ...head('ftypisom')],
      [0x1a, 0x45, 0xdf, 0xa3, 0x01, 0x00],
    ]) {
      expect(isArchive(other), isFalse, reason: '$other');
    }
  });

  test('a playlist is told by its address, its type or its first bytes', () {
    final plain = Uri.parse('https://a.example/get?u=x.m3u8');
    for (final address in ['/a/Master.M3U8?t=1', '/a/manifest.mpd']) {
      expect(isPlaylist(plain.resolve(address), null, const []), isTrue);
    }
    for (final type in [
      'application/vnd.apple.mpegurl',
      'audio/x-MpegURL',
      'application/dash+xml',
    ]) {
      expect(isPlaylist(plain, type, const []), isTrue, reason: type);
    }
    for (final text in ['\ufeff#EXTM3U\n', '<?xml version="1.0"?><MPD>']) {
      expect(isPlaylist(plain, 'text/html', head(text)), isTrue, reason: text);
    }
    expect(isPlaylist(plain, 'video/mp4', head('<html>')), isFalse);
  });
}
