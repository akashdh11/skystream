import 'dart:async' show unawaited;

import 'package:challenge_browser/challenge_browser.dart' show PageDialog;
import 'package:clock/clock.dart' show clock;
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:sky_extensions/sky_extensions.dart'
    show CloudStreamPageDialogAnswer, CloudStreamUiSession, ExtensionLog;
import 'package:skystream/features/extensions/extensions.dart'
    show cloudStreamPatience, showCloudStreamPageDialog, showCloudStreamScreen;

/// How long the end of a waiting screen that could not be shown is waited
/// for, after its force close: an engine whose plugin blocks its main thread
/// may never answer (Ruling 2F-64).
const Duration _endWait = Duration(seconds: 3);

/// Shows a CloudStream screen on a context until it ends, as
/// `showCloudStreamScreen` does.
typedef CloudStreamScreenPresenter = Future<void> Function(
  BuildContext context,
  CloudStreamUiSession session,
);

/// Shows the screens a CloudStream plugin opens while a person waits on it
/// (plan 2F-10, D7; Ruling 2F-67): a title opening, its links, a sign-in or a
/// "Pick a server". The runtime's `waitingScreens` give them, and 2F-8's
/// `CloudStreamJoin` hands each to [show]. The join attaches after the data
/// layer is ready, so after the first frame.
///
/// - **Each is shown** with `showCloudStreamScreen` on the root navigator's
///   [_context], over whatever is on screen, the player too: unlike a notice,
///   a waiting screen holds a call, so it is never dropped.
/// - **With no screen to show it on**, it is force-closed at once, and one
///   line of labels is logged.
/// - **One that cannot be shown**, its presenter failing, is force-closed,
///   and the error's type is logged.
///
/// Either way the session is let go of ([CloudStreamUiSession.dispose]) once
/// the screen has ended, or 3 s after its force close when the engine does
/// not answer.
///
/// It also shows the windows the app itself opens, an extension's settings and
/// its messages ([showOpened], plan 6D-4a), for the door they open by
/// (`extensionWindowsProvider`), which keeps and disposes their sessions.
///
/// It also shows a plugin page's own dialog ([showPageDialog], plan 2F-11),
/// which start-up hands the app's pages. A page that asks again at each answer
/// can't hold the person: its dialogs offer to end the screen they stand over.
/// Android's WebView shows those of its pages itself, and has no such way out.
///
/// A window's text, a field's value, a dialog's message and what the person
/// types are theirs: no line logged carries them, nor an error's text.
final class CloudStreamScreenMount {
  /// Screens shown on [context], the root navigator's, by [present], which is
  /// `showCloudStreamScreen` unless a test gives its own. [log] takes the
  /// lines.
  CloudStreamScreenMount({
    required BuildContext? Function() context,
    CloudStreamScreenPresenter present = showCloudStreamScreen,
    ExtensionLog? log,
  }) : _context = context,
       _present = present,
       _log = log;

  final BuildContext? Function() _context;
  final CloudStreamScreenPresenter _present;
  final ExtensionLog? _log;

  /// The screens shown now, in the order they came.
  final List<CloudStreamUiSession> _shown = [];

  /// The last answer to a page's own dialog: when it was given, over which
  /// screen, and how much had been done in that by then.
  ({DateTime at, CloudStreamUiSession? screen, int actions})? _answered;

  /// Shows [session] until it ends (see the class). Never throws.
  Future<void> show(CloudStreamUiSession session) async {
    final who = session.plugin.label;
    try {
      final context = _context();
      if (context == null || !context.mounted) {
        _note(
          '$who: a screen it opened while a person waited was closed: no '
          'screen to show it on',
        );
        await _end(session);
        return;
      }
      try {
        await _showOn(context, session);
      } on Object catch (error) {
        _note(
          '$who: a screen it opened while a person waited could not be shown '
          '(${error.runtimeType})',
          warning: true,
        );
        await _end(session);
      }
    } finally {
      session.dispose();
    }
  }

  /// Shows [session], a window the app opened, until it ends, as [show] does a
  /// waiting one; but leaves it as it is, standing or not, to whoever opened
  /// it. Fails as its presenter does, and with no screen to show it on.
  Future<void> showOpened(CloudStreamUiSession session) async {
    final context = _context();
    if (context == null || !context.mounted) {
      throw StateError('no screen to show a window on');
    }
    await _showOn(context, session);
  }

  Future<void> _showOn(
    BuildContext context,
    CloudStreamUiSession session,
  ) async {
    _shown.add(session);
    try {
      await _present(context, session);
    } finally {
      _shown.remove(session);
    }
  }

  /// Shows a plugin page's own alert, confirm or prompt that its chrome
  /// client left to the app (plan 2F-11; `CloudStreamPages.dialogs`) with
  /// `showCloudStreamPageDialog`, on the root navigator's [_context], over
  /// whatever is on screen, the player too, as the page's screen is; and
  /// answers what the person chose. It goes, answered no, when [gone]
  /// completes: its page went. With no screen to show it on, or a dialog that
  /// cannot be shown, it is answered no at once, and a line of labels is
  /// logged. Never throws.
  ///
  /// **One in a row**, asked within [cloudStreamPatience] of the last answer with
  /// nothing done in the screen between, has "Force close" as well, which ends
  /// the screen it stands over ([CloudStreamUiSession.forceEnd]). What the page
  /// of a screen that has ended still asks in that row, until its engine lets go
  /// of it, is answered no and never shown.
  Future<CloudStreamPageDialogAnswer> showPageDialog(
    PageDialog dialog,
    Future<void> gone,
  ) async {
    const no = (accept: false, text: null);
    final context = _context();
    if (context == null || !context.mounted) {
      _note(
        "CloudStream: a page's own dialog was answered no: no screen to show "
        'it on',
      );
      return no;
    }
    final last = _answered;
    final isNext =
        last != null && clock.now().difference(last.at) < cloudStreamPatience;
    final screen =
        _shown.where((one) => !one.closed).lastOrNull ??
        (isNext ? last.screen : null);
    try {
      if (screen != null && screen.closed) return no;
      final isInARow =
          isNext &&
          screen != null &&
          identical(screen, last.screen) &&
          screen.actionsSent == last.actions;
      return await showCloudStreamPageDialog(
        context,
        dialog,
        gone: gone,
        onForceClose: isInARow ? screen.forceEnd : null,
      );
    } on Object catch (error) {
      _note(
        "CloudStream: a page's own dialog could not be shown "
        '(${error.runtimeType})',
        warning: true,
      );
      return no;
    } finally {
      _answered = (
        at: clock.now(),
        screen: screen,
        actions: screen?.actionsSent ?? 0,
      );
    }
  }

  /// Force-closes [session], unless it has ended, and waits for its end, 3 s
  /// at most.
  static Future<void> _end(CloudStreamUiSession session) async {
    if (session.closed) return;
    unawaited(session.close(force: true));
    await session.done.timeout(_endWait, onTimeout: () {});
  }

  void _note(String line, {bool warning = false}) {
    try {
      _log?.call(line, warning: warning);
    } on Object {
      // A log that throws must not stop a screen's end.
    }
  }
}
