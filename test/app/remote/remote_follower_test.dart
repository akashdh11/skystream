// When this device is open to a phone's remote: by the switch, on TVs and
// computers alone, and on a TV only while the app is in front.
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/app/bootstrap/app_startup.dart';
import 'package:skystream/app/bootstrap/startup_phase.dart';
import 'package:skystream/app/remote/remote_follower.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/features/remote/application/remote_host_control.dart';

import '../support/test_preferences.dart';

class _Startup extends AppStartup {
  _Startup(this._first);
  final StartupPhase _first;

  @override
  StartupPhase build() => _first;

  void turn(StartupPhase phase) => state = phase;
}

/// The switch of the port, as it was turned.
final _turned = <bool>[];
var _made = 0;

class _Host extends RemoteHostControl {
  @override
  RemoteHostState build() {
    _made++;
    return const RemoteHostState();
  }

  @override
  Future<void> switchTo({required bool isOn}) async => _turned.add(isOn);
}

Future<ProviderContainer> _follow(
  WidgetTester tester, {
  bool isTv = false,
  bool isDesktop = false,
  bool isOn = false,
  StartupPhase phase = const StartupReady(),
}) async {
  _turned.clear();
  _made = 0;
  final preferences = await testPreferences();
  if (isOn) await preferences.set(PrefKeys.phoneRemote, true);
  final container = ProviderContainer(
    overrides: [
      preferencesProvider.overrideWithValue(preferences),
      appStartupProvider.overrideWith(() => _Startup(phase)),
      remoteHostControlProvider.overrideWith(_Host.new),
      deviceFactsProvider.overrideWithValue(
        DeviceFacts(
          isTv: isTv,
          isDesktopOs: isDesktop,
          osLowRamFlag: false,
          is32BitUserland: false,
          totalRamMb: 2048,
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  container.listen(remoteFollowerProvider, (_, _) {});
  await tester.pump(Duration.zero);
  return container;
}

Future<void> _switch(
  WidgetTester tester,
  ProviderContainer app, {
  required bool isOn,
}) async {
  await app.read(preferencesProvider).set(PrefKeys.phoneRemote, isOn);
  await tester.pump(Duration.zero);
}

void main() {
  testWidgets('nothing of it is made while the switch is off', (tester) async {
    await _follow(tester, isTv: true);
    expect(_turned, isEmpty);
    expect(_made, 0);
  });

  testWidgets('the switch opens the port and closes it', (tester) async {
    final app = await _follow(tester, isDesktop: true);
    await _switch(tester, app, isOn: true);
    expect(_turned, [true]);
    await _switch(tester, app, isOn: false);
    expect(_turned, [true, false]);
  });

  testWidgets('a switch that was on opens it as soon as start-up is through', (
    tester,
  ) async {
    final app = await _follow(
      tester,
      isDesktop: true,
      isOn: true,
      phase: const StartupMigrating(null),
    );
    expect(_turned, isEmpty);
    (app.read(appStartupProvider.notifier) as _Startup).turn(
      const StartupReady(),
    );
    await tester.pump(Duration.zero);
    expect(_turned, [true]);
  });

  testWidgets('a phone is never open, whatever the switch says', (
    tester,
  ) async {
    await _follow(tester, isOn: true);
    expect(_turned, isEmpty);
    expect(_made, 0);
  });

  for (final (name, isTv, turned) in [
    (
      'a TV closes behind another app, and opens again',
      true,
      [true, false, true],
    ),
    ('a computer stays open behind other windows', false, [true]),
  ]) {
    testWidgets(name, (tester) async {
      await _follow(tester, isTv: isTv, isDesktop: !isTv, isOn: true);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
        await tester.pump(Duration.zero);
      }
      expect(_turned, turned);
    });
  }
}
