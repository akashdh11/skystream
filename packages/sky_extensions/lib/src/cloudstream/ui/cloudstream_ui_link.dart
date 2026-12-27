/// A CloudStream plugin's screens (plan 2F-9, Ruling 2F-50), as one of the
/// runtime's engine listeners: the screens the app opens (a plugin's
/// settings, its kept pop-ups) and the ones the engine opens by itself for a
/// window the person waits on, each a [CloudStreamUiSession], and the
/// plugins' kept pop-ups' titles. Not exported: the runtime builds it.
library;

import 'dart:async';

import 'package:cs3_engine/cs3_engine.dart'
    show Cs3Client, Cs3EngineException, Cs3Request;
import 'package:meta/meta.dart' show visibleForTesting;
import 'package:sky_core/sky_core.dart' show ExtensionId;

import '../../logging/extension_log.dart';
import '../../model/extension_failure.dart';
import '../../scheduler/call_scope.dart';
import '../cloudstream_engine_listener.dart';
import '../cloudstream_runtime.dart' show CloudStreamLoad;
import 'cloudstream_typed_texts.dart';
import 'cloudstream_ui_session.dart';

/// Where a screen the app opens runs: the engine its plugin is loaded on, the
/// plugin's file and its name.
typedef CloudStreamUiTarget = ({Cs3Client client, String path, String name});

/// Links the CloudStream engine's screens to the app. The runtime builds one,
/// and tells it of every engine's start, events and stop (Ruling 2F-50).
/// - **Screens the app opens** ([openSettings], [openPopups]): the plugin
///   loads first, through the runtime; then `openSettings{path}` or
///   `openPopups{path}` goes straight to its engine, outside the lane, and
///   answers the screen's session. Its `ui` events can come before that
///   answer, and are kept for it, bounded: the last `ui` of each session not
///   yet known that can be read, its `uiClosed`, and the plugin's
///   `restartRequested`. The answer is waited for [openBackstop] at most. The
///   caller may give a scope, whose cancel ends its wait at once, during the
///   load or the open (plan 2H-7). The engine isn't told to stop an open given
///   up on: it would leave a window that still comes to nobody. Its answer
///   comes, and its screen is closed then.
/// - **One with nothing to show** fails as [ExtensionShowedNothing]: the engine
///   ends its screen as `nothing`, then fails the open.
/// - **Screens the engine opens by itself** (`uiOpened`), each for a window a
///   plugin showed while the person waits on it, come on [waitingScreens],
///   once each. One of a plugin not registered is closed at once.
/// - **A screen's events** reach it on the engine that runs it alone, each
///   screen held by its engine and its number there: `ui`, `uiClosed` and
///   Android's `pageFocusExit` (plan 2F-11, Ruling 2F-75) by its session,
///   `restartRequested` by its plugin. A `pageFocusExit` for a screen not yet
///   known is dropped: no page of it shows.
/// - **The policy's counts**: each screen counts as one of its plugin's in
///   use (`sessionOpened`) until it ends (`sessionClosed`, after which the
///   runtime runs its deferred unloads). A screen the app opens counts from
///   before its plugin's load ends, so nothing unloads the plugin between its
///   load and its screen; and one given up on until the engine has answered, or
///   stopped.
/// - **Full-screen windows** (Rulings 2F-94 and 2F-99): [showsFullScreen]
///   says whether one of a plugin's screens on an engine shows one, whoever
///   opened it, which holds the runtime's backstop of the plugin's person
///   calls still, as the engine's clock is; the runtime hears each change of
///   a screen's windows, and each screen's end.
/// - **A screen's end**, whatever ends it, is counted once: the engine's
///   `uiClosed`, or `unloaded` at once when its plugin is removed
///   ([pluginRemoved]), CloudStream is switched off ([switchedOff]), its
///   engine stops ([engineStopped]) or the runtime closes ([close]); or
///   `forced`, by whoever shows it ([CloudStreamUiSession.forceEnd]). A later
///   `uiClosed` for it is ignored, and nothing more is sent for it.
/// - **The apply rule**: a settings screen that ends after the person's
///   actions, or after its plugin asked to restart (`restartRequested`, or the
///   end's own reason), reloads the plugin afresh, which the screen then has
///   ([CloudStreamUiSession.reload]), unless it ended `unloaded`: the plugin is
///   no longer loaded then, and its next load runs anew anyway. Pop-ups and
///   waiting screens reload nothing.
/// - **What was typed** into a plugin's screens is kept in memory, so that it
///   is cut out of what the plugin says later ([withoutTyped]), until the
///   plugin is no longer installed ([keepTypedOf]).
/// - **Kept pop-ups** (`popups`): their titles come on [popupTitles], and a
///   dead engine's, a removed plugin's and an updated one's go empty.
///   `popupKept`, `popupDropped` and `popupEscaped` are logged.
///
/// Its log lines carry labels, the engine's own words and counts alone: a
/// window's text, a field's value, typed text, a plugin's crash or error and
/// a pop-up's title are the plugin's and the person's own.
final class CloudStreamUiLink implements CloudStreamEngineListener {
  /// A link whose screens' plugins load through [_load], which refuses as
  /// the runtime's loads do, and whose engine failures [_failureOf] types.
  /// [_idOf] and [_nameOf] read the registered plugin at an event's path.
  /// [_sessionOpened] and [_sessionClosed] count each screen in the policy;
  /// [_reloadAfresh] applies a settings screen's changes, and [_leftUnapplied]
  /// hears of those of one that ended `unloaded`. [_windowsChanged]
  /// hears a screen's windows change, or its end. [_log] takes its lines.
  CloudStreamUiLink({
    required this._load,
    required this._idOf,
    required this._nameOf,
    required this._failureOf,
    required this._sessionOpened,
    required this._sessionClosed,
    required this._reloadAfresh,
    this._leftUnapplied,
    this._windowsChanged,
    this._log,
  });

  final Future<CloudStreamUiTarget> Function(ExtensionId id) _load;
  final ExtensionId? Function(String path) _idOf;
  final String? Function(String path) _nameOf;
  final ExtensionFailure Function(Object error, ExtensionId id) _failureOf;
  final void Function(ExtensionId id) _sessionOpened;
  final void Function(ExtensionId id) _sessionClosed;
  final Future<CloudStreamLoad> Function(ExtensionId id) _reloadAfresh;
  final void Function(ExtensionId id)? _leftUnapplied;
  final void Function()? _windowsChanged;
  final ExtensionLog? _log;

  /// How long the engine's answer to `openSettings` or `openPopups` is
  /// waited for. The engine itself gives up on a screen that shows nothing
  /// within 33 s (30 s for its main thread to run the plugin's code, then
  /// 3 s for a window); a main thread the plugin blocks for good would hold
  /// the answer for ever.
  static const openBackstop = Duration(minutes: 1);

  /// The open screens, by the engine that runs each and its session there:
  /// each engine numbers its screens from 1, so a new engine's screen never
  /// takes an old one's place.
  final _screens = <(Cs3Client, int), _Screen>{};

  /// The screens the app is opening, until the engine answers.
  final _opening = <_Opening>{};

  /// Each plugin's kept pop-ups' titles, while it has any.
  final _kept = <ExtensionId, List<String>>{};

  /// What the person typed into each plugin's screens, until [keepTypedOf].
  final _typed = <ExtensionId, CloudStreamTypedTexts>{};

  final _waiting = StreamController<CloudStreamUiSession>.broadcast();
  final _titles = StreamController<(ExtensionId, List<String>)>.broadcast();

  bool _closed = false;

  /// The screens the engine opens by itself (`uiOpened`), once each. A
  /// broadcast stream, which ends at [close].
  Stream<CloudStreamUiSession> get waitingScreens => _waiting.stream;

  /// Each plugin's kept pop-ups' titles, newest first, as they change. A
  /// broadcast stream, which ends at [close].
  Stream<(ExtensionId, List<String>)> get popupTitles => _titles.stream;

  /// For tests: how many events the opens under way keep for their screens.
  @visibleForTesting
  int get earlyEventsKept =>
      _opening.fold(0, (kept, opening) => kept + opening.kept);

  /// Opens [id]'s settings screen: see the class's doc. [scope]'s cancel ends
  /// the wait at once, as [ExtensionCancelled]: the plugin's load goes on,
  /// and a screen the engine still opens is closed when it answers. One
  /// cancelled already starts nothing.
  Future<CloudStreamUiSession> openSettings(
    ExtensionId id, {
    CallScope? scope,
  }) => _open(id, _Purpose.settings, scope);

  /// Opens [id]'s kept pop-ups as a screen: see the class's doc. [scope] is
  /// as [openSettings]'s.
  Future<CloudStreamUiSession> openPopups(ExtensionId id, {CallScope? scope}) =>
      _open(id, _Purpose.popups, scope);

  /// [text], [id]'s own words, without what the person typed into its screens.
  String withoutTyped(ExtensionId id, String text) =>
      _typed[id]?.without(text) ?? text;

  /// [text], the engine's own words, which can quote any plugin's, without
  /// what the person typed into the screens of any.
  String withoutAnyTyped(String text) =>
      _typed.values.fold(text, (left, typed) => typed.without(left));

  /// Forgets what was typed into the screens of every plugin not among
  /// [installed].
  void keepTypedOf(Set<ExtensionId> installed) =>
      _typed.removeWhere((id, _) => !installed.contains(id));

  /// Force-closes [id]'s waiting screens on [client], the engine of a person
  /// call of [id]'s the runtime gave up on (a cancel, or its backstop), which
  /// may be held by one. Each ends as the engine then says.
  void closeWaitingScreens(ExtensionId id, Cs3Client client) {
    if (_closed) return;
    for (final screen in [..._screens.values]) {
      final session = screen.session;
      if (screen.purpose == _Purpose.waiting &&
          session.plugin == id &&
          identical(screen.client, client) &&
          !session.closed) {
        unawaited(_dismiss(client, session.id, id));
      }
    }
  }

  /// Whether one of [id]'s screens on [client] shows a full-screen window
  /// now (a game, a full-screen sign-in), a waiting screen or one the app
  /// opened: the engine's clock stands still for [id]'s person calls there
  /// while any does (Rulings 2F-94 and 2F-99).
  bool showsFullScreen(ExtensionId id, Cs3Client client) {
    for (final screen in _screens.values) {
      final session = screen.session;
      if (session.plugin == id &&
          identical(screen.client, client) &&
          !session.closed &&
          session.windows.any((window) => window.fullScreen)) {
        return true;
      }
    }
    return false;
  }

  /// Force-closes every screen open on [client], for a runtime that closes
  /// while its engine stays, as Android's and iOS's does (Ruling 2F-95), and
  /// completes once the engine has answered each: its failure is logged.
  /// Each ends as the engine says, or as `unloaded` at [close].
  Future<void> closeScreensOn(Cs3Client client) {
    if (_closed) return Future.value();
    return Future.wait([
      for (final screen in [..._screens.values])
        if (identical(screen.client, client) && !screen.session.closed)
          _dismiss(client, screen.session.id, screen.session.plugin),
    ]);
  }

  /// [id] was removed: its screens end as `unloaded` now, whether or not the
  /// engine's `uiClosed` comes, a screen it is opening is closed when the
  /// engine answers, and its kept pop-ups' titles go.
  void pluginRemoved(ExtensionId id) {
    if (_closed) return;
    for (final opening in _opening) {
      if (opening.id == id) opening.cancelled = true;
    }
    for (final screen in [..._screens.values]) {
      if (screen.session.plugin == id) screen.session.endUnloaded();
    }
    _forgetKept(id);
  }

  /// [id] has a new version, or a new file: its kept pop-ups' titles go, since
  /// the engine drops them by the old file's path, which is nobody's now.
  void pluginUpdated(ExtensionId id) {
    if (!_closed) _forgetKept(id);
  }

  void _forgetKept(ExtensionId id) {
    if (_kept.remove(id) != null) _titles.add((id, const <String>[]));
  }

  /// CloudStream was switched off: every screen ends as `unloaded` now, and a
  /// screen the app is opening is closed when the engine answers.
  void switchedOff() {
    if (_closed) return;
    for (final opening in _opening) {
      opening.cancelled = true;
    }
    for (final screen in [..._screens.values]) {
      screen.session.endUnloaded();
    }
  }

  /// Nothing to tell a new engine.
  @override
  Future<void> engineStarted(Cs3Client client) async {}

  @override
  void onEvent(Cs3Client client, Map<String, dynamic> event) {
    if (_closed) return;
    switch (event['event']) {
      case 'uiOpened':
        _onOpened(client, event);
      case 'ui' || 'uiClosed':
        _onScreenEvent(client, event);
      case 'pageFocusExit':
        _onPageFocusExit(client, event);
      case 'restartRequested':
        _onRestart(client, event);
      case 'popups':
        _onPopups(event);
      case 'popupKept' || 'popupDropped' || 'popupEscaped':
        _onPopupNews(event);
    }
  }

  /// [client] has stopped: its screens end as `unloaded`, what a screen
  /// opening on it kept goes (its open fails as the engine's death), and its
  /// kept pop-ups' titles go.
  @override
  void engineStopped(Cs3Client client) {
    if (_closed) return;
    for (final screen in [..._screens.values]) {
      if (identical(screen.client, client)) screen.session.endUnloaded();
    }
    for (final opening in _opening) {
      if (identical(opening.client, client)) opening.clear();
    }
    for (final id in [..._kept.keys]) {
      _kept.remove(id);
      _titles.add((id, const <String>[]));
    }
  }

  /// Every screen ends as `unloaded`, standing in for the stop of the engine
  /// the runtime shuts; a screen opening fails as cancelled, and is not
  /// closed: the engine goes. Nothing more is heard or sent, and
  /// [waitingScreens] and [popupTitles] end.
  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final opening in _opening) {
      opening
        ..cancelled = true
        ..clear();
    }
    for (final screen in [..._screens.values]) {
      screen.session.endUnloaded();
    }
    _kept.clear();
    // Not waited for: a paused listener would hold the end.
    unawaited(_waiting.close());
    unawaited(_titles.close());
  }

  /// Opens a screen of [id]'s for [purpose] (see the class's doc). Its count
  /// is the open's from before the load to the engine's answer, then the
  /// screen's, or given back when it fails, once the engine has answered.
  /// [scope]'s cancel ends it as [ExtensionCancelled], as a removed plugin's
  /// does.
  Future<CloudStreamUiSession> _open(
    ExtensionId id,
    _Purpose purpose,
    CallScope? scope,
  ) async {
    bool scopeCancelled() => scope?.isCancelled ?? false;
    if (_closed || scopeCancelled()) throw ExtensionCancelled(id);
    final opening = _Opening(id);
    _opening.add(opening);
    _sessionOpened(id);
    var holding = true;
    try {
      final target = await _until(_load(id), scope, id);
      if (_closed || opening.cancelled || scopeCancelled()) {
        throw ExtensionCancelled(id);
      }
      final client = target.client;
      opening.client = client;
      final request = client.request(purpose.method!, {'path': target.path});
      final number = _sessionIn(await _answer(request, opening, scope), id);
      if (_closed ||
          opening.cancelled ||
          scopeCancelled() ||
          !client.isRunning) {
        // Removed, switched off or given up meanwhile: the screen goes. A
        // closing runtime's engine goes with it.
        if (!_closed) unawaited(_dismiss(client, number, id));
        throw ExtensionCancelled(id);
      }
      final screen = _add(client, number, id, target.name, purpose);
      holding = false;
      // What came for it before the answer, in the order it came.
      for (final event in opening.keptFor(number)) {
        _deliver(screen, event);
      }
      return screen.session;
    } on ExtensionFailed {
      if (opening.showedNothing(_idOf)) throw ExtensionShowedNothing(id);
      rethrow;
    } on ExtensionFailure {
      rethrow;
    } on Object catch (error) {
      // Whatever went wrong, the open fails typed.
      throw _failureOf(error, id);
    } finally {
      _opening.remove(opening);
      if (holding) {
        if (opening.lateAnswer case final answer?) {
          unawaited(answer.whenComplete(() => _sessionClosed(id)));
        } else {
          _sessionClosed(id);
        }
      }
    }
  }

  /// The engine's answer to [request], the one [opening] asks its engine, or
  /// its failure, typed. After [openBackstop] it fails [ExtensionTimedOut], and
  /// at [scope]'s cancel [ExtensionCancelled]: the request goes on, and a screen
  /// it still opens is closed ([_Opening.lateAnswer]).
  Future<Object?> _answer(
    Cs3Request request,
    _Opening opening,
    CallScope? scope,
  ) {
    final id = opening.id;
    final client = opening.client!;
    final outcome = Completer<Object?>();
    late final Timer backstop;
    void giveUp(ExtensionFailure failure) {
      if (outcome.isCompleted) return;
      backstop.cancel();
      outcome.completeError(failure);
      // Not cancelled: the engine would end its session, and not the window
      // that still comes, which it would keep for Support.
      opening.lateAnswer = request.result.then<void>((answer) {
        final number = answer is Map ? _numberOf(answer['session']) : null;
        if (number != null && !_closed) unawaited(_dismiss(client, number, id));
      }, onError: (Object _) {});
    }

    backstop = Timer(
      openBackstop,
      () => giveUp(ExtensionTimedOut(id, openBackstop)),
    );
    // Its own child of [scope], detached once it ends.
    final wait = scope == null ? null : CallScope(parent: scope);
    wait?.whenCancelled.then<void>((_) => giveUp(ExtensionCancelled(id)));
    request.result.then<void>(
      (answer) {
        backstop.cancel();
        if (!outcome.isCompleted) outcome.complete(answer);
      },
      onError: (Object error) {
        backstop.cancel();
        if (!outcome.isCompleted) outcome.completeError(_failureOf(error, id));
      },
    );
    return wait == null
        ? outcome.future
        : outcome.future.whenComplete(wait.detach);
  }

  /// [work]'s outcome, unless [scope] is cancelled first: then the wait ends
  /// as [ExtensionCancelled] for [id], and [work] goes on, its outcome
  /// dropped. The wait hangs on a child scope of its own, detached after.
  static Future<T> _until<T>(Future<T> work, CallScope? scope, ExtensionId id) {
    if (scope == null) return work;
    final wait = CallScope(parent: scope);
    final outcome = Completer<T>();
    work.then<void>(
      (value) {
        if (!outcome.isCompleted) outcome.complete(value);
      },
      onError: (Object error, StackTrace stack) {
        if (!outcome.isCompleted) outcome.completeError(error, stack);
      },
    );
    wait.whenCancelled.then<void>((_) {
      if (!outcome.isCompleted) outcome.completeError(ExtensionCancelled(id));
    });
    return outcome.future.whenComplete(wait.detach);
  }

  /// The session an open's [answer] gives (`{session}`).
  static int _sessionIn(Object? answer, ExtensionId id) {
    final number = answer is Map ? _numberOf(answer['session']) : null;
    if (number == null) {
      throw ExtensionFailed(
        id,
        "the engine's answer could not be read",
        isOurs: true,
      );
    }
    return number;
  }

  /// A screen that the engine opened by itself, for a window a plugin showed
  /// while the person waits on it: delivered on [waitingScreens], unless this
  /// engine's screen of that session is held already. One of a plugin not
  /// registered is closed at once.
  void _onOpened(Cs3Client client, Map<String, dynamic> event) {
    final number = _numberOf(event['session']);
    if (number == null) return;
    if (_screens.containsKey((client, number))) return;
    final path = event['plugin'];
    final id = path is String ? _idOf(path) : null;
    if (path is! String || id == null) {
      _warn(
        'the CloudStream engine opened a screen for a plugin not registered; '
        'it was closed',
      );
      unawaited(_dismiss(client, number, null));
      return;
    }
    _sessionOpened(id);
    final screen = _add(
      client,
      number,
      id,
      _nameOf(path) ?? id.label,
      _Purpose.waiting,
    );
    _info('${id.label} opened a screen the person waits on');
    _waiting.add(screen.session);
    _changed();
  }

  /// A screen's `ui` or `uiClosed`: to the screen, on its own engine; or kept
  /// for a screen opening on that engine, whose answer has yet to come.
  void _onScreenEvent(Cs3Client client, Map<String, dynamic> event) {
    final number = _numberOf(event['session']);
    if (number == null) return;
    final screen = _screens[(client, number)];
    if (screen != null) {
      _deliver(screen, event);
      return;
    }
    for (final opening in _opening) {
      if (identical(opening.client, client)) opening.keep(number, event);
    }
  }

  /// The focus left a page Android lent a screen: to that screen, on its own
  /// engine.
  void _onPageFocusExit(Cs3Client client, Map<String, dynamic> event) {
    final number = _numberOf(event['session']);
    final screen = number == null ? null : _screens[(client, number)];
    if (screen != null) _deliver(screen, event);
  }

  /// A plugin asked to restart the app: each of its screens on [client]
  /// notes it, and so does one it is opening there.
  void _onRestart(Cs3Client client, Map<String, dynamic> event) {
    final path = event['plugin'];
    final id = path is String ? _idOf(path) : null;
    if (id == null) return;
    for (final screen in [..._screens.values]) {
      if (screen.session.plugin == id && identical(screen.client, client)) {
        _deliver(screen, event);
      }
    }
    for (final opening in _opening) {
      if (opening.id == id && identical(opening.client, client)) {
        opening.keepRestart(event);
      }
    }
  }

  void _onPopups(Map<String, dynamic> event) {
    final path = event['plugin'];
    final id = path is String ? _idOf(path) : null;
    if (id == null) return;
    final given = event['titles'];
    final titles = List<String>.unmodifiable([
      if (given is List)
        for (final title in given) '$title',
    ]);
    if (titles.isEmpty) {
      _kept.remove(id);
    } else {
      _kept[id] = titles;
    }
    _titles.add((id, titles));
  }

  /// What came of a pop-up, logged: kept, dropped, or shown outside the app.
  /// Its title is the plugin's, and stays out.
  void _onPopupNews(Map<String, dynamic> event) {
    final path = event['plugin'];
    final id = path is String ? _idOf(path) : null;
    final who = id?.label ?? 'a plugin not registered';
    switch (event['event']) {
      case 'popupKept':
        _info('$who kept a pop-up for its Support button');
      case 'popupDropped':
        _info('$who had a pop-up dropped (${_wordOf(event['reason'])})');
      case 'popupEscaped':
        _warn(
          '$who had a pop-up show outside the app (${_wordOf(event['why'])})',
        );
    }
  }

  /// A screen of [id]'s, session [number] on [client], named [name], held
  /// from now to its end.
  _Screen _add(
    Cs3Client client,
    int number,
    ExtensionId id,
    String name,
    _Purpose purpose,
  ) {
    final screen = _Screen(client, purpose);
    screen.session = CloudStreamUiSession.internal(
      _EngineUi(this, client, id),
      id: number,
      plugin: id,
      name: name,
      onEnd: (_) => _ended(screen),
      typed: _typed.putIfAbsent(id, CloudStreamTypedTexts.new),
    );
    _screens[(client, number)] = screen;
    return screen;
  }

  /// [event] to [screen]'s session. One it cannot read is logged by its
  /// error's type. The runtime hears that its windows may have changed.
  void _deliver(_Screen screen, Map<String, dynamic> event) {
    try {
      screen.session.handle(event);
    } on Object catch (error) {
      _warn(
        '${screen.session.plugin.label}: an event of its screen could not be '
        'read (${error.runtimeType})',
      );
    }
    _changed();
  }

  /// Tells the runtime a screen's windows changed, or a screen opened or
  /// ended. A throw is logged by its type.
  void _changed() {
    try {
      _windowsChanged?.call();
    } on Object catch (error) {
      _warn('a change of windows could not be told (${error.runtimeType})');
    }
  }

  /// [screen] has ended, once: it is let go, its count given back, and a
  /// settings screen's changes applied (the apply rule), by the reload it
  /// gives; null when there is nothing to apply.
  Future<CloudStreamLoad>? _ended(_Screen screen) {
    final session = screen.session;
    final id = session.plugin;
    final key = (screen.client, session.id);
    if (identical(_screens[key], screen)) _screens.remove(key);
    _sessionClosed(id);
    _changed();
    final reason = session.closedReason ?? 'closed';
    _info(
      '${id.label}: its ${screen.purpose.noun} ended ($reason, '
      '${_count(session.actionsSent, 'action')})',
    );
    // An old version's own request to restart names a file nobody has now.
    final asked = session.restartRequested || reason == 'restart';
    if (screen.purpose != _Purpose.settings ||
        (session.actionsSent == 0 && !asked)) {
      return null;
    }
    if (reason == 'unloaded') {
      _leftUnapplied?.call(id);
      return null;
    }
    return _apply(id);
  }

  /// Reloads [id] afresh, so what its settings saved applies: the new load
  /// comes on the runtime's `loads`. A failure is logged by [id]'s label and
  /// the failure's kind, whether or not anybody listens to the reload.
  Future<CloudStreamLoad> _apply(ExtensionId id) {
    _info('${id.label}: its settings changed, so it reloads');
    final reload = Future.sync(() => _reloadAfresh(id));
    unawaited(
      reload.then<void>(
        (_) {},
        onError: (Object error) => _warn(
          '${id.label} was not reloaded after its settings changed '
          '(${error is ExtensionFailure ? error.kind : error.runtimeType})',
        ),
      ),
    );
    return reload;
  }

  /// Sends [client] `closeUi{session: number, force: true}`: the screen's
  /// windows go at once. Completes once the engine has answered; its failure
  /// is logged by [id]'s label. Never fails.
  Future<void> _dismiss(Cs3Client client, int number, ExtensionId? id) {
    if (!client.isRunning) return Future.value();
    return client
        .request('closeUi', {'session': number, 'force': true})
        .result
        .then<void>(
          (_) {},
          onError: (Object error) {
            if (!client.isRunning) return;
            _warn(
              '${id?.label ?? 'CloudStream'}: closing its screen failed '
              '(${_kindOf(error)})',
            );
          },
        );
  }

  static int? _numberOf(Object? value) => value is num ? value.toInt() : null;

  /// The engine's [word] for what came of a pop-up: `page` or `thread`, and
  /// any other as `other`, so nothing of the plugin's reaches a log line.
  static String _wordOf(Object? word) => switch (word) {
    'page' => 'page',
    'thread' => 'thread',
    _ => 'other',
  };

  /// [error] by its type alone: an engine's error by the class it names.
  static String _kindOf(Object error) =>
      error is Cs3EngineException ? error.type : '${error.runtimeType}';

  static String _count(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';

  void _info(String line) {
    try {
      _log?.call(line);
    } on Object {
      // A log that throws must not stop the link.
    }
  }

  void _warn(String line) {
    try {
      _log?.call(line, warning: true);
    } on Object {
      // A log that throws must not stop the link.
    }
  }
}

/// What a screen is for: only a settings screen reloads its plugin after.
enum _Purpose {
  settings('openSettings', 'settings screen'),
  popups('openPopups', 'pop-ups'),
  waiting(null, 'waiting screen');

  const _Purpose(this.method, this.noun);

  /// The engine's method that opens it, for a screen the app opens.
  final String? method;

  /// What a log line calls it.
  final String noun;
}

/// One open screen, on the engine that runs it.
final class _Screen {
  _Screen(this.client, this.purpose);

  final Cs3Client client;
  final _Purpose purpose;
  late final CloudStreamUiSession session;
}

/// A screen the app is opening, until the engine answers.
final class _Opening {
  _Opening(this.id);

  final ExtensionId id;

  /// The engine it is asked of, once its plugin has loaded.
  Cs3Client? client;

  /// Its plugin was removed, CloudStream switched off, or the link closed: a
  /// screen it still opens is closed.
  bool cancelled = false;

  /// The engine's answer, once nobody waits for it: it completes as that has
  /// come and its screen was told to close, or its engine has stopped.
  Future<void>? lateAnswer;

  /// What may have come for its screen before the engine's answer, each with
  /// the order it came in: the last `ui` of each session not yet known that
  /// can be read (a `ui` gives a screen's windows whole), each one's first
  /// `uiClosed`, and the plugin's first `restartRequested`, as a live screen
  /// would keep them. However long the wait, that is two events a session,
  /// and one more.
  final _ui = <int, (int, Map<String, dynamic>)>{};
  final _closed = <int, (int, Map<String, dynamic>)>{};
  (int, Map<String, dynamic>)? _restart;
  int _came = 0;

  /// Keeps [event], a `ui` or a `uiClosed` of session [number]. A `ui` that
  /// can't be read never takes a kept one's place, as a live screen keeps its
  /// last windows when a `ui` can't be read.
  void keep(int number, Map<String, dynamic> event) {
    if (event['event'] == 'ui') {
      if (_ui.containsKey(number) && !_reads(event)) return;
      _ui[number] = (_came++, event);
    } else if (!_closed.containsKey(number)) {
      _closed[number] = (_came++, event);
    }
  }

  /// Whether a screen can read [event]'s windows.
  static bool _reads(Map<String, dynamic> event) {
    try {
      cloudStreamUiWindowsOf(event);
      return true;
    } on Object {
      return false;
    }
  }

  /// Keeps [event], the plugin's `restartRequested`.
  void keepRestart(Map<String, dynamic> event) => _restart ??= (_came++, event);

  /// What it kept for session [number], in the order it came.
  List<Map<String, dynamic>> keptFor(int number) {
    final kept = [?_ui[number], ?_closed[number], ?_restart]
      ..sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final (_, event) in kept) event];
  }

  /// Whether the engine's last word of a screen of its plugin's, which [idOf]
  /// knows by its path, was that it showed nothing: sent as it gives up on the
  /// open, which fails next.
  bool showedNothing(ExtensionId? Function(String path) idOf) {
    Object? reason;
    for (final (_, event) in _closed.values) {
      if (event['plugin'] case final String path when idOf(path) == id) {
        reason = event['reason'];
      }
    }
    return reason == 'nothing';
  }

  /// How many events it keeps.
  int get kept => _ui.length + _closed.length + (_restart == null ? 0 : 1);

  /// Lets go of what it kept.
  void clear() {
    _ui.clear();
    _closed.clear();
    _restart = null;
  }
}

/// A screen's requests, to the engine that runs it alone: nothing once that
/// engine has stopped or the link has closed. A failure is logged by the
/// plugin's label and the error's type, and fails typed.
final class _EngineUi implements CloudStreamUiApi {
  _EngineUi(this._link, this._client, this._plugin);

  final CloudStreamUiLink _link;
  final Cs3Client _client;
  final ExtensionId _plugin;

  @override
  Future<void> uiAction(int session, int node, String action, Object? value) =>
      _send('uiAction', {
        'session': session,
        'node': node,
        'action': action,
        'value': ?value,
      }, 'an action on its screen');

  @override
  Future<void> closeUi(int session, {required bool force}) => _send('closeUi', {
    'session': session,
    'force': force,
  }, 'closing its screen');

  Future<void> _send(
    String method,
    Map<String, Object?> params,
    String what,
  ) async {
    if (_link._closed || !_client.isRunning) return;
    try {
      await _client.request(method, params).result;
    } on Object catch (error) {
      if (_client.isRunning) {
        _link._warn(
          '${_plugin.label}: $what failed (${CloudStreamUiLink._kindOf(error)})',
        );
      }
      throw _link._failureOf(error, _plugin);
    }
  }
}
