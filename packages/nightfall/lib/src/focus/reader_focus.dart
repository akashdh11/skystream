import 'package:flutter/widgets.dart';

import '../input/input_modality.dart';
import 'focus_engine.dart' show focusPolicyOf, focusRegistryOf;

/// What the control of [node] does once a screen reader has come to it, for its
/// semantics' `onDidGainAccessibilityFocus`; null where that is nothing.
///
/// On a TV a screen reader takes the arrows for itself: it moves over what the
/// page tells it, asks the control it comes to to take focus, and the page
/// never sees a key. Flutter's engine refuses that wish (`ACTION_FOCUS`; heard
/// from TalkBack on Android 16, plan 7C), so focus would stay where it was, and
/// with it the page: what lies below the screen would never come up, and no
/// arrow would reach it. So the control takes focus here, by the engine's own
/// rules, and is revealed as an arrow's stop is.
///
/// While nothing has focus a page has just opened, and its first focus is still
/// to come: the first control the reader comes to then is where it settled by
/// itself, and takes none. The next is the person's choice, as it is wherever
/// something has focus already, a control without a stop too. It ends what the
/// page waits to focus, as a key does.
///
/// The page goes to it with a jump, as for a stop that is asked for: no press
/// says how far a person means to go.
///
/// Off a TV it is null: a finger goes over a page without focusing anything,
/// and on a desktop the framework's own controls do this.
VoidCallback? readerFocusOf(BuildContext context, FocusNode node) {
  if (!InputModality.of(context).television) return null;
  final registry = focusRegistryOf(context);
  final policy = focusPolicyOf(context);
  if (registry == null || policy == null) return null;
  return () {
    if (node.hasFocus || !node.canRequestFocus) return;
    final now = FocusManager.instance.primaryFocus;
    if (now == null) return;
    if (now is FocusScopeNode && !identical(registry.readerSettledIn, now)) {
      registry.readerSettledIn = now;
      return;
    }
    registry
      ..readerSettledIn = null
      ..keyDowns += 1;
    if (registry.pressDepth == 0) registry.beginEntry();
    policy.requestFocusCallback(
      node,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    );
  };
}
