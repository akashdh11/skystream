/// What mpv is told about SkyStream on Windows and Linux: the one place in the
/// app that names the engine. The player itself knows only the port.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:nightfall/nightfall.dart' show NfColors;
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show AppChannel;
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:skystream/app/desktop/foreground.dart' show giveAppIconTo;
import 'package:skystream/core/storage/app_temp_directory.dart'
    show appTempDirectory;
import 'package:skystream/common/desktop/window_strip.dart' show WindowStrip;

/// Tells the engine whose player it is, before the first film is opened. Does
/// nothing where another engine plays.
///
/// By [channel]'s id a Linux desktop knows that mpv's window is SkyStream's:
/// it shows it with the app's icon in one group with the app's own window. Some
/// under X11 take the icon from the window: [giveAppIconTo]. The media controls
/// find the icon by the desktop file, which has another name when
/// the app came as a .deb ([debEntry]).
///
/// The start doesn't wait for [temporary], the folder in which the engine keeps
/// how fast the line was and mpv's shaders. A player opened before it answers
/// keeps neither, and neither does one on a device where it fails.
void setUpDesktopEngine({
  AppChannel? channel,
  Future<Directory> Function() temporary = appTempDirectory,
  @visibleForTesting File? debEntry,
}) {
  if (defaultTargetPlatform != TargetPlatform.windows &&
      defaultTargetPlatform != TargetPlatform.linux) {
    return;
  }
  final app = channel ?? AppChannel.current;
  final entry = debEntry ?? File(_debEntry);
  // What a test has set already, an mpv of its own above all, stays.
  SkyPlayerMpv.config = SkyPlayerMpv.config.copyWith(
    appId: app.applicationId,
    appName: app.displayName,
    // One colour, not mixed with what is behind: Windows draws no other.
    windowsEdge:
        Color.alphaBlend(WindowStrip.edge, const NfColors().base).toARGB32() &
        0xFFFFFF,
    desktopEntry:
        defaultTargetPlatform == TargetPlatform.linux &&
            app == AppChannel.production &&
            entry.existsSync()
        ? p.basenameWithoutExtension(entry.path)
        : null,
    onX11Window: (window) => unawaited(giveAppIconTo(window)),
  );
  unawaited(
    temporary().then((folder) {
      SkyPlayerMpv.config = SkyPlayerMpv.config.copyWith(
        cacheDir: p.join(folder.path, 'mpv'),
      );
    }, onError: (Object _) {}),
  );
}

/// The desktop file of the .deb. fastforge names it after the program, and the
/// AppImage's is named after the app's id. A preview never comes as a .deb: with
/// this file its media controls would open the release beside it.
const _debEntry = '/usr/share/applications/skystream.desktop';
