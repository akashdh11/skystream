import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../profiles/profile.dart';
import '../profiles/profile_names.dart';

/// A store for secrets: OAuth tokens, API keys and account passwords.
///
/// It keeps text under a key. In the app the platform's secure storage backs
/// it; a test can back it with anything.
abstract interface class SecureStore {
  /// The value stored under [key], or null when there is none.
  Future<String?> read(String key);

  /// Stores [value] under [key], replacing what was there.
  Future<void> write(String key, String value);

  /// Removes [key] and its value. Nothing happens when there is no such key.
  Future<void> delete(String key);
}

/// Whether a secure store threw away what it held. A store has it beside
/// [SecureStore] where its platform can say so.
abstract interface class SecureStoreLosses {
  /// Whether entries that an earlier version of the app wrote can't be read any
  /// more. It is to be asked before anything else is asked of the store, and
  /// once: the platform may forget it with the answer, so whoever asks keeps it.
  Future<bool> haveEntriesBeenLost();
}

/// The platform's secure storage (Keychain on iOS and macOS, Keystore on
/// Android, the Credentials API on Windows, libsecret on Linux), built exactly
/// as v2 built its own.
///
/// v2 built its secure storage as
/// `const FlutterSecureStorage(aOptions: AndroidOptions())`: in
/// `SecureTokenStorage`, which kept every token and password, and in
/// `StorageService`, which deleted them on a reset. The native side finds an
/// entry by its key and by the options of the call, so this store starts from
/// the same construction. An option changed on any platform can address other
/// entries than v2's, so tokens and passwords stored under v2's options could
/// read as missing. Hand it another storage only in a test.
///
/// Every call goes straight to the storage, and its errors come straight back:
/// a missing keyring, as on Linux without libsecret, or any other failure
/// reaches the caller as the plugin threw it. This class does not retry, fall
/// back or swallow. What a failure means is for the caller to decide: the v2
/// importer decides it for the import, and `AppSecrets` for everything else.
class FlutterSecureStore implements SecureStore, SecureStoreLosses {
  /// A store over [storage], which is v2's construction unless a test gives
  /// another.
  FlutterSecureStore([
    FlutterSecureStorage storage = const FlutterSecureStorage(
      aOptions: AndroidOptions(),
    ),
  ]) : _storage = storage;

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);

  /// Only Android's plugin knows; on the others it is no.
  @override
  Future<bool> haveEntriesBeenLost() async =>
      (await _storage.checkUpgradeStatus()).hasDataLoss;
}

/// Whether [error] says that this app gets no place in the keychain of a Mac, an
/// iPhone or an iPad, whatever anybody does: Apple gives one only to an app with its
/// paid signature, and a tool that sideloads one may sign it without
/// (`errSecMissingEntitlement`). A keychain that is locked answers something else.
bool isShutOut(Object error) =>
    error is PlatformException &&
    error.details == -34018 &&
    (defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// The names in the secure store: the 14 that v2 kept there ([v2]), named as v2
/// named them, and v3's own.
///
/// The Keychain and Keystore entries are found by these strings, so none of
/// them can change. [all] lists every one, as the first profile has them. Another
/// profile has those of [personal] under names of its own ([ofProfile]).
abstract final class SecureKeys {
  /// Trakt's OAuth access token.
  static const String traktAccessToken = 'trakt_access_token';

  /// Trakt's OAuth refresh token.
  static const String traktRefreshToken = 'trakt_refresh_token';

  /// When Trakt's access token expires: milliseconds since the epoch, as text.
  static const String traktTokenExpiresAt = 'trakt_token_expires_at';

  /// Simkl's OAuth access token.
  static const String simklAccessToken = 'simkl_access_token';

  /// Simkl's OAuth refresh token.
  static const String simklRefreshToken = 'simkl_refresh_token';

  /// When Simkl's access token expires: milliseconds since the epoch, as text.
  static const String simklTokenExpiresAt = 'simkl_token_expires_at';

  /// MyAnimeList's OAuth access token.
  static const String malAccessToken = 'mal_access_token';

  /// MyAnimeList's OAuth refresh token.
  static const String malRefreshToken = 'mal_refresh_token';

  /// AniList's OAuth access token.
  static const String anilistAccessToken = 'anilist_access_token';

  /// The id of the debrid provider the user chose.
  static const String debridProvider = 'debrid_provider';

  /// The user's API key at the debrid provider.
  static const String debridApiKey = 'debrid_api_key';

  /// The account name the debrid provider reported for the API key.
  static const String debridUsername = 'debrid_username';

  /// The password of the user's OpenSubtitles account.
  static const String playerOsPass = 'player_os_pass';

  /// The password of the user's SubDL account.
  static const String playerSubdlPass = 'player_subdl_pass';

  /// The key that the passwords among Nuvio scrapers' settings are encrypted
  /// with (6G-R1). It is v3's own, so the v2 importer never looks for it.
  static const String extensionValuesKey = 'extension_values_key';

  /// The phones that may steer this device, or the devices that this phone may
  /// steer, each with the key of its pairing. It is v3's own.
  static const String remotePairings = 'remote_pairings';

  /// What a person's devices share, and nobody else has: who reads it reads all
  /// that they sync (`SyncSpace.toSecret`). It goes into no backup.
  static const String syncSecret = 'sync_secret';

  /// A person's session at TMDB, for their watchlist and their ratings there. It is
  /// v3's own.
  static const String tmdbSession = 'tmdb_session';

  /// The 14 that v2 kept: what the importer looks for.
  static const Set<String> v2 = {
    traktAccessToken,
    traktRefreshToken,
    traktTokenExpiresAt,
    simklAccessToken,
    simklRefreshToken,
    simklTokenExpiresAt,
    malAccessToken,
    malRefreshToken,
    anilistAccessToken,
    debridProvider,
    debridApiKey,
    debridUsername,
    playerOsPass,
    playerSubdlPass,
  };

  /// Every one of them.
  static const Set<String> all = {
    ...v2,
    extensionValuesKey,
    remotePairings,
    syncSecret,
    tmdbSession,
  };

  /// Those that are a person's own: the sign-ins at the trackers and at TMDB.
  static const Set<String> personal = {
    traktAccessToken,
    traktRefreshToken,
    traktTokenExpiresAt,
    simklAccessToken,
    simklRefreshToken,
    simklTokenExpiresAt,
    malAccessToken,
    malRefreshToken,
    anilistAccessToken,
    tmdbSession,
  };

  /// The names of [personal] that the profile [id] has.
  static Set<String> ofProfile(String id) => {
    for (final name in personal) ProfileNames.own(id, name),
  };

  /// Whether [name] is one of [all] or of a profile's own.
  static bool isOne(String name) {
    if (all.contains(name)) return true;
    final own = ProfileNames.read(name);
    return own.profile != Profile.firstId && personal.contains(own.name);
  }

  /// Those that lie in a plain copy only where the keychain shuts the app out
  /// ([isShutOut]). Every other refusal fails the write: whoever reads the key of a
  /// person's sync can change what is on all their devices.
  static const Set<String> copiedOnlyShutOut = {syncSecret};
}
