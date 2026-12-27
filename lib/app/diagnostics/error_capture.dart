import 'dart:collection';
import 'dart:isolate';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:sky_core/sky_core.dart';

/// Ends a text that was cut. The log ring ends its own cuts the same way.
const String _truncationMark = '... [truncated]';

/// The longest message a report keeps, not counting the mark.
const int _maxMessageChars = 4000;

/// The longest stack a report keeps, not counting the mark.
const int _maxStackChars = 8000;

/// How much of the message a signature holds.
const int _signatureMessageChars = 200;

/// How much of the message a signature looks at for digits, before it takes its
/// 200 characters.
const int _signatureScanChars = 1000;

/// How much of the message the `Repeated` warning quotes.
const int _repeatQuoteChars = 120;

/// How many signatures the throttle remembers.
const int _maxSignatures = 50;

/// The longest worker name a worker report keeps. A longer one is cut, with no
/// mark.
const int _maxWorkerNameChars = 64;

/// A run of digits, which a signature counts as one `#`.
final RegExp _digitRun = RegExp(r'\d+');

/// The capture that is installed, or null when none is.
_ErrorCapture? _active;

/// Reports every error that nothing else handles: it adds the error to [ring]
/// and keeps a record of it in [store].
///
/// One report function serves three hooks, one for each way an error can reach
/// the top:
///
/// * `FlutterError.onError` ([CrashKind.flutter]) for an error the framework
///   reports, such as one thrown while building a widget. Unless this is a
///   release build, it also calls the handler it replaced, so the dump to the
///   console and flutter_test's own capture keep working.
/// * `PlatformDispatcher.instance.onError` ([CrashKind.platform]) for an error
///   thrown in async code that nobody caught. It answers `true`: the error is
///   handled. Unless this is a release build, it also prints the error with
///   `FlutterError.presentError`, as the framework prints its own, so a
///   developer still sees it.
/// * The root isolate's error listener ([CrashKind.isolate]) for an uncaught
///   error that the isolate reports to its listeners.
///
/// Each of the first two passes the error on after the report, and outside its
/// guard, so a report that fails does not keep the error from the console.
/// `ErrorWidget.builder`, which draws the red screen, is left alone.
///
/// **A report.** Its message is the error's text, cut to 4,000 characters and
/// then run through [cleanForLog]. Its stack is cut to 8,000 characters and run
/// through [cleanStackForLog], which leaves a file called `token_service.dart`
/// its line number. A text that
/// was cut ends in `... [truncated]`. A framework error also has a context, such
/// as `Error in widgets library: building Foo`, which is redacted too: it
/// describes a widget, and a widget prints its key, which can be an address
/// with a credential in it. A context whose description throws is left out,
/// and the record is stored without it. A stored report adds one error entry
/// to [ring], `[flutter] <message>` with the stack, and one record to [store].
///
/// **The throttle comes first.** A broken widget in a list reports the same
/// error on every frame, which would be 60 file writes a second and a crash log
/// of one error. So the first thing a report does is ask the throttle, and a
/// report that is only counted is never cut, redacted or described: redacting
/// 4,000 characters costs milliseconds, and an error repeated every frame must
/// cost almost nothing.
///
/// A report is only counted when one with the same signature was stored less
/// than [repeatWindow] ago. The signature is the kind, the first 200 characters
/// of the message, and the stack's first line that names a place in the code. In
/// the message every run of digits is replaced by `#` before the 200 characters
/// are taken (the first 1,000 are looked at), so that a message that carries an
/// index, or a value that changes on every frame, is still one error, even when
/// the number changes length. The stack's line is compared as it is. It isn't
/// always the first one: a release is built with `--split-debug-info`, and there
/// every stack begins with the same warning and the build's id, and names its
/// places by address. The signature is built from the raw text and never leaves
/// memory, so it is not redacted.
///
/// The next report after the window is stored again, and when others were
/// counted meanwhile the ring gets a warning before it, such as `Repeated 599
/// times: GET failed`, which quotes the first 120 characters of the report that
/// was stored. The throttle keeps that text, redacted, when it stores a report.
///
/// The throttle remembers 50 signatures. A new one takes the place of the
/// signature stored longest ago only once that one's window is over. While all
/// 50 are inside their windows, a report with a new signature is only counted,
/// and the next report that is let through is preceded by one warning,
/// `Throttled 12 reports of other errors while 50 were repeating`. Dropping a
/// signature that is still inside its window would let 51 repeating errors
/// through on every report. A clock that moves back counts as a window that is
/// over. Silent errors (below) have a throttle of their own, with the same
/// window, limit and rules, and their own count and note, worded so the log
/// tells the two apart: `Throttled 12 silent reports while 50 were repeating`.
///
/// At most [maxRecordsPerRun] records are sent to [store] in a run. The ring is
/// not held to it: it still gets every report the throttle lets through. When
/// the last record of the run is sent, the ring gets one warning, `Crash
/// records: the limit of 20 for this run is reached; later errors go to the log
/// only`, so that whoever reads the log knows why no more records follow.
///
/// **Silent errors.** The framework marks an error `silent` when it is no logic
/// error but something the environment did, such as an image that failed to
/// load. Such an error goes to the ring as a warning, with the same message and
/// stack as an error entry, and is throttled like any other report, but by a
/// throttle of its own: a burst of failed images fills that one, and can never
/// hold a real error out of the store. It is never stored, and never counts
/// toward [maxRecordsPerRun].
///
/// **No hook throws.** An exception that escaped `FlutterError.onError` would
/// be reported by the framework in its turn. So building a report is guarded:
/// when it fails, because the error's `toString` throws, say, the hook adds
/// `Error report failed: <type of the failure>` to [ring] instead, throttled the
/// same way, and carries on. Nothing here logs through `talker`; the hooks write
/// to [ring].
///
/// The store is not awaited, and its failures are ignored: a [CrashStore] does
/// not throw.
///
/// Installing again does nothing, whatever the arguments.
void installErrorCapture({
  required LogRing ring,
  required CrashStore store,
  Duration repeatWindow = const Duration(seconds: 10),
  int maxRecordsPerRun = 20,
}) {
  if (_active != null) return;
  final capture = _ErrorCapture(
    ring: ring,
    store: store,
    repeatWindow: repeatWindow,
    maxRecordsPerRun: maxRecordsPerRun,
  );
  capture.hook();
  _active = capture;
}

/// Takes the capture down so a test can install another: it removes the
/// isolate error listener, closes its port, and forgets the throttle and the
/// counts.
///
/// The hooks on `FlutterError.onError` and `PlatformDispatcher.instance.onError`
/// are the test's to put back. One that is left in place goes quiet: it reports
/// nothing. Outside a release build `FlutterError.onError` still calls the
/// handler it replaced, and the platform hook still prints.
@visibleForTesting
void debugResetErrorCapture() {
  _active?.unhook();
  _active = null;
}

/// What the root isolate's error port does with a message.
///
/// The VM sends the errors that reach the listener as a list of two texts, the
/// error and its stack, and the stack is null when there is none. Anything else
/// is reported by its `toString()`, with no stack. Does nothing when no capture
/// is installed.
@visibleForTesting
void handleIsolateErrorMessage(Object? message) =>
    _active?.reportIsolate(message);

/// Reports an uncaught error of the supervised worker [worker], which the root
/// isolate's listener cannot hear.
///
/// It is one [CrashKind.isolate] report through the same path and throttle as
/// the root isolate's errors, so redaction and the cuts apply unchanged. Its
/// message is `[<worker>] <error>` and its context is `worker: <worker>`. Does
/// nothing when no capture is installed.
///
/// The worker name is cut to 64 characters. An [error] that is a list of two
/// elements, as the VM sends `[error, stack]`, is unpacked as [reportIsolate]
/// does, and its second element is the stack when [stack] is null.
///
/// A worker's errors share the capture's throttle with every other error, so a
/// flood of distinct errors from one worker can crowd out new errors from
/// others for one repeat window.
void reportWorkerError(String worker, Object error, StackTrace? stack) =>
    _active?.reportWorker(worker, error, stack);

/// The state behind [installErrorCapture]: where reports go, what the two
/// throttles know, and the isolate port.
final class _ErrorCapture {
  _ErrorCapture({
    required this.ring,
    required this.store,
    required Duration repeatWindow,
    required this.maxRecordsPerRun,
  }) : _errors = _Throttle(repeatWindow, refusedAs: 'reports of other errors'),
       _silent = _Throttle(repeatWindow, refusedAs: 'silent reports');

  final LogRing ring;
  final CrashStore store;
  final int maxRecordsPerRun;

  /// The throttle of the errors, and the one of the silent errors. They are
  /// two, so that a burst of failed images, which are silent, can fill only the
  /// second and never keep a real error out of the first.
  final _Throttle _errors;
  final _Throttle _silent;

  /// How many records were sent to the store.
  int _recorded = 0;

  /// Whether the ring has been told that the limit of records is reached.
  bool _limitNoted = false;

  RawReceivePort? _isolatePort;

  void hook() {
    final previous = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      reportFlutter(details);
      // The report is done, whatever became of it. In release the default
      // handler only prints to a console that start-up has silenced.
      if (!kReleaseMode) (previous ?? FlutterError.presentError)(details);
    };
    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      reportPlatform(error, stack);
      // After the report and outside its guard, as the chaining above, so a
      // report that failed still prints. presentError never calls onError, so
      // this cannot loop.
      if (!kReleaseMode) _present(error, stack);
      return true;
    };
    final port = RawReceivePort(handleIsolateErrorMessage);
    Isolate.current.addErrorListener(port.sendPort);
    _isolatePort = port;
  }

  void unhook() {
    final port = _isolatePort;
    if (port == null) return;
    _isolatePort = null;
    Isolate.current.removeErrorListener(port.sendPort);
    port.close();
  }

  void reportFlutter(FlutterErrorDetails details) => _guarded(
    () => _report(
      CrashKind.flutter,
      message: _safeText(details.exception, details.exceptionAsString),
      stack: _safeTextOrNull(details.stack),
      contextOf: () => _contextOf(details),
      silent: details.silent,
    ),
  );

  void reportPlatform(Object error, StackTrace stack) => _guarded(
    () => _report(
      CrashKind.platform,
      message: _safeText(error),
      stack: _safeText(stack),
    ),
  );

  void reportIsolate(Object? message) => _guarded(() {
    final (String error, String? stack) = switch (message) {
      [final error, final stack] => (_safeText(error), _safeTextOrNull(stack)),
      _ => (_safeText(message), null),
    };
    _report(CrashKind.isolate, message: error, stack: stack);
  });

  void reportWorker(String worker, Object error, StackTrace? stack) =>
      _guarded(() {
        final name = _head(worker, _maxWorkerNameChars);
        final (String text, String? stackText) = switch (error) {
          [final first, final second] => (
            _safeText(first),
            stack != null ? _safeText(stack) : _safeTextOrNull(second),
          ),
          _ => (_safeText(error), _safeTextOrNull(stack)),
        };
        _report(
          CrashKind.isolate,
          message: '[$name] $text',
          stack: stackText,
          contextOf: () => 'worker: $name',
          // Kept out of the digit collapsing, so js-1 and js-2 stay apart.
          signaturePrefix: name,
        );
      });

  /// Runs [build], a report, so that nothing it throws gets out.
  ///
  /// A capture that [debugResetErrorCapture] took down, or another has replaced,
  /// reports nothing.
  void _guarded(void Function() build) {
    if (!identical(_active, this)) return;
    try {
      build();
    } on Object catch (failure) {
      _noteFailure(failure);
    }
  }

  /// Logs that a report could not be built. The error's own text is not
  /// quoted: asking for it is what failed.
  void _noteFailure(Object failure) {
    try {
      final text = 'Error report failed: ${failure.runtimeType}';
      final now = clock.now();
      final admission = _errors.admit(
        'report failed|${failure.runtimeType}',
        now,
      );
      if (admission == null) return;
      admission.entry.quote = _head(text, _repeatQuoteChars);
      _logThrottled(_errors, now);
      _logRepeats(admission, now);
      ring.add(LogEntry(time: now, level: LogLevel.error, message: text));
    } on Object {
      // There is nothing left to try, and a hook must not throw.
    }
  }

  void _report(
    CrashKind kind, {
    required String message,
    required String? stack,
    String? Function()? contextOf,
    bool silent = false,
    String signaturePrefix = '',
  }) {
    // The throttle first, on the raw text: the signature never leaves memory,
    // so it needs no redaction, and a report that is only counted must cost
    // almost nothing. A silent error has a throttle of its own.
    final start = _head(
      _head(message, _signatureScanChars).replaceAll(_digitRun, '#'),
      _signatureMessageChars,
    );
    final signature =
        '${kind.name}|$signaturePrefix|$start|${_place(stack ?? '')}';
    final now = clock.now();
    final throttle = silent ? _silent : _errors;
    final admission = throttle.admit(signature, now);
    if (admission == null) return;

    final cutMessage = cleanForLog(_cut(message, _maxMessageChars));
    final cutStack = stack == null
        ? null
        : cleanStackForLog(_cut(stack, _maxStackChars));
    admission.entry.quote = _head(cutMessage, _repeatQuoteChars);
    _logThrottled(throttle, now);
    _logRepeats(admission, now);
    ring.add(
      LogEntry(
        time: now,
        level: silent ? LogLevel.warning : LogLevel.error,
        message: '[${kind.name}] $cutMessage',
        stack: cutStack,
      ),
    );
    if (silent) return;
    if (_recorded < maxRecordsPerRun) {
      // Only a record has a use for the context, so only a record builds it.
      final record = CrashRecord(
        time: now,
        kind: kind,
        message: cutMessage,
        stack: cutStack,
        context: _describe(contextOf),
      );
      _recorded++;
      store.record(record).ignore();
    }
    _noteLimit(now);
  }

  /// Tells the ring, once, that no more records are sent in this run.
  ///
  /// Called after each record: the report that sends the last one is the one
  /// that reaches the limit, and with a limit of 0 it is the first.
  void _noteLimit(DateTime now) {
    if (_limitNoted || _recorded < maxRecordsPerRun) return;
    _limitNoted = true;
    ring.add(
      LogEntry(
        time: now,
        level: LogLevel.warning,
        message:
            'Crash records: the limit of $maxRecordsPerRun for this run is '
            'reached; later errors go to the log only',
      ),
    );
  }

  /// Adds the warning that [throttle] counted reports for want of room, when it
  /// did, and starts its count again.
  void _logThrottled(_Throttle throttle, DateTime now) {
    if (throttle.refused == 0) return;
    ring.add(
      LogEntry(
        time: now,
        level: LogLevel.warning,
        message:
            'Throttled ${throttle.refused} ${throttle.refusedAs} while '
            '$_maxSignatures were repeating',
      ),
    );
    throttle.refused = 0;
  }

  /// Adds the warning that reports like the one stored before were counted,
  /// when any were.
  void _logRepeats(_Admission admission, DateTime now) {
    if (admission.repeats == 0) return;
    ring.add(
      LogEntry(
        time: now,
        level: LogLevel.warning,
        message: 'Repeated ${admission.repeats} times: ${admission.quote}',
      ),
    );
  }
}

/// The signatures stored lately, and what to do with a report that has one.
final class _Throttle {
  _Throttle(this.window, {required this.refusedAs});

  /// How long a report with a signature that was stored is only counted.
  final Duration window;

  /// What the note of [refused] calls the reports it counts, so the log tells
  /// the two throttles' notes apart.
  final String refusedAs;

  /// The signatures stored lately, the one stored longest ago first. Storing a
  /// signature takes it out and puts it back at the end, so the order is the
  /// order of the times the signatures were stored.
  final LinkedHashMap<String, _Seen> _seen = LinkedHashMap();

  /// How many reports with a new signature were only counted for want of room,
  /// since the ring was last told.
  int refused = 0;

  /// Decides whether a report with [signature] is stored at [now].
  ///
  /// Null means it is not, and the report is only counted: either one with the
  /// signature was stored less than [window] ago, or the signature is new and
  /// [_maxSignatures] others are inside their windows, so there is no room. The
  /// signature stored longest ago is forgotten for a new one only once its
  /// window is over. The map is in the order the signatures were stored, so when
  /// the first is inside its window, all of them are.
  ///
  /// Otherwise the signature is stored at [now], as the newest, and the answer
  /// holds its new entry and what the throttle knew of it: how many reports were
  /// counted since the last one was stored, and the text of that one. They are 0
  /// and empty for a signature the throttle did not know.
  _Admission? admit(String signature, DateTime now) {
    final seen = _seen[signature];
    if (seen != null && _isInside(seen, now)) {
      seen.repeats++;
      return null;
    }
    if (seen == null && _seen.length >= _maxSignatures) {
      final oldest = _seen.entries.first;
      if (_isInside(oldest.value, now)) {
        refused++;
        return null;
      }
      _seen.remove(oldest.key);
    }
    _seen.remove(signature);
    final entry = _seen[signature] = _Seen(now);
    return (
      entry: entry,
      repeats: seen?.repeats ?? 0,
      quote: seen?.quote ?? '',
    );
  }

  /// Whether [seen] was stored less than [window] before [now]. A clock that
  /// was set back puts the time of storing in the future, and that is a window
  /// that is over.
  bool _isInside(_Seen seen, DateTime now) {
    final age = now.difference(seen.storedAt);
    return !age.isNegative && age < window;
  }
}

/// What the throttle knows of a signature.
final class _Seen {
  _Seen(this.storedAt);

  /// When a report with the signature was stored last.
  final DateTime storedAt;

  /// How many reports with the signature were counted since.
  int repeats = 0;

  /// The first 120 characters of the report that was stored, redacted, which
  /// the warning that reports were counted quotes.
  String quote = '';
}

/// What [_Throttle.admit] answers for a report it lets through.
typedef _Admission = ({_Seen entry, int repeats, String quote});

/// Prints [error], which reached `PlatformDispatcher.onError`, the way the
/// framework prints its own errors: with `FlutterError.presentError`.
///
/// A print that fails, because the error's `toString` throws, say, is given
/// up: the hook still has to answer, and the report was made before.
void _present(Object error, StackTrace stack) {
  try {
    FlutterError.presentError(
      FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: 'platform dispatcher',
      ),
    );
  } on Object {
    // Nothing is printed, and nothing else is lost.
  }
}

/// What [contextOf] builds, redacted, or null when there is nothing to build or
/// building it throws.
///
/// A framework error's context describes a widget, and a widget prints its key:
/// a row keyed by an address shows the address, credential and all. A
/// description that throws costs the record its context, and not the record.
String? _describe(String? Function()? contextOf) {
  if (contextOf == null) return null;
  try {
    final context = contextOf();
    return context == null ? null : cleanForLog(context);
  } on Object {
    return null;
  }
}

/// [value] as text: what [text] gives, or `value.toString()` when it is not
/// given. When that throws, as a `toString` of an app's own error can, it is
/// the type of [value], and the report goes on: a throwing `toString` still
/// leaves a crash record, where it used to leave only a note that the report
/// failed (the phase fix wave).
String _safeText(Object? value, [String Function()? text]) {
  try {
    return text == null ? value.toString() : text();
  } on Object {
    return '${value.runtimeType} (its toString threw)';
  }
}

/// [_safeText] of [value], or null when there is none.
String? _safeTextOrNull(Object? value) =>
    value == null ? null : _safeText(value);

/// `Error in <library>: <context>`, or `Error in <library>` when the framework
/// gave no context.
String _contextOf(FlutterErrorDetails details) {
  final library = details.library ?? 'Flutter';
  final context = details.context?.toDescription();
  return context == null ? 'Error in $library' : 'Error in $library: $context';
}

/// [text], or its first [max] characters followed by the mark when it is longer.
String _cut(String text, int max) =>
    text.length <= max ? text : '${text.substring(0, max)}$_truncationMark';

/// The first [max] characters of [text], or all of it when it is not longer.
String _head(String text, int max) =>
    text.length <= max ? text : text.substring(0, max);

/// A line of a Dart stack that names a place: `#0      f (package:a/b.dart:1:2)`,
/// or `    #00 abs … virt …` where the names were split off the build.
final RegExp _placeLine = RegExp(r'^ *#\d+ .*$', multiLine: true);

/// The first line of [stack] that names a place, or its first line when none
/// does. No more of it is looked at than a stack is cut to.
String _place(String stack) {
  final text = _head(stack, _maxStackChars);
  final place = _placeLine.firstMatch(text);
  if (place != null) return place[0]!;
  final end = text.indexOf('\n');
  return end < 0 ? text : text.substring(0, end);
}
