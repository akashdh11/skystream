/// What `lib/app` hands to Settings' accounts: who asks the subtitle services,
/// and whether a sign-in lies unprotected, which the page says on a desktop. The
/// page of the sync says the same of the sync's key.
library;

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass;
import 'package:sky_data/sky_data.dart' show SecureKeys, SecureStore;
import 'package:skystream/app/settings/account_providers.dart';
import 'package:skystream/app/settings/app_settings.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/common/sync/sync.dart' show syncOfferedProvider;
import 'package:skystream/features/player/data/subtitle_service_checks.dart';
import 'package:skystream/features/settings/settings.dart'
    show playerSettingsProvider;
import 'package:skystream/features/sync/sync.dart'
    show syncKeyInTheOpenProvider;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/settings_tree_check.dart';
import '../support/test_preferences.dart';

/// A device's protected storage, which may refuse to work.
final class _Storage implements SecureStore {
  bool refuses = true;
  Object refusal = PlatformException(code: 'Libsecret error');

  /// How long each answer takes.
  Duration takes = Duration.zero;
  final Map<String, String> _values = {};

  Future<T> _asked<T>(T Function() then) async {
    if (takes > Duration.zero) await Future<void>.delayed(takes);
    if (refuses) throw refusal;
    return then();
  }

  @override
  Future<String?> read(String key) => _asked(() => _values[key]);

  @override
  Future<void> write(String key, String value) =>
      _asked(() => _values[key] = value);

  @override
  Future<void> delete(String key) => _asked(() => _values.remove(key));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Storage storage;
  late ProviderContainer container;
  late List<Override> overrides;

  setUp(() async {
    storage = _Storage();
    overrides = [
      preferencesProvider.overrideWithValue(await testPreferences()),
      platformSecureStoreProvider.overrideWithValue(storage),
    ];
    container = ProviderContainer.test(overrides: overrides);
  });

  /// What the page of accounts says over its rows on each kind of device.
  Map<DeviceClass, String?> notices() => {
    for (final (device, platform) in [
      (DeviceClass.phone, TargetPlatform.android),
      (DeviceClass.tv, TargetPlatform.android),
      (DeviceClass.desktop, TargetPlatform.linux),
    ])
      device: appSettings.find(SettingsPlace.tryParse('accounts')!)!.notice!(
        AppLocalizationsEn(),
        ContainerSettingsScope(container, device: device, platform: platform),
      ),
  };

  test('a password that the protected storage refuses is said to lie in the '
      'open, on a desktop alone, until the storage takes it', () async {
    container.listen(secretsUnprotectedProvider, (_, _) {});
    expect(notices().values, everyElement(isNull));

    final settings = container.read(playerSettingsProvider.notifier);
    await settings.setOpenSubtitlesCredentials('fixture-name', 'fixture-word');
    await pumpEventQueue();
    expect(notices(), {
      DeviceClass.phone: null,
      DeviceClass.tv: null,
      DeviceClass.desktop: startsWith("This computer's protected storage"),
    });

    storage.refuses = false;
    await settings.setOpenSubtitlesCredentials('fixture-name', 'fixture-new');
    await pumpEventQueue();
    expect(notices().values, everyElement(isNull));
  });

  // A tracker's sign-in changes before its token is on the device, and none of the
  // app's settings changes with it.
  test(
    'it follows a tracker in and out, whatever time the storage takes',
    () async {
      storage.takes = const Duration(milliseconds: 20);
      final said = <bool>[];
      container.listen(
        secretsUnprotectedProvider,
        (_, now) => said.add(now),
        fireImmediately: true,
      );
      final secrets = container.read(secureStoreProvider);
      await secrets.write(SecureKeys.traktAccessToken, 'fixture');
      await pumpEventQueue();
      expect(said, [false, true]);
      expect(notices()[DeviceClass.desktop], isNotNull);

      await secrets.delete(SecureKeys.traktAccessToken);
      await pumpEventQueue();
      expect(said, [false, true, false]);
      expect(notices()[DeviceClass.desktop], isNull);
    },
  );

  group("the key of the sync, on the sync's page:", () {
    /// Goes over to [platform], with a server to sync over or without.
    void runsOn(TargetPlatform platform, {bool isOffered = true}) {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      container = ProviderContainer.test(
        overrides: [
          ...overrides,
          syncOfferedProvider.overrideWithValue(isOffered),
        ],
      );
    }

    String? notice() =>
        appSettings.find(SettingsPlace.tryParse('backup')!)!.notice!(
          AppLocalizationsEn(),
          ContainerSettingsScope(
            container,
            device: DeviceClass.phone,
            platform: TargetPlatform.iOS,
          ),
        );
    Future<void> keep() => container
        .read(secureStoreProvider)
        .write(SecureKeys.syncSecret, 'fixture');
    final said = startsWith(
      "This device's protected storage doesn't take SkyStream's key",
    );
    final shutOut = PlatformException(
      code: 'Unexpected security result code',
      details: -34018,
    );

    test('a Mac says where it goes before anybody turns the sync on, and '
        'nothing without a server', () {
      runsOn(TargetPlatform.macOS);
      expect(notice(), said);
      runsOn(TargetPlatform.macOS, isOffered: false);
      expect(notice(), isNull);
    });

    test('an iPhone says it once its keychain has shut the app out, until '
        'the sync ends', () async {
      runsOn(TargetPlatform.iOS);
      storage.refusal = shutOut;
      container.listen(syncKeyInTheOpenProvider, (_, _) {});
      expect(notice(), isNull);
      await keep();
      await pumpEventQueue();
      expect(notice(), said);
      expect(notices().values, everyElement(isNull), reason: 'no sign-in');
      await container.read(secureStoreProvider).delete(SecureKeys.syncSecret);
      await pumpEventQueue();
      expect(notice(), isNull);
    });

    test('no other system says so, nor keeps it there', () async {
      storage.refusal = shutOut;
      for (final platform in [TargetPlatform.linux, TargetPlatform.windows]) {
        runsOn(platform);
        await expectLater(keep(), throwsA(isA<PlatformException>()));
        expect(notice(), isNull);
        expect(
          container
              .read(preferencesProvider)
              .containsRaw(SecureKeys.syncSecret),
          isFalse,
        );
      }
    });
  });

  test('the services are asked by the class the player searches with', () {
    expect(
      container.read(subtitleServiceChecksProvider),
      isA<PlayerSubtitleServiceChecks>(),
    );
  });
}
