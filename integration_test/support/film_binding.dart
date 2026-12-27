/// The test binding of a device suite whose films play for real.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:skystream/app/desktop/app_binding.dart'
    show AppBehindFilmBinding;

/// Whether a film plays in a window of its own, with the app's hidden behind
/// it: mpv, on Windows and Linux. The player's bars are no widgets there.
final filmHasItsWindow = Platform.isWindows || Platform.isLinux;

/// The app's own there, or its hidden window would be an app out of sight.
class _BehindFilmBinding extends IntegrationTestWidgetsFlutterBinding
    with AppBehindFilmBinding {}

/// Sets the binding up, the first thing in a suite's `main`: every frame that
/// the app asks for is drawn between the test's own pumps, as on a device.
///
/// On Windows and Linux nothing may have made another before. `flutter test`
/// has, so a suite with this runs under `flutter drive` or `flutter run` there.
void bindForFilms() {
  if (filmHasItsWindow) {
    // A hidden window draws nothing on Linux, so a pump would wait for its
    // frame until the test's time is up. Here a pump only lets time pass.
    _BehindFilmBinding().framePolicy =
        LiveTestWidgetsFlutterBindingFramePolicy.benchmarkLive;
  } else {
    IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
        LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  }
}
