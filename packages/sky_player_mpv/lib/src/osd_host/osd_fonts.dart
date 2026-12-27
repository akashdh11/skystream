import 'package:path/path.dart' as p;

import '../engine/host_info.dart';
import '../sky_player_mpv.dart';

/// Finds the folder with the fonts of the controls, for mpv to read them from.
/// Null when it is nowhere: mpv then draws with the system's fonts.
String? findOsdFonts(MpvEngineConfig config, MpvHostInfo host) {
  if (config.fontsDir case final folder?) return folder;
  // Where Flutter puts an app's assets, seen from the program.
  final (paths, assets) = switch (host.platform) {
    MpvPlatform.windows => (p.windows, 'data'),
    MpvPlatform.linux => (p.posix, 'data'),
    MpvPlatform.macos => (p.posix, '../Frameworks/App.framework/Resources'),
  };
  final folder = paths.normalize(
    paths.join(
      host.programFolder,
      assets,
      'flutter_assets',
      'packages',
      'sky_player_mpv',
      'assets',
      'osd_fonts',
    ),
  );
  return host.fileExists(paths.join(folder, 'InstrumentSans-Regular.ttf'))
      ? folder
      : null;
}
