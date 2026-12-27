// What the tests of code that logs through talker share (backlog g13): a
// `testWidgets` that keeps the log off the console and talker's history clean,
// one that keeps start-up's summary line off it (backlog g31c), readers of what
// was logged, and the check that nothing logged holds a secret (plan 3A).
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/logger/app_logger.dart'
    show kAppLogHistoryLimit, talker;
import 'package:talker/talker.dart' as talker_api show LogLevel, TalkerData;

/// A `testWidgets` for a test of code that logs: `debugPrint` is silenced for
/// its body, and talker's history is empty at the start of it.
///
/// The code under test logs what it cannot do through talker, which prints
/// outside a release build, and the test reads the lines from talker's history
/// ([loggedData], [loggedMessages]). Both are put back inside the body, in a
/// `finally`: the test binding checks the debug variables before the tear-downs
/// run.
void testLogging(
  String description,
  Future<void> Function(WidgetTester tester) body,
) {
  testWidgets(description, (tester) async {
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    talker.cleanHistory();
    try {
      await body(tester);
    } finally {
      debugPrint = originalDebugPrint;
      talker.cleanHistory();
    }
  });
}

/// A `testWidgets` whose body keeps start-up's summary off the console: the
/// `Startup: firstFrame 12 ms · ...` line that start-up logs once it is complete,
/// which a test of the app that pumps past its first idle moment comes to.
///
/// Only that line is dropped. Everything else is printed as before, a warning
/// or an error that start-up logs included, and a failure of the body is
/// reported as before: flutter_test reports it after the body, with its own
/// `debugPrint` back. Talker's history keeps the summary, for a test that reads
/// it. `debugPrint` is put back inside the body, in a `finally`, as in
/// [testLogging].
void testWidgetsWithoutStartupSummary(
  String description,
  Future<void> Function(WidgetTester tester) body,
) {
  testWidgets(description, (tester) async {
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null && _startupSummary.hasMatch(message)) return;
      originalDebugPrint(message, wrapWidth: wrapWidth);
    };
    try {
      await body(tester);
    } finally {
      debugPrint = originalDebugPrint;
    }
  });
}

/// Start-up's summary as talker prints it: an info line whose message starts
/// with `Startup: `, as in `[info] | 20:35:58 959ms | Startup: firstFrame 11 ms`.
final RegExp _startupSummary = RegExp(r'\[info\] \| [^|\n]* \| Startup: ');

/// What talker logged at [level] so far, oldest first, as talker keeps it: the
/// message with its exception and stack.
List<talker_api.TalkerData> loggedData(talker_api.LogLevel level) => [
  for (final data in talker.history)
    if (data.logLevel == level) data,
];

/// The messages talker logged at [level] so far, oldest first.
List<String> loggedMessages(talker_api.LogLevel level) => [
  for (final data in loggedData(level)) data.message ?? '',
];

/// Fails the test when anything talker has logged holds one of [needles]: the
/// message, the exception, the error or the stack trace of any entry in its
/// history, each read whole as text.
///
/// The history holds the same text as the log ring and the log file, but only
/// the newest [kAppLogHistoryLimit] entries. So a history that has reached
/// its limit fails the check, since an entry it may have dropped can't be
/// read: a test empties the history where its checked scope starts, and
/// checks before the scope logs that many lines.
///
/// A needle is a secret, or a piece of one: a planted key, `api_key`, an
/// address's path or port. So a failure names each entry, by its place in the
/// history and its level, with the field and the needle's place in [needles],
/// and quotes neither the needle nor the entry. An empty needle, which every
/// text holds, fails at once.
void expectLogHoldsNone(Iterable<String> needles) {
  final sought = needles.toList();
  for (final (place, needle) in sought.indexed) {
    if (needle.isEmpty) fail('needle $place is empty, which every text holds');
  }
  if (talker.history.length >= kAppLogHistoryLimit) {
    fail(
      "talker's history is full, at $kAppLogHistoryLimit entries, so an entry "
      'it dropped cannot be read: empty it where the checked scope starts, and '
      'check before the scope logs that many lines',
    );
  }
  final found = <String>[];
  for (final (entry, data) in talker.history.indexed) {
    final fields = {
      'message': data.message,
      'exception': data.exception?.toString(),
      'error': data.error?.toString(),
      'stack': data.stackTrace?.toString(),
    };
    for (final MapEntry(key: field, value: text) in fields.entries) {
      if (text == null) continue;
      for (final (place, needle) in sought.indexed) {
        if (text.contains(needle)) {
          found.add(
            'entry $entry (${data.logLevel?.name ?? 'no level'}): its $field '
            'holds needle $place',
          );
        }
      }
    }
  }
  expect(found, isEmpty, reason: 'talker logged what no line may hold');
}
