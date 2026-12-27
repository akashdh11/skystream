import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io' show File;

import 'package:flutter/foundation.dart';
// Prefixed, because talker exports a LogLevel of its own.
import 'package:sky_core/sky_core.dart' as core;
import 'package:talker/talker.dart';

// The redaction moved to sky_core. These two names keep resolving through this
// file for the error boundary and the tests.
export 'package:sky_core/sky_core.dart'
    show redactSecrets, kRedactedPlaceholder;

/// How many entries Talker's in-memory history keeps. (The log ring,
/// [appLogRing], has limits of its own.)
///
/// The history has to survive into release builds: it is where each entry is
/// cleaned on its way to the log ring and the log file behind it
/// ([attachLogFileSink]), which a bug report attaches, and the tests read it.
/// That makes an unbounded history a memory leak with a six-hour lower bound,
/// so the history is small enough that a long session can never grow it and
/// long enough to hold the run-up to a crash.
const int kAppLogHistoryLimit = 300;

/// Longest single log message the buffer will store.
///
/// Bounding the count is not enough on its own: one log line carrying a whole
/// JSON response would blow the budget by itself. 300 x 4 KB is a hard ceiling
/// of about 1.2 MB of message text.
const int kAppLogMessageLimit = 4000;

const String _truncationSuffix = '... [truncated]';

/// Redacts and truncates [data], and lets go of the error or exception object
/// it carries (Ruling 3H-31).
///
/// An entry carrying an object is always rebuilt, as a [TalkerLog]: the
/// object's cleaned text in its place, and its key, title, level, time, pen
/// and stack kept, so a log view that files entries by their key, as
/// talker_flutter's does, still files and shows it by its kind. The object
/// goes even when its text is clean, since talker's history would keep
/// whatever it holds as long as it keeps the entry: a `DioException`'s text
/// names no header, yet its request holds them, a bearer token among them. A
/// [TalkerError] or a [TalkerException] comes back a [TalkerLog] too: their
/// constructors take no time and no pen.
///
/// An entry with no object is rebuilt only when its message needs cleaning,
/// and otherwise returned as it is.
@visibleForTesting
TalkerData sanitizeLogEntry(TalkerData data) {
  final String? message = data.message;
  final String? cleanMessage = message == null ? null : _clean(message);

  final Object? thrown = data.exception ?? data.error;
  if (thrown == null && cleanMessage == message) return data;

  return TalkerLog(
    cleanMessage,
    key: data.key,
    title: data.title,
    logLevel: data.logLevel,
    stackTrace: data.stackTrace,
    time: data.time,
    pen: data.pen,
    exception: thrown == null ? null : _clean(thrown.toString()),
  );
}

/// Truncate first, clean second: it bounds the work the regexes have to do,
/// and a credential can only survive the cut by sitting in the part that is
/// thrown away anyway.
String _clean(String value) => core.cleanForLog(_bounded(value));

String _bounded(String value) => value.length <= kAppLogMessageLimit
    ? value
    : value.substring(0, kAppLogMessageLimit) + _truncationSuffix;

/// [data] as an entry of the log ring.
///
/// Call it on an entry [sanitizeLogEntry] has cleaned: the message and error
/// text it copies are then clean. The stack, which [sanitizeLogEntry] doesn't
/// touch, is cut and cleaned here (`cleanStackForLog`). Talker's `handle` leaves the
/// message null and the ring's cannot be, so such an entry gets an empty one.
/// The error text is the exception's, or else the error's.
///
/// Talker's `critical` and `error` become `error`, `warning` stays `warning`,
/// `info` stays `info`, and `debug`, `verbose` and no level at all become
/// `debug`.
@visibleForTesting
core.LogEntry logEntryFromTalker(TalkerData data) => core.LogEntry(
  time: data.time,
  level: _ringLevel(data.logLevel),
  message: data.message ?? '',
  error: (data.exception ?? data.error)?.toString(),
  stack: switch (data.stackTrace) {
    null => null,
    final stack => core.cleanStackForLog(_bounded(stack.toString())),
  },
);

core.LogLevel _ringLevel(LogLevel? level) => switch (level) {
  LogLevel.error || LogLevel.critical => core.LogLevel.error,
  LogLevel.warning => core.LogLevel.warning,
  LogLevel.info => core.LogLevel.info,
  LogLevel.debug || LogLevel.verbose || null => core.LogLevel.debug,
};

/// [TalkerHistory] that sanitizes every entry before it is stored.
///
/// Bounding is delegated to [DefaultTalkerHistory], which already honours
/// [TalkerSettings.maxHistoryItems] as a ring buffer.
///
/// The cleaned entry also goes into [ring], when there is one, so Talker's
/// history, the ring and the log file behind it all hold the same text, and the
/// cleaning is done once.
///
/// Never call `talker.configure()`. In talker 5.2.0 it installs a plain
/// history in place of this one, whatever it is given, which detaches the
/// ring, the log file and the redaction for the rest of the process.
class RedactingTalkerHistory implements TalkerHistory {
  RedactingTalkerHistory(TalkerSettings settings, {core.LogRing? ring})
    : _inner = DefaultTalkerHistory(settings),
      _ring = ring;

  final DefaultTalkerHistory _inner;
  final core.LogRing? _ring;

  @override
  List<TalkerData> get history => _inner.history;

  @override
  void clean() => _inner.clean();

  @override
  void write(TalkerData data) {
    final TalkerData cleaned = sanitizeLogEntry(data);
    _inner.write(cleaned);
    _ring?.add(logEntryFromTalker(cleaned));
  }
}

/// Builds the app's logger.
///
/// [releaseMode] is a parameter rather than a read of [kReleaseMode] so the
/// release configuration is reachable from a test - the whole point of this
/// object is what it does in a shipped build, and `kReleaseMode` is a
/// compile-time `false` everywhere a test can run.
///
/// In release the logger stays **enabled** (so the log ring and the log file
/// behind it hold something to attach when a user reports a crash) but writes
/// nothing to the console, which is a no-op there anyway since `main` silences
/// [debugPrint].
///
/// Every entry is also added to [ring], cleaned, when one is given. A logger
/// without one feeds nothing but its own history.
///
/// A log viewer or a crash reporter reads the logger's cleaned history, or
/// the log ring it feeds, and never an observer or the logger's `stream`:
/// talker hands both each entry as it was logged, before the history cleans
/// it, an error's object whole (Ruling 3H-31). talker_flutter's widgets read
/// that stream, and talker_dio_logger logs a request's headers, so the app
/// imports neither (test/architecture/talker_routes_test.dart).
Talker createAppTalker({
  required bool releaseMode,
  void Function(String)? output,
  core.LogRing? ring,
}) {
  final TalkerSettings settings = TalkerSettings(
    enabled: true,
    useHistory: true,
    useConsoleLogs: !releaseMode,
    maxHistoryItems: kAppLogHistoryLimit,
  );
  final void Function(String) sink = output ?? _consoleOutput;
  return Talker(
    // Talker formats for the console straight off the raw entry, bypassing the
    // history, so the redaction has to be repeated here or a debug console
    // would still print the credential the buffer just stripped.
    logger: TalkerLogger(
      output: (String line) => sink(core.redactSecrets(line)),
    ),
    settings: settings,
    history: RedactingTalkerHistory(settings, ring: ring),
  );
}

/// Mirrors `TalkerFlutter.init`'s default output, which is not reachable when
/// building a [Talker] directly (that helper takes no custom history).
void _consoleOutput(String message) {
  if (kIsWeb) {
    debugPrint(message);
    return;
  }
  switch (defaultTargetPlatform) {
    case TargetPlatform.iOS:
    case TargetPlatform.macOS:
      developer.log(message, name: 'Talker');
    case TargetPlatform.android:
    case TargetPlatform.fuchsia:
    case TargetPlatform.linux:
    case TargetPlatform.windows:
      debugPrint(message);
  }
}

/// The newest log entries, which [talker] adds to as it logs.
///
/// The file sink listens to it ([attachLogFileSink]), and a bug report can
/// attach what it holds.
final core.LogRing appLogRing = core.LogRing();

/// Global Talker instance for logging across the app.
final Talker talker = createAppTalker(
  releaseMode: kReleaseMode,
  ring: appLogRing,
);

/// The sink [attachLogFileSink] attached last, and its listener on the ring.
core.LogFileSink? _fileSink;
StreamSubscription<core.LogEntry>? _fileSubscription;

/// Writes the log to [sink]: first the entries [ring] holds now, then every one
/// added to it from here on. [ring] is [appLogRing] unless given.
///
/// Attached again with the same [sink], it does nothing. Attached with another
/// sink, it stops writing to the first one, which is left as it is for whoever
/// made it to flush and close, and starts on the new one, which gets the ring's
/// past too.
///
/// What the ring holds now is written in one go, so it goes through the sink's
/// buffer cap of 262,144 characters like any other lines: the lines past it are
/// dropped, and the sink writes a line that says how many. That is fine at
/// start-up, when the ring holds little, so attach the sink early.
///
/// The listener does one thing, [core.LogFileSink.write], which never throws
/// and never logs. Keep it so: an entry added to the ring is delivered to its
/// listeners, this one among them, so a listener that logged for each entry it
/// received would keep the ring delivering for ever.
void attachLogFileSink(core.LogFileSink sink, {core.LogRing? ring}) {
  if (identical(sink, _fileSink)) return;
  unawaited(_fileSubscription?.cancel());
  _fileSink = sink;
  final core.LogRing source = ring ?? appLogRing;
  source.snapshot().forEach(sink.write);
  _fileSubscription = source.entries.listen(sink.write);
}

/// Writes what the sink [attachLogFileSink] attached last still holds in memory
/// to its file, or does nothing when none is attached.
///
/// The sink writes by itself a few seconds after a line, and on the next turn
/// after an error (at most every 250 ms while errors keep coming). Call this
/// where the app may be stopped without further notice, such as when it goes
/// to the background.
Future<void> flushAppLog() => _fileSink?.flushNow() ?? Future<void>.value();

/// Forgets everything that was logged: what is in memory, and the files of the
/// sink [attachLogFileSink] attached last. The log names titles, so it goes when
/// a person starts over (plan 6F, R10).
///
/// It throws a [FileSystemException] when a file can't be deleted.
Future<void> clearAppLog() async {
  talker.cleanHistory();
  appLogRing.clear();
  await _fileSink?.clear();
}

/// The files that [attachLogFileSink]'s last sink writes, the older one first,
/// or none when no sink is attached. Either may not be there yet.
List<File> get appLogFiles => switch (_fileSink) {
  null => const [],
  final sink => [sink.previousFile, sink.currentFile],
};
