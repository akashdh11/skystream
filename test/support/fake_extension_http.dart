// A fake of the extension runtimes' HTTP port for the root tests of the app's
// wiring: it answers 404 to every address unless it is given a body for it,
// and records every request it was sent, so a test can tell that nothing went
// out. (sky_extensions' own rigs are not exported.)
import 'dart:convert' show utf8;
import 'dart:isolate' show TransferableTypedData;
import 'dart:typed_data' show Uint8List;

import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, ExtensionHttp, ExtensionHttpRequest, ExtensionHttpResponse;

final class FakeExtensionHttp implements ExtensionHttp {
  /// Every request sent, in order.
  final requests = <ExtensionHttpRequest>[];

  final _bodies = <String, String>{};

  /// Answers 200 with [body] to every request for [url].
  void answer(Uri url, String body) => _bodies['$url'] = body;

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) async {
    requests.add(request);
    final body = _bodies['${request.url}'];
    final bytes = Uint8List.fromList(utf8.encode(body ?? ''));
    return ExtensionHttpResponse(
      statusCode: body == null ? 404 : 200,
      headers: const {
        'content-type': ['application/json; charset=utf-8'],
      },
      finalUrl: request.url,
      body: TransferableTypedData.fromList([bytes]),
      head: bytes,
    );
  }
}
