/// A page's wait for the network ([NetworkWait]): it says that the device is
/// offline, and loads by itself once the network is back.
library;

import 'dart:async' show scheduleMicrotask;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show AsyncValue, ProviderSubscription, Ref;
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart'
    show appLifecycleControllerProvider;
import 'package:skystream/common/net/device_network.dart'
    show networkChangesProvider;

/// Loads a page again once the network is back, for as long as the page says
/// that there is none.
///
/// It is for one build of a page's controller, whose [Ref] it listens with: a
/// page that is covered hears of the network as it shows again. While the app
/// itself is out of sight, as when the person switches Wi-Fi on in the
/// system's settings, it waits for the app's return: Android may keep an app
/// that isn't in front off the network.
///
/// A network that is back is used once: a load that then fails isn't tried
/// again until the network has gone and come back, so that nothing goes round
/// in circles where the device and the servers don't agree.
final class NetworkWait {
  /// Calls [onBack] a microtask after the network is back: never inside a
  /// frame's build, where a listener may be told and no provider may change.
  NetworkWait(this._ref, {required this._onBack}) {
    _ref.onDispose(_stop);
  }

  final Ref _ref;
  final void Function() _onBack;

  /// What says whether the app is in front, and the listen to the network:
  /// both null but while the page says that there is none.
  ValueListenable<bool>? _foreground;
  ProviderSubscription<AsyncValue<bool>>? _hearing;

  /// Whether the network is up, as last heard.
  bool _isUp = false;

  /// Whether the network that is up has been used.
  bool _isSpent = false;

  /// The page says that the device is [offline], or no longer does.
  void says({required bool offline}) {
    if (!offline) return _stop();
    if (_hearing != null) return;
    _isUp = false;
    _foreground = _ref.read(appLifecycleControllerProvider).foreground
      ..addListener(_loadOnce);
    _hearing = _ref.listen(networkChangesProvider, (_, next) {
      final isUp = next.value;
      if (isUp == null) return;
      _isUp = isUp;
      if (!isUp) _isSpent = false;
      _loadOnce();
    }, fireImmediately: true);
  }

  void _stop() {
    _hearing?.close();
    _hearing = null;
    _foreground?.removeListener(_loadOnce);
    _foreground = null;
  }

  void _loadOnce() {
    if (!_isUp || _isSpent || !(_foreground?.value ?? false)) return;
    _isSpent = true;
    scheduleMicrotask(() {
      if (_ref.mounted && _hearing != null) _onBack();
    });
  }
}
