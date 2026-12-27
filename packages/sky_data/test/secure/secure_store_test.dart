import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';

/// v2's secure storage, built the way `SecureTokenStorage` and `StorageService`
/// build theirs.
const _v2Storage = FlutterSecureStorage(aOptions: AndroidOptions());

/// The platforms the plugin has an options map for, and the app runs on.
const _platforms = [
  TargetPlatform.android,
  TargetPlatform.iOS,
  TargetPlatform.macOS,
  TargetPlatform.windows,
  TargetPlatform.linux,
];

/// A storage whose options differ from v2's, for each platform where an option
/// can differ. Linux has none: `LinuxOptions` has no fields.
const _otherStorages = <(TargetPlatform, FlutterSecureStorage)>[
  (
    TargetPlatform.android,
    FlutterSecureStorage(aOptions: AndroidOptions(resetOnError: false)),
  ),
  (
    TargetPlatform.iOS,
    FlutterSecureStorage(
      iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
    ),
  ),
  (
    TargetPlatform.macOS,
    FlutterSecureStorage(
      mOptions: MacOsOptions(accessibility: KeychainAccessibility.first_unlock),
    ),
  ),
  (
    TargetPlatform.windows,
    FlutterSecureStorage(
      wOptions: WindowsOptions(useBackwardCompatibility: true),
    ),
  ),
];

/// An in-memory platform that keeps the options map of every call it gets, and
/// can be made to fail every call.
class _FakePlatform extends FlutterSecureStoragePlatform {
  _FakePlatform({this.failure});

  /// What every call fails with, or null when none does.
  final Object? failure;

  /// Whether it says that it lost entries, or null when it knows nothing of it,
  /// as every platform but Android's.
  bool? hasLost;

  @override
  Future<SecureStorageUpgradeStatus> checkUpgradeStatus({
    required Map<String, String> options,
  }) => switch (hasLost) {
    null => super.checkUpgradeStatus(options: options),
    final lost => _call(
      options,
      () => SecureStorageUpgradeStatus(
        state: lost
            ? SecureStorageUpgradeState.legacyDataUnreadable
            : SecureStorageUpgradeState.ok,
      ),
    ),
  };

  /// What the platform stores.
  final Map<String, String> data = {};

  /// The options map of every call, in order: what the native side receives.
  final List<Map<String, String>> seenOptions = [];

  Future<T> _call<T>(Map<String, String> options, T Function() run) async {
    seenOptions.add(options);
    final error = failure;
    if (error != null) throw error;
    return run();
  }

  @override
  Future<String?> read({
    required String key,
    required Map<String, String> options,
  }) => _call(options, () => data[key]);

  @override
  Future<void> write({
    required String key,
    required String value,
    required Map<String, String> options,
  }) => _call(options, () => data[key] = value);

  @override
  Future<void> delete({
    required String key,
    required Map<String, String> options,
  }) => _call(options, () => data.remove(key));

  @override
  Future<bool> containsKey({
    required String key,
    required Map<String, String> options,
  }) => _call(options, () => data.containsKey(key));

  @override
  Future<Map<String, String>> readAll({required Map<String, String> options}) =>
      _call(options, () => Map.of(data));

  @override
  Future<void> deleteAll({required Map<String, String> options}) =>
      _call(options, data.clear);
}

/// Makes the rest of the test run on [platform], over a new [_FakePlatform].
_FakePlatform _runOn(TargetPlatform platform) {
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  final fake = _FakePlatform();
  FlutterSecureStoragePlatform.instance = fake;
  return fake;
}

void main() {
  // A test that installs a platform must not leave it for the next one.
  final pluginPlatform = FlutterSecureStoragePlatform.instance;
  tearDown(() => FlutterSecureStoragePlatform.instance = pluginPlatform);

  group('FlutterSecureStore', () {
    // The native side finds an entry by the key and by these options, so the
    // options are what keeps v2's Keychain and Keystore entries readable. Each
    // platform has its own map, and a change to any of them signs the user out
    // there, so every platform is compared, and every operation.
    for (final platform in _platforms) {
      test('uses exactly the options v2 used on ${platform.name}', () async {
        final fake = _runOn(platform);

        await _v2Storage.read(key: 'k');
        await _v2Storage.write(key: 'k', value: 'v');
        await _v2Storage.delete(key: 'k');
        final store = FlutterSecureStore();
        await store.read('k');
        await store.write('k', 'v');
        await store.delete('k');

        // On Linux every map is empty, because the plugin has no Linux options
        // to differ on. The case stays for a plugin that adds some.
        expect(fake.seenOptions, hasLength(6));
        expect(
          fake.seenOptions.sublist(3),
          fake.seenOptions.sublist(0, 3),
          reason: 'the options of read, write and delete, in that order',
        );
      });
    }

    // The comparison above can only fail if the options it records can differ.
    group('given a storage with other options', () {
      for (final (platform, other) in _otherStorages) {
        test('uses them on ${platform.name}', () async {
          final fake = _runOn(platform);

          await FlutterSecureStore().read('k');
          await FlutterSecureStore(other).read('k');

          expect(fake.seenOptions, hasLength(2));
          expect(fake.seenOptions[1], isNot(fake.seenOptions[0]));
        });
      }
    });

    test('read, write and delete pass through', () async {
      FlutterSecureStorage.setMockInitialValues({
        'trakt_access_token': 't',
        'mal_refresh_token': 'r',
      });
      final SecureStore store = FlutterSecureStore();

      // What v2 stored reads as it is.
      expect(await store.read('trakt_access_token'), 't');
      expect(await store.read('mal_access_token'), isNull);

      // What it writes lands under the key it was given, where v2 reads it.
      await store.write('mal_access_token', 'm');
      expect(await store.read('mal_access_token'), 'm');
      expect(await _v2Storage.read(key: 'mal_access_token'), 'm');

      // A delete takes only the key it names.
      await store.delete('trakt_access_token');
      expect(await store.read('trakt_access_token'), isNull);
      expect(await store.read('mal_refresh_token'), 'r');
    });

    test('says whether the platform lost entries, asked with the options of '
        'every other call', () async {
      final fake = _runOn(TargetPlatform.android);
      final store = FlutterSecureStore();

      expect(await store.haveEntriesBeenLost(), isFalse, reason: 'unknown');
      fake.hasLost = false;
      expect(await store.haveEntriesBeenLost(), isFalse);
      fake.hasLost = true;
      expect(await store.haveEntriesBeenLost(), isTrue);

      await store.read('k');
      expect(fake.seenOptions.first, fake.seenOptions.last);
    });

    test('a failure of the platform reaches the caller as it is', () async {
      final failure = PlatformException(
        code: 'unavailable',
        message: 'no keyring',
      );
      FlutterSecureStoragePlatform.instance = _FakePlatform(failure: failure);
      final store = FlutterSecureStore();

      await expectLater(store.read('k'), throwsA(same(failure)));
      await expectLater(store.write('k', 'v'), throwsA(same(failure)));
      await expectLater(store.delete('k'), throwsA(same(failure)));
    });
  });

  group('SecureKeys', () {
    // v2's strings, each beside the constant that should carry it.
    const keys = <(String v2, String constant)>[
      ('trakt_access_token', SecureKeys.traktAccessToken),
      ('trakt_refresh_token', SecureKeys.traktRefreshToken),
      ('trakt_token_expires_at', SecureKeys.traktTokenExpiresAt),
      ('simkl_access_token', SecureKeys.simklAccessToken),
      ('simkl_refresh_token', SecureKeys.simklRefreshToken),
      ('simkl_token_expires_at', SecureKeys.simklTokenExpiresAt),
      ('mal_access_token', SecureKeys.malAccessToken),
      ('mal_refresh_token', SecureKeys.malRefreshToken),
      ('anilist_access_token', SecureKeys.anilistAccessToken),
      ('debrid_provider', SecureKeys.debridProvider),
      ('debrid_api_key', SecureKeys.debridApiKey),
      ('debrid_username', SecureKeys.debridUsername),
      ('player_os_pass', SecureKeys.playerOsPass),
      ('player_subdl_pass', SecureKeys.playerSubdlPass),
    ];

    test('lists the 14 v2 keys', () {
      expect(keys, hasLength(14));
      expect(SecureKeys.v2, {for (final (v2, _) in keys) v2});
      // And v3's own, which an entry of theirs is found by from now on.
      expect(SecureKeys.all.difference(SecureKeys.v2), {
        'extension_values_key',
        'remote_pairings',
        'sync_secret',
        'tmdb_session',
      });
      expect(SecureKeys.extensionValuesKey, 'extension_values_key');
      expect(SecureKeys.remotePairings, 'remote_pairings');
      expect(SecureKeys.all.containsAll(SecureKeys.v2), isTrue);
    });

    test('names each key as v2 did', () {
      for (final (v2, constant) in keys) {
        expect(constant, v2);
      }
    });

    test('all is a set nothing can change', () {
      expect(() => SecureKeys.all.add('x'), throwsUnsupportedError);
      expect(
        () => SecureKeys.all.remove('trakt_access_token'),
        throwsUnsupportedError,
      );
    });
  });
}
