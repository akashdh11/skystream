import 'dart:io';

import 'package:meta/meta.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'client/mpv_client.dart';
import 'engine/host_info.dart';
import 'engine/mpv_capabilities.dart';
import 'engine/mpv_player_engine.dart';
import 'engine/mpv_screen.dart';

/// Who draws the title bar of the player's window.
enum MpvTitleBar {
  /// Nobody, as on the app's own window: the app's controls move and close the
  /// player's window. On X11 the system's stays all the same, since without it
  /// a viewer can't resize the window.
  none,

  /// The system, where it does so. GNOME on Wayland never draws one for mpv.
  system,
}

/// The settings of the engine. Every one has a default that works.
@immutable
final class MpvEngineConfig {
  const MpvEngineConfig({
    this.appId = 'sky_player',
    this.appName = 'Player',
    this.desktopEntry,
    this.libraryPath,
    this.fontsDir,
    this.logLevel = 'warn',
    this.titleBar = MpvTitleBar.none,
    this.cacheDir,
    this.windowsIconResource = 101,
    this.windowsEdge,
    this.onX11Window,
    this.clientFactory,
    this.host,
  });

  /// The app's id: its `APPLICATION_ID` on Linux. By it a Linux desktop gives the
  /// player's window the app's name and icon.
  final String appId;

  /// The app's name as people read it, in the system's sound mixer and on Linux
  /// in its media controls too.
  final String appName;

  /// The name of the app's desktop file without the ending, by which a Linux
  /// desktop gives the media controls the app's icon. Null where it is [appId].
  final String? desktopEntry;

  /// The libmpv to load, instead of the one the app brings along.
  final String? libraryPath;

  /// The folder with the fonts of the controls, instead of the package's own.
  final String? fontsDir;

  /// How much mpv logs: `fatal`, `error`, `warn` or `info`, each with all before
  /// it. At least `warn`: from these lines the engine learns why a stream failed.
  /// Not more than `info`: beyond it mpv logs the headers and keys of a source.
  final String logLevel;

  final MpvTitleBar titleBar;

  /// A folder for the engine alone, in the app's cache. It keeps two small things
  /// there: mpv's compiled shaders, so that the next film shows its first picture
  /// sooner, and how fast the line was, so that the first film after a start opens
  /// in a quality that fits. Null means it keeps neither.
  ///
  /// The only other file the engine writes is a subtitle, in the system's
  /// temporary folder while mpv reads it.
  final String? cacheDir;

  /// The number of the app's icon in the Windows program, for the player's
  /// window: `IDI_APP_ICON` in the app's `windows/runner/resource.h`, which
  /// Flutter's template sets to 101.
  final int windowsIconResource;

  /// The colour of the fine line round the player's window on Windows 11, such as
  /// `0x2E2E2E`, for one that looks like the app's own. Null leaves it to Windows.
  final int? windowsEdge;

  /// Called with the number of each new window of the player under X11, so that
  /// the app can give it its icon. It comes with mpv's, and some desktops show
  /// that rather than the one they find by [appId].
  final void Function(int window)? onX11Window;

  /// Starts the engine's mpv, instead of a real one. For tests.
  final MpvClientFactory? clientFactory;

  /// The machine to go by, instead of this one. For tests.
  final MpvHostInfo? host;

  /// These settings with some of them changed. What is null stays.
  MpvEngineConfig copyWith({
    String? appId,
    String? appName,
    String? desktopEntry,
    String? cacheDir,
    int? windowsEdge,
    void Function(int window)? onX11Window,
    MpvClientFactory? clientFactory,
    MpvHostInfo? host,
  }) => MpvEngineConfig(
    appId: appId ?? this.appId,
    appName: appName ?? this.appName,
    desktopEntry: desktopEntry ?? this.desktopEntry,
    libraryPath: libraryPath,
    fontsDir: fontsDir,
    logLevel: logLevel,
    titleBar: titleBar,
    cacheDir: cacheDir ?? this.cacheDir,
    windowsIconResource: windowsIconResource,
    windowsEdge: windowsEdge ?? this.windowsEdge,
    onX11Window: onX11Window ?? this.onX11Window,
    clientFactory: clientFactory ?? this.clientFactory,
    host: host ?? this.host,
  );
}

/// Where the app sets the engine up.
abstract final class SkyPlayerMpv {
  /// The settings of every engine made from now on. Set it before the first.
  static MpvEngineConfig config = const MpvEngineConfig();

  /// Makes this the player engine. Flutter calls it on Windows and Linux as the
  /// app starts.
  static void registerWith() {
    final host = config.host ?? MpvHostInfo.current();
    SkyPlayerPlatform.register(
      MpvPlayerEngine.new,
      capabilities: mpvCapabilities(
        multiKey: true,
        opensAhead: true,
        hasScreen: MpvScreen.systemOf(host) != null,
      ),
    );
  }

  /// Makes this the player engine on a Mac, for this package's example. Throws
  /// a [StateError] on any other system.
  static void registerForDevelopment() {
    final system = config.host?.platform.name ?? Platform.operatingSystem;
    if (system != 'macos') {
      throw StateError(
        'registerForDevelopment() is there to work on this package on macOS, '
        'and this is $system. On Windows and Linux Flutter registers the '
        'engine itself.',
      );
    }
    registerWith();
  }
}
