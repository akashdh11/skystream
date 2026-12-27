import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart' show BuildContext, WidgetsBinding;
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfContext, NfToast, NfToastAction, NfToasts;
import 'package:skystream/common/tracking/tracker.dart' show SignInService;
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show TrackerSessions;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Tells somebody that a sign-in at a tracker or at TMDB has ended: once, in a toast, on
/// whatever screen shows (Ruling 6E-R2).
///
/// - **Not while the player is open,** and not in the background: the toast host
///   hides a message then and lets its time run out. The news waits until the
///   player has closed and the app is in front.
/// - **Once, also over restarts:** that it was told is kept with the sign-in's
///   mark, once the toast's time is over or its button was pressed. One that
///   nobody could see to its end, because a film was opened or the app left, is
///   told again after that, or at the next launch on its first screen.
/// - **One after another:** when several have ended, the next is told once the
///   toast before it is over, if it can be seen by then.
/// - **Its words** fit the two lines a toast has: beside the button that leads
///   to the settings, that the sign-in has ended. A TV's toast has no button, so
///   there it names the way too.
final class TrackerNews {
  /// Starts listening to [sessions]. [context] gives the root navigator's, which
  /// lies under the app's toast host, or null while there is none, and
  /// [openSettings] opens the settings at the accounts.
  TrackerNews({
    required this._sessions,
    required this._context,
    required this._playerOnTop,
    required this._foreground,
    required this._openSettings,
  }) {
    _endListening = _sessions.listen(_tell);
    _playerOnTop.addListener(_tell);
    _foreground.addListener(_tell);
    _tell();
  }

  final TrackerSessions _sessions;
  final BuildContext? Function() _context;
  final ValueListenable<bool> _playerOnTop;
  final ValueListenable<bool> _foreground;
  final void Function() _openSettings;

  late final void Function() _endListening;
  bool _disposed = false;
  bool _asksAgain = false;

  /// Runs while a toast of ours is up.
  Timer? _showing;

  /// Whether that toast could be seen all the time so far.
  bool _seen = false;

  void dispose() {
    _disposed = true;
    _showing?.cancel();
    _endListening();
    _playerOnTop.removeListener(_tell);
    _foreground.removeListener(_tell);
  }

  void _tell() {
    if (_disposed) return;
    final hidden = _playerOnTop.value || !_foreground.value;
    if (_showing != null) {
      if (hidden) _seen = false;
      return;
    }
    if (hidden) return;
    final service = _sessions.untold.firstOrNull;
    if (service == null) return;
    final context = _context();
    if (context == null || !context.mounted) {
      _askAgain();
      return;
    }
    final toast = _toast(context, service);
    NfToasts.of(context).show(toast);
    _seen = true;
    _showing = Timer(toast.effectiveDuration, () {
      _showing = null;
      if (_seen) _sessions.told(service);
      _tell();
    });
  }

  /// There is no screen yet: asks again after the next frame.
  void _askAgain() {
    if (_asksAgain) return;
    _asksAgain = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _asksAgain = false;
      _tell();
    });
  }

  NfToast _toast(BuildContext context, SignInService service) {
    final strings = AppLocalizations.of(context)!;
    final ended = strings.accountSignInEnded(service.title);
    if (context.nf.device == DeviceClass.tv) {
      return NfToast(
        strings.accountSignInAgain,
        title: ended,
        duration: const Duration(seconds: 8),
      );
    }
    return NfToast(
      ended,
      action: NfToastAction(
        label: strings.settings,
        onPressed: () {
          _sessions.told(service);
          _openSettings();
        },
      ),
    );
  }
}
