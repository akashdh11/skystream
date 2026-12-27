import '../extensions/extension_id.dart' show ExtensionSystem;

/// A page of the Settings tab that a feature can send the person to, through
/// `AppNavigator.openSettings` (Ruling 2J-3).
///
/// None of them takes a parameter, so each is a fixed location in the Settings
/// branch.
enum SettingsPage {
  /// Settings itself, the tab's first page.
  root,

  /// The extensions, for whoever needs one and can't say of which system:
  /// Settings' list, where the four systems stand, each with what is on its
  /// page, or that it is off.
  extensions,

  /// The profiles: who uses the app on this device, each with a history of their
  /// own.
  profiles,

  /// The accounts' page: the subtitle services, the trackers and debrid.
  accounts,

  /// Debrid's row on that page, for whoever's code is asked for or isn't taken any
  /// more (plan 6G, R16).
  accountsDebrid,

  /// The page of the backup file and of the sync between devices.
  backup,

  /// The phone remote's page: on a TV and a computer whether a phone may steer
  /// it, and the code for one; on a phone the devices it can steer.
  remote,

  /// The integrations' page: the TMDB key, and who says where an intro is.
  integrations,

  /// The network's page: DNS over HTTPS, the way past a provider that blocks a
  /// site, and the GitHub proxy.
  network,

  /// SkyStream's page: its repositories and their extensions (plan 3B, Ruling
  /// 3B-7).
  skystream,

  /// The form on that page that adds a repository, for whoever has just asked to
  /// add one.
  addRepository,

  /// CloudStream's page, where the system is switched on and off too.
  cloudstream,

  /// Nuvio's page, where the system is switched on and off too.
  nuvio,

  /// Stremio's page: its add-ons (plan 3B, Ruling 3B-7).
  stremio,

  /// Discover on that page: the add-ons there are to pick from (plan 6G, §4), for
  /// whoever has none that would do.
  stremioDiscover;

  /// The page of [system].
  static SettingsPage of(ExtensionSystem system) => switch (system) {
    ExtensionSystem.skystream => skystream,
    ExtensionSystem.cloudstream => cloudstream,
    ExtensionSystem.nuvio => nuvio,
    ExtensionSystem.stremio => stremio,
  };
}
