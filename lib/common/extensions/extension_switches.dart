import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart' show PrefKey, PrefKeys;

/// [system]'s switch, its preference: CloudStream's and Nuvio's, which their
/// runtimes follow too. SkyStream and Stremio have none, and are always on.
///
/// A launch that leaves extensions out (safe start) leaves the switches as
/// they are: it is no switch of the person's.
PrefKey<bool>? extensionSystemSwitch(ExtensionSystem system) =>
    switch (system) {
      ExtensionSystem.cloudstream => PrefKeys.cloudStreamEnabled,
      ExtensionSystem.nuvio => PrefKeys.nuvioEnabled,
      ExtensionSystem.skystream || ExtensionSystem.stremio => null,
    };
