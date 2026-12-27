import 'dart:async';
import 'dart:io';

import '../client/mpv_client.dart';
import '../ffi/win32_keyboard.dart';
import '../ffi/win32_window.dart';
import '../osd_host/mpv_osd.dart';
import '../osd_host/viewer_keyboard.dart';
import '../sky_player_mpv.dart';
import '../window/mpv_window.dart';
import 'host_info.dart';

/// mpv's window and what the app draws in it, for an engine that has both.
///
/// It lives as long as the engine, and is given each mpv with [attach].
final class MpvScreen {
  /// [stopPlaying] has mpv leave the film, and [failPlaying] says that the film
  /// has failed, since its window went away: see [MpvWindow]. [placePicture] is
  /// for [MpvOsd]. [win32] and [keyboard] are for tests.
  MpvScreen({
    required MpvEngineConfig config,
    required MpvWindowSystem system,
    required Future<void> Function() stopPlaying,
    required void Function() failPlaying,
    required PlacePicture placePicture,
    Win32Window? win32,
    ViewerKeyboard? keyboard,
  }) : osd = MpvOsd(
         keyboard ??
             (system == MpvWindowSystem.windows
                 ? Win32Keyboard()
                 : KnownLayouts(Platform.localeName)),
         placePicture: placePicture,
       ) {
    window = MpvWindow(
      system: system,
      appName: config.appName,
      titleBar: config.titleBar,
      windowsIconResource: config.windowsIconResource,
      windowsEdge: config.windowsEdge,
      onX11Window: config.onX11Window,
      stopPlaying: stopPlaying,
      failPlaying: failPlaying,
      letGo: osd.letGo,
      win32: win32,
    );
    osd.closeRequests.listen((_) => window.reportCloseRequest());
  }

  /// What draws the window on [host]. Null on a Mac, which is there to work on
  /// this package: mpv's window comes and goes by itself there, and the engine
  /// draws nothing in it.
  static MpvWindowSystem? systemOf(MpvHostInfo host) => switch (host.platform) {
    MpvPlatform.windows => MpvWindowSystem.windows,
    MpvPlatform.linux =>
      host.isWaylandSession ? MpvWindowSystem.wayland : MpvWindowSystem.x11,
    MpvPlatform.macos => null,
  };

  final MpvOsd osd;
  late final MpvWindow window;

  /// Ends the wait for the size of the window.
  Completer<void>? _sizeWait;

  /// Whether that was waited for in vain.
  bool _isSizeUnknown = false;

  /// Whether the app can show something: the window is up, and it is known how
  /// big it is.
  bool get isUp =>
      window.isVisible && (_isSizeUnknown || !osd.size.value.isEmpty);

  /// Takes the place of the mpv before.
  void attach(MpvClient client) {
    _isSizeUnknown = false;
    window.attach(client);
    osd.attach(client);
  }

  /// mpv has gone, or none comes. See [MpvWindow.detach].
  void detach({required bool isSilent}) {
    window.detach(isSilent: isSilent);
    osd.detach();
    _endSizeWait();
  }

  /// Has the window come up, and ends when the screen [isUp], or won't be.
  ///
  /// mpv knows the size once it has drawn something. No film waits longer for that
  /// than for the window: what the app draws is kept until the size is there.
  Future<void> comeUp() async {
    if (!window.isVisible) await window.show();
    if (!window.isVisible || isUp) return;
    final wait = _sizeWait = Completer();
    final timer = Timer(const Duration(seconds: 5), () {
      _isSizeUnknown = true;
      _endSizeWait();
    });
    osd.size.addListener(_endSizeWait);
    await wait.future;
    osd.size.removeListener(_endSizeWait);
    timer.cancel();
  }

  void _endSizeWait() {
    _sizeWait?.complete();
    _sizeWait = null;
  }

  /// Ends all that waits, since a newer call counts.
  void endWaits() {
    window.endWaits();
    _endSizeWait();
  }

  /// The window goes first, then what is held down in it. The engine ends mpv
  /// after that.
  void dispose() {
    unawaited(window.dispose());
    unawaited(osd.dispose());
    _endSizeWait();
  }
}
