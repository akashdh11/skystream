import 'dart:async' show StreamController;

import 'package:file/file.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart' show Fake;

/// A cache manager for artwork tests: it answers from [files] and records what
/// it was asked.
///
/// [files] gives each URL the files `getFileStream` yields for it, in order,
/// each as a `FileInfo` from the cache: a stale copy first and the refreshed
/// one after it, as the real manager yields them, so that a test that gives a
/// URL two files can tell which one a provider took.
///
/// A URL with no entry in [files] is a 404, as the real manager reports one: the
/// stream ends in an `HttpExceptionWithStatus` with status 404, and a load of a
/// missing file fails and is never left waiting. A URL with an empty list is a
/// stream that ends with no file.
///
/// Only `getFileStream` and `removeFile` are answered. Any other call fails,
/// which `Fake` does.
class FakeArtworkCacheManager extends Fake implements BaseCacheManager {
  FakeArtworkCacheManager({Map<String, List<File>>? files})
    : files = files ?? {};

  /// The files to yield, by URL. A test may add to it after the fake is made.
  final Map<String, List<File>> files;

  /// Every call of `getFileStream`, in order: the URL and the headers it was
  /// given.
  final List<({String url, Map<String, String>? headers})> requests = [];

  /// The URL of every call of `getFileStream`, in order.
  List<String> get requestedUrls => [for (final r in requests) r.url];

  /// The key of every call of `removeFile`, in order: the files a reader took
  /// out of the cache because they did not decode. A removal changes nothing in
  /// [files]: a test that wants the next answer to differ sets it.
  final List<String> removed = [];

  @override
  Future<void> removeFile(String key) async {
    removed.add(key);
  }

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) {
    requests.add((url: url, headers: headers));
    final found = files[url];
    if (found == null) {
      return Stream<FileResponse>.error(
        HttpExceptionWithStatus(
          404,
          'Invalid statusCode: 404',
          uri: Uri.parse(url),
        ),
      );
    }
    return Stream<FileResponse>.fromIterable([
      for (final file in found)
        // From the cache, and valid for ever: a provider reads neither.
        FileInfo(file, FileSource.Cache, DateTime.utc(2100), url),
    ]);
  }
}

/// A fake cache manager that answers some URLs with a stream of its own, and
/// leaves the rest to the fake.
///
/// A test overrides [streamFor]: the stream for a URL, or null to have the fake
/// answer it. An answer that waits for something and then answers as the fake
/// does asks [fakeStream] for the second part. The fake records the requests it
/// answers, and not the ones that [streamFor] does.
abstract class ScriptedArtworkCacheManager extends FakeArtworkCacheManager {
  ScriptedArtworkCacheManager({super.files});

  /// The stream that answers [url], or null for the fake's own answer.
  Stream<FileResponse>? streamFor(String url, Map<String, String>? headers);

  /// What the fake answers [url] with: the files it holds under it, or a 404.
  Stream<FileResponse> fakeStream(String url, {Map<String, String>? headers}) =>
      super.getFileStream(url, headers: headers);

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) =>
      streamFor(url, headers) ??
      super.getFileStream(
        url,
        key: key,
        headers: headers,
        withProgress: withProgress,
      );
}

/// A cache manager that never answers: every URL's stream waits for ever, so
/// its artwork stays loading, and the image cache tracks it as pending. It
/// records each request in [requests], with its headers, as the fake records
/// its own, so [requestedUrls] gives the URLs (plan 3C, Ruling 3C-67: the
/// hero tests' one never-answering host).
class NeverAnsweringCacheManager extends ScriptedArtworkCacheManager {
  @override
  Stream<FileResponse>? streamFor(String url, Map<String, String>? headers) {
    requests.add((url: url, headers: headers));
    return StreamController<FileResponse>().stream;
  }
}
