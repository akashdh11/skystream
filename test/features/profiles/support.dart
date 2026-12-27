import 'dart:async' show Completer;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show AppNavigator, DeviceFacts;
import 'package:sky_data/in_memory.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/profiles/profiles.dart';
import 'package:skystream/common/sync/sync.dart' show syncProvider;
import 'package:skystream/features/profiles/profiles.dart';

import '../../app/support/test_preferences.dart';
import '../../support/app_golden.dart';
import '../sync/support/stand_in_sync.dart' show StandInSync;

/// Three who share a device. The second has the PIN 4711.
const mayaId = '000000000000000000000000000000a2';
const raviId = '000000000000000000000000000000a3';
const three = [
  Profile(id: Profile.firstId, position: 0, name: 'Akira', picture: 'smile'),
  Profile(id: mayaId, position: 1, name: 'Maya', picture: 'laugh'),
  Profile(id: raviId, position: 2, name: 'Ravi', picture: 'shades'),
];

late Preferences _settings;

/// Gives each test of a file settings of its own, in memory. For the top of its
/// `main`.
void useDeviceSettings() =>
    setUp(() async => _settings = await testPreferences());

/// What the profiles ask of the rest of a device ([useDeviceSettings]): a phone,
/// which asks nobody who they are as long as the first one has no PIN.
List<Override> get deviceOverrides => [
  preferencesProvider.overrideWithValue(_settings),
  deviceFactsProvider.overrideWithValue(
    const DeviceFacts(
      isTv: false,
      isDesktopOs: false,
      osLowRamFlag: false,
      is32BitUserland: false,
      totalRamMb: 4096,
    ),
  ),
];

/// A device with profiles in memory, and the time on it.
final class Device {
  Device({
    List<Profile> profiles = three,
    Map<String, String>? pins,
    AppNavigator? navigator,
    StandInSync? sync,
  }) {
    store = InMemoryProfileStore(
      profiles: profiles,
      pins: pins ?? const {mayaId: '4711'},
      clock: () => now,
    );
    container = ProviderContainer(
      overrides: [
        ...deviceOverrides,
        profileStoreProvider.overrideWithValue(_HeldStore(this)),
        if (navigator != null)
          appNavigatorProvider.overrideWithValue(navigator),
        if (sync != null) syncProvider.overrideWith(() => sync),
      ],
    );
    addTearDown(container.dispose);
    // As start-up does while it asks who is there, also under the PIN's page.
    container.listen(profilesProvider, (_, _) {});
  }

  late final InMemoryProfileStore store;
  late final ProviderContainer container;

  /// Holds up everything that the app asks of the store until it completes.
  Completer<void>? gate;

  /// What everything that the app changes fails with.
  Object? failure;
  DateTime now = DateTime.utc(2026, 12, 28);

  /// Who is open now.
  String get open => switch (container.read(profilesProvider).value!) {
    ProfileOpened(:final profile) => profile.id,
    ProfileAsked() => '',
  };

  /// Pumps "Who's watching?" over the profiles as they are now.
  Future<void> pumpWho(
    WidgetTester tester, {
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    Locale? locale,
    String last = Profile.firstId,
  }) async {
    await pumpAppScreen(
      tester,
      Consumer(
        builder: (context, ref, _) {
          final profiles = ref.watch(profilesProvider).value?.profiles;
          if (profiles == null) return const SizedBox.shrink();
          return WhoIsWatching(
            profiles: profiles,
            last: profiles.firstWhere((profile) => profile.id == last),
          );
        },
      ),
      preset: preset,
      locale: locale,
      container: container,
    );
    await tester.pumpAndSettle();
  }
}

/// The store of a [Device] as its app has it: it can be slow, and it can fail.
final class _HeldStore implements ProfileStore {
  _HeldStore(this._device);

  final Device _device;
  ProfileStore get _store => _device.store;

  Future<R> _held<R>(Future<R> Function() work) async {
    await _device.gate?.future;
    if (_device.failure case final failure?) throw failure;
    return work();
  }

  @override
  Future<List<Profile>> list() => _store.list();

  @override
  Stream<List<Profile>> watch() => _store.watch();

  @override
  Future<void> eraseLeft() => _store.eraseLeft();

  @override
  Future<Profile> make({required String name, String? picture}) =>
      _held(() => _store.make(name: name, picture: picture));

  @override
  Future<void> rename(String id, String name) =>
      _held(() => _store.rename(id, name));

  @override
  Future<void> setPicture(String id, String? picture) =>
      _held(() => _store.setPicture(id, picture));

  @override
  Future<void> reorder(List<String> ids) => _held(() => _store.reorder(ids));

  @override
  Future<void> setPin(String id, String? pin) =>
      _held(() => _store.setPin(id, pin));

  @override
  Future<PinAnswer> checkPin(String id, String pin) =>
      _held(() => _store.checkPin(id, pin));

  @override
  Future<void> remove(String id) => _held(() => _store.remove(id));

  @override
  Future<void> forget(String id) => _held(() => _store.forget(id));
}

/// Presses the keys of a PIN, one after the other, and waits for the answer,
/// unless what comes after it never [settles].
Future<void> typePin(
  WidgetTester tester,
  String pin, {
  bool settles = true,
}) async {
  for (final digit in pin.split('')) {
    await tester.tap(findStop('pin.$digit'));
    await tester.pump(const Duration(milliseconds: 50));
  }
  if (settles) await tester.pumpAndSettle();
}
