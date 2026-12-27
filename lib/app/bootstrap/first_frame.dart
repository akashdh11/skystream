import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'first_frame.g.dart';

/// Completes once the engine has rasterized the app's first frame: what
/// `AppStartup` waits for before it marks `firstFrame` and starts the work that
/// follows (1G Ruling 1).
///
/// It is the binding's `waitUntilFirstFrameRasterized`, the raster signal that
/// plan 1J's `firstFrame` mark measures. That future completes only when the
/// engine reports frame timings, which never happens in a widget test, even
/// when the test reports timings itself (pre-flight probes P1 and P1b). So
/// every test that runs start-up past its wait overrides this provider with a
/// future that the test completes after pumping.
@Riverpod(keepAlive: true)
Future<void> firstFrameRasterized(Ref ref) =>
    WidgetsBinding.instance.waitUntilFirstFrameRasterized;
