// What a test reads of the errors a link raises: the reports made through
// `FlutterError.onError` while it runs, and which of them come from outside
// the app. deep_link_test.dart and title_route_test.dart read a link whose
// query does not decode through them (1E Ruling 55).
import 'package:flutter/foundation.dart' show FlutterError, FlutterErrorDetails;

/// The errors reported through `FlutterError.onError` while [body] runs. They
/// are kept here instead of failing the test, and the handler is put back
/// before [body]'s caller goes on: the binding checks it before any tear-down.
Future<List<FlutterErrorDetails>> reportsDuring(
  Future<void> Function() body,
) async {
  final reports = <FlutterErrorDetails>[];
  final original = FlutterError.onError;
  FlutterError.onError = reports.add;
  try {
    await body();
  } finally {
    FlutterError.onError = original;
  }
  return reports;
}

/// Whether [report] is one of the two that a query which does not decode
/// raises outside the app: go_router's information provider, or the
/// framework's inherited `WidgetsBindingObserver.didPushRouteInformation`.
///
/// It knows them by a file and a method on the report's stack, go_router
/// 18.1.3's and the framework's: an upgrade that moves either is fixed here,
/// for every test that reads a link's reports.
bool outsideTheApp(FlutterErrorDetails report) {
  final stack = report.stack.toString();
  return report.exception is FormatException &&
      (stack.contains('package:go_router/src/information_provider.dart') ||
          stack.contains('WidgetsBindingObserver.didPushRouteInformation'));
}
