/// The compatibility suite's row model (plan 2K, Task 2K-7; Ruling 2K-2):
/// one extension's row of spec §11's five checks (install, load, search,
/// open a title, return sources), each passed, failed, skipped or not
/// applicable, and the `COMPAT` line the suites print for it. Both layers
/// make their rows with it: the offline layer's host tests (`test/compat/`)
/// and the device suite (`integration_test/compat/`), each through the row
/// drivers in `compat_rows.dart`.
///
/// - **A check the system lacks** is not applicable, never a pass: a row is
///   made with the checks its system has, and the rest read `n/a`.
/// - **A check after a failed or skipped one** is skipped "after" the first
///   check that failed or was skipped ("after search"), and its body never
///   runs.
/// - **A row its suite rules on before it runs** (a pinned row's fate, no
///   network) reads the reason in every check it has: [CompatRow.skipAll],
///   [CompatRow.failAll].
/// - **A row passes** when every check it has passed. It fails when one
///   failed, and is skipped otherwise.
/// - **A reason** is a fixed phrase or an error's type, never an error's
///   message, which can hold an address.
///
/// The line, one per row:
///
/// ```text
/// COMPAT {"row":"<system>:<name>","outcome":"passed|failed|skipped",
///   "install":…,"load":…,"search":…,"open":…,"sources":…,"note":…}
/// ```
///
/// on one line. A passed check is `{"ms":…}`, with `"count"` when it counted
/// something; the others are `{"failed":"<reason>"}`,
/// `{"skipped":"<reason>"}` and `"n/a"`. `note` is there only when the row
/// has one. The suite's last line is [compatSummary]'s.
library;

import 'dart:convert' show jsonEncode;

import 'package:sky_core/sky_core.dart' show ExtensionSystem;

/// Spec §11's five checks, in the order a row runs them and its line lists
/// them.
enum CompatCheck { install, load, search, open, sources }

/// What came of one check of a row.
sealed class CompatResult {
  const CompatResult();
}

/// The check passed, in [ms], having found [count] things (titles,
/// providers, links) when it counted: null when it counted nothing, as a
/// run that ended well with no link counts none (Ruling 2K-38).
final class CompatPassed extends CompatResult {
  const CompatPassed(this.ms, {this.count});

  final int ms;
  final int? count;
}

/// The check failed: [reason] is a fixed phrase or an error's type.
final class CompatFailed extends CompatResult {
  const CompatFailed(this.reason);

  final String reason;
}

/// The check was not run: [reason] says why, a fixed phrase.
final class CompatSkipped extends CompatResult {
  const CompatSkipped(this.reason);

  final String reason;
}

/// The row's system has no such check.
final class CompatNotApplicable extends CompatResult {
  const CompatNotApplicable();
}

/// What a row came to as a whole.
enum CompatOutcome { passed, failed, skipped }

/// A check's failure in a fixed phrase of its driver's: a [CompatRow.run]
/// body that throws one fails its check with [reason], where any other throw
/// fails it with the error's type. For a failure no error's type would say,
/// such as a plugin's screen the row had to close. [reason] is a constant,
/// never built from an error's message or an address.
final class CompatCheckFailed implements Exception {
  const CompatCheckFailed(this.reason);

  final String reason;

  @override
  String toString() => 'CompatCheckFailed: $reason';
}

/// One extension's row of checks (Ruling 2K-2), run one at a time by its
/// driver through [run], or skipped or failed whole by its suite through
/// [skipAll] or [failAll].
final class CompatRow {
  /// A row of [system]'s extension [name], which has [checks]: the rest are
  /// not applicable. A row with no check is an [ArgumentError]: it would pass
  /// having proved nothing.
  CompatRow(this.system, this.name, {required Set<CompatCheck> checks})
    : _checks = Set.unmodifiable(checks) {
    if (checks.isEmpty) {
      throw ArgumentError.value(checks, 'checks', 'a row has a check at least');
    }
  }

  /// The skip of a check the row has that its driver never ran, with nothing
  /// failed or skipped before it.
  static const _notRun = CompatSkipped('not run');

  /// The extension's system: its line's row id starts with its name.
  final ExtensionSystem system;

  /// What the row calls the extension, after its system in the line's row
  /// id.
  final String name;

  /// What the line says besides the checks, when anything: "rebuilt at the
  /// same version", say.
  String? note;

  final Set<CompatCheck> _checks;

  /// The results recorded so far, in the order they were.
  final _recorded = <CompatCheck, CompatResult>{};

  /// `<system>:<name>`.
  String get _id => '${system.name}:$name';

  /// Every check, in [CompatCheck]'s order:
  /// - one the row lacks reads [CompatNotApplicable];
  /// - one run, or skipped or failed whole ([skipAll], [failAll]), reads its
  ///   result;
  /// - one not run yet reads skipped "after" the first check that failed or
  ///   was skipped, once one has, else skipped "not run".
  ///
  /// Unmodifiable.
  Map<CompatCheck, CompatResult> get results {
    final after = _firstShort();
    return Map.unmodifiable({
      for (final check in CompatCheck.values)
        check: !_checks.contains(check)
            ? const CompatNotApplicable()
            : _recorded[check] ??
                  (after == null
                      ? _notRun
                      : CompatSkipped('after ${after.name}')),
    });
  }

  /// Runs [check], timed: its value, or null when it failed or was skipped.
  /// A throw fails it with the error's type, or a [CompatCheckFailed]'s
  /// phrase; after a failure or a skip it is skipped "after" the first check
  /// that failed or was skipped, and [body] never runs. [count] gives what it
  /// found: zero fails it with [none], a fixed phrase, and null passes it
  /// with nothing counted, so its line has no count (Ruling 2K-38).
  ///
  /// A check the row lacks, or one with a result already, is a [StateError]:
  /// a driver's mistake, which runs nothing and records nothing.
  Future<T?> run<T extends Object>(
    CompatCheck check,
    Future<T> Function() body, {
    required int? Function(T value) count,
    required String none,
  }) async {
    if (!_checks.contains(check)) {
      throw StateError('$_id has no ${check.name} check');
    }
    if (_recorded.containsKey(check)) {
      throw StateError("$_id's ${check.name} check has a result already");
    }
    final after = _firstShort();
    if (after != null) {
      _recorded[check] = CompatSkipped('after ${after.name}');
      return null;
    }
    final watch = Stopwatch()..start();
    try {
      final value = await body();
      final found = count(value);
      if (found != null && found < 1) {
        _recorded[check] = CompatFailed(none);
        return null;
      }
      _recorded[check] = CompatPassed(watch.elapsedMilliseconds, count: found);
      return value;
    } on CompatCheckFailed catch (failure) {
      _recorded[check] = CompatFailed(failure.reason);
      return null;
    } on Object catch (error) {
      // The type alone: an error's message can hold an address.
      _recorded[check] = CompatFailed('${error.runtimeType}');
      return null;
    }
  }

  /// Skips every check the row has that has no result yet, for [reason], a
  /// fixed phrase: "no network", "not fetched". A check that ran keeps its
  /// result.
  void skipAll(String reason) {
    for (final check in CompatCheck.values) {
      if (_checks.contains(check) && !_recorded.containsKey(check)) {
        _recorded[check] = CompatSkipped(reason);
      }
    }
  }

  /// Fails every check the row has that has no result yet, for [reason], a
  /// fixed phrase: a pinned row's fate, which its suite rules before any
  /// check runs, "moved on: re-pin" (Task 2K-8's `compat_set.dart`). So each
  /// check reads the reason, as a row skipped whole does. A check that ran
  /// keeps its result.
  void failAll(String reason) {
    for (final check in CompatCheck.values) {
      if (_checks.contains(check) && !_recorded.containsKey(check)) {
        _recorded[check] = CompatFailed(reason);
      }
    }
  }

  /// Failed when one of its checks failed; passed when every check it has
  /// passed; skipped otherwise.
  CompatOutcome get outcome {
    final mine = [
      for (final MapEntry(key: check, value: result) in results.entries)
        if (_checks.contains(check)) result,
    ];
    if (mine.any((result) => result is CompatFailed)) {
      return CompatOutcome.failed;
    }
    if (mine.every((result) => result is CompatPassed)) {
      return CompatOutcome.passed;
    }
    return CompatOutcome.skipped;
  }

  /// The row's `COMPAT` line: its id, its outcome, every check in order, and
  /// its note when it has one.
  String get line {
    final fields = <String, Object?>{
      'row': _id,
      'outcome': outcome.name,
      for (final MapEntry(key: check, value: result) in results.entries)
        check.name: _jsonOf(result),
      'note': ?note,
    };
    return 'COMPAT ${jsonEncode(fields)}';
  }

  /// The first check recorded that failed or was skipped, or null.
  CompatCheck? _firstShort() {
    for (final MapEntry(key: check, value: result) in _recorded.entries) {
      if (result is CompatFailed || result is CompatSkipped) return check;
    }
    return null;
  }

  static Object _jsonOf(CompatResult result) => switch (result) {
    CompatPassed(:final ms, :final count) => {'ms': ms, 'count': ?count},
    CompatFailed(:final reason) => {'failed': reason},
    CompatSkipped(:final reason) => {'skipped': reason},
    CompatNotApplicable() => 'n/a',
  };
}

/// The suite's summary, after its last row:
/// `COMPAT_SUMMARY {"passed":…,"failed":…,"skipped":…}`, the rows of each
/// outcome counted.
String compatSummary(Iterable<CompatRow> rows) {
  final counts = {for (final outcome in CompatOutcome.values) outcome.name: 0};
  for (final row in rows) {
    counts.update(row.outcome.name, (count) => count + 1);
  }
  return 'COMPAT_SUMMARY ${jsonEncode(counts)}';
}
