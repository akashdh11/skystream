import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart'
    show CrashRecord, DeviceFacts, LogLevel, cleanForLog, cleanStackForLog;
import 'package:skystream/common/diagnostics/log_tail.dart' show LoggedEntry;

/// How long a report may be that goes to the clipboard: GitHub refuses an issue
/// over 65,536 characters, and Android a clipboard near a megabyte
/// (plan 6F, R4).
const int kCopiedReportChars = 60000;

/// How many crashes a report tells of.
const int kReportedCrashes = 10;

/// What a report says about the app and the device. It holds no setting: a
/// setting can be a sign-in (plan 6E, R5).
@immutable
final class ReportHead {
  /// A report's first lines.
  const ReportHead({
    required this.app,
    required this.system,
    required this.device,
    required this.written,
    this.missing = const [],
  });

  /// The app's name, version and build.
  final String app;

  /// The system and its version.
  final String system;

  /// What the app knows of the device.
  final DeviceFacts device;

  /// When the report is written.
  final DateTime written;

  /// What the import from version 2 couldn't bring over, in words (plan 7A, R8).
  final List<String> missing;

  @override
  String toString() {
    final kind = device.isTv
        ? 'TV'
        : device.isDesktopOs
        ? 'computer'
        : 'phone or tablet';
    return [
      app,
      cleanForLog(system),
      '$kind, ${device.totalRamMb} MB of memory (${device.ramClass.name})'
          '${device.is32BitUserland ? ', 32 bit' : ''}',
      if (missing.isNotEmpty)
        'Not taken over from version 2: ${cleanForLog(missing.join(', '))}',
      'Written ${_stamp(written)}. Titles, sites and folder names may be in it; '
          'sign-ins, keys and the rest of an address are not.',
    ].join('\n');
  }
}

/// The report that a person sends when something doesn't work: who the app is,
/// its newest crashes, the newest first, and the log, in the order it was
/// written, from [log], which has its newest entry first.
///
/// The crashes are cleaned here once more, and the log was as it was read back.
///
/// With [most] it is that many characters long at most. The oldest entries of
/// the log are left out then, and only whole ones; the crashes take half of the
/// room at the most.
String appReport({
  required ReportHead head,
  required List<CrashRecord> crashes,
  required List<LoggedEntry> log,
  int? most,
}) {
  final out = StringBuffer('$head\n\nCrashes\n');
  final forCrashes = most == null ? null : most ~/ 2;
  var told = 0;
  for (final crash in crashes.take(kReportedCrashes)) {
    final text = _crash(crash);
    if (forCrashes != null && out.length + text.length + 1 > forCrashes) break;
    out.writeln(text);
    told++;
  }
  if (crashes.isEmpty) {
    out.writeln('none');
  } else if (told < crashes.length) {
    out.writeln('… and ${crashes.length - told} older');
  }
  out.write('\nLog\n');
  final lines = <String>[];
  // Room for the line that says how many are left out.
  var left = most == null ? null : most - out.length - 40;
  for (final entry in log) {
    final line = _entry(entry);
    if (left != null) {
      left -= line.length + 1;
      if (left < 0) break;
    }
    lines.add(line);
  }
  if (log.isEmpty) out.writeln('empty');
  if (lines.length < log.length) {
    out.writeln('… ${log.length - lines.length} older entries left out');
  }
  lines.reversed.forEach(out.writeln);
  return out.toString();
}

String _crash(CrashRecord crash) => [
  '${_stamp(crash.time)} ${crash.kind.name}: ${cleanForLog(crash.message)}',
  if (crash.context case final context?) '  in ${cleanForLog(context)}',
  if (crash.stack case final stack?)
    for (final line in cleanStackForLog(stack.trimRight()).split('\n'))
      '  $line',
].join('\n');

/// An entry as the log's file has it. Its text is clean: it was read back so.
String _entry(LoggedEntry entry) =>
    '${entry.time.toUtc().toIso8601String()} ${switch (entry.level) {
      LogLevel.debug => 'D',
      LogLevel.info => 'I',
      LogLevel.warning => 'W',
      LogLevel.error => 'E',
    }} ${entry.text}';

/// [time] to the second, in UTC, so that two people read the same.
String _stamp(DateTime time) =>
    '${time.toUtc().toIso8601String().substring(0, 19)}Z';
