import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

const _viewType = 'dev.akash.skyplayer/view';

/// Shows the native player [playerId]: its picture, and the subtitles it draws
/// itself. It takes no touch and no click, so they reach what lies below it.
Widget buildDarwinSurface(BuildContext context, int playerId) {
  final params = {'playerId': playerId};
  const codec = StandardMessageCodec();
  return switch (defaultTargetPlatform) {
    TargetPlatform.iOS => IgnorePointer(
      child: UiKitView(
        viewType: _viewType,
        creationParams: params,
        creationParamsCodec: codec,
      ),
    ),
    TargetPlatform.macOS => IgnorePointer(
      child: AppKitView(
        viewType: _viewType,
        creationParams: params,
        creationParamsCodec: codec,
      ),
    ),
    _ => const SizedBox.expand(),
  };
}
