import 'dart:async' show Completer;

import 'package:challenge_browser/challenge_browser.dart'
    show
        ChallengeBrowser,
        ChallengeSheetResult,
        ChallengeSheetStrings,
        showChallengeSheet;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:nightfall/nightfall.dart' show FormFactor;
import 'package:skystream/features/player/player.dart' show FilmWindow;

/// Shows a site's check that wants a person: the check sheet, on the root
/// navigator, over whatever is on screen, the player too. Start-up hands it to
/// the app's clearance (`Clearance.showChecksWith`), whose rules say when one
/// opens by itself; Verify opens one always.
///
/// Its shape is `showChallengeSheet`'s own: a bottom sheet on a phone, a dialog
/// on a tablet and a desktop, the whole screen on a TV.
final class CheckSheetMount {
  /// Sheets shown on [context], the root navigator's. The rest is what
  /// [appSeen] goes by: the app's [foreground], the [film] that is open in a
  /// window of its own, if any, and whether the app is the [smallWindow].
  CheckSheetMount({
    required BuildContext? Function() context,
    required ValueListenable<bool> foreground,
    required FilmWindow? Function() film,
    required ValueListenable<bool> smallWindow,
  }) : _context = context,
       _foreground = foreground,
       _film = film,
       _smallWindow = smallWindow {
    _gone.future.ignore();
  }

  final BuildContext? Function() _context;
  final ValueListenable<bool> _foreground;
  final FilmWindow? Function() _film;
  final ValueListenable<bool> _smallWindow;

  /// Fails once the app's screens go.
  final _gone = Completer<Never>();

  /// Whether the person has the app's own window before them, so that they see a
  /// sheet that opens by itself: the app is in front, it hasn't shrunk to the
  /// small window, and no film's window stands over it or has it hidden still.
  bool appSeen() {
    if (!_foreground.value || _smallWindow.value) return false;
    final film = _film();
    if (film == null) return true;
    return !film.isInFront && !(film.keeper?.isAppAway.value ?? false);
  }

  /// Shows [browser]'s page until the person leaves the sheet or [cleared]
  /// completes. With no screen to show it on, or once that goes ([end]), it
  /// throws, and the check waits for Verify: nobody has closed it, which would
  /// keep the site's next one away.
  Future<ChallengeSheetResult> show({
    required ChallengeBrowser browser,
    required ChallengeSheetStrings strings,
    required Future<void> cleared,
  }) async {
    final context = _context();
    if (context == null || !context.mounted) {
      throw StateError('no screen to show a check on');
    }
    final sheet = showChallengeSheet(
      context,
      browser: browser,
      strings: strings,
      cleared: cleared,
      tv: FormFactor.peek(context).isTv,
    );
    return Future.any([sheet, _gone.future]);
  }

  /// The app's screens go, as at a restart from the error page. A sheet that is
  /// up goes with them and never answers, and the solver, which outlives them,
  /// would keep every later check waiting for it.
  void end() {
    if (!_gone.isCompleted) _gone.completeError(StateError('no screen left'));
  }
}
