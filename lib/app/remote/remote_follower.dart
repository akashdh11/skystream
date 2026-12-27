import 'dart:async' show unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/app/bootstrap/app_startup.dart'
    show appStartupProvider;
import 'package:skystream/app/bootstrap/startup_phase.dart' show StartupReady;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart'
    show appLifecycleControllerProvider;
import 'package:skystream/features/remote/remote.dart'
    show isSteeredProvider, remoteHostControlProvider;

part 'remote_follower.g.dart';

/// Opens this device to phones while the switch "Phone remote" is on
/// ([PrefKeys.phoneRemote]), and closes it when it goes off. TVs and computers
/// only. The app's root listens to it for as long as it stands.
///
/// While the switch is off nothing of the remote is made: no port, no key, no
/// memory. It waits for start-up, and goes by its phase, as
/// `fullScreenModeFollower` does.
///
/// A TV is open only while the app is in front: a phone could do nothing with an
/// app that nobody sees, and Android may stop it there at any moment. A
/// computer's window may lie behind others, so there it stays open.
@Riverpod(keepAlive: true)
void remoteFollower(Ref ref) {
  if (!ref.watch(isSteeredProvider)) return;
  final started = ref.watch(
    appStartupProvider.select((phase) => phase is StartupReady),
  );
  if (!started) return;

  final front = ref.watch(deviceFactsProvider).isTv
      ? ref.watch(appLifecycleControllerProvider).foreground
      : null;
  var isWanted = false;
  var isOpen = false;
  void follow() {
    final opens = isWanted && (front?.value ?? true);
    if (opens == isOpen) return;
    isOpen = opens;
    unawaited(
      ref.read(remoteHostControlProvider.notifier).switchTo(isOn: opens),
    );
  }

  final changes = ref
      .watch(preferencesProvider)
      .watch(PrefKeys.phoneRemote)
      .listen((saved) {
        isWanted = saved;
        follow();
      });
  front?.addListener(follow);
  ref.onDispose(() {
    unawaited(changes.cancel());
    front?.removeListener(follow);
  });
}
