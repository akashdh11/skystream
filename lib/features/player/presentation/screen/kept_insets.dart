import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// [child] in a window whose upper edge and sides stay taken as the player came to
/// it.
///
/// The player hides the system's bars, and what stood beside them, Back and the
/// title's name, would move by their size just then: up, and where a phone on its
/// side has its buttons at one end, to that side. It stays where it is as long as
/// the window has the size it had; a turned phone is another window.
class KeptInsets extends StatefulWidget {
  const KeptInsets({super.key, required this.child});

  final Widget child;

  @override
  State<KeptInsets> createState() => _KeptInsetsState();
}

class _KeptInsetsState extends State<KeptInsets> {
  ({Size window, EdgeInsets taken})? _came;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final (:window, :taken) = _came ??= (
      window: media.size,
      taken: media.viewPadding,
    );
    EdgeInsets atLeast(EdgeInsets now) => EdgeInsets.fromLTRB(
      math.max(now.left, taken.left),
      math.max(now.top, taken.top),
      math.max(now.right, taken.right),
      now.bottom,
    );
    final viewPadding = atLeast(media.viewPadding);
    final kept = media.size == window && viewPadding != media.viewPadding;
    // The same widgets either way, or the film's surface would begin anew.
    return MediaQuery(
      data: kept
          ? media.copyWith(
              padding: atLeast(media.padding),
              viewPadding: viewPadding,
            )
          : media,
      child: widget.child,
    );
  }
}
