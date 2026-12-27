import 'package:dio/dio.dart';

import 'doh_adapter.dart';

/// The client a `DohResolver` sends its lookups through when it is given
/// none: dio with a 5 second connect and receive timeout, over a [DohAdapter].
/// Idle connections close after 3 s, which was dio's own default for a client it
/// makes itself, and v2's DoH client had that (1H's Ruling 35 (d)).
Dio dohTransport() => Dio(
  BaseOptions(
    connectTimeout: const Duration(seconds: 5),
    receiveTimeout: const Duration(seconds: 5),
  ),
)..httpClientAdapter = DohAdapter();
