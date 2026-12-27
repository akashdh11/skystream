import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyEvent, KeyRepeatEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ConsumerState, ConsumerStatefulWidget;
import 'package:go_router/go_router.dart' show GoRouter;
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/app/shell/shell_back_controller.dart'
    show backDispatcherProvider;

/// A page's own answer to Flutter's dismiss key: a keyboard's Back (1E Ruling
/// 54).
///
/// Esc is `DismissIntent`, and a control that closes something takes it first:
/// an open menu, an `Autocomplete` with its options showing, the toolbar of a
/// text field. Three of Flutter's own, a text field, a `SelectionArea` and an
/// `Autocomplete`, take the intent whether they have anything to close or not,
/// and pass it on to the action next above them when they have not. On a page
/// that next action was the route's, which is disabled, so Esc closed nothing
/// and went nowhere. This widget puts an action for the intent above the page's
/// content: where a chain of those ends on a page, the keyboard's Back is asked
/// for, as it is for Esc with focus on a plain control.
///
/// Every page of the route table has one (`NfRoutePage`'s page). The shell's own
/// page does not, so focus in the TV rail, which is part of it, goes where it
/// always went: to `BackShortcuts`. A dialog or a sheet is a route over the page,
/// and its own dismiss action is nearer the focus than this one.
///
/// ## When it stands down
///
/// - **A held key is one Back.** The key goes on repeating, and each repeat
///   reaches Flutter's own Esc shortcut, which takes them: a held Esc would pop
///   every page of the tab, or climb the Back ladder on a TV to the exit. So the
///   action is disabled for a repeat, which it learns of before any shortcut
///   sees the key (a `HardwareKeyboard` handler). `BackShortcuts` ignores
///   repeats in the same way.
/// - **The player.** While the player is on top ([playerOnTopProvider]) the
///   keys go on to the player, whose panels close on Esc through
///   `DismissIntent` of their own; this action is disabled, as `BackShortcuts`
///   is. The player's route is a page like the others, and is wrapped too. The
///   keys are the next page's as soon as the player begins to leave, so this
///   does not read `playerUpProvider`, which is true until its exit has ended.
///
/// ## Where it cannot reach
///
/// A chain of actions that pass the intent on stops at one that does not, and
/// at a disabled one in its way. A `Scaffold` inside the page has a disabled
/// action for its drawers nearer than this one: the shell hosts the screens in
/// its own `Scaffold`, above them, and a screen brings none; a page that does
/// wraps what is inside its `Scaffold` in a [BackOnDismiss] too. A Material
/// `DropdownMenu` takes the key and passes nothing on. `BackShortcuts` lists
/// these.
///
/// It needs a `ProviderScope` above it and the router above it, as a page has.
class BackOnDismiss extends ConsumerStatefulWidget {
  const BackOnDismiss({super.key, required this.child});

  /// The page's content.
  final Widget child;

  @override
  ConsumerState<BackOnDismiss> createState() => _BackOnDismissState();
}

class _BackOnDismissState extends ConsumerState<BackOnDismiss> {
  /// Whether the key event being dispatched is a repeat of a key held down.
  bool _repeating = false;

  late final Action<DismissIntent> _goBack = _GoBack(this);

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_note);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_note);
    super.dispose();
  }

  /// Notes whether the key event about to be dispatched is a repeat, and takes
  /// nothing of it. The keyboard calls it before the focus manager hears the
  /// event, so it has been noted before any key handler runs, the early ones
  /// included: Nightfall hands Esc to the focus tree from an early handler
  /// while a tooltip shows (Flutter 3.50's #193192).
  bool _note(KeyEvent event) {
    _repeating = event is KeyRepeatEvent;
    return false;
  }

  @override
  Widget build(BuildContext context) => Actions(
    actions: <Type, Action<Intent>>{DismissIntent: _goBack},
    child: widget.child,
  );
}

/// What a page does with `DismissIntent`: pops, as a keyboard's Back does.
class _GoBack extends DismissAction {
  _GoBack(this._page);

  final _BackOnDismissState _page;

  @override
  bool isEnabled(DismissIntent intent) =>
      !_page._repeating && !_page.ref.read(playerOnTopProvider).value;

  @override
  Future<bool> invoke(DismissIntent intent) => _page.ref
      .read(backDispatcherProvider)
      .keyboardBack(GoRouter.of(_page.context), byEsc: true);
}
