import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart'
    show PrefKey, PrefKeys, Preferences, ProfilePreferences;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/profiles/last_restore.dart' show LastRestore;

import '../../../core/storage/secure_token_storage.dart';
import '../../../core/storage/storage_service.dart'
    show kOsPasswordKey, kSubDlPasswordKey;
import '../../player/data/subtitle_providers.dart' show OpenSubtitlesProvider;
import '../../player/domain/network_buffer.dart';
import '../../player/domain/subtitle_code_pages.dart';
import '../../player/domain/track_language.dart';

part 'player_settings_provider.g.dart';

enum PlayerGesture { brightness, volume, none }

/// The quality on Wi-Fi and by cable of a viewer who has never chosen one: what
/// the device itself can do. The names are what is stored, so whoever chose a
/// quality keeps it.
const QualityPreference kDefaultWifiQuality = QualityPreference.automatic;

/// Preferred playback quality tier. Plugins don't guarantee a specific
/// quality but sources are sorted so the preferred tier is tried first.
enum QualityPreference {
  any, // no preference — keep original order
  q360, // 360p
  q480, // 480p / SD
  q720, // 720p / HD
  q1080, // 1080p / FHD
  q4k, // 4K / UHD / 2160p
  automatic, // by this device's screen, and the engine's own choice
}

/// Controls how the quality preference threshold is applied when streams are loaded.
enum QualityFilterMode {
  any, // Sort only — show everything (current behaviour)
  atOrAbove, // Hide sources strictly below the preferred quality tier
  atOrBelow, // Hide sources strictly above the preferred tier (data-saver mode)
}

/// Whether a video starts with a subtitle showing.
///
/// A default, not a lock. [off] decides only what the player does with media
/// it has just opened by itself; the Subtitles menu keeps working exactly as
/// it does today, and a track the viewer picks there stays picked for as long
/// as that media is playing.
///
/// Applied per opened media, which is what "by default" has to mean here:
/// every failover, recovery, rendition step-down, live reconnect and episode
/// advance opens media anew, which selects a subtitle on its own, so the
/// default is re-applied to each. See `PlayerScreen`'s
/// `_applySubtitleDefault` for the whole rule.
enum SubtitleDefault {
  /// Today's behaviour, unchanged: whatever the source and the engine select is
  /// what plays, including the preferred-language side-car match in
  /// `preferredSubtitleIndex`.
  auto,

  /// Media starts with no subtitle selected.
  off,
}

/// How heavily subtitle letters are outlined.
///
/// The engine and SkyStream's own subtitles draw it at one width: see
/// `subtitle_style.dart`.
/// [thin] is the outline every install had before this was a setting.
enum SubtitleOutline { none, thin, normal, thick }

/// The typeface subtitles are drawn in.
///
/// [standard] is each renderer's own, which is what every install had before
/// this was a setting; the others are families every platform has under some
/// name - see `subtitleFontFamily`.
enum SubtitleFont { standard, serif, monospace }

/// The lifts the player offers for subtitles, as shares of the picture's
/// height: at the bottom, and up to a fifth of the way up.
const List<double> kSubtitleRaises = <double>[0, 0.05, 0.1, 0.15, 0.2];

/// The text opacities the player offers, opaque first. A quarter is the
/// least: text nobody can see is not a style.
const List<double> kSubtitleTextOpacities = <double>[1, 0.75, 0.5, 0.25];

/// Every encoding the player offers: Auto, then each code page there is a
/// table for, in code page order.
final List<String> kSubtitleEncodings = <String>['', ...subtitleCodePages.keys];

class PlayerSettings {
  final PlayerGesture leftGesture;
  final PlayerGesture rightGesture;
  final bool doubleTapEnabled;
  final bool swipeSeekEnabled;
  final int seekDuration;
  final String defaultResizeMode;
  final double subtitleSize;
  final int subtitleColor;
  final int subtitleBackgroundColor;
  final double subtitleBackgroundOpacity;

  /// How heavily the letters are outlined. While nobody has chosen that, they have
  /// a line round them only where they have no box: see [usualOutline].
  final SubtitleOutline subtitleOutline;

  /// How far the lines are lifted from the bottom, as a share of the picture's
  /// height: one of [kSubtitleRaises].
  final double subtitleRaise;

  /// Whether the letters are bold.
  final bool subtitleBold;

  final SubtitleFont subtitleFont;

  /// How opaque the letters are: one of [kSubtitleTextOpacities].
  final double subtitleTextOpacity;

  /// The code page subtitle files that are not Unicode are read in, by its name
  /// (`Windows-1251`), or empty for Auto - Windows-1252, which is what every
  /// install read them as before this was a setting.
  ///
  /// A change reads the files already fetched again, so the one showing
  /// changes at once - see `SideCarSubtitles.encoding`.
  final String subtitleEncoding;

  /// Whether a newly opened video starts with a subtitle showing.
  /// [SubtitleDefault.auto] is what every install did before this setting
  /// existed, so an upgrade changes nothing.
  final SubtitleDefault subtitleDefault;

  /// Empty means leave the source's audio choice unchanged. A recognized
  /// ISO language code prefers a matching track on each newly opened video.
  final String preferredAudioLanguage;

  final String?
  preferredPlayer; // null = internal, 'vlc' / 'mpv' etc. = external

  /// Quality to prefer when on Wi-Fi. Defaults to [kDefaultWifiQuality]
  /// (1080p), not 4K — see that constant for why.
  final QualityPreference wifiQuality;

  /// Quality to prefer when on mobile data. Default: 1080p.
  final QualityPreference mobileQuality;

  /// Controls whether streams below/above the quality preference are hidden.
  /// Default: [QualityFilterMode.any] (sort only, no filtering).
  final QualityFilterMode qualityFilterMode;

  /// The read-ahead size the viewer picked, in megabytes, or null for Auto.
  ///
  /// Auto sizes each open's read-ahead from the video's bitrate, the network
  /// and this device's memory (`bufferPlanFor`, spec 1.2). A size picked here
  /// replaces that for every kind of media: a file, a torrent, and HLS, which
  /// gets it as seconds at its bitrate.
  ///
  /// Stored under `player_buffer_override_mb`. The key before it,
  /// `player_network_buffer_mb`, held a size every install had been nudged
  /// into, so it is never read: everyone starts on Auto.
  final int? bufferOverrideMb;

  /// Maximum volume the player allows, as a percentage (100–200).
  /// mpv can amplify beyond the source level; 100 disables the boost.
  final int maxVolumePercent;

  /// When true, the progress-bar time header shows the remaining time
  /// (e.g. "-1:23:45 / 2:00:00") instead of the elapsed time. Sticky
  /// across sessions because users who prefer one view almost always
  /// want it always.
  final bool showRemainingTime;

  /// Toggles for individual player control-bar buttons. All default to
  /// visible. Options stays available for sources, tracks, and episodes.
  /// The episode toggle controls only the previous/next transport buttons.
  ///
  /// The rotate toggle is back with the rotate button (2026-10-11), on the
  /// `player_show_rotate` key it had before the button went away, so an old
  /// install that hid it keeps it hidden.
  ///
  /// Old installs may still hold `player_readahead` and the five
  /// `player_hdr_*` / `player_tone_map` / `player_inverse_tone_map` keys in the
  /// stored settings; they are never read, so they cost one unread value each
  /// and need no migration.
  final bool showVolume;
  final bool showPip;
  final bool showResize;
  final bool showRotate;
  final bool showPlaybackSpeed;
  final bool showEpisodes;

  // Subtitle Accounts
  final String osUsername;
  final String osPassword;
  final String osApiKey;
  final String subdlEmail;
  final String subdlPassword;
  final String subdlApiKey;
  final String subsourceApiKey;

  const PlayerSettings({
    this.leftGesture = PlayerGesture.brightness,
    this.rightGesture = PlayerGesture.volume,
    this.doubleTapEnabled = true,
    this.swipeSeekEnabled = true,
    this.seekDuration = 10,
    this.defaultResizeMode = 'Fit',
    this.subtitleSize = 22.0,
    this.subtitleColor = 0xFFFFFFFF, // White
    this.subtitleBackgroundColor = 0x00000000, // Transparent
    // White letters on a black box, as YouTube has them.
    this.subtitleBackgroundOpacity = 0.75,
    this.subtitleOutline = SubtitleOutline.none,
    this.subtitleRaise = 0.0,
    this.subtitleBold = false,
    this.subtitleFont = SubtitleFont.standard,
    this.subtitleTextOpacity = 1.0,
    this.subtitleEncoding = '',
    this.subtitleDefault = SubtitleDefault.auto,
    this.preferredAudioLanguage = '',
    this.preferredPlayer,
    this.wifiQuality = kDefaultWifiQuality,
    this.mobileQuality = QualityPreference.q1080,
    this.qualityFilterMode = QualityFilterMode.any,
    this.bufferOverrideMb,
    this.maxVolumePercent = 200,
    this.showRemainingTime = false,
    this.showVolume = true,
    this.showPip = true,
    this.showResize = true,
    this.showRotate = true,
    this.showPlaybackSpeed = true,
    this.showEpisodes = true,
    this.osUsername = '',
    this.osPassword = '',
    this.osApiKey = '',
    this.subdlEmail = '',
    this.subdlPassword = '',
    this.subdlApiKey = '',
    this.subsourceApiKey = '',
  });

  /// Whether a box of [opacity] is to be seen behind the subtitles.
  static bool isBox(double opacity) =>
      (opacity.clamp(0.0, 1.0) * 100).round() > 0;

  /// The outline while nobody has chosen one: none in a box, and a thin one
  /// without it. Bare white letters can't be read on a bright film.
  static SubtitleOutline usualOutline({required double boxOpacity}) =>
      isBox(boxOpacity) ? SubtitleOutline.none : SubtitleOutline.thin;

  PlayerSettings copyWith({
    PlayerGesture? leftGesture,
    PlayerGesture? rightGesture,
    bool? doubleTapEnabled,
    bool? swipeSeekEnabled,
    int? seekDuration,
    String? defaultResizeMode,
    double? subtitleSize,
    int? subtitleColor,
    int? subtitleBackgroundColor,
    double? subtitleBackgroundOpacity,
    SubtitleOutline? subtitleOutline,
    double? subtitleRaise,
    bool? subtitleBold,
    SubtitleFont? subtitleFont,
    double? subtitleTextOpacity,
    String? subtitleEncoding,
    SubtitleDefault? subtitleDefault,
    String? preferredAudioLanguage,
    String? preferredPlayer,
    bool clearPreferredPlayer = false,
    QualityPreference? wifiQuality,
    QualityPreference? mobileQuality,
    QualityFilterMode? qualityFilterMode,
    int? bufferOverrideMb,
    bool clearBufferOverride = false,
    int? maxVolumePercent,
    bool? showRemainingTime,
    bool? showVolume,
    bool? showPip,
    bool? showResize,
    bool? showRotate,
    bool? showPlaybackSpeed,
    bool? showEpisodes,
    String? osUsername,
    String? osPassword,
    String? osApiKey,
    String? subdlEmail,
    String? subdlPassword,
    String? subdlApiKey,
    String? subsourceApiKey,
  }) {
    return PlayerSettings(
      leftGesture: leftGesture ?? this.leftGesture,
      rightGesture: rightGesture ?? this.rightGesture,
      doubleTapEnabled: doubleTapEnabled ?? this.doubleTapEnabled,
      swipeSeekEnabled: swipeSeekEnabled ?? this.swipeSeekEnabled,
      seekDuration: seekDuration ?? this.seekDuration,
      defaultResizeMode: defaultResizeMode ?? this.defaultResizeMode,
      subtitleSize: subtitleSize ?? this.subtitleSize,
      subtitleColor: subtitleColor ?? this.subtitleColor,
      subtitleBackgroundColor:
          subtitleBackgroundColor ?? this.subtitleBackgroundColor,
      subtitleBackgroundOpacity:
          subtitleBackgroundOpacity ?? this.subtitleBackgroundOpacity,
      subtitleOutline: subtitleOutline ?? this.subtitleOutline,
      subtitleRaise: subtitleRaise ?? this.subtitleRaise,
      subtitleBold: subtitleBold ?? this.subtitleBold,
      subtitleFont: subtitleFont ?? this.subtitleFont,
      subtitleTextOpacity: subtitleTextOpacity ?? this.subtitleTextOpacity,
      subtitleEncoding: subtitleEncoding ?? this.subtitleEncoding,
      subtitleDefault: subtitleDefault ?? this.subtitleDefault,
      preferredAudioLanguage:
          preferredAudioLanguage ?? this.preferredAudioLanguage,
      preferredPlayer: clearPreferredPlayer
          ? null
          : (preferredPlayer ?? this.preferredPlayer),
      wifiQuality: wifiQuality ?? this.wifiQuality,
      mobileQuality: mobileQuality ?? this.mobileQuality,
      qualityFilterMode: qualityFilterMode ?? this.qualityFilterMode,
      bufferOverrideMb: clearBufferOverride
          ? null
          : (bufferOverrideMb ?? this.bufferOverrideMb),
      maxVolumePercent: maxVolumePercent ?? this.maxVolumePercent,
      showRemainingTime: showRemainingTime ?? this.showRemainingTime,
      showVolume: showVolume ?? this.showVolume,
      showPip: showPip ?? this.showPip,
      showResize: showResize ?? this.showResize,
      showRotate: showRotate ?? this.showRotate,
      showPlaybackSpeed: showPlaybackSpeed ?? this.showPlaybackSpeed,
      showEpisodes: showEpisodes ?? this.showEpisodes,
      osUsername: osUsername ?? this.osUsername,
      osPassword: osPassword ?? this.osPassword,
      osApiKey: osApiKey ?? this.osApiKey,
      subdlEmail: subdlEmail ?? this.subdlEmail,
      subdlPassword: subdlPassword ?? this.subdlPassword,
      subdlApiKey: subdlApiKey ?? this.subdlApiKey,
      subsourceApiKey: subsourceApiKey ?? this.subsourceApiKey,
    );
  }

  /// Whether OpenSubtitles can answer at all.
  ///
  /// Without a key the provider returns an empty list before it sends a
  /// request, so a stored [osUsername] is not evidence of a working account —
  /// nothing ever logged in with it. The same two candidates the provider
  /// itself weighs, in the same order.
  bool get hasOpenSubtitlesKey =>
      osApiKey.isNotEmpty || OpenSubtitlesProvider.buildTimeApiKey.isNotEmpty;
}

@Riverpod(keepAlive: true)
class PlayerSettingsNotifier extends _$PlayerSettingsNotifier {
  /// Each setting is a typed key of [PrefKeys], under the name and with the
  /// default that v2 gave it. A value of another kind than its key's reads as
  /// the default, and costs no other setting its own.
  Preferences get _preferences => ref.read(preferencesProvider);

  /// Keychain (iOS/macOS) / Keystore (Android) / libsecret / Credentials API,
  /// with the one-shot migration out of the plaintext settings built in.
  ///
  /// The same store the OAuth tokens already use — deliberately not a second
  /// mechanism.
  SecureTokenStorage get _credentials => ref.read(secureTokenStorageProvider);

  /// Resolves without an await so no consumer can observe an unresolved
  /// [PlayerSettings].
  ///
  /// The player is pushed straight from Continue Watching and from both source
  /// sheets, none of which wait for this provider; while `build` was async
  /// those routes built the player from `const PlayerSettings()` and the
  /// viewer's subtitle appearance, resize mode and decode preference were the
  /// factory defaults for the rest of the session. Every value here therefore
  /// comes out of the already-open preferences. The two account passwords are the
  /// exception - they live in the platform secure store, which is a channel
  /// call - so they are folded in by [_loadAccountPasswords] when they arrive.
  ///
  /// It follows the preferences from then on, whoever changes them: a setter
  /// below, the sync, or a backup that is restored.
  @override
  FutureOr<PlayerSettings> build() {
    final Preferences prefs = _preferences;
    final Set<PrefKey<Object?>> keys = {};
    final PlayerSettings settings = _read(<T>(PrefKey<T> key) {
      keys.add(key);
      return prefs.peek(key);
    });
    final changes = prefs
        .changesOf(keys)
        .listen(
          (_) => _update(
            (PlayerSettings current) => _read(prefs.peek).copyWith(
              osPassword: current.osPassword,
              subdlPassword: current.subdlPassword,
            ),
          ),
        );
    ref.onDispose(changes.cancel);
    _loadAccountPasswords();
    return settings;
  }

  /// Every setting as [peek] gives it, without the two passwords.
  PlayerSettings _read(T Function<T>(PrefKey<T> key) peek) {
    // A name this build does not know - written by a newer one, or a
    // corrupted store - reads as the default, as the subtitle default does.
    final String? outline = peek(PrefKeys.playerSubOutline);
    final double boxOpacity = peek(PrefKeys.playerSubBgOpacity);
    final subOutline = SubtitleOutline.values.firstWhere(
      (e) => e.name == outline,
      orElse: () => PlayerSettings.usualOutline(boxOpacity: boxOpacity),
    );
    final String? font = peek(PrefKeys.playerSubFont);
    final subFont = SubtitleFont.values.firstWhere(
      (e) => e.name == font,
      orElse: () => SubtitleFont.standard,
    );
    // Absent (a fresh install, or an upgrade from before this setting) and
    // unrecognised (a value written by a newer build, or a corrupted store)
    // both land on Auto, which is the behaviour every install already had.
    final String? startsWith = peek(PrefKeys.playerSubtitleDefault);
    final subtitleDefault = SubtitleDefault.values.firstWhere(
      (e) => e.name == startsWith,
      orElse: () => SubtitleDefault.auto,
    );

    return PlayerSettings(
      leftGesture: _parse(peek(PrefKeys.playerGestureLeft)),
      rightGesture: _parse(peek(PrefKeys.playerGestureRight)),
      doubleTapEnabled: peek(PrefKeys.playerDoubleTap),
      swipeSeekEnabled: peek(PrefKeys.playerSwipeSeek),
      seekDuration: peek(PrefKeys.playerSeekDuration),
      defaultResizeMode: peek(PrefKeys.playerDefaultResize),
      subtitleSize: peek(PrefKeys.playerSubSize),
      subtitleColor: peek(PrefKeys.playerSubColor),
      subtitleBackgroundColor: peek(PrefKeys.playerSubBg),
      subtitleBackgroundOpacity: boxOpacity,
      subtitleOutline: subOutline,
      subtitleRaise: peek(PrefKeys.playerSubRaise),
      subtitleBold: peek(PrefKeys.playerSubBold),
      subtitleFont: subFont,
      subtitleTextOpacity: peek(PrefKeys.playerSubTextOpacity),
      subtitleEncoding: _knownEncoding(peek(PrefKeys.playerSubEncoding)),
      subtitleDefault: subtitleDefault,
      preferredAudioLanguage:
          languageCodeOf(peek(PrefKeys.playerAudioLanguage)) ?? '',
      preferredPlayer: peek(PrefKeys.playerPreferred),
      wifiQuality: _parseQuality(
        peek(PrefKeys.playerWifiQuality),
        kDefaultWifiQuality,
      ),
      mobileQuality: _parseQuality(
        peek(PrefKeys.playerMobileQuality),
        QualityPreference.q1080,
      ),
      qualityFilterMode: _parseFilterMode(
        peek(PrefKeys.playerQualityFilterMode),
      ),
      // Null when nothing is stored, which is what Auto is stored as. The old
      // key, player_network_buffer_mb, is never read.
      bufferOverrideMb: peek(PrefKeys.playerBufferOverrideMb),
      maxVolumePercent: peek(PrefKeys.playerMaxVolume),
      showRemainingTime: peek(PrefKeys.playerShowRemaining),
      showVolume: peek(PrefKeys.playerShowVolume),
      showPip: peek(PrefKeys.playerShowPip),
      showResize: peek(PrefKeys.playerShowResize),
      showRotate: peek(PrefKeys.playerShowRotate),
      showPlaybackSpeed: peek(PrefKeys.playerShowPlaybackSpeed),
      showEpisodes: peek(PrefKeys.playerShowEpisodes),
      osUsername: peek(PrefKeys.playerOsUser) ?? '',
      osApiKey: peek(PrefKeys.playerOsKey) ?? '',
      subdlEmail: peek(PrefKeys.playerSubdlEmail) ?? '',
      subdlApiKey: peek(PrefKeys.playerSubdlKey) ?? '',
      subsourceApiKey: peek(PrefKeys.playerSsKey) ?? '',
    );
  }

  /// Folds the two subtitle account passwords in once the platform secure
  /// store answers.
  ///
  /// Reusable account passwords, not tokens, so they never touch the
  /// preferences. [SecureTokenStorage.read] migrates a value an older build
  /// left there on first read and deletes the plaintext copy, so nothing is
  /// lost on upgrade. See [kOsPasswordKey].
  ///
  /// A sign-in that lands while the store is being read wins: it is the newer
  /// of the two, and it has already been written back.
  ///
  /// Nothing awaits this, so a store that cannot be read has to end here: an
  /// escaping error would be an unhandled one, and the rest of the settings
  /// have already been returned. The two rows then read as signed out, which
  /// is what an unreadable credential store means.
  Future<void> _loadAccountPasswords() async {
    final String osPass;
    final String dlPass;
    try {
      osPass = await _credentials.read(kOsPasswordKey) ?? '';
      dlPass = await _credentials.read(kSubDlPasswordKey) ?? '';
    } catch (_) {
      return;
    }
    if (osPass.isEmpty && dlPass.isEmpty) return;
    _update(
      (PlayerSettings current) => current.copyWith(
        osPassword: current.osPassword.isEmpty ? osPass : null,
        subdlPassword: current.subdlPassword.isEmpty ? dlPass : null,
      ),
    );
  }

  /// Looks for OpenSubtitles' password once more, as the person presses its row:
  /// a key ring that was locked while the settings were read may be open by now.
  Future<void> findOpenSubtitlesPassword() async {
    _credentials.askAgain();
    final String pass = await _credentials.read(kOsPasswordKey) ?? '';
    _update(
      (PlayerSettings current) => current.osPassword.isEmpty
          ? current.copyWith(osPassword: pass)
          : current,
    );
  }

  /// Applies [change] to the settings already in hand, or does nothing.
  ///
  /// It is for what the store tells of and for the two passwords: a setter below
  /// only stores its value. Nobody waits for either, so a state without a value,
  /// which a failed `build` leaves, must not throw here.
  void _update(PlayerSettings Function(PlayerSettings) change) {
    if (!ref.mounted) return;
    final PlayerSettings? current = state.value;
    if (current == null) return;
    state = AsyncData(change(current));
  }

  Future<void> setLeftGesture(PlayerGesture g) async {
    await _preferences.set(PrefKeys.playerGestureLeft, g.name);
  }

  Future<void> setRightGesture(PlayerGesture g) async {
    await _preferences.set(PrefKeys.playerGestureRight, g.name);
  }

  Future<void> setDoubleTapEnabled(bool val) async {
    await _preferences.set(PrefKeys.playerDoubleTap, val);
  }

  Future<void> setSwipeSeekEnabled(bool val) async {
    await _preferences.set(PrefKeys.playerSwipeSeek, val);
  }

  Future<void> setSeekDuration(int seconds) async {
    await _preferences.set(PrefKeys.playerSeekDuration, seconds);
  }

  Future<void> setDefaultResizeMode(String mode) async {
    await _preferences.set(PrefKeys.playerDefaultResize, mode);
  }

  /// Whether the next video the player opens starts with a subtitle showing.
  ///
  /// Takes effect on the next media the player opens, not on the one already
  /// on screen: the rule is applied while media is being handed to the engine.
  Future<void> setSubtitleDefault(SubtitleDefault value) async {
    await _preferences.set(PrefKeys.playerSubtitleDefault, value.name);
  }

  /// Applies to the next opened media, not the track already playing.
  /// Invalid codes are treated as Automatic instead of storing a selection
  /// that can never match any language the UI offers.
  Future<void> setPreferredAudioLanguage(String language) async {
    final normalized = languageCodeOf(language) ?? '';
    await _preferences.set(PrefKeys.playerAudioLanguage, normalized);
  }

  /// Picks a read-ahead size, or Auto with null.
  Future<void> setBufferOverrideMb(int? megabytes) async {
    if (megabytes == null) {
      await _preferences.set(PrefKeys.playerBufferOverrideMb, null);
      return;
    }
    // The ends of [kNetworkBufferChoicesMb]. Clamped rather than validated so
    // a value from an older build - or a newer one - lands inside the range
    // this build actually offers.
    final clamped = megabytes.clamp(
      kNetworkBufferChoicesMb.first,
      kNetworkBufferChoicesMb.last,
    );
    await _preferences.set(PrefKeys.playerBufferOverrideMb, clamped);
  }

  Future<void> setMaxVolumePercent(int percent) async {
    final clamped = percent.clamp(100, 200);
    await _preferences.set(PrefKeys.playerMaxVolume, clamped);
  }

  Future<void> setShowVolume(bool val) async {
    await _preferences.set(PrefKeys.playerShowVolume, val);
  }

  Future<void> setShowPip(bool val) async {
    await _preferences.set(PrefKeys.playerShowPip, val);
  }

  Future<void> setShowResize(bool val) async {
    await _preferences.set(PrefKeys.playerShowResize, val);
  }

  Future<void> setShowRotate(bool val) async {
    await _preferences.set(PrefKeys.playerShowRotate, val);
  }

  Future<void> setShowPlaybackSpeed(bool val) async {
    await _preferences.set(PrefKeys.playerShowPlaybackSpeed, val);
  }

  Future<void> setShowEpisodes(bool val) async {
    await _preferences.set(PrefKeys.playerShowEpisodes, val);
  }

  Future<void> setSubtitleSettings(
    double size,
    int color,
    int bg, [
    double? opacity,
  ]) async {
    await _preferences.set(PrefKeys.playerSubSize, size);
    await _preferences.set(PrefKeys.playerSubColor, color);
    await _preferences.set(PrefKeys.playerSubBg, bg);
    if (opacity != null) {
      await _preferences.set(PrefKeys.playerSubBgOpacity, opacity);
    }
  }

  /// Saves only the size, without rewriting the viewer's colour and
  /// background choices: the player's Subtitle style page steps it on its own.
  Future<void> setSubtitleSize(double size) async {
    final value = size.round().clamp(10, 80).toDouble();
    await _preferences.set(PrefKeys.playerSubSize, value);
  }

  /// Saves only the text colour, as [setSubtitleSize] saves only the size.
  Future<void> setSubtitleColor(int color) async {
    await _preferences.set(PrefKeys.playerSubColor, color);
  }

  /// The box behind the text: its colour and its opacity together, because
  /// neither means anything alone - zero opacity is no box, whatever the
  /// colour says.
  Future<void> setSubtitleBackground(int color, double opacity) async {
    await _preferences.set(PrefKeys.playerSubBg, color);
    await _preferences.set(PrefKeys.playerSubBgOpacity, opacity);
  }

  Future<void> setSubtitleOutline(SubtitleOutline outline) async {
    await _preferences.set(PrefKeys.playerSubOutline, outline.name);
  }

  /// Held to [kSubtitleRaises]' range, so a lift from an older or newer build
  /// lands inside what this one offers.
  Future<void> setSubtitleRaise(double raise) async {
    final value = raise
        .clamp(kSubtitleRaises.first, kSubtitleRaises.last)
        .toDouble();
    await _preferences.set(PrefKeys.playerSubRaise, value);
  }

  Future<void> setSubtitleBold(bool bold) async {
    await _preferences.set(PrefKeys.playerSubBold, bold);
  }

  Future<void> setSubtitleFont(SubtitleFont font) async {
    await _preferences.set(PrefKeys.playerSubFont, font.name);
  }

  /// Held to [kSubtitleTextOpacities]' range: a quarter at the least.
  Future<void> setSubtitleTextOpacity(double opacity) async {
    final value = opacity
        .clamp(kSubtitleTextOpacities.last, kSubtitleTextOpacities.first)
        .toDouble();
    await _preferences.set(PrefKeys.playerSubTextOpacity, value);
  }

  /// A code page this build has no table for is stored as Auto: SkyStream's own
  /// reader couldn't follow it.
  Future<void> setSubtitleEncoding(String encoding) async {
    final value = _knownEncoding(encoding);
    await _preferences.set(PrefKeys.playerSubEncoding, value);
  }

  Future<void> setPreferredPlayer(String? playerId) async {
    await _preferences.set(PrefKeys.playerPreferred, playerId);
  }

  Future<void> setSubtitleBackgroundOpacity(double val) async {
    await _preferences.set(PrefKeys.playerSubBgOpacity, val);
  }

  /// Every subtitle appearance setting back to what a fresh install has, and
  /// nothing else.
  Future<void> resetSubtitleSettings() async {
    const PlayerSettings fresh = PlayerSettings();
    await _preferences.set(PrefKeys.playerSubSize, fresh.subtitleSize);
    await _preferences.set(PrefKeys.playerSubColor, fresh.subtitleColor);
    await _preferences.set(PrefKeys.playerSubBg, fresh.subtitleBackgroundColor);
    await _preferences.set(
      PrefKeys.playerSubBgOpacity,
      fresh.subtitleBackgroundOpacity,
    );
    // Nobody has chosen one then, so that whoever takes the box away gets a line.
    await _preferences.set(PrefKeys.playerSubOutline, null);
    await _preferences.set(PrefKeys.playerSubRaise, fresh.subtitleRaise);
    await _preferences.set(PrefKeys.playerSubBold, fresh.subtitleBold);
    await _preferences.set(PrefKeys.playerSubFont, fresh.subtitleFont.name);
    await _preferences.set(
      PrefKeys.playerSubTextOpacity,
      fresh.subtitleTextOpacity,
    );
    await _preferences.set(PrefKeys.playerSubEncoding, fresh.subtitleEncoding);
  }

  Future<void> setWifiQuality(QualityPreference q) async {
    await _preferences.set(PrefKeys.playerWifiQuality, q.name);
  }

  Future<void> setMobileQuality(QualityPreference q) async {
    await _preferences.set(PrefKeys.playerMobileQuality, q.name);
  }

  Future<void> setQualityFilterMode(QualityFilterMode mode) async {
    await _preferences.set(PrefKeys.playerQualityFilterMode, mode.name);
  }

  Future<void> setShowRemainingTime(bool val) async {
    await _preferences.set(PrefKeys.playerShowRemaining, val);
  }

  /// Keeps what OpenSubtitles is signed in to with. An empty [pass] leaves no
  /// password behind, rather than an empty one.
  Future<void> setOpenSubtitlesCredentials(
    String user,
    String pass, [
    String? key,
  ]) async {
    // Not for the person's own key alone, which lies in the settings.
    final String before = _preferences.peek(PrefKeys.playerOsUser) ?? '';
    if (pass.isNotEmpty || before.isNotEmpty) _credentials.askAgain();
    await _preferences.set(PrefKeys.playerOsUser, user);
    // Secure store, and [SecureTokenStorage.write] clears any legacy plaintext
    // copy as it goes.
    if (pass.isEmpty) {
      await _credentials.delete(kOsPasswordKey);
      LastRestore.noteSignOut(kOsPasswordKey);
    } else {
      await _credentials.write(kOsPasswordKey, pass);
      LastRestore.noteSignIn(kOsPasswordKey);
    }
    if (key != null) {
      await _preferences.set(PrefKeys.playerOsKey, key);
    }
    _update((PlayerSettings current) => current.copyWith(osPassword: pass));
  }

  Future<void> setSubDlAuth({
    required String apiKey,
    String? email,
    String? pass,
  }) async {
    await _preferences.set(PrefKeys.playerSubdlKey, apiKey);
    if (email != null) {
      await _preferences.set(PrefKeys.playerSubdlEmail, email);
    }
    if (pass != null) {
      await _credentials.write(kSubDlPasswordKey, pass);
      LastRestore.noteSignIn(kSubDlPasswordKey);
      _update(
        (PlayerSettings current) => current.copyWith(subdlPassword: pass),
      );
    }
  }

  /// Keeps SubDL's [key], which is all that a search needs. The e-mail address
  /// and the password that v2 kept beside it go.
  Future<void> setSubDlApiKey(String key) async {
    await _preferences.set(PrefKeys.playerSubdlKey, key);
    await _preferences.set(PrefKeys.playerSubdlEmail, '');
    await _credentials.delete(kSubDlPasswordKey);
    key.isEmpty
        ? LastRestore.noteSignOut(kSubDlPasswordKey)
        : LastRestore.noteSignIn(kSubDlPasswordKey);
    _update((PlayerSettings current) => current.copyWith(subdlPassword: ''));
  }

  Future<void> setSubSourceApiKey(String key) async {
    await _preferences.set(PrefKeys.playerSsKey, key);
  }

  /// Removes the two subtitle account passwords from the platform secure
  /// store.
  ///
  /// "Reset Data" empties the settings, which takes the usernames with it and
  /// leaves both rows reading "Not logged in" while the passwords are still on
  /// the device. Named keys only: the OAuth tokens share this store, and a
  /// reset that keeps extensions keeps those sessions too.
  Future<void> clearCredentials() async {
    await _credentials.delete(kOsPasswordKey);
    await _credentials.delete(kSubDlPasswordKey);
    _update(
      (PlayerSettings current) =>
          current.copyWith(osPassword: '', subdlPassword: ''),
    );
  }

  PlayerGesture _parse(String s) {
    return PlayerGesture.values.firstWhere(
      (e) => e.name == s,
      orElse: () => PlayerGesture.none,
    );
  }

  QualityPreference _parseQuality(String? s, QualityPreference fallback) {
    if (s == null) return fallback;
    return QualityPreference.values.firstWhere(
      (e) => e.name == s,
      orElse: () => fallback,
    );
  }

  /// [encoding] when this build can read files in it, else Auto.
  static String _knownEncoding(String? encoding) =>
      subtitleCodePages.containsKey(encoding) ? encoding! : '';

  QualityFilterMode _parseFilterMode(String? s) {
    if (s == null) return QualityFilterMode.any;
    return QualityFilterMode.values.firstWhere(
      (e) => e.name == s,
      orElse: () => QualityFilterMode.any,
    );
  }
}
