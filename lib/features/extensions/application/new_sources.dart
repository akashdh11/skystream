import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:skystream/common/data/data_providers.dart'
    show extensionDataStoreProvider;

/// The SkyStream extensions whose source a pass changed by itself, or found, and
/// whose person hasn't seen it said yet: the token of the new one, by package
/// name (`ExtensionDataStore.newSources`; 6C-13c).
final newSourcesProvider = StreamProvider.autoDispose<Map<String, String>>(
  (ref) => ref.watch(extensionDataStoreProvider).newSources,
);
