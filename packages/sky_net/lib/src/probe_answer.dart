/// Reading what a link answered with, for the checks that decide whether a
/// source is worth opening.
///
/// A status code says only that something answered. PodCloud's 10Gbps buttons
/// answer 200 with a link generator - a web page whose script sends a browser
/// on to the file - and a player handed one gets a page, not a video. The
/// first kilobyte of an answer tells the two apart.
library;

import 'dart:convert';

/// How much of an answer the checks read: enough for a page's `<!doctype
/// html>` or a playlist's `#EXTM3U`, which both come first.
const int kProbeSniffBytes = 1024;

/// Whether [contentType] leaves room for a web page, so an answer's first
/// bytes are worth reading. A video type is taken at its word.
bool mayBeWebPage(String? contentType) {
  final type = contentType?.toLowerCase().trim() ?? '';
  return type.isEmpty || type.contains('html') || type.startsWith('text/');
}

/// Whether an answer is a web page rather than something to play.
///
/// Judged on its first bytes, not its type alone: a script that serves an HLS
/// playlist often never sets a type, and the default is text/html.
bool isWebPage(String? contentType, List<int> head) {
  if (!mayBeWebPage(contentType)) return false;
  final text = _leading(head);
  // Comments may come first. They are skipped one by one: a pattern that does
  // it tries every way to split them, and a page of nothing else would hold it
  // up for ever.
  var at = 0;
  while (text.startsWith('<!--', at)) {
    final end = text.indexOf('-->', at + 4);
    if (end < 0) return false;
    at = _behindSpace.matchAsPrefix(text, end + 3)!.end;
  }
  return _pageStart.matchAsPrefix(text, at) != null;
}

/// Whether [url] is an HLS or DASH playlist, which a player seeks in by
/// segment: byte ranges do not matter to it.
bool isPlaylist(Uri url, String? contentType, List<int> head) {
  final path = url.path.toLowerCase();
  if (path.endsWith('.m3u8') || path.endsWith('.mpd')) return true;
  final type = contentType?.toLowerCase() ?? '';
  if (type.contains('mpegurl') || type.contains('dash+xml')) return true;
  final text = _leading(head);
  return text.startsWith('#extm3u') || text.contains('<mpd');
}

/// How much of an answer [isArchive] needs.
const int kArchiveSniffBytes = 6;

/// Whether an answer begins as a ZIP, a RAR or a 7z file does. Some hosts have
/// one where a film should be and give it out as bytes of no type, which an
/// engine may take for sound.
bool isArchive(List<int> head) => _archiveStarts.any(
  (start) =>
      head.length >= start.length &&
      start.indexed.every((byte) => head[byte.$1] == byte.$2),
);

const List<List<int>> _archiveStarts = [
  // ZIP: with a file in it, with none, and one of several parts.
  [0x50, 0x4b, 0x03, 0x04],
  [0x50, 0x4b, 0x05, 0x06],
  [0x50, 0x4b, 0x07, 0x08],
  // RAR.
  [0x52, 0x61, 0x72, 0x21, 0x1a, 0x07],
  // 7z.
  [0x37, 0x7a, 0xbc, 0xaf, 0x27, 0x1c],
];

/// A document's opening tag.
final RegExp _pageStart = RegExp(r'<(?:!doctype\s+html|html|head|body)\b');

final RegExp _behindSpace = RegExp(r'\s*');

String _leading(List<int> head) => utf8
    .decode(head, allowMalformed: true)
    .replaceFirst('﻿', '')
    .trimLeft()
    .toLowerCase();
