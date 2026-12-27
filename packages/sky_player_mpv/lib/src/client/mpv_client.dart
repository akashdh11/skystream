import 'mpv_error.dart';
import 'mpv_event.dart';

/// Starts an mpv with [initialOptions], some of which can't be set later. Fails
/// with an [MpvStartException] when mpv can't start.
typedef MpvClientFactory = Future<MpvClient> Function(
  Map<String, String> initialOptions,
);

/// One running mpv, as the engine sees it. It never waits on mpv: every call
/// sends a request, and its future ends with mpv's answer.
///
/// **Values** are plain Dart: bool, int, double, String, List, Map, and null for
/// none. mpv reads a String the way it reads one on its command line.
///
/// **Order.** Answers and events arrive in the order mpv made them, each in a
/// turn of the event loop of its own. So what waits for an answer has run before
/// the next event arrives. Two kinds come late, because mpv hands them out only
/// when it has no answer or event left: the change of a property, and after
/// those a line of the log. The line that says why a file ended can follow its
/// [MpvEndFile]. [MpvSettled] closes each batch: everything has arrived by then
/// that changed or was logged along with the events before it and the requests
/// answered before it. So judge only then, and once more at the next one: a value
/// that changes all the time is the newest only when mpv has come to rest.
///
/// mpv may carry requests out in another order than they were made. Where the
/// order matters, wait for one before making the next.
///
/// **The end.** When mpv quits and nobody here asked it to, [MpvShutdown] is the
/// last event, and the client frees what is left of mpv by itself. From then on,
/// and from [destroy] on, [isAlive] is false and every request fails with a
/// [StateError], also one that still waits for its answer.
abstract interface class MpvClient {
  /// mpv's name for this client. Bound keys send their messages to it.
  String get clientName;

  /// The start-up options mpv refused, each with one of [MpvError].
  Map<String, int> get refusedOptions;

  /// What mpv tells, for any number of listeners. What comes while nobody
  /// listens is lost.
  Stream<MpvEvent> get events;

  /// Whether mpv still runs.
  bool get isAlive;

  /// Runs a command: its name, then its arguments by place. Answers what the
  /// command answers, null for most. Throws [MpvException] if mpv refuses.
  ///
  /// An answer means only that mpv has taken the command on. `loadfile` of a
  /// missing file names an entry too, and that entry fails afterwards.
  Future<Object?> command(List<Object?> command);

  /// Runs a command with its arguments by name.
  Future<Object?> commandNamed(String name, Map<String, Object?> args);

  /// Sets a property, or an option that can change while mpv runs. Throws
  /// [MpvException] if mpv refuses.
  Future<void> setProperty(String name, Object value);

  /// Reads a property. Throws [MpvException] when it has no value now.
  Future<Object?> getProperty(String name);

  /// Has mpv tell a property's value with [MpvPropertyChange]: once now, then
  /// each time it is another, also after [setProperty]. Of several values in
  /// quick succession mpv tells only the newest. Call it once for each property.
  void observeProperty(String name);

  /// Ends mpv and closes [events]. Its future ends when mpv has gone, or after
  /// five seconds without an answer from it. A second call shares that future.
  Future<void> destroy();
}
