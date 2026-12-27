// The root's one recording clearance hook (plan 3A, M15): what the app's
// tests read to check that a request skipped the bot-check clearance. Task
// 3A-9 moves app_extension_http_test.dart's private copy here; debrid's test
// keeps its own.
import 'package:dio/dio.dart' show Dio, Interceptor, InterceptorsWrapper;
import 'package:sky_net/sky_net.dart' show ClearanceHook;

/// A clearance hook that is ready at once, and whose interceptor notes each
/// request's `extra` and adds nothing.
///
/// A test gives it to `clearanceHookProvider`, so `skyDioProvider`'s client
/// stays off the app's real clearance, and reads whether each request carried
/// the clearance's opt-out, `skipClearanceExtra`.
///
/// The interceptor sees what the client's clearance gate sees: each request
/// that reaches the network, a retry and the one call that coalesced GETs
/// share among them, and no answer the cache gave.
final class RecordingClearanceHook implements ClearanceHook {
  final List<Map<String, Object?>> _extras = [];

  /// The `extra` of each request, in the order they were sent, each a copy
  /// taken as the request passed.
  List<Map<String, Object?>> get extras => List.unmodifiable(_extras);

  late final Interceptor _interceptor = InterceptorsWrapper(
    onRequest: (options, handler) {
      _extras.add(Map.of(options.extra));
      handler.next(options);
    },
  );

  @override
  Future<void> ready() async {}

  @override
  Interceptor? interceptorFor(Dio dio) => _interceptor;
}
