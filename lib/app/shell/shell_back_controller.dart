import 'dart:async' show unawaited;
import 'dart:ui' as ui show KeyEventDeviceType;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart'
    show KeyDownEvent, KeyEvent, LogicalKeyboardKey, SystemNavigator;
import 'package:flutter/widgets.dart' show RootBackButtonDispatcher;
import 'package:go_router/go_router.dart' show GoRouter;
import 'package:nightfall/nightfall.dart' show FormFactor;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:skystream/app/shell/rail_focus.dart';

part 'shell_back_controller.g.dart';

/// The rungs of the Back ladder, from the top. A Back takes the first rung that
/// has something to close, so one press is one rung.
///
/// The first five are not the shell's: the on-screen keyboard, an overlay, a
/// mode of a page, a page pushed on the tab, and a pane of Settings. The system
/// closes the keyboard itself, and the rest are routes and `PopScope`s that the
/// router tries before it reaches the shell's own `PopScope` (go_router's
/// `popRoute` goes from the innermost navigator out, and an overlay is the top
/// route of the root navigator). The shell never returns them; they are here so
/// that the ladder is written in one place.
///
/// The last four are the shell's own, and [ShellBackController.handle] returns
/// them.
enum BackLevel {
  /// The on-screen keyboard, which the system closes before the app is asked.
  ime,

  /// A dialog, sheet, panel or popover: a route over the shell.
  overlay,

  /// A mode of a page, a selection or a search panel say: a `PopScope` at the
  /// root of the tab.
  mode,

  /// A page pushed on the tab, the developer page say.
  route,

  /// A pane of Settings: a `PopScope` at the root of the Settings tab.
  pane,

  /// On a TV, the tab's content: Back moves focus to the rail's item for the
  /// tab and leaves the page as it is.
  tabContent,

  /// The navigation chrome: Back went to the Default Home Screen tab.
  rail,

  /// The app was asked to leave.
  exit,

  /// Back does nothing at this level.
  none,
}

/// Where a Back came from.
enum BackSource {
  /// The system's Back: the Android gesture or button, the remote's Back, or
  /// the accessibility escape gesture.
  system,

  /// A keyboard or a mouse: Alt+←, the mouse's back button, or an Esc that a phone
  /// presses which steers this computer. They reach the router through
  /// [BackDispatcher.keyboardBack].
  keyboard,

  /// Esc on this computer's own keyboard. It goes where [keyboard] goes, and where
  /// nothing is left to go back it takes the window out of full screen.
  escape,
}

/// Starts the Back of a keyboard or a mouse, and says which kind of Back is
/// being handled.
///
/// The system's Back reaches the router by the platform's `popRoute` message,
/// and the shell's `PopScope` is asked when nothing else takes the pop. A key
/// cannot tell the shell where it came from, so the key's handler pops
/// through [keyboardBack], and the shell reads [source] while that pop is in
/// flight. A keyboard's Back never leaves the app and never switches tabs
/// (unless the device is a TV, whose ladder is the same for a key as for the
/// remote), so [ShellBackController.handle] returns [BackLevel.none] for it.
class BackDispatcher {
  int _keyboardPops = 0;
  int _escapes = 0;

  /// Whether the Esc that went down last was one that the phone remote made up
  /// (`KeyPresser`), and not a press on this computer's keyboard.
  bool _isMadeUp = false;

  /// [BackSource.escape] or [BackSource.keyboard] while a pop that [keyboardBack]
  /// started is in flight, and [BackSource.system] otherwise.
  BackSource get source => _escapes > 0
      ? BackSource.escape
      : _keyboardPops > 0
      ? BackSource.keyboard
      : BackSource.system;

  /// Hears of each key before anything acts on it, to know whose Esc it is. On a
  /// Mac a field's Esc comes back later, from the system's text input, which says
  /// nothing of the key.
  void hear(KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      _isMadeUp = event.deviceType != ui.KeyEventDeviceType.keyboard;
    }
  }

  /// Pops the router as a keyboard's Back does, and says whether something took
  /// the pop: a page that was popped, or a `PopScope` that handled it. [byEsc] says
  /// that the key was Esc.
  ///
  /// True does not mean that something closed. The shell's own `PopScope` takes
  /// a keyboard's Back too, and does nothing with it: off a TV that is the root
  /// of every tab but the default one, and, on a platform other than Android,
  /// the root of every tab ([ShellBackController.systemCanPop]). A caller must
  /// not read the result as "something closed" (`BackShortcuts` does not read
  /// it). False means that nothing took the pop at all, which is the root of the
  /// default tab on Android, where the system's Back would have left.
  ///
  /// The pop goes through the router's dispatcher, as the system's does: what
  /// takes a Back before any route, an open search say, is asked first. It
  /// doesn't go through the binding's `handlePopRoute`, which asks the system to
  /// exit when nothing took the pop. A keyboard's Back never does: it says false
  /// and nothing happens. A router
  /// that has shown nothing yet has nothing to pop, and neither has one that is
  /// out of the tree: 1G's gate takes the router out when the data layer fails
  /// after the shell was up. Such a router still holds its location, whose last
  /// match may be a shell route's, and that match's navigator has no state, so
  /// go_router would throw a null check from its pop.
  Future<bool> keyboardBack(GoRouter router, {bool byEsc = false}) async {
    if (router.routerDelegate.currentConfiguration.isEmpty) return false;
    if (router.routerDelegate.navigatorKey.currentState == null) return false;
    final isOwnEsc = byEsc && !_isMadeUp;
    _keyboardPops++;
    if (isOwnEsc) _escapes++;
    try {
      final dispatcher = router.backButtonDispatcher;
      return dispatcher is RootBackButtonDispatcher
          ? await dispatcher.didPopRoute()
          : await router.routerDelegate.popRoute();
    } finally {
      _keyboardPops--;
      if (isOwnEsc) _escapes--;
    }
  }
}

/// The app's one [BackDispatcher], which the Back shortcuts pop through and the
/// shell reads the source of a Back from.
@Riverpod(keepAlive: true)
BackDispatcher backDispatcher(Ref ref) => BackDispatcher();

/// What Back does once the current tab's own stack cannot pop: the shell's rungs
/// of the ladder ([BackLevel]).
///
/// The shell asks it from its `PopScope`, which the router reaches only when
/// nothing else took the pop: no overlay, no mode, no page pushed on the tab and
/// no pane of Settings.
///
/// ## On a TV
///
/// One rung for each press, and never a dialog:
/// 1. Focus is in the tab's content: it moves to the rail's item for the tab,
///    and the page stays as it is ([BackLevel.tabContent]). The stop it came
///    from is kept, so the end direction goes back to it.
/// 2. Focus is on the rail and the tab is not the Default Home Screen tab: the
///    app goes to the default tab and focus is on that tab's rail item
///    ([BackLevel.rail]).
/// 3. Focus is on the rail and the tab is the default one: the app leaves with
///    `SystemNavigator.pop` ([BackLevel.exit]).
///
/// A TV with a keyboard follows the same ladder for a key as for the remote.
///
/// ## On an Android phone or tablet
///
/// At the root of a tab other than the default one, system Back goes to the
/// default tab ([BackLevel.rail]). At the default tab's root the shell's
/// `PopScope` lets the pop through ([systemCanPop]): the framework tells Android
/// that it handles no Back, which is what makes Android show its predictive
/// back-to-home animation, and the system leaves.
///
/// A keyboard's Back does nothing here ([BackLevel.none]): Esc closes overlays
/// and pages, and the router already did that.
///
/// ## On a computer
///
/// The same, but for one thing: Esc on its own keyboard asks for the way out of full
/// screen (the owner, 29 December 2026). This is the one place that knows that
/// nothing was left to go back: the shell is asked when nothing else took the Back,
/// and what [BackDispatcher.keyboardBack] returns doesn't say so.
class ShellBackController {
  /// A controller that moves focus with [rail], changes tabs with [goTab]
  /// (`ShellBranchSwitcher.goTab`), takes the window out of full screen with
  /// [leaveFullScreen], and leaves the app with [exitApp], which is
  /// `SystemNavigator.pop` unless a test says otherwise.
  ShellBackController({
    required RailFocus rail,
    required void Function(AppDestination d) goTab,
    required Future<void> Function() leaveFullScreen,
    Future<void> Function()? exitApp,
  }) : _rail = rail,
       _goTab = goTab,
       _leaveFullScreen = leaveFullScreen,
       _exitApp = exitApp ?? SystemNavigator.pop;

  final RailFocus _rail;
  final void Function(AppDestination d) _goTab;
  final Future<void> Function() _leaveFullScreen;
  final Future<void> Function() _exitApp;

  /// Whether the shell lets the system have a Back that nothing else took: true
  /// only off a TV, on Android, at the root of the Default Home Screen tab, while
  /// no page there holds Back.
  ///
  /// This is the shell's `PopScope.canPop`. When it is true the pop goes on to
  /// the system, and Android, told by the framework that it handles no Back
  /// (`SystemNavigator.setFrameworkHandlesBack`), animates back to the home
  /// screen as it leaves.
  /// Everywhere else the shell keeps the Back, for [handle].
  ///
  /// [atBranchRoot] says whether the page on top is [current]'s own root. A tab
  /// with a page pushed on it pops that page first, so the shell is not asked.
  ///
  /// [tabHoldsBack] says whether the tab has something to close with a Back: a
  /// selection, a search, a pane. It is asked before the shell, but only the shell
  /// is there to say so once a dialog or a page over the shell has gone: the
  /// framework then asks the pages of the root navigator alone. Told that nothing
  /// is left to close, Android would leave the app with the next Back.
  /// Only Android has a system Back that goes to the home screen with an
  /// animation. On the other platforms the shell keeps the Back, and [handle]
  /// answers it.
  bool systemCanPop({
    required FormFactor formFactor,
    required AppDestination current,
    required AppDestination defaultHome,
    required bool atBranchRoot,
    required bool tabHoldsBack,
  }) =>
      !formFactor.isTv &&
      defaultTargetPlatform == TargetPlatform.android &&
      atBranchRoot &&
      current == defaultHome &&
      !tabHoldsBack;

  /// Handles a Back that nothing else took, and says which rung it took. Run it
  /// from the `PopScope` when it is told the pop did not happen.
  ///
  /// [current] is the tab on show and [defaultHome] the Default Home Screen tab.
  /// [source] is [BackDispatcher.source].
  ///
  /// On a TV the ladder is the class documentation's. Changing to the default
  /// tab and parking focus on its rail item are one call: the shell's first-focus
  /// rule runs after every change of tab, and sees the rail's own park
  /// ([RailFocus.parkPending]) only if it was asked in the same call as the
  /// change.
  BackLevel handle({
    required FormFactor formFactor,
    required AppDestination current,
    required AppDestination defaultHome,
    required BackSource source,
  }) {
    if (formFactor.isTv) return _tvLadder(current, defaultHome);
    if (source == BackSource.escape) unawaited(_leaveFullScreen());
    if (source != BackSource.system) return BackLevel.none;
    if (current == defaultHome &&
        defaultTargetPlatform == TargetPlatform.android) {
      // The tab said that it holds Back ([systemCanPop]), and then took none.
      unawaited(_exitApp());
      return BackLevel.exit;
    }
    _goTab(defaultHome);
    return BackLevel.rail;
  }

  BackLevel _tvLadder(AppDestination current, AppDestination defaultHome) {
    // Focus is in the page, or in no stop. A rail that is not in the tree, or
    // cannot take focus, does not stop the ladder: a Back that does nothing
    // reads as an app that is stuck.
    if (!_rail.hasFocus && _rail.enterFromContent(current)) {
      return BackLevel.tabContent;
    }
    if (current != defaultHome) {
      _goTab(defaultHome);
      _rail.focusItem(defaultHome);
      return BackLevel.rail;
    }
    unawaited(_exitApp());
    return BackLevel.exit;
  }
}
