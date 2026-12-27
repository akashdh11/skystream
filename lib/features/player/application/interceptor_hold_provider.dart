import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;

/// Keeps the extension loaded whose interceptor a stream plays through, until
/// the answer is called: once, when nothing plays the stream any more. Null
/// when that interceptor is gone, with the extension that had it: only new
/// links bring another.
typedef HoldInterceptor = Future<void Function()?> Function(String handle);

/// How the player holds an extension for an engine that takes its interceptor
/// by itself. For any other engine the local proxy does. A provider, so a
/// screen test can answer for the extensions.
final interceptorHoldProvider = Provider<HoldInterceptor>(
  (ref) => (handle) async {
    final hold = await ref
        .read(cloudStreamRuntimeProvider)
        .holdVideo(handle, endpoint: false);
    return hold?.close;
  },
);
