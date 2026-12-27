import 'dart:async';
import 'dart:ui' show Rect;

import 'package:sky_core/sky_core.dart' show CrashRecord, CrashStore;
import 'package:skystream/common/diagnostics/report_outlets.dart'
    show ReportOutlets;

/// The ways a report leaves the app, which keep what was [sent] and send
/// nothing.
final class FakeReportOutlets implements ReportOutlets {
  final List<({String way, String name, String text, Rect? from})> sent = [];

  /// What stood in the bar of each window that asked where to save.
  final List<String> titles = [];

  /// What the next one answers with (a name or null, now or later), or fails
  /// with (anything else).
  Object? answer = 'report.txt';

  Future<String?> _send(String way, String name, String text, [Rect? from]) {
    sent.add((way: way, name: name, text: text, from: from));
    return switch (answer) {
      final Completer<String?> later => later.future,
      final String? said => Future.value(said),
      final Object fault => Future.error(fault),
    };
  }

  @override
  Future<void> share(String name, String text, {required Rect? from}) =>
      _send('share', name, text, from);

  @override
  Future<String?> save(String name, String text, {required String title}) {
    titles.add(title);
    return _send('save', name, text);
  }

  @override
  Future<String> keep(String name, String text) async =>
      (await _send('keep', name, text))!;
}

/// A store of crashes without one.
final class NoCrashes implements CrashStore {
  @override
  Future<List<CrashRecord>> recent({int limit = 20}) async => const [];

  @override
  Future<void> record(CrashRecord r) async {}

  @override
  Future<bool> clear() async => true;
}
