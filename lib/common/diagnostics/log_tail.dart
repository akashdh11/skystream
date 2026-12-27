import 'dart:async' show TimeoutException;
import 'dart:convert' show utf8;
import 'dart:io' show File, FileSystemException, RandomAccessFile;
import 'dart:isolate' show Isolate;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show LogEntry, LogLevel, LogRing, cleanForLog, cleanStackForLog;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show logRingProvider;
import 'package:skystream/core/logger/app_logger.dart'
    show appLogFiles, flushAppLog, talker;

part 'log_tail.g.dart';

/// How much of the log is read: its newest 512 KiB (plan 6F, R2).
const int kLogTailBytes = 512 * 1024;

/// How long the last lines get to reach the file, before what is there is read
/// without them.
const Duration _flushLimit = Duration(seconds: 2);

/// One entry of the log, read back to be shown and reported.
@immutable
final class LoggedEntry {
  /// An entry that says [text], logged at [time].
  factory LoggedEntry({
    required DateTime time,
    required LogLevel level,
    required String text,
  }) {
    final here = time.toLocal();
    final clock = here.toIso8601String().substring(11, 23);
    return LoggedEntry._(
      time: time,
      level: level,
      text: text,
      day: DateTime(here.year, here.month, here.day),
      line: '$clock ${level.name.toUpperCase()} $text',
    );
  }

  const LoggedEntry._({
    required this.time,
    required this.level,
    required this.text,
    required this.day,
    required this.line,
  });

  /// When it was logged, in UTC.
  final DateTime time;

  /// How serious it is.
  final LogLevel level;

  /// What it says: the message, and under it what was thrown and where.
  final String text;

  /// The day it was logged on, where the device is.
  final DateTime day;

  /// The entry as the page of the log shows it: the time where the device is,
  /// how serious it is, and [text]. It is made with the entry, on the worker, as
  /// there are thousands.
  final String line;
}

/// The end of the log, the newest entry first, as it is when it is asked for:
/// it doesn't follow the log.
///
/// It comes from the log's files, so after a crash the lines before it are
/// there. What this run logged and no file has yet comes on top: on a full disk
/// that is all of it. It is cleaned once more, and read and cleaned on a worker.
@riverpod
Future<List<LoggedEntry>> logTail(Ref ref) =>
    readAppLog(ref.watch(logRingProvider));

/// What [logTailProvider] holds, read now. [ring] is what this run logged.
Future<List<LoggedEntry>> readAppLog(LogRing ring) async {
  try {
    await flushAppLog().timeout(_flushLimit);
  } on TimeoutException {
    // A disk that hangs. What is in the files is worth more than a wait.
  }
  final paths = [for (final file in appLogFiles) file.path];
  var written = const <LoggedEntry>[];
  try {
    written = await _readOnWorker(paths);
  } on Object catch (error, stack) {
    talker.warning("The log's files couldn't be read", error, stack);
  }
  final last = written.firstOrNull?.time;
  final unwritten = [
    for (final entry in ring.snapshot())
      if (last == null || entry.time.isAfter(last)) entry,
  ];
  if (unwritten.isEmpty) return written;
  return [...await _parseOnWorker(_textOf(unwritten)), ...written];
}

// Each in a function of its own: a closure takes everything along that the ones
// beside it hold, and a `Ref` can't go to a worker.
Future<List<LoggedEntry>> _readOnWorker(List<String> paths) =>
    Isolate.run(() => readLogTail(paths));

Future<List<LoggedEntry>> _parseOnWorker(String text) =>
    Isolate.run(() => logEntriesIn(text));

/// The newest of [entries], as the files would hold them.
String _textOf(List<LogEntry> entries) {
  final lines = <String>[];
  var length = 0;
  for (final entry in entries.reversed) {
    final line = entry.format();
    length += line.length + 1;
    if (length > kLogTailBytes) break;
    lines.add(line);
  }
  return lines.reversed.join('\n');
}

/// The entries in the last [most] bytes of the files at [paths], the oldest file
/// first, and the newest entry first. A file that isn't there, or can't be read,
/// is as one that is empty.
///
/// It reads and cleans on the isolate it is called on, so call it on a worker.
List<LoggedEntry> readLogTail(List<String> paths, {int most = kLogTailBytes}) {
  final texts = <String>[];
  var left = most;
  for (final path in paths.reversed) {
    if (left <= 0) break;
    RandomAccessFile? open;
    try {
      open = File(path).openSync();
      final from = math.max(0, open.lengthSync() - left);
      open.setPositionSync(from);
      final bytes = open.readSync(left);
      left -= bytes.length;
      // The first and the last letter may be cut in two.
      texts.add(utf8.decode(bytes, allowMalformed: true));
    } on FileSystemException {
      // There is none yet, or it can't be read. The other one may do.
      continue;
    } finally {
      open?.closeSync();
    }
  }
  return logEntriesIn(texts.reversed.join());
}

/// The head of an entry ([LogEntry.format]).
final RegExp _head = RegExp(
  r'(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3,6}Z) ([DIWE]) ',
);

/// The entries in [text], which the log wrote, the newest first, cleaned.
///
/// What stands before the first head is the end of an entry whose start is cut
/// off, and goes. A head counts wherever it stands: where the app died in the
/// middle of a line, the next run's first entry follows on the same one.
List<LoggedEntry> logEntriesIn(String text) {
  final heads = _head.allMatches(text).toList();
  final entries = <LoggedEntry>[];
  for (var i = heads.length - 1; i >= 0; i--) {
    final head = heads[i];
    final time = DateTime.tryParse(head[1]!);
    if (time == null) continue;
    final end = i + 1 < heads.length ? heads[i + 1].start : text.length;
    entries.add(
      LoggedEntry(
        time: time,
        level: switch (head[2]) {
          'E' => LogLevel.error,
          'W' => LogLevel.warning,
          'I' => LogLevel.info,
          _ => LogLevel.debug,
        },
        text: _cleaned(text.substring(head.end, end).trimRight()),
      ),
    );
  }
  return entries;
}

/// [text] cleaned as the log cleans it: the first line as a message, and those
/// under it as a stack, whose places in the code keep their numbers.
String _cleaned(String text) {
  final end = text.indexOf('\n');
  if (end < 0) return cleanForLog(text);
  return '${cleanForLog(text.substring(0, end))}'
      '${cleanStackForLog(text.substring(end))}';
}
