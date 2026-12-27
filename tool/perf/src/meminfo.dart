import 'dart:convert';

/// One `adb shell dumpsys meminfo <package>` sample: the PSS column of the
/// output's App Summary, in KB.
class MemorySample {
  const MemorySample({
    required this.totalPssKb,
    this.javaHeapKb,
    this.nativeHeapKb,
    this.codeKb,
    this.stackKb,
    this.graphicsKb,
    this.privateOtherKb,
    this.systemKb,
    this.swapPssKb,
  });

  /// The summary's total: `TOTAL PSS:` on Android 10 and later, `TOTAL:` on
  /// Android 9.
  final int totalPssKb;

  /// The summary's `Java Heap:`, `Native Heap:`, `Code:`, `Stack:`,
  /// `Graphics:`, `Private Other:` and `System:` rows, each null when the
  /// summary has no such row.
  final int? javaHeapKb,
      nativeHeapKb,
      codeKb,
      stackKb,
      graphicsKb,
      privateOtherKb,
      systemKb;

  /// The total line's `TOTAL SWAP PSS:`, what zram holds of the process, or null
  /// when that line has none.
  final int? swapPssKb;

  /// Every field by its name, a missing row as null.
  Map<String, Object?> toJson() => {
    'totalPssKb': totalPssKb,
    'javaHeapKb': javaHeapKb,
    'nativeHeapKb': nativeHeapKb,
    'codeKb': codeKb,
    'stackKb': stackKb,
    'graphicsKb': graphicsKb,
    'privateOtherKb': privateOtherKb,
    'systemKb': systemKb,
    'swapPssKb': swapPssKb,
  };
}

/// The App Summary's total line: Android 10 and later print
/// `TOTAL PSS: n TOTAL RSS: n TOTAL SWAP PSS: n`, Android 9 `TOTAL: n TOTAL
/// SWAP PSS: n`.
final _summaryTotal = RegExp(
  r'^[ \t]*TOTAL(?: PSS)?:[ \t]+(\d+)',
  multiLine: true,
);

/// Reads the App Summary of `adb shell dumpsys meminfo <package>`, in either
/// layout: Android 10 and later print a `Pss(KB)` and an `Rss(KB)` column, and
/// Android 9 only the first. Only the summary is read: the table above it has
/// rows of the same names with other values, and the summary ends at its total.
///
/// Throws a [FormatException], quoting what dumpsys printed, when there is no
/// summary (`No process found for: <package>` when the process is not
/// running) or the summary has no total.
MemorySample parseMeminfo(String dumpsysOutput) {
  final start = dumpsysOutput.indexOf('App Summary');
  if (start < 0) {
    final said = dumpsysOutput.trim();
    throw FormatException(
      'No App Summary in the dumpsys meminfo output, so the process is not '
      'running: ${said.isEmpty ? '(no output)' : said.split('\n').first}',
    );
  }
  final rest = dumpsysOutput.substring(start);
  final total = _summaryTotal.firstMatch(rest);
  if (total == null) {
    throw const FormatException(
      'The App Summary has no TOTAL PSS: or TOTAL: line.',
    );
  }
  final summary = rest.substring(0, total.start);
  final lineEnd = rest.indexOf('\n', total.end);
  final totalLine = rest.substring(
    total.start,
    lineEnd < 0 ? rest.length : lineEnd,
  );
  final swap = _swapTotal.firstMatch(totalLine);
  int? row(String label) => switch (RegExp(
    '^[ \\t]*${RegExp.escape(label)}:[ \\t]+(\\d+)',
    multiLine: true,
  ).firstMatch(summary)) {
    null => null,
    final match => int.parse(match.group(1)!),
  };
  return MemorySample(
    totalPssKb: int.parse(total.group(1)!),
    javaHeapKb: row('Java Heap'),
    nativeHeapKb: row('Native Heap'),
    codeKb: row('Code'),
    stackKb: row('Stack'),
    graphicsKb: row('Graphics'),
    privateOtherKb: row('Private Other'),
    systemKb: row('System'),
    swapPssKb: swap == null ? null : int.parse(swap.group(1)!),
  );
}

/// The swap total on the App Summary's total line.
final _swapTotal = RegExp(r'TOTAL SWAP PSS:[ \t]+(\d+)');

/// An event-log line: the tag, then logcat's `tag: ` (threadtime, the default)
/// or `tag(  pid): ` (brief), then the bracketed fields.
final _event = RegExp(
  r'\b(am_kill|am_proc_died|killinfo)[ \t]*(?:\([ \t]*\d+[ \t]*\))?[ \t]*:[ \t]*\[(.*)\]',
);

/// The lines of [logcat] that report the death of the process [pid] of
/// [package]:
/// - `am_kill: [user,pid,process,adj,reason(,rss)]`, unless the reason starts
///   with `stop ` (a force-stop, or an install: the harness's own stops);
/// - `am_proc_died: [user,pid,process(,adj,state)]`;
/// - lmkd's `Kill '<package>' (<pid>)`, which Android 9 and 10 write as
///   `Killing '<package>' (<pid>)`, as [pressureKills] reads them;
/// - lmkd's `killinfo: [pid,uid,…]`.
///
/// A line must name [pid], and a line that names a process must name
/// [package]: another process can be given the pid once the tour's has died.
/// Android 9's in-kernel low-memory killer logs to the kernel log, not to
/// logcat, so the tour also checks that the pid lives on.
List<String> killLinesFor(
  String logcat, {
  required int pid,
  required String package,
}) {
  final lmkd = RegExp("Kill(?:ing)? '${RegExp.escape(package)}' \\($pid\\)");
  bool namesTour(List<String> fields) =>
      fields.length >= 3 && fields[1] == '$pid' && fields[2] == package;
  bool isKill(String line) {
    if (lmkd.hasMatch(line)) return true;
    final event = _event.firstMatch(line);
    if (event == null) return false;
    final fields = [for (final f in event.group(2)!.split(',')) f.trim()];
    return switch (event.group(1)) {
      'killinfo' => fields.first == '$pid',
      'am_kill' =>
        namesTour(fields) &&
            !(fields.length > 4 && fields[4].startsWith('stop ')),
      _ => namesTour(fields),
    };
  }

  return [
    for (final line in const LineSplitter().convert(logcat))
      if (isKill(line)) line,
  ];
}

/// An `am_low_memory: <processes>` event, in threadtime or brief format.
final _lowMemory = RegExp(
  r'\bam_low_memory[ \t]*(?:\([ \t]*\d+[ \t]*\))?[ \t]*:',
);

/// The number of `am_low_memory` events in [eventsLog]. They name no process:
/// each says the device ran short of memory, so they are pressure, not kills.
int lowMemoryEvents(String eventsLog) =>
    const LineSplitter().convert(eventsLog).where(_lowMemory.hasMatch).length;

/// A kill by the low-memory killer daemon in the main log, from Android 11
/// `Kill '<name>' (<pid>)`, and before it `Killing '<name>' (<pid>)`.
final _lmkdKill = RegExp(
  r"\blowmemorykiller\b.*\bKill(?:ing)? '[^']*' \((\d+)\)",
);

/// A logcat time in threadtime format, `MM-DD HH:MM:SS.mmm`, at the start of a
/// line.
final _logTime = RegExp(r'^\d\d-\d\d \d\d:\d\d:\d\d\.\d{3}');

/// Whether [time] is a logcat threadtime time, `MM-DD HH:MM:SS.mmm`.
bool isLogTime(String time) => time.length == 18 && _logTime.hasMatch(time);

/// The number of processes other than [pid] that the low-memory killer killed
/// in [logcat], the main log, between [from] and [to], both included: device
/// pressure during the tour, which `am_low_memory` reports only once no cached
/// process is left.
///
/// [from] and [to] are threadtime times, `MM-DD HH:MM:SS.mmm`, compared as text
/// within one year. With neither, every kill counts; a line with no time counts
/// only then. Only lmkd's own main-log lines count, so its `killinfo` events
/// and the system's `am_kill` and `am_proc_died` for the same death are not
/// counted twice, and the tour's own death is [killLinesFor]'s.
int pressureKills(String logcat, {required int pid, String? from, String? to}) {
  var count = 0;
  for (final line in const LineSplitter().convert(logcat)) {
    final kill = _lmkdKill.firstMatch(line);
    if (kill == null || kill.group(1) == '$pid') continue;
    if (from != null || to != null) {
      final at = _logTime.firstMatch(line)?.group(0);
      if (at == null) continue;
      if (from != null && at.compareTo(from) < 0) continue;
      if (to != null && at.compareTo(to) > 0) continue;
    }
    count++;
  }
  return count;
}
