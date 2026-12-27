import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

import 'log_ring.dart';

/// The least time between the starts of two flushes that errors asked for.
const Duration _errorFlushFloor = Duration(milliseconds: 250);

/// Writes log entries to `app.log` in a directory, and keeps the file before it
/// as `app.1.log`, so a long run never takes more than two files.
///
/// [write] only adds the entry to a buffer in memory. A flush appends everything
/// buffered, the chunk, to `app.log` in one piece, as UTF-8. It happens
///
/// - `flushInterval` after the first line that waits, however many lines join
///   it, so a quiet app writes in bursts and a silent one never wakes up;
/// - after an error entry, on the next turn of the event loop, so unless the
///   process is killed within the next few milliseconds, the error is on disk.
///   Flushes that errors ask for start at least 250 ms apart: an error that
///   comes sooner after the last one waits for the 250 ms mark, and every
///   error until then is written with it. An extension that logs an error in
///   a loop would otherwise keep a slow disk writing without a pause;
/// - when [flushNow] or [close] is called.
///
/// At most `maxBufferedChars` characters wait in memory, whether or not a flush
/// is running. A line that would take the buffer past that is dropped. The next
/// chunk ends with one line, `… <n> lines dropped`, which counts the lines
/// dropped since the previous such line was written, whether for the buffer or
/// for a file-system error.
///
/// When the size of `app.log` and the chunk together would pass `maxFileBytes`,
/// the flush first deletes `app.1.log` and renames `app.log` to it. The chunk
/// is never split, so one larger than `maxFileBytes` makes `app.log` larger
/// too. With the defaults that cannot happen: a chunk is at most 262,144
/// characters and a drop line, which is under 1 MiB even at three bytes a
/// character.
///
/// The sink counts the size of `app.log` itself, so only one sink may write to
/// a directory.
///
/// A flush is not forced to the disk. What it has appended survives the app
/// being killed, which is what the system does to a cached app, but not the
/// power being cut.
///
/// The sink never throws and never logs. A file-system error drops the chunk it
/// hit, and the next flush tries again. It is meant to listen to a [LogRing],
/// so a sink that logged its own failure would feed the ring that feeds it.
class LogFileSink {
  /// A sink that writes to [dir], which is created on the first flush.
  ///
  /// The size at which `app.log` is rotated is `maxFileBytes`, the time a line
  /// waits for a flush is `flushInterval`, and the characters that may wait
  /// are `maxBufferedChars`. The defaults are the app's own.
  ///
  /// Nothing touches the file system, and no timer runs, until a line is
  /// written.
  LogFileSink({
    required Directory dir,
    this._maxFileBytes = 2097152,
    this._flushInterval = const Duration(seconds: 5),
    this._maxBufferedChars = 262144,
  }) : _dir = dir,
       currentFile = File(p.join(dir.path, 'app.log')),
       previousFile = File(p.join(dir.path, 'app.1.log'));

  final Directory _dir;
  final int _maxFileBytes;
  final Duration _flushInterval;
  final int _maxBufferedChars;

  /// `app.log`, the file lines are appended to.
  final File currentFile;

  /// `app.1.log`, which is `app.log` as it was when it last filled up.
  final File previousFile;

  /// The lines that wait for a flush, each followed by its newline.
  final StringBuffer _buffer = StringBuffer();

  /// The characters in [_buffer], newlines included. This is what
  /// `maxBufferedChars` limits.
  int _bufferedChars = 0;

  /// The entries in [_buffer].
  int _bufferedLines = 0;

  /// The entries lost to the buffer cap or to a file-system error, over the
  /// sink's life.
  int _droppedTotal = 0;

  /// The entries lost since the last drop line was written. The next chunk
  /// reports them.
  int _droppedUnreported = 0;

  Timer? _timer;
  bool _closed = false;

  /// The flush that an error asked for, while it is scheduled and has not
  /// run. [close] takes it down: its own flush writes the lines.
  Timer? _errorFlush;

  /// When the last flush that an error asked for ran, or null before the first.
  DateTime? _lastErrorFlushAt;

  /// The flushes run in a chain, one at a time. A link takes the buffer when
  /// the one before it has finished.
  Future<void> _flushes = Future<void>.value();

  /// The link that waits in the chain and has not started yet, or null when
  /// there is none. It has not taken the buffer, so a [flushNow] call that
  /// finds it joins it instead of adding a link: the chain never holds more
  /// than the flush that runs and this one, however slow the file system is.
  Future<void>? _queued;

  /// Whether the directory exists, as far as the sink knows. It is only set
  /// once creating it has worked, so a failure is tried again.
  bool _dirCreated = false;

  /// The size of `app.log` in bytes, or null when it has to be read.
  int? _fileBytes;

  /// How many entries the sink has lost over its life, to the buffer cap or to
  /// file-system errors.
  ///
  /// The drop line in the file counts the same entries, but only those since
  /// the previous drop line was written.
  int get droppedLines => _droppedTotal;

  /// Whether the timer that flushes the buffer after `flushInterval` is
  /// waiting. It starts with the first line that waits, and ends when it fires
  /// or when a flush takes the buffer.
  @visibleForTesting
  bool get debugTimerArmed => _timer != null;

  /// Adds [entry] to the buffer, or drops it when the buffer is full.
  ///
  /// Does nothing once the sink is closed. Never throws.
  void write(LogEntry entry) {
    if (_closed) return;
    final line = entry.format();
    final size = line.length + 1;
    if (_bufferedChars + size > _maxBufferedChars) {
      _droppedTotal++;
      _droppedUnreported++;
    } else {
      final wasEmpty = _bufferedLines == 0;
      _buffer
        ..write(line)
        ..write('\n');
      _bufferedChars += size;
      _bufferedLines++;
      // Only the first line that waits starts the clock. The ones after it are
      // written with it, so a steady stream is flushed every interval and does
      // not keep postponing its own flush.
      if (wasEmpty) _timer ??= Timer(_flushInterval, _onIntervalElapsed);
    }
    // A full buffer is a reason to flush too, so an error that was dropped
    // still brings the lines before it to disk.
    if (entry.level == LogLevel.error) _scheduleErrorFlush();
  }

  /// Writes everything buffered, or drops it when the file system fails.
  ///
  /// Completes once every line that was buffered when this was called has been
  /// written or dropped. When a flush is already running, that flush has taken
  /// its lines already, so this one waits for it and then flushes again. When
  /// a flush already waits for the running one, this call joins it, as do the
  /// flushes that errors and the interval ask for: it has not taken the buffer
  /// yet, so it takes these lines too. Never throws.
  Future<void> flushNow() {
    final queued = _queued;
    if (queued != null) return queued;
    final flushed = _flushes.then<void>((_) {
      // It starts: the lines buffered from now on are for the next flush.
      _queued = null;
      return _flushBuffer();
    });
    _queued = flushed;
    _flushes = flushed;
    return flushed;
  }

  /// Flushes what remains and stops the sink: [write] ignores every entry from
  /// now on, and counts none of them.
  ///
  /// Completes once the last flush has finished. Closing twice is harmless.
  Future<void> close() {
    _closed = true;
    _timer?.cancel();
    _timer = null;
    _errorFlush?.cancel();
    _errorFlush = null;
    return flushNow();
  }

  /// Deletes both files, with the lines that wait for a flush. What is written
  /// once it has begun goes into a new `app.log`.
  ///
  /// It waits for the flush that runs. Unlike the rest of the sink it throws:
  /// a [FileSystemException] when a file can't be deleted, once both have been
  /// tried.
  Future<void> clear() {
    final cleared = _flushes.then((_) => _clear());
    _flushes = cleared.then<void>((_) {}, onError: (Object _) {});
    return cleared;
  }

  Future<void> _clear() async {
    _buffer.clear();
    _bufferedChars = 0;
    _bufferedLines = 0;
    _timer?.cancel();
    _timer = null;
    _fileBytes = null;
    FileSystemException? failure;
    for (final file in [currentFile, previousFile]) {
      try {
        await file.delete();
      } on PathNotFoundException {
        // There was none.
      } on FileSystemException catch (error) {
        failure ??= error;
      }
    }
    if (failure != null) throw failure;
  }

  void _onIntervalElapsed() {
    _timer = null;
    unawaited(flushNow());
  }

  /// Flushes on the next turn of the event loop, not inside [write], so a
  /// burst of errors is written once and the listener that called [write]
  /// returns at once.
  ///
  /// When the last flush that an error asked for ran less than 250 ms ago, the
  /// flush waits for the 250 ms mark instead. While one is scheduled, every
  /// error joins it. A clock that was set back counts as 250 ms gone by.
  void _scheduleErrorFlush() {
    if (_errorFlush != null) return;
    final last = _lastErrorFlushAt;
    final since = last == null ? null : clock.now().difference(last);
    _errorFlush = Timer(
      since == null || since.isNegative || since >= _errorFlushFloor
          ? Duration.zero
          : _errorFlushFloor - since,
      _onErrorFlushDue,
    );
  }

  /// The flush that an error asked for. It notes when it ran, for the floor.
  void _onErrorFlushDue() {
    _errorFlush = null;
    _lastErrorFlushAt = clock.now();
    unawaited(flushNow());
  }

  /// One flush: takes the buffer, and appends it to `app.log`. Never throws.
  Future<void> _flushBuffer() async {
    // Lines that are dropped wait for a chunk to be reported in. They are not
    // a reason to write one.
    if (_bufferedLines == 0) return;
    final lines = _bufferedLines;
    final reported = _droppedUnreported;
    if (reported > 0) _buffer.write('… $reported lines dropped\n');
    final chunk = _buffer.toString();
    // From here on the buffer is empty, so lines that arrive while the chunk is
    // being written are counted against the cap afresh, and the first of them
    // starts the timer again.
    _buffer.clear();
    _bufferedChars = 0;
    _bufferedLines = 0;
    _timer?.cancel();
    _timer = null;
    try {
      final bytes = utf8.encode(chunk);
      if (!_dirCreated) {
        await _dir.create(recursive: true);
        _dirCreated = true;
      }
      var size = _fileBytes ?? await _readFileBytes();
      // An empty file is not rotated: there is nothing in it to keep.
      if (size > 0 && size + bytes.length > _maxFileBytes) {
        await _rotate();
        size = 0;
      }
      await currentFile.writeAsBytes(bytes, mode: FileMode.append);
      _fileBytes = size + bytes.length;
      // The lines dropped while the chunk was being written stay owed.
      _droppedUnreported -= reported;
    } on Object {
      // The chunk is lost, and so is the drop line in it, so what it reported
      // is still owed. Whatever the sink believed about the files may have gone
      // stale, such as a deleted directory or a half-written file, so it looks
      // again next time.
      _dirCreated = false;
      _fileBytes = null;
      _droppedTotal += lines;
      _droppedUnreported += lines;
    }
  }

  /// The size of `app.log`, which is 0 when there is none yet.
  Future<int> _readFileBytes() async {
    final stat = await currentFile.stat();
    return stat.type == FileSystemEntityType.file ? stat.size : 0;
  }

  /// Makes `app.log` the new `app.1.log`, which replaces the old one.
  Future<void> _rotate() async {
    if (await previousFile.exists()) await previousFile.delete();
    await currentFile.rename(previousFile.path);
  }
}
