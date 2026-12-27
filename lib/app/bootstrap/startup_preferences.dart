import 'package:sky_core/sky_core.dart' show TmdbConfig;
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:skystream/features/player/player.dart' show QoeLog;

/// The five saved settings that start-up puts into effect itself, rather than
/// leaving to a provider that follows the preferences: the developer's QoE
/// switch, Stay on Top, Full screen mode, the user's TMDB key and the TMDB key
/// the user gave Nuvio.
///
/// They are read twice on the first launch after updating from v2: before the
/// first frame, when the preferences still hold v3's defaults, and again once
/// the import has written the user's settings, so that they take effect in the
/// same session (Review Focus 1). Every later launch reads them once.
final class StartupPreferences {
  const StartupPreferences({
    required this.devQoeLog,
    required this.alwaysOnTop,
    required this.fullScreenMode,
    required this.tmdbApiKey,
    required this.nuvioTmdbApiKey,
  });

  /// Reads the five from [prefs], each with v2's default where nothing is
  /// saved. Full screen mode, which the store keeps as a nullable flag, reads
  /// a missing value as off.
  factory StartupPreferences.read(Preferences prefs) => StartupPreferences(
    devQoeLog: prefs.peek(PrefKeys.devQoeLog),
    alwaysOnTop: prefs.peek(PrefKeys.alwaysOnTop),
    fullScreenMode: prefs.peek(PrefKeys.fullScreenMode) ?? false,
    tmdbApiKey: prefs.peek(PrefKeys.tmdbApiKey),
    nuvioTmdbApiKey: prefs.peek(PrefKeys.nuvioTmdbApiKey),
  );

  /// Whether the player writes its quality-of-experience events to the app
  /// log, as the developer option has it.
  final bool devQoeLog;

  /// Whether the desktop window stays above the others.
  final bool alwaysOnTop;

  /// Whether the desktop app runs full screen, with the player laid out for
  /// ten feet.
  final bool fullScreenMode;

  /// The TMDB key the user saved in Settings, or null.
  final String? tmdbApiKey;

  /// The TMDB key the user gave Nuvio's extensions, or null. It is a secret:
  /// nothing here logs it, or says whether it changed.
  final String? nuvioTmdbApiKey;

  /// Puts the three process-wide switches into effect: the player's
  /// `QoeLog.writeToAppLog` follows [devQoeLog], [tmdbApiKey] becomes the key
  /// TMDB requests use (`TmdbConfig.setUserApiKey`), and [nuvioTmdbApiKey] the
  /// one behind it (`TmdbConfig.setNuvioApiKey`), ahead of the build's. A saved
  /// key is in force from the launch (audit 01 P8), and none is when none is
  /// saved.
  ///
  /// Nuvio's is mirrored as v2 mirrored it, so that a person who gave a key to
  /// Nuvio alone reaches TMDB from the rest of the app too (plan 3A, Ruling
  /// 3A-26).
  ///
  /// The window's two are not here: they need a window, which only a desktop
  /// has, and the window manager to answer (`restoreWindowState`).
  void applyToProcess() {
    QoeLog.writeToAppLog = devQoeLog;
    TmdbConfig.setUserApiKey(tmdbApiKey);
    TmdbConfig.setNuvioApiKey(nuvioTmdbApiKey);
  }
}
