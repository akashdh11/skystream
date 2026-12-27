/// The network symbols the player uses keep their types (plan 1H, task 1H-13).
///
/// A function that gains a parameter or returns another type, or a constant that
/// changes type, stops this file compiling.
///
/// Each symbol is held as the type the player relies on, and is imported from
/// the file the player imports it from.
library;

import 'package:dio/dio.dart' show Dio;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/dio_client_provider.dart';
import 'package:skystream/core/network/link_probe_service.dart';

void main() {
  test('network files keep what the player imports', () {
    Dio dio(ProviderContainer c) => c.read(dioClientProvider);
    const String ua = kDefaultBrowserUserAgent;
    final Map<String, String> Function(Uri, Map<String, String>) withClearance =
        Clearance.instance.withClearance;
    final bool ready = Clearance.instance.isReady;
    const List<HlsVariant> Function(String) variants = hlsVariantsOf;
    const String Function(int) label = resolutionLabelFor;
    const int sniff = kProbeSniffBytes;
    const bool Function(String?, List<int>) page = isWebPage;
    const bool Function(Uri, String?, List<int>) playlist = isPlaylist;
    const bool Function(String?) maybePage = mayBeWebPage;
    expect([
      dio,
      ua,
      withClearance,
      ready,
      variants,
      label,
      sniff,
      page,
      playlist,
      maybePage,
    ], hasLength(10));
  });
}
