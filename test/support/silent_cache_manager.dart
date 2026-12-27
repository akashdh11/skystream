// A cache manager that never answers (plan 3B, Ruling 3B-68): what a test of
// a screen with art hands its NfArtworkScope, so that every picture stays
// loading and nothing is fetched. It keeps every fetch it is asked for.
import 'dart:async' show StreamController;

import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show BaseCacheManager, FileResponse;
import 'package:flutter_test/flutter_test.dart' show Fake;

/// A [BaseCacheManager] that never answers: a picture stays loading, and
/// every fetch it was asked for is kept in [asked], with its headers.
final class SilentCacheManager extends Fake implements BaseCacheManager {
  /// Every fetch asked for, in order: its URL and its headers.
  final asked = <({String url, Map<String, String>? headers})>[];

  /// The URL of every fetch asked for, in order.
  List<String> get askedUrls => [for (final fetch in asked) fetch.url];

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) {
    asked.add((url: url, headers: headers));
    return StreamController<FileResponse>().stream;
  }
}
