import 'dart:async';
import 'dart:collection';

import 'package:meta/meta.dart';

/// How serious a [LogEntry] is, from the least to the most.
enum LogLevel { debug, info, warning, error }

/// One entry of the app's log.
///
/// [error] and [stack] are text, so an entry can be written to a file or a bug
/// report as it is.
@immutable
final class LogEntry {
  const LogEntry({
    required this.time,
    required this.level,
    required this.message,
    this.error,
    this.stack,
  });

  /// When the entry was logged.
  final DateTime time;

  /// How serious the entry is.
  final LogLevel level;

  /// What happened, in a line of text.
  final String message;

  /// What was thrown, as text, or null when the entry is not about an error.
  final String? error;

  /// The stack trace, as text with one frame to a line, or null.
  final String? stack;

  /// The characters in [message], [error] and [stack] together.
  ///
  /// This is what [LogRing] counts an entry by, once it has cut the fields.
  int get length =>
      message.length + (error?.length ?? 0) + (stack?.length ?? 0);

  /// The entry as text, for the log file and for a bug report.
  ///
  /// The first line holds the time in UTC, a letter for the level (`D`, `I`,
  /// `W` or `E`) and the [message]. Then, when there is an [error], comes a
  /// line `  ! <error>`, and then each line of the [stack] indented by two
  /// spaces:
  ///
  /// ```
  /// 2026-10-20T13:04:05.123Z W m
  ///   ! boom
  ///   #0 a
  ///   #1 b
  /// ```
  ///
  /// Empty stack lines are left out. The text of a `StackTrace` ends with a
  /// newline, which would otherwise add a line of two spaces to every error
  /// entry. A [message] or [error] of several lines is written as it is.
  ///
  /// The lines are joined with `\n` and none follows the last, so whoever
  /// writes entries one after another adds the newline between them.
  String format() {
    final out = StringBuffer()
      ..write(time.toUtc().toIso8601String())
      ..write(' ')
      ..write(_levelLetter)
      ..write(' ')
      ..write(message);
    final error = this.error;
    if (error != null) out.write('\n  ! $error');
    final stack = this.stack;
    if (stack != null) {
      for (final line in stack.split('\n')) {
        if (line.isNotEmpty) out.write('\n  $line');
      }
    }
    return out.toString();
  }

  String get _levelLetter => switch (level) {
    LogLevel.debug => 'D',
    LogLevel.info => 'I',
    LogLevel.warning => 'W',
    LogLevel.error => 'E',
  };
}

/// The newest log entries, kept in memory so a bug report can attach them, and
/// handed on to whoever listens, such as the file sink, as they arrive.
///
/// Three limits keep it small however much is logged: the number of entries
/// (`capacity`), the length of each text field (`maxEntryChars`), and the
/// characters in all the entries together (`maxTotalChars`). When an entry does
/// not fit, the oldest entries make room.
class LogRing {
  /// A ring of at most [capacity] entries and [maxTotalChars] characters in
  /// all, in which no text field is longer than [maxEntryChars] characters,
  /// bar the `... [truncated]` that says a field was cut. The defaults are the
  /// app's own.
  LogRing({
    int capacity = 2000,
    int maxEntryChars = 4000,
    int maxTotalChars = 1000000,
  }) : assert(capacity > 0, 'capacity must be positive'),
       assert(maxEntryChars >= 0, 'maxEntryChars must not be negative'),
       assert(maxTotalChars >= 0, 'maxTotalChars must not be negative'),
       _maxEntryChars = maxEntryChars,
       _maxTotalChars = maxTotalChars,
       _buffer = List<LogEntry?>.filled(capacity, null);

  /// Ends a text field that was cut.
  static const String _truncationMark = '... [truncated]';

  final int _maxEntryChars;
  final int _maxTotalChars;

  /// The circular buffer. The [_length] entries it holds run from [_start] to
  /// the end of the list and on from its beginning, the oldest first.
  final List<LogEntry?> _buffer;
  int _start = 0;
  int _length = 0;
  int _totalChars = 0;

  final StreamController<LogEntry> _controller =
      StreamController<LogEntry>.broadcast(sync: true);

  /// The entries that are stored but not yet delivered. An entry is stored the
  /// moment it is added; only its delivery can wait here.
  ///
  /// A synchronous broadcast controller throws when it is asked to fire an
  /// event while it is firing another, and a listener that logs does just that.
  final Queue<LogEntry> _pending = Queue<LogEntry>();
  bool _delivering = false;

  /// The entries added from now on, each one as [add] stored it, cut.
  ///
  /// This is a synchronous broadcast stream, so any number of listeners may
  /// listen, and they run inside [add]. A listener may add an entry itself: it
  /// is stored at once, and delivered once the listener has returned and the
  /// entries before it have been delivered. A listener that adds an entry for
  /// each entry it receives would keep the ring delivering for ever.
  Stream<LogEntry> get entries => _controller.stream;

  /// How many entries the ring holds.
  int get length => _length;

  /// The characters in the entries the ring holds, counted as
  /// [LogEntry.length] counts them. It never exceeds `maxTotalChars`.
  int get totalChars => _totalChars;

  /// Adds [entry]: stores it and delivers it to the listeners of [entries].
  ///
  /// A text field longer than `maxEntryChars` is cut to that length and ends
  /// with `... [truncated]`. The entry is stored at once, so [snapshot] shows
  /// it as soon as this call is made, and the oldest entries make room for it:
  /// one when the ring has no free place, then as many as it takes to bring
  /// [totalChars] back to `maxTotalChars`. That can include the entry itself,
  /// if it alone is longer than `maxTotalChars`.
  void add(LogEntry entry) {
    final stored = _fit(entry);
    _store(stored);
    _pending.add(stored);
    // Called again by a listener, while the loop below is delivering, this only
    // queues: that loop sends the entry once it has sent the one in hand.
    if (_delivering) return;
    _delivering = true;
    try {
      while (_pending.isNotEmpty) {
        _controller.add(_pending.removeFirst());
      }
    } finally {
      // Whatever delivery does, the ring must not stay "delivering", or it
      // would queue every entry from here on and send none. Entries still
      // queued go out with the next add.
      _delivering = false;
    }
  }

  /// A copy of the entries the ring holds, the oldest first. Later additions do
  /// not change it.
  List<LogEntry> snapshot() => [
    for (var i = 0; i < _length; i++) _buffer[(_start + i) % _buffer.length]!,
  ];

  /// Empties the ring. Listeners are not affected, and an entry already queued
  /// for delivery is still delivered.
  void clear() {
    _buffer.fillRange(0, _buffer.length, null);
    _start = 0;
    _length = 0;
    _totalChars = 0;
  }

  /// [entry] with every text field cut to the limit, or [entry] itself when
  /// none is longer, which is nearly always.
  LogEntry _fit(LogEntry entry) {
    final error = entry.error;
    final stack = entry.stack;
    if (entry.message.length <= _maxEntryChars &&
        (error == null || error.length <= _maxEntryChars) &&
        (stack == null || stack.length <= _maxEntryChars)) {
      return entry;
    }
    return LogEntry(
      time: entry.time,
      level: entry.level,
      message: _cut(entry.message),
      error: error == null ? null : _cut(error),
      stack: stack == null ? null : _cut(stack),
    );
  }

  String _cut(String text) => text.length <= _maxEntryChars
      ? text
      : '${text.substring(0, _maxEntryChars)}$_truncationMark';

  void _store(LogEntry entry) {
    if (_length == _buffer.length) _dropOldest();
    _buffer[(_start + _length) % _buffer.length] = entry;
    _length++;
    _totalChars += entry.length;
    while (_length > 0 && _totalChars > _maxTotalChars) {
      _dropOldest();
    }
  }

  void _dropOldest() {
    _totalChars -= _buffer[_start]!.length;
    _buffer[_start] = null;
    _start = (_start + 1) % _buffer.length;
    _length--;
  }
}
