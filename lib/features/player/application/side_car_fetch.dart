/// How the player reads a subtitle file: from this device, or over the
/// network with the headers it came with.
library;

import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/source_reader.dart';
import '../domain/side_car_subtitles.dart';

/// How long a subtitle file may take to answer, and to go on once it has begun.
const Duration _kTimeout = Duration(seconds: 20);

/// The most of a subtitle file that is read. Files run to kilobytes, a large
/// SubStation Alpha script with styling to a few megabytes.
const int _kMaxBytes = 16 * 1024 * 1024;

/// The fetch [SideCarSubtitles] reads files with. A provider so a test can
/// serve files from memory.
final sideCarFetchProvider = Provider<SideCarFetch>(
  (ref) =>
      (url, headers) =>
          fetchSideCar(ref.read(sourceReaderProvider), url, headers),
);

/// Reads the subtitle file at [url] - a `file:` one from this device, an
/// `http(s):` one with [reader] and [headers] - or null when it cannot be had.
Future<List<int>?> fetchSideCar(
  SourceReader reader,
  Uri url,
  Map<String, String>? headers,
) async {
  if (url.scheme == 'file') {
    try {
      return await File.fromUri(url).readAsBytes();
    } on FileSystemException {
      return null;
    }
  }
  if (!url.scheme.startsWith('http')) return null;
  final body = await reader.open(url, headers ?? const {}, patience: _kTimeout);
  if (body == null) return null;
  final bytes = BytesBuilder(copy: false);
  try {
    await for (final chunk in body) {
      bytes.add(chunk);
      // An address that turns out to be a video is abandoned rather than read
      // into memory whole.
      if (bytes.length > _kMaxBytes) return null;
    }
  } catch (_) {
    return null;
  }
  return bytes.takeBytes();
}
