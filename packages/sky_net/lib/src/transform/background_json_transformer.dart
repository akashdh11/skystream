import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:meta/meta.dart';

import '../config/sky_net_extra.dart';

/// Turns a response body into the value a caller reads from `Response.data`,
/// and decodes a large body on a worker isolate instead of the calling one.
///
/// It gives the same shapes as dio's `FusedTransformer`, which the app used
/// before `sky_net`, so no caller sees a change:
///
/// * a JSON content type with `ResponseType.json` is parsed, and an empty body
///   is `null`;
/// * any other body is a `String`, and an empty one is `''`: that includes
///   JSON labelled `text/plain`, a 204 and `ResponseType.plain`;
/// * `ResponseType.bytes` is the body's `Uint8List`;
/// * `ResponseType.stream` is the `ResponseBody` itself, unread.
///
/// A request's own `responseDecoder` still decides what the text is. It is the
/// caller's function, so it runs on the calling isolate, and so does parsing
/// the text it gives back.
///
/// What differs is where the work runs. `FusedTransformer` as the app uses it
/// goes by the `Content-Length` header when there is one, and for a gzip answer
/// that is the compressed size: a small header on a large body parses on the UI
/// isolate. This transformer reads the whole body first (dart:io has already
/// removed gzip) and goes by its length: a body longer than [isolateThreshold]
/// bytes is decoded off the calling isolate, whether it is JSON or text.
class BackgroundJsonTransformer extends Transformer {
  /// Creates a transformer that decodes a body of more than [isolateThreshold]
  /// bytes off the calling isolate.
  ///
  /// [offIsolate] replaces the worker isolate, for tests: it receives the bytes
  /// of a body past the threshold and says whether to parse them as JSON
  /// (`json: true`) or to read them as text.
  BackgroundJsonTransformer({
    this.isolateThreshold = 64 * 1024,
    @visibleForTesting
    Future<Object?> Function(Uint8List bytes, {required bool json})? offIsolate,
  }) : _offIsolate = offIsolate ?? _decodeInWorker;

  /// A body of more than this many bytes is decoded off the calling isolate. A
  /// body of exactly this many bytes, or fewer, is decoded on it.
  ///
  /// Zero sends every non-empty body away.
  final int isolateThreshold;

  final Future<Object?> Function(Uint8List bytes, {required bool json})
  _offIsolate;

  @override
  Future<String> transformRequest(RequestOptions options) async =>
      Transformer.defaultTransformRequest(options, jsonEncode);

  /// Reads the body and shapes it as described on the class.
  ///
  /// When the request's `extra` holds [SkyNetExtra.keepRawBody] as `true`, the
  /// body's bytes are left in the same `extra` under [SkyNetExtra.rawBody]
  /// once they are decoded, for the HTTP cache to store. They are the bytes
  /// after dart:io has removed gzip, as the decoder saw them, not a
  /// re-encoding of the text. A body that arrived in one chunk is that chunk,
  /// not a copy of it, and for `ResponseType.bytes` it is also the list the
  /// caller gets as `data`: copy the bytes before changing them or giving them
  /// a second owner.
  ///
  /// A decode that runs past `RequestOptions.transformTimeout` fails with a
  /// `DioExceptionType.transformTimeout` error, as it does under
  /// `FusedTransformer`. Only a decode off the calling isolate can be timed:
  /// the worker is left to finish and its answer is dropped.
  @override
  Future<dynamic> transformResponse(
    RequestOptions options,
    ResponseBody responseBody,
  ) async {
    // A stream is the caller's to read: nothing is consolidated or decoded.
    if (options.responseType == ResponseType.stream) {
      return responseBody;
    }
    final bytes = await _consolidate(responseBody.stream);
    final data = await _shape(options, responseBody, bytes);
    if (options.extra[SkyNetExtra.keepRawBody] == true) {
      options.extra[SkyNetExtra.rawBody] = bytes;
    }
    return data;
  }

  Future<Object?> _shape(
    RequestOptions options,
    ResponseBody responseBody,
    Uint8List bytes,
  ) async {
    final responseType = options.responseType;
    if (responseType == ResponseType.bytes) {
      return bytes;
    }
    final json =
        Transformer.isJsonMimeType(
          responseBody.headers[Headers.contentTypeHeader]?.first,
        ) &&
        responseType == ResponseType.json;

    final decoder = options.responseDecoder;
    if (decoder != null) {
      final text = await decoder(
        bytes,
        options,
        responseBody..stream = const Stream<Uint8List>.empty(),
      );
      return json && text != null && text.isNotEmpty ? jsonDecode(text) : text;
    }
    if (bytes.isEmpty) {
      return json ? null : '';
    }
    if (bytes.length > isolateThreshold) {
      return _decodeAway(options, bytes, json: json);
    }
    return _decode(bytes, json: json);
  }

  Future<Object?> _decodeAway(
    RequestOptions options,
    Uint8List bytes, {
    required bool json,
  }) {
    final work = _offIsolate(bytes, json: json);
    final timeout = options.transformTimeout;
    if (timeout == null || timeout <= Duration.zero) {
      return work;
    }
    return work.timeout(
      timeout,
      onTimeout: () => throw DioException.transformTimeout(
        timeout: timeout,
        requestOptions: options,
        error: TimeoutException(
          'Decoding the response body took longer than $timeout.',
          timeout,
        ),
      ),
    );
  }
}

/// All the chunks of [stream] as one list. A body that arrives in one chunk is
/// that chunk, not a copy of it.
Future<Uint8List> _consolidate(Stream<Uint8List> stream) async {
  final builder = BytesBuilder(copy: false);
  await for (final chunk in stream) {
    builder.add(chunk);
  }
  return builder.takeBytes();
}

/// UTF-8 straight to JSON in one pass, as `FusedTransformer` does it. Malformed
/// UTF-8 is an error here.
final Converter<List<int>, Object?> _utf8Json = const Utf8Decoder().fuse(
  const JsonDecoder(),
);

/// Decodes [bytes] on the isolate that runs it, in the one way the calling
/// isolate and the worker both use, so that they cannot disagree.
///
/// As JSON, malformed UTF-8 fails. As text it becomes U+FFFD, as under
/// `FusedTransformer`.
Object? _decode(Uint8List bytes, {required bool json}) =>
    json ? _utf8Json.convert(bytes) : utf8.decode(bytes, allowMalformed: true);

/// The default for the `offIsolate` parameter of
/// [BackgroundJsonTransformer.new]: decodes [bytes] on a worker isolate.
///
/// The bytes cross as a [TransferableTypedData]: making it copies them once, and
/// the worker takes it over without copying them again. `Isolate.run` hands the
/// answer back by `Isolate.exit`, which does not copy it either. The closure
/// holds nothing but the transferable and the flag, so it can be sent.
Future<Object?> _decodeInWorker(Uint8List bytes, {required bool json}) {
  final handoff = TransferableTypedData.fromList([bytes]);
  return Isolate.run(
    () => _decodeHandoff(handoff, json: json),
    debugName: 'sky_net decode',
  );
}

Object? _decodeHandoff(TransferableTypedData handoff, {required bool json}) =>
    _decode(handoff.materialize().asUint8List(), json: json);
