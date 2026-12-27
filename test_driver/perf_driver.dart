/// The perf suites' driver, run on the host by `flutter drive`, with the whole
/// command that each suite's header gives (`integration_test/perf/*_test.dart`):
/// the flavor, `--no-dds`, and on Android `--keep-app-running` and the
/// force-stop after it. It writes what a suite reported to `build/perf/`, where
/// `tool/perf/compare.dart` reads it, and it writes it when a test failed too.
// A note on what was not written goes to the drive's output, as
// integrationDriver's own lines do.
// ignore_for_file: avoid_print
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_driver/flutter_driver.dart';
import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  responseDataCallback: writePerfResults,
  writeResponseOnFailure: true,
);

/// Writes a suite's report data to [directory]:
/// - each timeline that `traceAction` recorded, which it keeps under its
///   `reportKey` as a map holding `traceEvents`, as `<key>.timeline.json`,
///   with its [TimelineSummary] as `<key>.timeline_summary.json`: each hold's
///   `<name>_hold_timeline`, as `home_hold_timeline`, and ui_isolate_test's
///   opt-in `ui_after_start`;
/// - every other entry whose value is a map, as `<key>.perf.json`, holding
///   `{"name": key, "metrics": value}`.
///
/// Other values, such as screenshots, are skipped. A timeline with nothing to
/// summarise, such as no frames or frames with no raster events, has no
/// summary: it is noted, and the other entries are still written.
Future<void> writePerfResults(
  Map<String, dynamic>? data, {
  String directory = 'build/perf',
}) async {
  for (final MapEntry(:key, :value) in (data ?? const {}).entries) {
    if (value is! Map<String, dynamic>) continue;
    if (value['traceEvents'] is List) {
      try {
        await TimelineSummary.summarize(Timeline.fromJson(value))
            .writeTimelineToFile(
              key,
              destinationDirectory: directory,
              pretty: true,
            );
      } on StateError catch (e) {
        // TimelineSummary throws when the timeline lacks the events a
        // statistic needs: no frames, or frames with no raster events.
        print('perf_driver: $key has nothing to summarise: $e');
      }
    } else {
      final file = File('$directory/$key.perf.json');
      await file.parent.create(recursive: true);
      await file.writeAsString(
        const JsonEncoder.withIndent('  ')
            .convert({'name': key, 'metrics': value}),
      );
    }
  }
}
