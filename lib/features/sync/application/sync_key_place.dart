import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show AppSecrets, SecureKeys;
import 'package:skystream/common/data/data_providers.dart'
    show secureStoreProvider;

part 'sync_key_place.g.dart';

/// Whether the key of the sync has to lie in the app's own settings, because the
/// keychain shuts the app out: whoever reads them can change what is on all the
/// person's devices.
///
/// A Mac's keychain does that to every SkyStream, which has no paid signature of
/// Apple's, so it is said there before anybody turns the sync on. On an iPhone or
/// iPad it depends on how the app was sideloaded, and is known once it happened.
@riverpod
bool syncKeyInTheOpen(Ref ref) {
  if (defaultTargetPlatform == TargetPlatform.macOS) return true;
  final secrets = ref.watch(secureStoreProvider);
  if (secrets is! AppSecrets) return false;
  ref.onDispose(secrets.listen(ref.invalidateSelf));
  return secrets.isInTheOpen(SecureKeys.syncSecret);
}
