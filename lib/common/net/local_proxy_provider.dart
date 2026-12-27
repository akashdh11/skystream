import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../core/network/clearance/clearance.dart' show Clearance;
import '../../core/services/local_proxy_service.dart';
import 'net_providers.dart';

part 'local_proxy_provider.g.dart';

/// The app's local proxy (plan NP-05), `LocalProxyService.instance`, kept as the
/// app is set: it finds hosts through [dohResolverProvider]'s DNS over HTTPS,
/// and lets a cookie go as far as its site reaches by the app's list. The
/// player's own checks of a source find hosts the same way ([useSourceDns]).
///
/// Whoever hands out an address of the proxy takes it from here. Reading this
/// starts no server. Once one runs, it is looked after whenever the app comes
/// back from the background: iOS takes a suspended app's listener away without
/// a word, and a film that was paused would find nobody at its address. That
/// needs a binding.
@Riverpod(keepAlive: true)
LocalProxyService localProxy(Ref ref) {
  final proxy = LocalProxyService.instance;
  final doh = ref.watch(dohResolverProvider);
  proxy.configureDns(doh.settings);
  final changes = doh.settingsChanges.listen(proxy.configureDns);
  ref.onDispose(changes.cancel);
  useSourceDns(doh);
  ref.onDispose(() => useSourceDns(null));
  AppLifecycleListener? lifecycle;
  void lookAfter() => lifecycle ??= AppLifecycleListener(
    onShow: () {
      if (proxy.port != 0) proxy.ensureStarted(verify: true).ignore();
    },
  );
  proxy.onStarted = lookAfter;
  // Somebody else may have started it before.
  if (proxy.port != 0) lookAfter();
  ref.onDispose(() {
    proxy.onStarted = null;
    lifecycle?.dispose();
  });
  unawaited(_giveSites(proxy));
  return proxy;
}

/// The list comes with the saved clearances, which the app loads at launch in
/// any case. Without it, each host stays a site of its own.
Future<void> _giveSites(LocalProxyService proxy) async {
  final clearance = Clearance.instance;
  await clearance.init();
  if (clearance.isReady) proxy.configureSites(clearance.siteKeys.siteOf);
}
