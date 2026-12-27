import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The native view's type, as the plugin registers it.
const _viewType = 'dev.akash.skyplayer/view';

/// Shows the picture and the subtitles of the native player [playerId].
///
/// The native view holds a real `SurfaceView`, which is what lets HDR, tunneling
/// and exact frame timing work. Only Hybrid Composition keeps such a surface as
/// it is. A plain `AndroidView` would copy it into a texture.
///
/// It is a picture only. The app draws its controls over it and handles every
/// touch and key itself, so the view takes neither. It has nothing for a screen
/// reader either: what there is to say about the picture, the app says.
class SkyPlayerSurface extends StatelessWidget {
  const SkyPlayerSurface({super.key, required this.playerId});

  final int playerId;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ExcludeFocus(
      child: PlatformViewLink(
        // A view belongs to one player for good, and to one density: Flutter
        // scales it by the one at which it was made (FlutterMutatorView.java).
        key: ValueKey((playerId, MediaQuery.maybeDevicePixelRatioOf(context))),
        viewType: _viewType,
        surfaceFactory: (_, controller) => AndroidViewSurface(
          controller: controller as AndroidViewController,
          gestureRecognizers: const {},
          hitTestBehavior: PlatformViewHitTestBehavior.transparent,
        ),
        onCreatePlatformView: (params) =>
            PlatformViewsService.initExpensiveAndroidView(
                id: params.id,
                viewType: _viewType,
                layoutDirection: TextDirection.ltr,
                creationParams: {'playerId': playerId},
                creationParamsCodec: const StandardMessageCodec(),
              )
              ..addOnPlatformViewCreatedListener(params.onPlatformViewCreated)
              ..create(),
      ),
    ),
  );
}
