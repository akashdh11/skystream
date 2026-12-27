import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerEvent,
        PointerPanZoomStartEvent,
        PointerScrollEvent;
import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyEvent, KeyUpEvent;
import 'package:flutter/widgets.dart';

import 'focus_engine.dart' show focusPolicyOf, focusRegistryOf;
import 'focus_registry.dart';
import 'spatial_traversal_policy.dart';

/// Moves focus on when the stop that has it is lost, so a remote always has
/// something to move.
///
/// The stop is lost when the node that has focus, the stop's own or one inside
/// it, leaves the tree, as a deleted row does, or can no longer take focus, as
/// a row that turns busy under an [ExcludeFocus] does. While its route stays
/// shown, focus moves before the next frame paints, to the first of these that
/// can take focus:
/// 1. the stop now at the lost stop's place in its group, as the group's order
///    stands after the change (the next one): the row built anew under the
///    lost row's id, the row that took a removed row's place, or the row after
///    a busy one;
/// 2. the stop before that place (the previous one);
/// 3. the group's entry, by the group's entry rule.
///
/// When the stop's group has gone too, and no group is registered under its id
/// on the route, or nothing in it can take focus, the next and the previous
/// are taken one level up: at the group's place among its parent's children,
/// its parent group's or the route's own, by the same place rule (a group
/// still there at its own position), and again further up while that level
/// has gone or has nothing either, never outside the route (1D Rulings 45,
/// 48). So an emptied row of a browse page, gone or left mounted, hands focus
/// to the next row, not to the top of the page. The route's own children, at
/// the top of that climb, hold every stop of the route, its `InitialFocus`
/// stop and its first stop among them. When even they have nothing that can
/// take focus, no stop of the route can, and Flutter's own landing stands
/// (1D Ruling 49).
///
/// A route is shown when it is current, and so is every route around it (1D
/// Ruling 41). The places are those of the focus engine's registry: a group's
/// children in their order, and a stop in no group among its route's. A group
/// rebuilt under the same id is the same group, so a list rebuilt under focus
/// keeps it on the row in its place.
///
/// Flutter moves focus itself on such a loss: `FocusAttachment.detach` and
/// the `descendantsAreFocusable` setter call
/// `unfocus(disposition: UnfocusDisposition.previouslyFocusedChild)`, which
/// lands on the previously focused child of the stop's focus scope. That
/// landing is part of the loss. Flutter applies it after the frame, and the
/// recovery replaces it in the focus notification that reports it, so the
/// next frame paints the stop it chose (1D Ruling 4). The landing is still
/// seen before it is replaced: the landed control's `onFocusChange` hears it
/// gain focus and then lose it, and the engine's focus memory records it
/// first. A screen that also moves focus within the route in that frame is
/// overridden; it asks for that focus after the frame instead.
///
/// It does nothing when the lost stop's route went away or is no longer shown,
/// as under a dialog that opened in the same frame, or when focus landed in
/// another route: one outside the lost stop's route, as a navigator beside it
/// whose stop the app focused in that frame. A navigator nested in the lost
/// stop's route counts as inside it, so a rail item that goes hands focus to
/// the next item even when Flutter's own landing went into the content (1D
/// Ruling 47). A stop in no route, above the navigator, is left to Flutter's
/// own landing.
///
/// It acts only while focus is visible (`InputModality.focusVisible`): a key
/// was the last input, or a TV has seen no pointer since. For a pointer or
/// touch user Flutter's own landing stands, which opens no keyboard and
/// scrolls nothing (1D Ruling 46).
///
/// The stop is revealed with a jump, as a request to enter it is, unless a
/// mouse wheel or a trackpad has scrolled since the last key, which leaves
/// focus visible. A list that builds what is in view drops the focused stop
/// when it is scrolled away, so the scroll itself is what loses it, and a
/// reveal would throw the page back to where it was (Ruling 5A-R22). Focus
/// still moves on, by the same rule, so that the next key starts from a stop
/// the list still has; but nothing scrolls, however many stops go one after
/// another and however long a trackpad's momentum runs on. The next key ends
/// that, and nothing else does: whatever is lost after it is revealed again.
///
/// The `FocusEngine` builds one around the app, so an app needs no other.
/// Without a focus engine above it, it does nothing.
class FocusRecovery extends StatefulWidget {
  const FocusRecovery({super.key, required this.child});

  /// The widget below this one: the app's navigator and what is around it.
  final Widget child;

  @override
  State<FocusRecovery> createState() => _FocusRecoveryState();
}

class _FocusRecoveryState extends State<FocusRecovery> {
  /// The registry of the engine above, or null when there is none.
  FocusRegistry? _registry;

  /// The engine's traversal policy, which focuses and reveals.
  SpatialTraversalPolicy? _policy;

  /// Whether a wheel or a trackpad has scrolled since the last key.
  bool _isScrolled = false;

  void _pointerSeen(PointerEvent event) {
    if (event is PointerScrollEvent || event is PointerPanZoomStartEvent) {
      _isScrolled = true;
    }
  }

  /// Never handles the key: it only looks.
  bool _keySeen(KeyEvent event) {
    if (event is! KeyUpEvent) _isScrolled = false;
    return false;
  }

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_focusChanged);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_pointerSeen);
    HardwareKeyboard.instance.addHandler(_keySeen);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final registry = focusRegistryOf(context);
    if (!identical(registry, _registry)) _registry?.watchFocus(null);
    _registry = registry;
    _policy = focusPolicyOf(context);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_focusChanged);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_pointerSeen);
    HardwareKeyboard.instance.removeHandler(_keySeen);
    _registry?.watchFocus(null);
    super.dispose();
  }

  /// Hears every focus change. It watches the node that has focus now, and
  /// when the stop that had focus before has been lost, while focus shows,
  /// moves focus on within that stop's route.
  void _focusChanged() {
    final registry = _registry;
    final policy = _policy;
    if (registry == null || policy == null) return;
    final primary = FocusManager.instance.primaryFocus;
    final loss = registry.lostFocus();
    registry.watchFocus(primary);
    if (loss == null || !registry.focusVisible) return;
    final root = loss.stop.root;
    if (!root.isCurrent || !_isIn(root, primary)) return;
    final stop = policy.recoveryFor(loss);
    if (stop == null) return;
    if (_isScrolled) {
      stop.node.requestFocus();
    } else {
      policy.focus(stop);
    }
  }

  /// Whether [node], where focus is now, is in [root]'s route: the route's own
  /// focus scope or below it, as a navigator nested in the route is. The root
  /// of no route, and a route whose scope is not known, hold nothing.
  static bool _isIn(RouteRoot root, FocusNode? node) {
    final scope = root.scope;
    if (scope == null) return false;
    for (FocusNode? at = node; at != null; at = at.parent) {
      if (identical(at, scope)) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
