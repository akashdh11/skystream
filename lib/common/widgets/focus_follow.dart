import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show FocusStop;

// What a list that moves focus after the kit's recovery reads (plan 2J,
// Ruling 2J-49): Search's sections and the sources panel's groups. The kit's
// recovery picks the next stop by its registry's order when the stop that has
// focus goes, which jumps, so such a list puts focus on a stop of its own
// choosing once the recovery has acted, where the recovery acts. These are its
// one reading of where that is, so a change to it reaches both (the final
// review's M4).

/// The id of the stop that [node] is, or is inside: the nearest stop at or
/// above it. Null when it is in none.
String? stopIdOf(FocusNode? node) {
  for (var at = node; at != null; at = at.parent) {
    final stop = FocusStop.idOf(at);
    if (stop != null) return stop;
  }
  return null;
}

/// The node of the stop [id] somewhere below [round], or null when there is
/// none.
FocusNode? stopBelow(FocusNode round, String id) {
  for (final node in round.descendants) {
    if (FocusStop.idOf(node) == id) return node;
  }
  return null;
}

/// Whether focus shows: while the focus manager's highlight is traditional,
/// which the input modality scope sets to match it (`InputModalityScope`), so it
/// is read there, which builds nothing again when it changes.
bool get focusShows =>
    FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

/// The context of the node that has focus, or null when none has, and when that
/// node is on its way out in this very frame. Then it is inside nothing any
/// more, and what asks what is round it is answered with nothing; a debug build
/// answers it with an assertion.
BuildContext? get focusedContext {
  final focused = FocusManager.instance.primaryFocus?.context;
  if (focused == null || !focused.mounted) return null;
  var isInTree = true;
  assert(() {
    isInTree = (focused as Element).debugIsActive;
    return true;
  }(), 'only ever true');
  return isInTree ? focused : null;
}

/// Whether [focusShows], and the node that has it is inside [state]'s widget,
/// [state] being the nearest [T] round it: where the kit's recovery acts.
/// False for no [state].
///
/// While focus is hidden, as after a touch, the recovery moves nothing, and nor
/// does such a list.
bool focusShowsIn<T extends State>(T? state) {
  if (state == null || !focusShows) return false;
  final focused = focusedContext;
  if (focused == null) return false;
  return identical(focused.findAncestorStateOfType<T>(), state);
}
