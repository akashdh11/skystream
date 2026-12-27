import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

import 'atomic_write.dart';

/// Where a crash was caught.
enum CrashKind {
  /// `FlutterError.onError`: an error the framework reported, such as one
  /// thrown while building a widget.
  flutter,

  /// `PlatformDispatcher.onError`: an error nothing else caught, such as one
  /// thrown in a future that nobody awaited.
  platform,

  /// An uncaught error of the root isolate that reached its error listener. In
  /// practice the engine hands such an error to `PlatformDispatcher.onError`
  /// first.
  isolate,

  /// A run that the system ended badly, found out when the app next started,
  /// such as an ANR or a native crash.
  exit,
}

/// One crash, as the app keeps it for the bug report.
@immutable
final class CrashRecord {
  const CrashRecord({
    required this.time,
    required this.kind,
    required this.message,
    this.stack,
    this.context,
  });

  /// Reads a record that [toJson] wrote.
  ///
  /// A `stack` or a `context` that is null or missing is null. Anything else
  /// that is not a record throws a [FormatException]: a `time` that is not a
  /// text `DateTime.parse` reads, a `kind` that is not the name of a
  /// [CrashKind], a `message` that is not text, or a `stack` or a `context`
  /// that is neither text nor null. The time comes back in UTC.
  factory CrashRecord.fromJson(Map<String, Object?> json) => CrashRecord(
    time: _timeOf(json['time']),
    kind: _kindOf(json['kind']),
    message: _textOf(json, 'message'),
    stack: _optionalTextOf(json, 'stack'),
    context: _optionalTextOf(json, 'context'),
  );

  /// When the crash happened. For a [CrashKind.exit], it is when the system
  /// ended the run.
  final DateTime time;

  /// Where the crash was caught.
  final CrashKind kind;

  /// What went wrong, in a text of its own.
  final String message;

  /// The stack trace as text, or null when there was none.
  final String? stack;

  /// Where the crash was caught, such as the library that reported it, or
  /// null.
  final String? context;

  /// The record as JSON.
  ///
  /// The `time` is an ISO 8601 text in UTC, the `kind` is its name, and then
  /// come the `message`, the `stack` and the `context`. A `stack` or a
  /// `context` that is null is left out.
  Map<String, Object?> toJson() => {
    'time': time.toUtc().toIso8601String(),
    'kind': kind.name,
    'message': message,
    if (stack != null) 'stack': stack,
    if (context != null) 'context': context,
  };
}

final Map<String, CrashKind> _kindsByName = CrashKind.values.asNameMap();

DateTime _timeOf(Object? value) {
  if (value is! String) throw const FormatException('"time" is not a text');
  return DateTime.parse(value).toUtc();
}

CrashKind _kindOf(Object? value) =>
    (value is String ? _kindsByName[value] : null) ??
    (throw const FormatException('"kind" is not the name of a crash kind'));

String _textOf(Map<String, Object?> json, String key) => switch (json[key]) {
  final String text => text,
  _ => throw FormatException('"$key" is not a text'),
};

String? _optionalTextOf(Map<String, Object?> json, String key) =>
    switch (json[key]) {
      null => null,
      final String text => text,
      _ => throw FormatException('"$key" is neither a text nor null'),
    };

/// Where the app keeps the record of its crashes, so that a later run can tell
/// the user what went wrong, and a bug report can show it.
///
/// Error hooks call a store and do not wait for it. A failure to record an
/// error would be one more error to report, so no method of a store throws,
/// however it fails.
abstract interface class CrashStore {
  /// Keeps [r]. The future completes once [r] is stored or, when it could not
  /// be, lost. It never completes with an error.
  Future<void> record(CrashRecord r);

  /// The newest [limit] records, the newest first, or fewer when the store
  /// holds fewer. The list is empty when the store holds none, when [limit] is
  /// not above 0, and when the store cannot be read. The future never
  /// completes with an error.
  Future<List<CrashRecord>> recent({int limit = 20});

  /// Forgets every record, and says whether they are gone. A crash's message can
  /// name a title or a film's file, so they go when a person starts over. The
  /// future never completes with an error.
  Future<bool> clear();
}

/// A [CrashStore] that keeps its records in `crashes.jsonl` in a directory.
///
/// The file holds one JSON object to a line (see [CrashRecord.toJson]), the
/// oldest first, and the newest `keep` lines at most.
///
/// [record] appends a line and flushes it to the disk before it completes, so a
/// record survives the process dying right after it. The process can also die
/// in the middle of the append, and then the file ends in a line that stops
/// short and has no newline. The next record starts with a newline, so that
/// line stays a line of its own and does not swallow the record after it.
/// [recent] skips every line that is not a record, so a line like that costs
/// nothing but its place.
///
/// When the file then holds more than `keep` lines, the newest `keep` of them
/// are written back with [writeFileAtomically]. Every line counts, the ones
/// that are not records too, and those are kept as they are for as long as they
/// are among the newest.
///
/// [record], [recent] and [clear] run one at a time, in the order they were
/// called. So
/// [recent] sees every record that was called before it on the same store,
/// whether or not the caller waited for it. The store does not know about other
/// stores: only one may write to a directory.
///
/// The file is read once, when the first record is written, to learn how many
/// lines it holds and whether the last one ends in a newline. The store keeps
/// both from then on, so a record costs one append and, when the file is full,
/// the read and the write of a trim. After an error the store forgets what it
/// knew, such as a half-written line or a directory that was deleted, and reads
/// the file again before the next record. Each of these reads is preceded by
/// creating the directory, parents included, if it is not there.
///
/// The store never throws and never logs: an error hook is its caller, and
/// logging from there could report the error again. A record that cannot be
/// written is lost, and [recent] answers an empty list for a file it cannot
/// read.
final class FileCrashStore implements CrashStore {
  /// A store that keeps its records in [dir], and `keep` of them at most.
  ///
  /// Nothing touches the file system until the first call.
  FileCrashStore(Directory dir, {this._keep = 50})
    : assert(_keep > 0, 'keep must be positive'),
      _dir = dir,
      file = File(p.join(dir.path, 'crashes.jsonl'));

  final Directory _dir;
  final int _keep;

  /// `crashes.jsonl`, the file the records are kept in.
  final File file;

  /// What the store knows of the file: how many lines it holds, and whether the
  /// last one ends in a newline, which an empty file does too. It is null when
  /// the file has to be read to find out.
  ({int lines, bool endsInNewline})? _known;

  /// The calls run in a chain: each waits for the one before it.
  Future<void> _tail = Future<void>.value();

  @override
  Future<void> record(CrashRecord r) => _queued(() async {
    try {
      await _append(r);
    } on Object {
      _known = null;
    }
  });

  @override
  Future<List<CrashRecord>> recent({int limit = 20}) => _queued(() async {
    try {
      return await _read(limit);
    } on Object {
      return <CrashRecord>[];
    }
  });

  @override
  Future<bool> clear() => _queued(() async {
    _known = null;
    try {
      await file.delete();
      return true;
    } on PathNotFoundException {
      return true;
    } on Object {
      return false;
    }
  });

  /// Runs [task] once every task queued before it has finished.
  ///
  /// A task catches its own errors. If one escaped, it would fail every task
  /// after it too.
  Future<T> _queued<T>(Future<T> Function() task) {
    final result = _tail.then((_) => task());
    _tail = result;
    return result;
  }

  /// Appends [r] as a line, and trims the file when it has grown past `keep`.
  Future<void> _append(CrashRecord r) async {
    final known = _known ?? await _scan();
    final line = jsonEncode(r.toJson());
    await file.writeAsString(
      '${known.endsInNewline ? '' : '\n'}$line\n',
      mode: FileMode.append,
      flush: true,
    );
    final lines = known.lines + 1;
    _known = (lines: lines, endsInNewline: true);
    if (lines > _keep) await _trim();
  }

  /// Reads the file, to learn what [_known] holds. The directory is created
  /// first, so the append that follows has a place to go.
  Future<({int lines, bool endsInNewline})> _scan() async {
    await _dir.create(recursive: true);
    final bytes = await _readBytes();
    return (
      lines: _linesIn(bytes).length,
      endsInNewline: bytes.isEmpty || bytes.last == _newline,
    );
  }

  /// Writes the newest `keep` lines of the file back.
  Future<void> _trim() async {
    final lines = _linesIn(await _readBytes());
    if (lines.length <= _keep) {
      // The count was out of date, as it is when someone else changed the file.
      // Nothing to cut: look again at the next record.
      _known = null;
      return;
    }
    final kept = lines.sublist(lines.length - _keep);
    await writeFileAtomically(
      file,
      [for (final line in kept) '$line\n'].join(),
    );
    _known = (lines: kept.length, endsInNewline: true);
  }

  /// The newest [limit] records of the file, the newest first.
  Future<List<CrashRecord>> _read(int limit) async {
    final records = <CrashRecord>[];
    final lines = _linesIn(await _readBytes());
    for (var i = lines.length - 1; i >= 0 && records.length < limit; i--) {
      final record = _recordOf(lines[i]);
      if (record != null) records.add(record);
    }
    return records;
  }

  /// The bytes of the file, or none when the file is not there yet.
  Future<Uint8List> _readBytes() async {
    try {
      return await file.readAsBytes();
    } on PathNotFoundException {
      return Uint8List(0);
    }
  }
}

/// The byte of `\n`.
const int _newline = 0x0A;

/// The lines of [bytes], without their newlines.
///
/// A byte sequence that is not UTF-8 becomes U+FFFD. A character that a dying
/// process cut in two thus spoils its own line, and not the whole file.
List<String> _linesIn(Uint8List bytes) {
  final lines = utf8.decode(bytes, allowMalformed: true).split('\n');
  // What follows the last newline is not a line when it is empty, and it is
  // empty both in a file that ends in a newline and in a file with nothing in it.
  if (lines.last.isEmpty) lines.removeLast();
  return lines;
}

/// The record that [line] holds, or null when it holds none.
CrashRecord? _recordOf(String line) {
  try {
    final json = jsonDecode(line);
    if (json is Map<String, Object?>) return CrashRecord.fromJson(json);
  } on FormatException {
    // Not JSON, or JSON that is no record.
  }
  return null;
}
