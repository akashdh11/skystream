import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/widgets.dart';

import '../view_models/player_metrics.dart';

/// Draws a TV's layout on a desktop as large as it is on a TV ([tvLookScale]):
/// [child] is laid out in a window that many times smaller, and drawn larger. The
/// viewer's text size stays as it is, and a click and the mouse hit what they
/// point at. Everywhere else it is [child] and nothing more.
///
/// It goes round what fills the player's window.
class TvLookScale extends StatelessWidget {
  const TvLookScale({super.key, required this.device, required this.child});

  /// The player's layout, which in "Full screen mode" is a TV's.
  final DeviceClass device;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final platform = defaultTargetPlatform;
    if (!scalesTvLook(device: device, platform: platform)) return child;
    final media = MediaQuery.of(context);
    final scale = tvLookScale(media.size, device: device, platform: platform);
    // The same widgets at every size of the window, so that nothing of the child
    // begins anew as it is pulled larger.
    return MediaQuery(
      data: media.copyWith(
        size: media.size / scale,
        // The pictures are as sharp as the screen.
        devicePixelRatio: media.devicePixelRatio * scale,
        padding: media.padding / scale,
        viewPadding: media.viewPadding / scale,
        viewInsets: media.viewInsets / scale,
        systemGestureInsets: media.systemGestureInsets / scale,
      ),
      child: SizedBox.fromSize(
        size: media.size,
        child: FittedBox(
          fit: BoxFit.fill,
          child: SizedBox.fromSize(size: media.size / scale, child: child),
        ),
      ),
    );
  }
}
