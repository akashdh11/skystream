/// An extension's own windows (plan 6D, 6D-R9 and R11): the one door they open
/// by, what stands with each, and the messages an extension has kept. They are
/// CloudStream's: a SkyStream extension's settings are a form of the app's
/// (`extension_form.dart`).
///
/// No text is made here: a page makes the sentence of a state, in the person's
/// language.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallScope,
        CatalogErrorKind,
        CatalogFault,
        CatalogFaultCode,
        CloudStreamRuntime,
        CloudStreamUiSession,
        ExtensionCancelled,
        ExtensionFailed,
        ExtensionFailure,
        ExtensionShowedNothing,
        loadFaultOf,
        storedLoadFailure;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionLogProvider;

part 'extension_windows.g.dart';

/// Which of an extension's windows.
enum ExtensionWindowKind {
  /// Its settings.
  settings,

  /// The messages it has kept, behind Support.
  messages,
}

/// How an extension's window ended, or its opening.
enum ExtensionWindowEnd {
  /// It closed, by the person or by itself.
  closed,

  /// The extension asked to restart the app: it is loaded again instead.
  restart,

  /// Another window took its place: the engine shows one at a time.
  replaced,

  /// It had nothing to show.
  nothing,

  /// The extension threw in it.
  stopped,

  /// The extension is no longer loaded: it was removed, reloaded or switched
  /// off, its files went, or its engine stopped. It may come back by itself.
  unloaded,

  /// It didn't answer, and was ended without it.
  forced,

  /// The opening was given up: by the person, by leaving the page, or by a
  /// press on another extension.
  cancelled,
}

/// Why an extension's window didn't open, or what came of one that did.
enum ExtensionWindowProblem {
  /// It has no settings window, or none any more.
  noWindow,

  /// It keeps no messages any more.
  noMessages,

  /// It couldn't be opened, or shown, for its fault.
  notOpened,

  /// It threw in its window, whose words say how. What was set in it holds.
  stopped,

  /// What was set in it is saved, but the extension doesn't load now, for its
  /// fault.
  notApplied,
}

/// What stands with one extension's windows. Equal by value.
///
/// It holds no value a person typed, and an extension's words only redacted and
/// cut; its [toString] leaves them out.
@immutable
sealed class ExtensionWindow {
  const ExtensionWindow();

  /// How the last one ended; null while one opens or stands, and when none has
  /// in this run of the app.
  ExtensionWindowEnd? get ended => null;
}

/// None stands, and there is nothing to say but how the last one [ended].
final class ExtensionWindowNone extends ExtensionWindow {
  const ExtensionWindowNone({this.ended});

  @override
  final ExtensionWindowEnd? ended;

  @override
  bool operator ==(Object other) =>
      other is ExtensionWindowNone && other.ended == ended;

  @override
  int get hashCode => Object.hash(ExtensionWindowNone, ended);

  @override
  String toString() => 'ExtensionWindowNone(${ended?.name})';
}

/// One is on its way, which can take as long as the extension's load:
/// `cancel` gives it up.
final class ExtensionWindowOpening extends ExtensionWindow {
  const ExtensionWindowOpening(this.kind);

  final ExtensionWindowKind kind;

  @override
  bool operator ==(Object other) =>
      other is ExtensionWindowOpening && other.kind == kind;

  @override
  int get hashCode => Object.hash(ExtensionWindowOpening, kind);

  @override
  String toString() => 'ExtensionWindowOpening(${kind.name})';
}

/// One is open; [ending] once it was asked to close and still stands.
final class ExtensionWindowOpen extends ExtensionWindow {
  const ExtensionWindowOpen(this.kind, {this.ending = false});

  final ExtensionWindowKind kind;
  final bool ending;

  @override
  bool operator ==(Object other) =>
      other is ExtensionWindowOpen &&
      other.kind == kind &&
      other.ending == ending;

  @override
  int get hashCode => Object.hash(ExtensionWindowOpen, kind, ending);

  @override
  String toString() =>
      'ExtensionWindowOpen(${kind.name}${ending ? ', ending' : ''})';
}

/// The last one [ended], and the extension loads again, so that what was set in
/// it applies.
final class ExtensionWindowApplying extends ExtensionWindow {
  const ExtensionWindowApplying(this.ended);

  @override
  final ExtensionWindowEnd ended;

  @override
  bool operator ==(Object other) =>
      other is ExtensionWindowApplying && other.ended == ended;

  @override
  int get hashCode => Object.hash(ExtensionWindowApplying, ended);

  @override
  String toString() => 'ExtensionWindowApplying(${ended.name})';
}

/// The last one [ended], and what was set in it applies.
final class ExtensionWindowApplied extends ExtensionWindow {
  const ExtensionWindowApplied(this.ended);

  @override
  final ExtensionWindowEnd ended;

  @override
  bool operator ==(Object other) =>
      other is ExtensionWindowApplied && other.ended == ended;

  @override
  int get hashCode => Object.hash(ExtensionWindowApplied, ended);

  @override
  String toString() => 'ExtensionWindowApplied(${ended.name})';
}

/// One didn't open, or came to no good: [problem].
final class ExtensionWindowFailed extends ExtensionWindow {
  const ExtensionWindowFailed(
    this.problem, {
    this.ended,
    this.fault,
    this.words,
  });

  final ExtensionWindowProblem problem;

  /// How it ended; null for one that never stood, unless the extension went
  /// while it opened, or had nothing to show.
  @override
  final ExtensionWindowEnd? ended;

  /// Why, for [ExtensionWindowProblem.notOpened] and
  /// [ExtensionWindowProblem.notApplied], as a page tells every fault: null
  /// when the extension went meanwhile, whose own state says it.
  final CatalogFault? fault;

  /// What the extension said itself, where it did: redacted, cut, and without
  /// what the person typed. Shown, never logged.
  final String? words;

  @override
  bool operator ==(Object other) =>
      other is ExtensionWindowFailed &&
      other.problem == problem &&
      other.ended == ended &&
      other.fault == fault &&
      other.words == words;

  @override
  int get hashCode => Object.hash(problem, ended, fault, words);

  @override
  String toString() {
    final told = [
      problem.name,
      ?ended?.name,
      ?fault?.toString(),
      if (words != null) 'with words',
    ];
    return 'ExtensionWindowFailed(${told.join(', ')})';
  }
}

/// Shows [session], an extension's window, until it has ended or can't be
/// shown any more, and fails when it can't be shown at all. It doesn't dispose
/// it: the door does.
typedef ExtensionWindowPresenter = Future<void> Function(
  CloudStreamUiSession session,
);

/// The one door to the extensions' own windows, and what stands with each
/// extension that had a press since the app started (6D-R9). `lib/app` says how
/// a window is shown ([showWith]).
///
/// - **One press at a time.** While one extension's window opens, the same
///   press again does nothing, and a press on another extension gives the first
///   up, however long it has been loading. A window that stands is ended by the
///   engine as another opens, whoever owns it.
/// - **Every end is one end:** the session counts it once, in the runtime, and
///   says whether the extension loads again (`CloudStreamUiSession.reload`).
///   This follows it: applying, then applied, or why not.
/// - **Nobody holds a window that nobody shows.** One that comes too late, or
///   that can't be shown, and one whose presenter is gone, is ended here and
///   now, whether its engine answers or not.
///
/// It lives as long as the app: a window outlives the page it was opened from.
@Riverpod(keepAlive: true)
class ExtensionWindows extends _$ExtensionWindows {
  /// The last press on each extension: only that one says what stands with it.
  final _presses = <ExtensionId, _Press>{};

  /// The press whose window is on its way.
  _Press? _opening;

  ExtensionWindowPresenter? _presenter;

  @override
  Map<ExtensionId, ExtensionWindow> build() {
    ref.onDispose(() => _opening?.scope.cancel());
    return const {};
  }

  /// [presenter] shows the windows from now on; null when none can be shown.
  void showWith(ExtensionWindowPresenter? presenter) => _presenter = presenter;

  /// [presenter] no longer shows them, unless another has taken its place.
  void showNoMoreWith(ExtensionWindowPresenter presenter) {
    if (_presenter == presenter) _presenter = null;
  }

  /// Opens the settings window of [id], loading it first. What comes of it is
  /// [id]'s state; the future ends once all of it is told and nobody shows the
  /// window any more, never fails, and needs nobody to wait for it.
  Future<void> open(ExtensionId id) => _press(id, ExtensionWindowKind.settings);

  /// Opens the messages that [id] keeps ([extensionMessagesProvider]), as
  /// [open] does its settings. With none left it says so, and loads nothing.
  Future<void> support(ExtensionId id) =>
      _press(id, ExtensionWindowKind.messages);

  /// Has [id] tell whether it has a settings window ([extensionHasWindow]), by
  /// loading it: for a page that shows this one extension, and never for a list.
  /// It opens nothing, tells no state, and fails as the load does.
  Future<void> ask(ExtensionId id, {required CallScope scope}) =>
      ref.read(cloudStreamRuntimeProvider).load(id, scope: scope);

  /// What stands with [id] now, for one who waited for a press to end and has no
  /// `ref` any more.
  ExtensionWindow? last(ExtensionId id) => ref.mounted ? state[id] : null;

  /// Gives up the opening of a window of [id], if there is one: the person
  /// cancelled, or left the page. A window that stands isn't touched. It
  /// changes the state a moment later, so a widget may call it as it goes.
  void cancel(ExtensionId id) {
    if (_opening case final press? when press.id == id) press.scope.cancel();
  }

  /// The person has seen what came of [id]'s last window, or it is no longer
  /// true: it goes. One that opens, stands or applies stays as it is.
  void seen(ExtensionId id) {
    switch (state[id]) {
      case ExtensionWindowNone() ||
          ExtensionWindowApplied() ||
          ExtensionWindowFailed():
        state = Map.unmodifiable({...state}..remove(id));
      case null ||
          ExtensionWindowOpening() ||
          ExtensionWindowOpen() ||
          ExtensionWindowApplying():
        return;
    }
  }

  Future<void> _press(ExtensionId id, ExtensionWindowKind kind) async {
    if (_presses[id] case final last?
        when last.stands || (last.opens && last.kind == kind)) {
      return;
    }
    _opening?.scope.cancel();
    final press = _Press(id, kind);
    _presses[id] = _opening = press;
    _tell(press, ExtensionWindowOpening(kind));
    final session = await _sessionOf(press);
    press.opening = false;
    if (identical(_opening, press)) _opening = null;
    // One given up doesn't come: the runtime looks for that as its engine's
    // answer comes, and nothing else runs between that and here.
    if (session != null) await _follow(press, session);
  }

  /// The window [press] asks for, once its engine has opened it; or null, with
  /// the reason told.
  Future<CloudStreamUiSession?> _sessionOf(_Press press) async {
    final _Press(:id, :kind, :scope) = press;
    var loaded = false;
    try {
      if (kind == ExtensionWindowKind.messages && !_keepsMessages(id)) {
        _tell(
          press,
          const ExtensionWindowFailed(ExtensionWindowProblem.noMessages),
        );
        return null;
      }
      if (_presenter == null) {
        _tell(
          press,
          ExtensionWindowFailed(
            ExtensionWindowProblem.notOpened,
            fault: _unexpected,
          ),
        );
        return null;
      }
      final runtime = ref.read(cloudStreamRuntimeProvider);
      // By itself first: why it doesn't load is another thing than why its
      // window doesn't open, and a load tells whether it has one.
      final load = await runtime.load(id, scope: scope);
      loaded = true;
      if (kind == ExtensionWindowKind.messages) {
        return await runtime.openPopups(id, scope: scope);
      }
      if (load.hasSettings == false) {
        _tell(
          press,
          const ExtensionWindowFailed(ExtensionWindowProblem.noWindow),
        );
        return null;
      }
      return await runtime.openSettings(id, scope: scope);
    } on Object catch (error) {
      if (scope.isCancelled || !ref.mounted) {
        _tell(
          press,
          const ExtensionWindowNone(ended: ExtensionWindowEnd.cancelled),
        );
      } else if (error is ExtensionCancelled) {
        // Nobody here gave it up: it was removed or switched off meanwhile.
        _tell(
          press,
          const ExtensionWindowFailed(
            ExtensionWindowProblem.notOpened,
            ended: ExtensionWindowEnd.unloaded,
          ),
        );
      } else if (error is ExtensionShowedNothing) {
        _tell(
          press,
          ExtensionWindowFailed(
            _nothingIn(kind),
            ended: ExtensionWindowEnd.nothing,
          ),
        );
      } else if (kind == ExtensionWindowKind.messages && !_keepsMessages(id)) {
        // They went while it opened.
        _tell(
          press,
          const ExtensionWindowFailed(ExtensionWindowProblem.noMessages),
        );
      } else {
        final (:fault, :words) = _faultOf(error, loading: !loaded);
        _tell(
          press,
          ExtensionWindowFailed(
            ExtensionWindowProblem.notOpened,
            fault: fault,
            words: words,
          ),
        );
      }
      return null;
    }
  }

  /// Follows [session], [press]'s window, from its coming to its end, and what
  /// was set in it until it applies. It ends no sooner than whoever shows the
  /// window has done with it.
  Future<void> _follow(_Press press, CloudStreamUiSession session) async {
    void changed() {
      if (session.closed) return;
      _tell(press, ExtensionWindowOpen(press.kind, ending: session.closing));
    }

    press.stands = true;
    changed();
    session.addListener(changed);
    final shown = _present(press, session);
    await session.done;
    press.stands = false;
    final ended = _endOf(session.closedReason);
    final stopped = ended == ExtensionWindowEnd.stopped
        ? ExtensionWindowFailed(
            ExtensionWindowProblem.stopped,
            ended: ended,
            words: session.closedWords,
          )
        : null;
    final reload = session.reload;
    if (reload == null) {
      _tell(
        press,
        stopped ??
            switch (ended) {
              ExtensionWindowEnd.nothing => ExtensionWindowFailed(
                _nothingIn(press.kind),
                ended: ended,
              ),
              _ when press.unshown => ExtensionWindowFailed(
                ExtensionWindowProblem.notOpened,
                ended: ended,
                fault: _unexpected,
              ),
              _ => ExtensionWindowNone(ended: ended),
            },
      );
      return shown;
    }
    _tell(press, ExtensionWindowApplying(ended));
    try {
      await reload;
      _tell(press, stopped ?? ExtensionWindowApplied(ended));
    } on ExtensionCancelled {
      // Removed or switched off meanwhile: it applies when it loads next.
      _tell(press, stopped ?? ExtensionWindowNone(ended: ended));
    } on Object catch (error) {
      final (:fault, :words) = _faultOf(error, loading: true);
      _tell(
        press,
        ExtensionWindowFailed(
          ExtensionWindowProblem.notApplied,
          ended: ended,
          fault: fault,
          words: words,
        ),
      );
    }
    return shown;
  }

  /// Has [session], [press]'s window, shown until it has ended, and lets go of
  /// it. One that still stands when nobody shows it any more is ended. It never
  /// fails.
  Future<void> _present(_Press press, CloudStreamUiSession session) async {
    try {
      if (session.closed) return;
      if (_presenter case final show?) {
        await show(session);
      } else {
        press.unshown = true;
      }
    } on Object catch (error) {
      press.unshown = !session.closed;
      _warn(
        '${session.plugin.label}: its window could not be shown '
        '(${error.runtimeType})',
      );
    } finally {
      session
        ..forceEnd()
        ..dispose();
    }
  }

  /// [window] is what stands with [press]'s extension, unless a later press
  /// says it now.
  void _tell(_Press press, ExtensionWindow window) {
    final id = press.id;
    if (!ref.mounted || !identical(_presses[id], press)) return;
    if (state[id] == window) return;
    state = Map.unmodifiable({...state, id: window});
  }

  bool _keepsMessages(ExtensionId id) =>
      ref.read(extensionMessagesProvider).containsKey(id);

  void _warn(String line) {
    try {
      if (ref.mounted) ref.read(extensionLogProvider)(line, warning: true);
    } on Object {
      // A log that throws must not hold a window.
    }
  }
}

/// One press for a window of [id], until the next one on it.
final class _Press {
  _Press(this.id, this.kind);

  final ExtensionId id;
  final ExtensionWindowKind kind;

  /// Its cancel gives the opening up.
  final CallScope scope = CallScope();

  /// Whether its window is still to come.
  bool opening = true;

  /// Whether its window stands.
  bool stands = false;

  /// Whether its window couldn't be shown.
  bool unshown = false;

  /// Whether its window is still to come, and wanted.
  bool get opens => opening && !scope.isCancelled;
}

/// What it is that an extension has nothing to show in a window of [kind].
ExtensionWindowProblem _nothingIn(ExtensionWindowKind kind) => switch (kind) {
  ExtensionWindowKind.settings => ExtensionWindowProblem.noWindow,
  ExtensionWindowKind.messages => ExtensionWindowProblem.noMessages,
};

/// The end the session calls [reason]. A word of a newer engine is a close.
ExtensionWindowEnd _endOf(String? reason) => switch (reason) {
  'restart' => ExtensionWindowEnd.restart,
  'replaced' => ExtensionWindowEnd.replaced,
  'nothing' => ExtensionWindowEnd.nothing,
  'error' => ExtensionWindowEnd.stopped,
  'unloaded' => ExtensionWindowEnd.unloaded,
  'forced' => ExtensionWindowEnd.forced,
  _ => ExtensionWindowEnd.closed,
};

final CatalogFault _unexpected = CatalogFault(
  kind: CatalogErrorKind.unexpected,
  code: CatalogFaultCode.unexpected,
);

/// Why [error] kept an extension from loading, or, when not [loading], one that
/// is loaded from opening its window, with its own words where it said any.
({CatalogFault fault, String? words}) _faultOf(
  Object error, {
  required bool loading,
}) {
  if (error is! ExtensionFailure) return (fault: _unexpected, words: null);
  if (loading || error is! ExtensionFailed) {
    return loadFaultOf(storedLoadFailure(error));
  }
  // It loads, so that it doesn't is not why.
  final words = error.ownWords?.trim() ?? '';
  return (fault: _unexpected, words: words.isEmpty ? null : words);
}

/// What stands with the windows of [id].
@riverpod
ExtensionWindow extensionWindow(Ref ref, ExtensionId id) => ref.watch(
  extensionWindowsProvider.select(
    (windows) => windows[id] ?? const ExtensionWindowNone(),
  ),
);

/// How many messages each extension keeps for its Support button, for those
/// that keep any (6D-R11). The engine tells them as they change, and only then:
/// they go after ten idle minutes, as the extension loads again, and with
/// CloudStream's switch. The app's side of the runtime hands them on.
///
/// The messages' titles are the extensions' words, and aren't kept.
@Riverpod(keepAlive: true)
class ExtensionMessages extends _$ExtensionMessages {
  @override
  Map<ExtensionId, int> build() => const {};

  /// [id] keeps [count] messages now. Once the app's container is gone, it does
  /// nothing: the app's side of the runtime takes the last ones back a moment
  /// after its own end.
  void kept(ExtensionId id, int count) {
    if (!ref.mounted || (state[id] ?? 0) == count) return;
    state = Map.unmodifiable({
      for (final MapEntry(:key, :value) in state.entries)
        if (key != id) key: value,
      if (count > 0) id: count,
    });
  }
}

/// Whether [id] has settings of its own to open: null when nobody knows, as
/// before its first load, and for an extension that isn't registered. It asks
/// no engine, and loads nothing.
@riverpod
bool? extensionHasWindow(Ref ref, ExtensionId id) =>
    ref.watch(extensionsWithWindowsProvider.select((known) => known[id]));

/// What is known of all of them, for [extensionHasWindow]: read once at each
/// change of the registry, not once a row.
@riverpod
Map<ExtensionId, bool> extensionsWithWindows(Ref ref) {
  final CloudStreamRuntime runtime;
  try {
    runtime = ref.watch(cloudStreamRuntimeProvider);
  } on Object {
    // It couldn't be built, which start-up says.
    return const {};
  }
  final changes = runtime.registryChanged.listen((_) => ref.invalidateSelf());
  ref.onDispose(changes.cancel);
  return Map.unmodifiable({
    for (final source in runtime.sources)
      source.id: ?runtime.hasSettings(source.id),
  });
}

/// A page on the web that an extension offered. Its address is a stranger's and
/// can hold a key: a page shows the [host] alone, and nothing logs it.
@immutable
final class ExtensionLink {
  const ExtensionLink._(this.address);

  /// [address] as a link, or null when it isn't a page of a site: another app's
  /// address has no host a person could go by.
  static ExtensionLink? of(Uri address) =>
      (address.isScheme('https') || address.isScheme('http')) &&
          address.host.isNotEmpty
      ? ExtensionLink._(address)
      : null;

  final Uri address;

  /// The site, without the user, the port and the path.
  String get host => address.host;

  @override
  bool operator ==(Object other) =>
      other is ExtensionLink && other.address == address;

  @override
  int get hashCode => address.hashCode;

  @override
  String toString() => 'ExtensionLink()';
}

/// The last link that each extension offered in a toast, since the app started
/// (finding F10): the toast goes after a few seconds, and on a TV it has no
/// button. The extension's details keep it.
@Riverpod(keepAlive: true)
class ExtensionLinks extends _$ExtensionLinks {
  @override
  Map<ExtensionId, ExtensionLink> build() => const {};

  /// [id] offered [address].
  void offered(ExtensionId id, Uri address) {
    final link = ExtensionLink.of(address);
    if (!ref.mounted || link == null || state[id] == link) return;
    state = Map.unmodifiable({...state, id: link});
  }
}
