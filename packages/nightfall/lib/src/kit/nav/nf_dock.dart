import 'package:flutter/widgets.dart';

import '../../overlays/nf_toast_host.dart' show NfToastClearance;
import '../../tokens/nf_tokens.dart' show NfContext;

/// The ground of a bar at the window's bottom, as wide as the window, for what
/// can be done with what is being picked on the page over it.
///
/// It is the last child of the page's column, so that it covers nothing: what
/// scrolls over it ends at its top edge. As it comes, the page brings what it is
/// about back into view, which may have stood there. A hairline divides the two. It takes the window's bottom inset and
/// the insets at its sides, and toasts stand over it.
///
/// [child] is at most [maxWidth] wide, in the middle.
class NfDock extends StatelessWidget {
  /// A bar at the bottom that holds [child].
  const NfDock({super.key, this.maxWidth = 640, required this.child});

  /// The most room [child] gets.
  final double maxWidth;

  /// What stands in the bar.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    return NfToastClearance.drawnBottom(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.colors.surface1,
          border: Border(
            top: BorderSide(
              color: tokens.colors.hairline,
              width: tokens.sizes.hairline,
            ),
          ),
        ),
        child: Padding(
          padding: MediaQuery.viewPaddingOf(context)
              .copyWith(top: 0)
              .add(
                EdgeInsets.symmetric(
                  horizontal: spacing.s8,
                  vertical: spacing.s4,
                ),
              ),
          child: Align(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
