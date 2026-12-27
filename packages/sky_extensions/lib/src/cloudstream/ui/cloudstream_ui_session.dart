/// A screen a CloudStream plugin has open (plan 2F-9): v2's
/// `ExtensionUiSession`, over the runtime. The runtime's screens' link
/// (`CloudStreamUiLink`) makes each one, routes its engine's events to it,
/// and hears its end.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;

import '../../model/extension_failure.dart';
import '../cloudstream_runtime.dart' show CloudStreamLoad;
import '../cloudstream_words.dart' show cloudStreamWords;
import 'cloudstream_typed_texts.dart';
import 'cloudstream_ui_tree.dart';

/// The windows of [event], an engine's `ui` event, bottom to top: what a
/// screen shows. Throws when a window can't be read. A screen given a `ui` it
/// can't read keeps its last windows, and so does what the runtime keeps for
/// a screen it is opening.
@internal
List<CloudStreamUiWindow> cloudStreamUiWindowsOf(Map<String, dynamic> event) {
  final windows = event['windows'];
  return List.unmodifiable([
    if (windows is List)
      for (final window in windows)
        if (window is Map)
          CloudStreamUiWindow.fromJson(Map<String, dynamic>.from(window)),
  ]);
}

/// What a [CloudStreamUiSession] sends to the engine that runs its screen:
/// v2's `ExtensionUiApi`, cut to a screen's own requests. The runtime gives
/// each session its own engine's, which sends nothing once that engine has
/// stopped or the runtime has closed; a test gives its own.
abstract interface class CloudStreamUiApi {
  /// Applies the person's [action] to [node] of screen [session]
  /// (`uiAction{session, node, action, value?}`). Fails with an
  /// [ExtensionFailure].
  Future<void> uiAction(int session, int node, String action, Object? value);

  /// Ends screen [session] (`closeUi{session, force}`): Back on each window,
  /// top first, and any that stay dismissed after; every window dismissed at
  /// once when [force]. Fails with an [ExtensionFailure].
  Future<void> closeUi(int session, {required bool force});
}

/// One screen a CloudStream plugin has open in the engine: its windows as
/// they change, and the person's actions, sent one after another (v2's
/// `ExtensionUiSession`, over the runtime).
///
/// The runtime makes each: a plugin's settings or kept pop-ups the app opened,
/// or a screen the engine opened by itself for a window the person waits on.
/// Its `ui` events can come before the engine answers the app's open: the
/// runtime keeps them for it. It ends once, whatever ends it: the engine
/// (`uiClosed`), or the runtime, as `unloaded`, when its plugin is removed,
/// CloudStream is switched off, its engine stops or the runtime closes; or
/// whoever shows it, as `forced` ([forceEnd]), which waits for no engine. Once
/// it has ended, nothing more is sent for it, and nothing the engine still says
/// changes it.
///
/// On Android a page node is the plugin's own WebView, lent to the screen
/// (plan 2F-11, Ruling 2F-75): [focusPage] and [blurPage] hand it the
/// keyboard and the D-pad and take them back, and [pageExits] says where the
/// focus leaves it.
///
/// Its windows' texts, the person's typed text and the plugin's crash are the
/// plugin's and the person's own: shown, never logged.
class CloudStreamUiSession extends ChangeNotifier {
  /// Screen [id] of [plugin], named [name], on the engine its first argument
  /// sends to; `onEnd` hears its end, once, and gives the reload that applies
  /// what was done in it ([reload]); `typed` takes up what is typed into it.
  /// Made by the runtime.
  @internal
  CloudStreamUiSession.internal(
    this._api, {
    required this.id,
    required this.plugin,
    required this.name,
    this._onEnd,
    CloudStreamTypedTexts? typed,
  }) : _windows = const [],
       _typedTexts = typed ?? CloudStreamTypedTexts();

  /// For tests: screen [id] of [plugin], named [name], showing [windows],
  /// whose requests go to the [CloudStreamUiApi] given first. Only its own
  /// listeners hear its end, and `onEnd` when given, whose answer is its
  /// [reload].
  @visibleForTesting
  CloudStreamUiSession.test(
    this._api, {
    this.id = 1,
    this.plugin = const ExtensionId(ExtensionSystem.cloudstream, 'test/Test'),
    this.name = 'Test',
    this._windows = const [],
    this._onEnd,
  }) : _typedTexts = CloudStreamTypedTexts();

  /// The engine's number for the screen: its events and actions name it.
  final int id;

  /// The plugin whose screen it is.
  final ExtensionId plugin;

  /// The plugin's name, as its registered source gives it: what the screen is
  /// titled with.
  final String name;

  final CloudStreamUiApi _api;
  final Future<CloudStreamLoad>? Function(CloudStreamUiSession session)? _onEnd;
  final CloudStreamTypedTexts _typedTexts;

  List<CloudStreamUiWindow> _windows;
  String? _closedReason;
  String? _closedError;
  Future<CloudStreamLoad>? _reload;
  bool _closing = false;

  /// The windows there were when [closeAll] asked last; null once that is over,
  /// for a [close] by force, and where nothing holds it up any more ([_heldAt]).
  Set<String>? _closingWindows;

  /// [actionsSent] when a question of the plugin last held up a [closeAll]. While
  /// the person has done nothing since, the next one goes through, as it does in
  /// the engine.
  int? _heldAt;
  bool _restartRequested = false;
  int _actionsSent = 0;
  ExtensionFailure? _error;
  bool _disposed = false;
  final _done = Completer<void>();

  /// The last action sent: the next one waits for it. Null until the first.
  Future<void>? _queue;

  /// The text being typed, by node, until it is sent.
  final Map<int, String> _typing = {};
  Timer? _typed;

  final _pageExits =
      StreamController<({int node, String direction})>.broadcast();

  /// How long the person pauses before what they typed is sent.
  static const _typingPause = Duration(milliseconds: 300);

  /// The actions that aren't the person's changes, as the engine counts them:
  /// closing, and a page's focus. Nothing applies after them.
  static const _uncounted = {'close', 'focus', 'blur'};

  /// Its windows, bottom to top: the last is on top. Empty before the first
  /// come, and once it has ended.
  List<CloudStreamUiWindow> get windows => _windows;

  /// Why it ended: the engine's reason (`closed`, `restart`, `replaced`,
  /// `nothing`, `error` or `unloaded`), `unloaded` when its plugin was
  /// removed, CloudStream switched off, its engine stopped or the runtime
  /// closed, or `forced` ([forceEnd]). Null while it is open.
  String? get closedReason => _closedReason;

  /// What the plugin's crash said, when it ended with `error`.
  String? get closedError => _closedError;

  /// [closedError] as a page may show and keep it: without what the person
  /// typed into the plugin's screens, redacted, and cut. Null when the crash
  /// said nothing.
  String? get closedWords => switch (_closedError?.trim()) {
    null || '' => null,
    final words => cloudStreamWords(words, scrub: _typedTexts.without),
  };

  /// Whether it has ended.
  bool get closed => _closedReason != null;

  /// Whether the whole of it was asked to close ([closeAll], or a [close] by
  /// force) and it still stands. Not once the plugin has asked something back.
  bool get closing => _closing && !closed;

  /// The reload that applies what the person did in it, or the restart its
  /// plugin asked for: set as it ends, before anybody hears of the end. Null
  /// before that, and when there is nothing to apply: nothing was done in it,
  /// it wasn't its plugin's settings, or it ended `unloaded`, whose plugin
  /// loads anew anyway. It fails as the load does, with an [ExtensionFailure];
  /// nobody has to listen. It ends: the load's own backstop does, at the latest.
  Future<CloudStreamLoad>? get reload => _reload;

  /// Completes once it has ended, or it is disposed.
  Future<void> get done => _done.future;

  /// Completes once its first windows have come, it has ended, or [timeout]
  /// has passed: what decides whether the screen opens in a sheet or full
  /// screen.
  Future<void> firstWindows({Duration timeout = const Duration(seconds: 2)}) {
    if (_windows.isNotEmpty || closed || _disposed) return Future.value();
    final ready = Completer<void>();
    void check() {
      if ((_windows.isNotEmpty || closed) && !ready.isCompleted) {
        ready.complete();
      }
    }

    addListener(check);
    return ready.future
        .timeout(timeout, onTimeout: () {})
        .whenComplete(() => removeListener(check));
  }

  /// The plugin asked to restart the app while it was open: a settings screen
  /// then reloads its plugin instead.
  bool get restartRequested => _restartRequested;

  /// The person's actions sent, closing and a page's focus aside: none means
  /// nothing to apply.
  int get actionsSent => _actionsSent;

  /// Why the last action, or a close, failed, until an action succeeds. Its
  /// message is redacted and cut, for the person.
  ExtensionFailure? get error => _error;

  /// Keyboard or D-pad focus leaving a page Android lent the screen (the
  /// engine's `pageFocusExit`): its node, and which way, `forward`,
  /// `backward`, `up`, `down`, `left` or `right`. A broadcast stream, which
  /// ends at [dispose].
  Stream<({int node, String direction})> get pageExits => _pageExits.stream;

  /// Gives the page at [node] the keyboard and the D-pad (Android's lent
  /// WebView): the `focus` action. It enters at the page's first control when
  /// [forward], at its last when not, and when null where the page had the
  /// focus before, or at its first if it had none.
  ///
  /// Not one of the person's actions: it is not counted in [actionsSent], and
  /// it is sent at once, waiting for no action the plugin still holds. Its
  /// failure is dropped. Once ended, it does nothing.
  void focusPage(int node, {required bool? forward}) {
    if (closed) return;
    _api.uiAction(id, node, 'focus', forward).ignore();
  }

  /// Takes the keyboard and the D-pad from the page at [node]: the `blur`
  /// action, sent as [focusPage] is.
  void blurPage(int node) {
    if (closed) return;
    _api.uiAction(id, node, 'blur', null).ignore();
  }

  /// Sends [action] on [node], with [value] when it takes one, after every
  /// action before it; text being typed goes first. The engine's vocabulary:
  /// `click`, `longClick`, `check` (bool), `text` (string), `submit`, `select`
  /// (index), `slide` (number), `close` (on the window holding [node]; with
  /// `'force'`, dismissed), and `focus` (bool or null) and `blur` on a page. A
  /// failure is kept in [error]: it never throws. Once ended, it does nothing.
  Future<void> act(int node, String action, [Object? value]) {
    if (closed) return Future.value();
    _flushText();
    return _send(node, action, value);
  }

  /// The person typed [text] into [node]: sent once they pause for 300 ms,
  /// or before any other action, the last text alone. Once ended, it does
  /// nothing.
  void type(int node, String text) {
    if (closed) return;
    _typing[node] = text;
    _typed?.cancel();
    _typed = Timer(_typingPause, _flushText);
  }

  /// Closes the top window, as Back would, once the actions before it are
  /// sent; with no window, asks the engine to close the screen. [force]
  /// dismisses every window at once (the visible Close). Text being typed
  /// goes first: with [force], it is sent at once, then `closeUi`, and only
  /// `closeUi`'s answer is waited for, not the text's, nor an action the
  /// plugin still holds. The engine ends the screen once its windows are gone
  /// ([done]). A failure is kept in [error]: it never throws. Once ended, it
  /// does nothing.
  Future<void> close({bool force = false}) async {
    if (closed) return;
    if (force) {
      _flushText(now: true);
      _closingWindows = null;
      _asksToClose();
      await _closeUi(force: true);
      return;
    }
    _flushText();
    await _queue;
    if (closed) return;
    if (_windows.isEmpty) {
      await _closeUi(force: false);
      return;
    }
    await _send(_windows.last.root.id, 'close', null);
  }

  /// Closes all of it as its author meant it, what the × on it does: Back on
  /// each window, top first; the engine then dismisses what still stands. A window
  /// that comes up meanwhile is the plugin's question ("Save first?"): all of it
  /// stays then, until it is answered, or this is called once more, which nothing
  /// holds up. Text
  /// being typed is sent first. It waits for no action the plugin still holds,
  /// as [close] would, and completes once the engine has answered or it has
  /// ended ([done] says when). A failure is kept in [error]: it never throws.
  /// Once ended, it does nothing.
  Future<void> closeAll() async {
    if (closed) return;
    _flushText(now: true);
    _closingWindows = _heldAt == _actionsSent
        ? null
        : {for (final window in _windows) window.id};
    _asksToClose();
    await Future.any<void>([_closeUi(force: false), done]);
  }

  /// Ends it here and now, as `forced`, whether the engine answers or not: the
  /// way out of a screen whose plugin hangs. The engine is told what was being
  /// typed, and to dismiss every window, and nobody waits for it. Its end is
  /// one as any other: counted back once, so that the plugin can be unloaded,
  /// and applied ([reload]). Once ended, it does nothing.
  void forceEnd() {
    if (closed) return;
    _flushText(now: true);
    unawaited(_closeUi(force: true));
    _end('forced', null);
  }

  /// For tests: as if the runtime had routed [event], one of the engine's
  /// `ui`, `uiClosed`, `pageFocusExit` or `restartRequested` events, to this
  /// screen.
  @visibleForTesting
  void receive(Map<String, dynamic> event) => handle(event);

  /// One engine event for this screen, routed by the runtime: `ui` (its
  /// windows, bottom to top), `uiClosed` (its end, with the reason and the
  /// plugin's crash), `pageFocusExit` (the focus left a page Android lent it,
  /// on [pageExits]; `forward` when the engine names no way) or
  /// `restartRequested` (its plugin asked to restart the app). Another
  /// screen's `ui`, `uiClosed` or `pageFocusExit` is left alone, and so is
  /// every event once it has ended.
  @internal
  void handle(Map<String, dynamic> event) {
    if (closed) return;
    switch (event['event']) {
      case 'ui' when event['session'] == id:
        // One that can't be read throws here, and the last windows stay.
        _windows = cloudStreamUiWindowsOf(event);
        if (_closingWindows case final before?
            when _windows.isNotEmpty && !before.contains(_windows.last.id)) {
          _closingWindows = null;
          _heldAt = _actionsSent;
          _closing = false;
        }
        _notify();
      case 'uiClosed' when event['session'] == id:
        final reason = event['reason'];
        final error = event['error'];
        _end(
          reason is String ? reason : 'closed',
          error is String ? error : null,
        );
      case 'pageFocusExit' when event['session'] == id:
        final node = event['node'];
        final direction = event['direction'];
        if (node is! num || _pageExits.isClosed) return;
        _pageExits.add((
          node: node.toInt(),
          direction: direction is String ? direction : 'forward',
        ));
      case 'restartRequested':
        if (_restartRequested) return;
        _restartRequested = true;
        _notify();
    }
  }

  /// Ends it as `unloaded`, unless it has ended: its plugin was removed,
  /// CloudStream switched off, its engine stopped or the runtime closed. A
  /// later `uiClosed` for it is ignored.
  @internal
  void endUnloaded() => _end('unloaded', null);

  /// Lets go of its listeners: [done] completes, [pageExits] ends, and what
  /// is being typed is dropped. The screen itself is left as it is: whoever
  /// shows it closes it first. Its end, when it comes, still counts.
  @override
  void dispose() {
    _disposed = true;
    _typed?.cancel();
    _typing.clear();
    if (!_done.isCompleted) _done.complete();
    unawaited(_pageExits.close());
    super.dispose();
  }

  /// Its end, once: why, and what the plugin's crash said.
  void _end(String reason, String? error) {
    if (closed) return;
    _closedReason = reason;
    _closedError = error;
    _windows = const [];
    _typed?.cancel();
    _typing.clear();
    if (!_done.isCompleted) _done.complete();
    try {
      // Before anybody hears of the end: who waits for [done] hears it later.
      _reload = _onEnd?.call(this);
    } finally {
      _notify();
    }
  }

  /// The whole of it is asked to close: told once.
  void _asksToClose() {
    if (_closing) return;
    _closing = true;
    _notify();
  }

  /// Sends the text being typed, after every action before it; [now], at
  /// once, ahead of an action the plugin still holds (a force close).
  void _flushText({bool now = false}) {
    _typed?.cancel();
    _typed = null;
    if (_typing.isEmpty) return;
    final typed = Map.of(_typing);
    _typing.clear();
    typed.forEach(
      (node, text) => unawaited(
        now ? _sendNow(node, 'text', text) : _send(node, 'text', text),
      ),
    );
  }

  /// Sends [action] after every action before it.
  Future<void> _send(int node, String action, Object? value) {
    _count(node, action, value);
    // Chained in the caller's zone: a completed future made where the session
    // was built would run what follows it in that zone, which may not be
    // running (a widget test's session made in setUp).
    final previous = _queue;
    final sending = previous == null
        ? _request(node, action, value)
        : previous.then((_) => _request(node, action, value));
    _queue = sending;
    return sending;
  }

  /// Sends [action] at once, ahead of the actions still under way; the next
  /// action waits for it too.
  Future<void> _sendNow(int node, String action, Object? value) {
    _count(node, action, value);
    final sending = _request(node, action, value);
    final previous = _queue;
    _queue = previous == null ? sending : Future.wait([previous, sending]);
    return sending;
  }

  /// [action] is the person's: it counts, and so does what they typed, before
  /// the plugin can quote it.
  void _count(int node, String action, Object? value) {
    if (!_uncounted.contains(action)) _actionsSent++;
    if (value is String && action == 'text') {
      _typedTexts.note(id, node, value, password: _isPassword(node));
    }
  }

  /// Whether [node] is a field for a password, or for a number that is one, as
  /// its windows show it now.
  bool _isPassword(int node) {
    bool among(CloudStreamUiNode view) =>
        (view.id == node && view.input == 'password') ||
        view.children.any(among);
    return _windows.any((window) => among(window.root));
  }

  /// [action]'s request, unless the screen has ended by its turn. Its failure
  /// is kept in [error], and an action that succeeds clears it.
  Future<void> _request(int node, String action, Object? value) async {
    if (closed) return;
    try {
      await _api.uiAction(id, node, action, value);
      if (_error != null && !closed) {
        _error = null;
        _notify();
      }
    } on Object catch (error) {
      _failed(error);
    }
  }

  Future<void> _closeUi({required bool force}) async {
    try {
      await _api.closeUi(id, force: force);
    } on Object catch (error) {
      _failed(error);
    }
  }

  /// A request failed. A word that comes after its end changes nothing.
  void _failed(Object error) {
    if (closed) return;
    _error = error is ExtensionFailure
        ? error
        : ExtensionFailed(
            plugin,
            'the screen could not be reached (${error.runtimeType})',
            isOurs: true,
          );
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }
}
