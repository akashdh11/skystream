import 'dart:convert' show jsonDecode;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:skystream/common/data/data_providers.dart'
    show extensionPluginStoreProvider;
import 'package:skystream/common/extensions/adult_types.dart';
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;

part 'adult_plugins.g.dart';

/// Tells whether an extension brings adult titles: it says so in what was stored as it
/// was installed, or in what its providers said as they were loaded.
///
/// Home never opens with such a one by itself, and nobody else is asked about its
/// titles. Null when nothing of it is stored, so that it has said neither: who hands
/// its titles on takes only a clear no. It fails when what the extension says can't
/// be read: then it counts as one that does.
typedef AdultCheck = Future<bool?> Function(ExtensionId plugin);

/// The app's [AdultCheck].
@Riverpod(keepAlive: true)
AdultCheck adultCheck(Ref ref) => (plugin) async {
  if (plugin.system == ExtensionSystem.cloudstream) {
    final loaded = ref
        .read(cloudStreamRuntimeProvider)
        .providers()
        .where((it) => it.plugin == plugin);
    if (loaded.any((it) => isAdultType(it.info.types))) return true;
  }
  final details = await ref.read(extensionPluginStoreProvider).details(plugin);
  return details == null ? null : saysAdult(jsonDecode(details));
};
