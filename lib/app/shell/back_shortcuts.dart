import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart'
    show
        GestureDisposition,
        OneSequenceGestureRecognizer,
        PointerDownEvent,
        PointerEvent,
        PointerUpEvent,
        kBackMouseButton;
import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ConsumerState, ConsumerStatefulWidget, WidgetRef;
import 'package:skystream/app/router/app_router.dart' show appRouterProvider;
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/app/shell/back_on_dismiss.dart' show BackOnDismiss;
import 'package:skystream/app/shell/desktop_platform.dart';
import 'package:skystream/app/shell/shell_back_controller.dart'
    show BackDispatcher, backDispatcherProvider;

/// A Back that a key asks for: Esc or Alt+←. [BackShortcuts] maps the keys to
/// it and acts on it.
class BackIntent extends Intent {
  /// A Back that a text field with focus keeps when [yieldsToTextField], and
  /// that is a dismiss action's above the control with focus when
  /// [offersDismissFirst].
  const BackIntent({
    this.yieldsToTextField = false,
    this.offersDismissFirst = false,
  });

  /// Whether a text field that has focus keeps the key that asked. Alt+←
  /// moves the caret by word in one, and the shortcut does not take it.
  final bool yieldsToTextField;

  /// Whether the key first offers `DismissIntent` to the control that has
  /// focus, as Esc does: when an enabled action for it sits above the control,
  /// the key invokes that action in place of the Back.
  final bool offersDismissFirst;
}

/// Esc, Alt+← and the mouse's back button, as a Back that pops overlays and
/// pages.
///
/// Each of the three is `BackDispatcher.keyboardBack` on the app's router:
/// - **It pops, and goes no further.** A keyboard's Back closes an overlay or a
///   page that was pushed, and never switches a tab or leaves the app, at the
///   root of the default tab included: the dispatcher pops through the router
///   and not through the system, so a Back that no page took is not an exit.
/// - **On a TV** the keyboard's Esc and the mouse's button follow the remote's
///   Back ladder (the content, the rail, the default tab, then the exit): the
///   shell answers them as it answers the remote.
/// - **A held key is one Back, for pages and for the TV ladder.** The keys
///   ignore repeats. Esc held down on a TV would otherwise climb the whole
///   ladder to the exit in a moment, and on a desktop pop every page of the
///   tab. A repeat is not consumed here, so it goes on to Flutter's own Esc
///   shortcut, which takes repeats: dialogs stacked on a page still close one
///   after another on one held Esc.
/// - **The mouse's button is a desktop's.** It acts on Windows, Linux and
///   macOS, as the platform stands when the button goes down, and goes back as
///   it comes up. On Android the system turns it into its own Back, so acting
///   here as well would pop twice; on any other platform it is left to the
///   system too.
///
/// The result of the pop is not used. It is true when a `PopScope` took the Back
/// and did nothing visible, as the shell's does at the root of another tab, so
/// it does not say that something closed.
///
/// - **Esc leaves the app's full screen** on a computer where nothing is left to go
///   back, one press after the last thing closed (the owner, 29 December 2026). The
///   shell knows where that is (`ShellBackController`). Neither Alt+← nor the
///   mouse's button does it, nor the Back of a phone that steers the computer, which
///   presses Esc: [BackDispatcher.hear] tells the two apart. F11 leaves from
///   anywhere.
///
/// ## Standing down
///
/// - **The player.** While the player is on top ([playerOnTopProvider]) the
///   keys do nothing here and go on to whatever has them next: the player has
///   keys of its own, and its panels close on Esc by the `DismissIntent` that
///   Esc offers first (below). The action is disabled, not taken and dropped,
///   which is what lets the key go on. The mouse's button is nobody else's, so it goes back there as
///   everywhere: it closes what is open over the film, and the player's own
///   `PopScope` answers the rest.
/// - **A text field.** Alt+← is disabled while an `EditableText` has focus. It
///   moves the caret by word there, and the app's text shortcuts are above
///   these, so a key taken here never reaches them. Esc is not: it goes where
///   it goes outside a field (below).
///
/// ## Esc offers `DismissIntent` first
///
/// Esc is also Flutter's dismiss key: the app maps it to `DismissIntent`, and a
/// dialog, an `Autocomplete` with its options showing or an open menu closes in
/// place on it. So before it goes back, Esc offers the intent to the control
/// that has focus. When an action for `DismissIntent` sits above the control
/// and is enabled, Esc invokes that action. Otherwise it goes back.
///
/// It invokes it here, as the app's own shortcut would, and doesn't leave the key
/// to that one: on its way there it would pass the app's root, which keeps Esc
/// while a tooltip fades. A control shows its tooltip as soon as the keys are on
/// it, so on a page's Back disc the first press would only hide the name. Who
/// steers a computer with a phone has Back alone, and one press is one Back (the
/// owner, 28 December 2026).
/// - A dialog or a panel is a route whose own dismiss action is enabled (the
///   kit's overlays are dismissible), so Esc closes it as Flutter does.
/// - **A page has an action of its own that goes back** ([BackOnDismiss], 1E
///   Ruling 54). Every page of the route table has one: the route's own is
///   disabled, and the page's is what is next in line. With focus on a plain
///   control Esc therefore goes back by it, and not by this Back; the result is
///   the same. Chains of Flutter's own actions end at it too: a text field, a
///   `SelectionArea` and an `Autocomplete` register dismiss actions that are
///   always enabled, close their toolbar or their options when there is
///   something to close, and otherwise pass the intent to the action above
///   them. So in a field, in a `SelectionArea` or in an `Autocomplete` whose
///   options are hidden, Esc goes back, as it does outside them.
/// - A `MenuAnchor` keeps Esc with shortcuts of its own, nearer the focus than
///   these, and closes first.
/// - **Where the page's action cannot reach.** A chain stops at an action that
///   passes nothing on, and at a disabled one in its way.
///   - A Material `DropdownMenu`: its dismiss action is always enabled and only
///     closes its menu, a no-op when it is closed, so with focus in one Esc
///     goes nowhere while the menu is closed. The kit has its own pickers.
///   - A `Scaffold` inside a page has an action for its drawers, disabled while
///     none is open and nearer than the page's. The shell hosts the screens in
///     its `Scaffold`, above them, and a screen brings none; a page that does
///     wraps what is inside it in a [BackOnDismiss] too.
///   - A route the router did not make, pushed straight onto the root navigator,
///     has no such action, and Esc in a field, a `SelectionArea` or an
///     `Autocomplete` on it goes nowhere.
/// - The TV rail is part of the shell's own page, which has no such action: Esc
///   with focus on it is this Back's, and follows the Back ladder.
///
/// ## Where it sits
///
/// Above the router's `Navigator` and below the focus engine, so every route is
/// under it and a key reaches it from whatever has focus. It reads the router
/// from [appRouterProvider], for there is no `GoRouter` in the context above the
/// router, and needs a `ProviderScope` above it.
///
/// Esc reaches these shortcuts before the app's own, which are above them. A
/// repeat goes on to those, and so does Esc in the player with nothing to dismiss.
/// A control below that handles Esc itself has the key first.
///
/// The mouse's back button has a gesture of its own ([_BackButtonGesture]) round
/// the app. It is translucent, so every pointer reaches the page as it did.
class BackShortcuts extends ConsumerStatefulWidget {
  const BackShortcuts({super.key, required this.child});

  /// The app below: the router.
  final Widget child;

  @override
  ConsumerState<BackShortcuts> createState() => _BackShortcutsState();
}

class _BackShortcutsState extends ConsumerState<BackShortcuts> {
  static const Map<ShortcutActivator, Intent> _shortcuts =
      <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.escape, includeRepeats: false):
            BackIntent(offersDismissFirst: true),
        SingleActivator(
          LogicalKeyboardKey.arrowLeft,
          alt: true,
          includeRepeats: false,
        ): BackIntent(
          yieldsToTextField: true,
        ),
      };

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_hear);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_hear);
    super.dispose();
  }

  /// Takes nothing of the key.
  bool _hear(KeyEvent event) {
    ref.read(backDispatcherProvider).hear(event);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true,
      gestures: {
        _BackButtonGesture:
            GestureRecognizerFactoryWithHandlers<_BackButtonGesture>(
              _BackButtonGesture.new,
              (gesture) => gesture.onPressed = () => unawaited(_back(ref)),
            ),
      },
      child: Shortcuts(
        debugLabel: '<Back shortcuts>',
        shortcuts: _shortcuts,
        child: Actions(
          actions: <Type, Action<Intent>>{BackIntent: _BackAction(ref)},
          child: widget.child,
        ),
      ),
    );
  }
}

/// The mouse's back button on a desktop, anywhere in the app. Any other button is
/// not a Back.
///
/// As it goes down the press is taken from all that is under it: a barrier takes
/// any button of a mouse, and would close a panel that has only gone back a page.
/// As it comes up it goes back, and not before: a window that leaves full screen
/// under a held button may never hear that it was let go of, and then no other
/// press counts (macOS).
class _BackButtonGesture extends OneSequenceGestureRecognizer {
  _BackButtonGesture()
    : super(allowedButtonsFilter: (buttons) => buttons & kBackMouseButton != 0);

  void Function()? onPressed;

  /// The platform is read now and not when the widget builds, so that the one a
  /// test sets applies (1E Ruling 50).
  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      isDesktopPlatform(defaultTargetPlatform) && super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }

  @override
  void handleEvent(PointerEvent event) {
    stopTrackingIfPointerNoLongerDown(event);
    if (event is PointerUpEvent) onPressed?.call();
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => "the mouse's back button";
}

/// Whether the player is the page on top, read when a key goes down and not when
/// the widget builds, so that the answer is the current one.
bool _playerIsOnTop(WidgetRef ref) => ref.read(playerOnTopProvider).value;

/// Pops the router as a keyboard's Back does.
Future<bool> _back(WidgetRef ref, {bool byEsc = false}) => ref
    .read(backDispatcherProvider)
    .keyboardBack(ref.read(appRouterProvider), byEsc: byEsc);

/// The context of the node that has focus, or null when none has.
BuildContext? _focusContext() {
  final context = FocusManager.instance.primaryFocus?.context;
  return context != null && context.mounted ? context : null;
}

/// Whether a text field is being edited: the node that has focus is in an
/// `EditableText`, which every text field of Flutter and of the kit builds.
bool _editing() =>
    _focusContext()?.findAncestorWidgetOfExactType<EditableText>() != null;

/// The action for `DismissIntent` that is above the control that has focus, and that
/// control's context, or null where there is none that is enabled.
///
/// It is the nearest action for the intent from the control, as the app's own Esc
/// shortcut finds it, and it counts when it is enabled.
(Action<Intent>, BuildContext)? _dismissAbove() {
  final focus = _focusContext();
  if (focus == null) return null;
  final action = Actions.maybeFind<Intent>(focus, intent: _dismiss);
  return action != null && action.isEnabled(_dismiss) ? (action, focus) : null;
}

const DismissIntent _dismiss = DismissIntent();

/// What a [BackIntent] does: the dismiss action above the control that has focus,
/// where the key offers it that and there is one, else a Back through the
/// dispatcher. It is disabled where neither is for these keys to take, which is
/// what lets the key go on to whatever has it next.
class _BackAction extends Action<BackIntent> {
  _BackAction(this._ref);

  final WidgetRef _ref;

  @override
  bool isEnabled(BackIntent intent) {
    if (intent.offersDismissFirst && _dismissAbove() != null) {
      return !_editing();
    }
    if (_playerIsOnTop(_ref)) return false;
    return !(intent.yieldsToTextField && _editing());
  }

  @override
  Object? invoke(BackIntent intent) {
    if (intent.offersDismissFirst) {
      if (_dismissAbove() case (final action, final context)?) {
        return Actions.of(context).invokeAction(action, _dismiss, context);
      }
    }
    // Esc alone offers that.
    return _back(_ref, byEsc: intent.offersDismissFirst);
  }
}
