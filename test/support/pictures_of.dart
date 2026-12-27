import 'dart:typed_data';

import 'package:dio/dio.dart';

/// A web where every address is a picture of [bytes] bytes, for a test that
/// fills the artwork cache as the app does: only a download leaves the length
/// in the cache's record, and gives a picture fetched anew a new file.
final class PicturesOf implements HttpClientAdapter {
  PicturesOf(this.bytes);

  int bytes;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromBytes(
    Uint8List(bytes),
    200,
    headers: {
      'content-type': ['image/jpeg'],
      'cache-control': ['max-age=86400'],
    },
  );

  @override
  void close({bool force = false}) {}
}
