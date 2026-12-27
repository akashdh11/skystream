/// The window's own buttons, in the upper corner of the film's window, without a
/// player round them.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Offset;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/testing.dart'
    show FakeEngineWindow;
import 'package:skystream/common/desktop/window_strip.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/osd/window_band.dart';
import 'package:skystream/features/player/presentation/osd/window_corner.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What the app is asked for by the window's buttons.
class StandInApp implements WindowActions {
  final asked = <String>[];

  /// Null where nothing can hold a window above the others.
  @override
  ValueNotifier<bool>? staysOnTop = ValueNotifier(false);

  @override
  void toggleStayOnTop() {
    asked.add('pin');
    staysOnTop!.value = !staysOnTop!.value;
  }

  @override
  void toggleFullscreen() => asked.add('fullscreen');

  @override
  void closeApp() => asked.add('close the app');
}

/// The buttons in a window of [look], which has no title bar of the system's. With
/// the mouse at the one [hovered] there are five of them. It needs a platform that
/// draws a strip.
OsdScene? cornerScene(
  OsdLook look,
  AppLocalizations l10n, {
  WindowButton? hovered,
  bool isPressed = false,
  bool isMaximized = false,
  bool isOnTop = false,
  CornerGround ground = CornerGround.shade,
}) {
  final window = FakeEngineWindow()..change(maximized: isMaximized);
  final app = StandInApp()..staysOnTop!.value = isOnTop;
  final band = WindowBand(window, app, up: ChangeNotifier());
  final corner = WindowCorner(
    band,
    ground: ValueNotifier(ground),
    look: () => look,
    l10n: () => l10n,
  );
  if (hovered != null) {
    final id = WindowCorner.idOf(hovered);
    corner.takes(OsdEnter(id));
    if (isPressed) {
      corner.takes(OsdPress(id, Offset.zero, null, OsdButton.left));
    }
  }
  final scene = corner.scene(look);
  corner.dispose();
  band.dispose();
  return scene;
}
