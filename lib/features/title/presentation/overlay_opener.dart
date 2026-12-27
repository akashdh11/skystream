/// What the dialogs that follow one another over a title's page share: whether
/// one may open, where the focus is as the next one opens, and how long their
/// buttons take no press.
library;

import 'package:flutter/widgets.dart';

/// How long a button takes no press after it appeared or changed: a second OK
/// on Play would cancel, and a Cancel would land on Retry.
const Duration kUnpressed = Duration(milliseconds: 500);

/// Whether nothing lies over [context]'s page, in its own navigator and in
/// those around it. Read from the routes themselves, so that it is true no
/// longer in the frame that opened something.
bool isOnTop(BuildContext context) {
  BuildContext? at = context;
  while (at != null) {
    if (ModalRoute.of(at)?.isCurrent == false) return false;
    // The next one out: `Navigator.of` a navigator's own context is itself.
    at = at.findAncestorStateOfType<NavigatorState>()?.context;
  }
  return true;
}

/// Completes with true once nothing lies over [context]'s page and it can be seen,
/// also when that takes long: another page, a site's check or another tab may be
/// up. With false once the page has gone.
Future<bool> comesOnTop(BuildContext context) async {
  bool isShown() =>
      isOnTop(context) && TickerMode.getValuesNotifier(context).value.enabled;
  while (context.mounted) {
    if (isShown()) return true;
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
  return false;
}

/// The control that had the focus as an overlay was opened.
///
/// The kit gives it the focus back once the frame is done, unless another
/// overlay has opened by then: that one would take the button of the overlay
/// before it, which is about to go, for its own opener. So it has the focus
/// here before the next one opens. No frame is drawn in between, and nothing
/// is seen or read of it.
class Opener {
  final FocusNode? _node = switch (FocusManager.instance.primaryFocus) {
    null || FocusScopeNode() => null,
    final node => node,
  };

  void focus() {
    final node = _node;
    if (node == null || node.parent == null || !node.canRequestFocus) return;
    node.requestFocus();
    FocusManager.instance.applyFocusChangesIfNeeded();
  }
}
