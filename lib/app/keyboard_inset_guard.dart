import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Holds back a keyboard height that can't be, and gives [child] the last one
/// that could.
///
/// On iOS the engine works out the height of a moving keyboard from a spring and
/// the time since it began to move (`KeyboardInsetManager`, Flutter 3.50.3). When
/// the app is busy just then, the frame it is given can be older than the
/// movement. The time is negative, and the spring answers with a height far off
/// the screen or below zero: 150,618 dp were seen on a phone of 874. The next
/// frame is right again, but a sheet has moved out of sight for the one between.
///
/// The bottom of the safe area is the engine's sum of the same height, so it is
/// put right with it.
class KeyboardInsetGuard extends StatefulWidget {
  const KeyboardInsetGuard({super.key, required this.child});

  final Widget child;

  @override
  State<KeyboardInsetGuard> createState() => _KeyboardInsetGuardState();
}

class _KeyboardInsetGuardState extends State<KeyboardInsetGuard> {
  double _last = 0;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final height = media.viewInsets.bottom;
    final can = height >= 0 && height <= media.size.height;
    if (can) _last = height;
    final bottom = math.min(_last, media.size.height);
    // One tree in both cases, so that nothing below it is made anew.
    return MediaQuery(
      data: can
          ? media
          : media.copyWith(
              viewInsets: media.viewInsets.copyWith(bottom: bottom),
              padding: media.padding.copyWith(
                bottom: math.max(0, media.viewPadding.bottom - bottom),
              ),
            ),
      child: widget.child,
    );
  }
}
