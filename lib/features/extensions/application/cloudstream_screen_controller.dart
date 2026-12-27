import 'dart:async' show Timer, unawaited;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show
        CatalogErrorKind,
        CatalogFault,
        CatalogFaultCode,
        CloudStreamUiSession,
        CloudStreamUiWindow,
        ExtensionFailed,
        ExtensionFailure,
        loadFaultOf,
        storedLoadFailure;
import 'package:skystream/features/extensions/application/cloudstream_screen_state.dart';

part 'cloudstream_screen_controller.g.dart';

/// How long a plugin's screen has to do what it was asked before the app stops
/// waiting for it (plan 6D-R10): until "Force close" takes the place of ×,
/// between two Backs that count as one after the other, and until a full screen
/// that heard two of them goes.
const Duration cloudStreamPatience = Duration(seconds: 3);

/// The state of the frame round one CloudStream session (plan 2F-10, D7; plan
/// 6D-R10), and the ways the person leaves it:
/// - **×** ([close]) asks the whole screen to close as its author meant it, and
///   the engine then takes away what still stands. The screen stays until it has
///   ended, or until the plugin has asked something back: "Save first?". That
///   holds it up once.
/// - **Force close** ([force]) ends it here and now, whether the engine answers
///   or not. The frame offers it once the screen has been [cloudStreamPatience]
///   on its way out.
/// - **Back** ([back]) is × when there is one window. With several, or for one
///   that asked for the whole screen, it goes to the top one, as the plugin's
///   own Back.
///
/// None of them waits for what the plugin still does.
///
/// It follows the session: its windows, its end and its last failure. It is the
/// session's from the screen's first build to its last, across the switch
/// between the form overlay and the full screen; whoever shows the session
/// disposes it after, and the listener goes with this.
@riverpod
class CloudStreamScreenController extends _$CloudStreamScreenController {
  /// The window that the last Back went to, with its steps back
  /// (`CloudStreamUiWindow.stepsBack`), and all there were then, for as long as
  /// another Back counts as its second.
  ({String top, Set<String> windows, int steps})? _asked;
  Timer? _askedOver;

  /// The window that a Back or × raised, "Quit the game?", while it stands.
  String? _question;

  /// Runs once a full screen has heard two Backs, for the window they went to,
  /// or for all of it when that is null.
  ({String? window, Timer timer})? _leaving;

  @override
  CloudStreamScreenState build(CloudStreamUiSession session) {
    session.addListener(_changed);
    ref.onDispose(() {
      session.removeListener(_changed);
      _forget();
    });
    return _read();
  }

  /// ×: asks the whole screen to close. Once it is on its way out, or has
  /// ended, it sends nothing more.
  void close() {
    if (session.closing) return;
    _ask(session.windows);
    unawaited(session.closeAll());
  }

  /// "Force close": the screen ends now.
  void force() => session.forceEnd();

  /// Back, and Esc, in a frame that has the [fullScreen] or not. Says whether it
  /// went to a window; if not, it is the frame's button that the person means, ×
  /// or "Force close". [byKeys] is whether they go by keys, as on every TV.
  ///
  /// - **One window** is the button's. So is every Back once the screen was
  ///   asked to close.
  /// - **Of several** the top one is asked. If it still stands at a second Back
  ///   in the time of [cloudStreamPatience], that one is the button's.
  /// - **A window whose page takes Back** (`CloudStreamUiWindow.takesBack`) hears
  ///   each, as often as it does: a page inside the page goes back to the one
  ///   before, and only the first page's Back is the button's. A dialog with a
  ///   key listener closes by itself at a Back which that leaves alone; one that
  ///   can't be closed so takes none any more, and the next is the button's.
  /// - **A window that the last Back or × raised** is a question, "Quit?", and
  ///   the next Back says yes to it: that is the button's too, so Back never goes
  ///   to and fro between a window and its question.
  /// - **A window that asked for the whole screen** hears Back though it is the
  ///   only one: its page goes back a step by it. One that did isn't the first
  ///   of two (`CloudStreamUiWindow.stepsBack`).
  ///
  /// In the full screen, which every window has on a TV, a page may keep every
  /// key but Back, so that who goes by keys can't reach the button. So two Backs
  /// are enough there, whatever the plugin does: after a second one to the same
  /// window, or to a screen that was asked to close, or after a yes, the screen
  /// is ended by force if it hasn't gone [cloudStreamPatience] later. A question
  /// that the second Back raised is an answer, and stops that. A finger reaches
  /// the button: who goes two steps back in a page by touch keeps it.
  bool back({required bool fullScreen, required bool byKeys}) {
    if (session.closed) return true;
    final isOutOfReach = fullScreen && byKeys;
    final windows = session.windows;
    if (session.closing || windows.isEmpty) {
      if (isOutOfReach && session.closing) _leaveSoon(null);
      return false;
    }
    final top = windows.last;
    if (top.id == _question) {
      if (isOutOfReach) _leaveSoon(null);
      return false;
    }
    final hearsBack = top.fullScreen || top.takesBack;
    if (windows.length == 1 && !hearsBack) return false;
    if (_asked?.top == top.id) {
      if (!fullScreen && !top.takesBack) return false;
      if (isOutOfReach) _leaveSoon(top.id);
    }
    _ask(windows);
    unawaited(session.close());
    return true;
  }

  /// Notes that [windows] are asked now: what comes up next is their question.
  void _ask(List<CloudStreamUiWindow> windows) {
    if (windows.isEmpty) return;
    _asked = (
      top: windows.last.id,
      windows: {for (final window in windows) window.id},
      steps: windows.last.stepsBack,
    );
    _askedOver?.cancel();
    _askedOver = Timer(cloudStreamPatience, () => _asked = null);
  }

  /// Ends the screen by force after [cloudStreamPatience], if it, or its
  /// [window] when one is given, still stands by then.
  void _leaveSoon(String? window) => _leaving ??= (
    window: window,
    timer: Timer(cloudStreamPatience, session.forceEnd),
  );

  void _changed() {
    if (session.closed) {
      _forget();
    } else {
      _watchWindows(session.windows);
    }
    if (ref.mounted) state = _read();
  }

  /// Notes the window that the last Back or × raised, and the ones that went.
  void _watchWindows(List<CloudStreamUiWindow> windows) {
    final ids = {for (final window in windows) window.id};
    if (!ids.contains(_question)) _question = null;
    if (_leaving case (:final window?, timer: _) when !ids.contains(window)) {
      _stay();
    }
    final asked = _asked;
    if (asked == null || ids.isEmpty) return;
    if (!asked.windows.contains(ids.last)) {
      _question = ids.last;
    } else if (!windows.any(
      (window) => window.id == asked.top && window.stepsBack > asked.steps,
    )) {
      return;
    }
    _asked = null;
    _stay();
  }

  /// Two Backs did something after all.
  void _stay() {
    _leaving?.timer.cancel();
    _leaving = null;
  }

  void _forget() {
    _asked = null;
    _askedOver?.cancel();
    _question = null;
    _stay();
  }

  /// The session as it stands.
  CloudStreamScreenState _read() {
    final (:fault, :words) = _faultOf(session.error);
    return CloudStreamScreenState(
      windows: session.windows,
      closing: session.closing,
      ended: session.closed,
      fault: fault,
      words: words,
    );
  }
}

/// Why [error] kept a plugin's screen from doing what it was asked, with the
/// plugin's own words where it said any. They are behind the general redaction,
/// as in the extension's detail (6D-6).
({CatalogFault? fault, String? words}) _faultOf(ExtensionFailure? error) {
  if (error == null) return (fault: null, words: null);
  final read = loadFaultOf(storedLoadFailure(error));
  if (error is! ExtensionFailed) return read;
  // It loads, so that it doesn't is not why.
  return (
    fault: CatalogFault(
      kind: CatalogErrorKind.unexpected,
      code: CatalogFaultCode.unexpected,
    ),
    words: read.words,
  );
}
