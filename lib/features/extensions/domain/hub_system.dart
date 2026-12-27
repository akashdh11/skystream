import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_extensions/sky_extensions.dart' show CatalogFault;
import 'package:skystream/common/settings/settings.dart' show PrefValue;
import 'package:skystream/features/extensions/domain/fault_way.dart';

/// The sections of a hub's rows, and of the pages it opens.
enum HubSectionKind {
  /// What is installed; of a system without installs, what is on. It has a page
  /// of its own, and the first place in a search's results.
  installed,

  /// The repositories that something is installed from, or on.
  inUse,

  /// The others; of a search's results, all that it found.
  repositories,

  /// The collections: rows of their own below the repositories (6C-R11).
  collections,

  /// What a repository lists, on its own page. Of a search's results, what the
  /// repositories list: a row for each that lists it.
  listed,
}

/// What a system's texts call its extensions.
enum HubNoun { provider, extension, scraper, addOn }

/// What a system's hub is, where the systems differ (plan 6C, R18). The hub's
/// other code asks this, never which system it is.
@immutable
final class HubSystem {
  const HubSystem({
    required this.system,
    required this.noun,
    required this.copies,
    this.hasRows = true,
    this.installs = true,
    this.tests = false,
    this.keepsSources = false,
    this.settings = false,
    this.windows = false,
    this.quotes = true,
    this.checksWhatIsOff = false,
    this.switched,
  });

  /// SkyStream's.
  static const HubSystem skystream = HubSystem(
    system: ExtensionSystem.skystream,
    noun: HubNoun.provider,
    copies: true,
    keepsSources: true,
    settings: true,
  );

  /// CloudStream's (plan 6D, §4).
  static const HubSystem cloudstream = HubSystem(
    system: ExtensionSystem.cloudstream,
    noun: HubNoun.extension,
    copies: false,
    settings: true,
    windows: true,
    quotes: false,
    switched: PrefValue(PrefKeys.cloudStreamEnabled),
  );

  /// Nuvio's (plan 6G, §4): its repositories' scrapers are there at once, and
  /// each is on or off.
  static const HubSystem nuvio = HubSystem(
    system: ExtensionSystem.nuvio,
    noun: HubNoun.scraper,
    copies: false,
    installs: false,
    tests: true,
    settings: true,
    switched: PrefValue(PrefKeys.nuvioEnabled),
  );

  /// Stremio's. Its page has rows of its own (`stremio_rows.dart`), for an add-on
  /// is its own repository: of the hub it has what every system's page has.
  static const HubSystem stremio = HubSystem(
    system: ExtensionSystem.stremio,
    noun: HubNoun.addOn,
    hasRows: false,
    copies: false,
    checksWhatIsOff: true,
  );

  /// For the calls that take one: the catalog's, the shelf's, a fault's text.
  /// Nothing in the hub is decided by it.
  final ExtensionSystem system;

  final HubNoun noun;

  /// Whether its page shows the repositories, and what is in them. Without it the
  /// page has rows of its own, and the hub has none.
  final bool hasRows;

  /// Whether an extension that is installed can be taken from another
  /// repository instead: "Install this copy".
  final bool copies;

  /// Whether an extension is installed and removed one by one. Without it, what
  /// a repository lists is there from the start: a row ends in a switch, which is
  /// all there is to being installed, a repository's page turns all on and off,
  /// and only a repository is removed (plan 6G, R4).
  final bool installs;

  /// Whether a person can try an extension by itself: Test (plan 6G, R2).
  final bool tests;

  /// Whether an extension's updates can come from another repository than its
  /// first one, and what is set in it stays with the source it was set for (plan
  /// 6C, 6C-13 and 6C-13c).
  final bool keepsSources;

  /// Whether an extension can have settings of its own.
  final bool settings;

  /// Whether the extensions have windows of their own (plan 6D, R9 and R11):
  /// their settings open in one, where any are, and what they have to say waits
  /// behind Support. They run in an engine that tells what each brings, and can
  /// add repositories by themselves.
  final bool windows;

  /// Whether an extension's settings open in the app's own form for them.
  bool get hasForm => settings && !windows;

  /// Whether a row quotes the extension's own words of why it doesn't load. The
  /// app knows the passwords that were set in a SkyStream extension or a Nuvio
  /// scraper and cuts them out by value. Where it knows none, only the detail
  /// quotes them, which a person has to open.
  final bool quotes;

  /// Whether "Check for updates" is there while everything the person has is
  /// switched off. A repository that is off shows nothing; an add-on that is off
  /// says how it answered, and may be off because it didn't.
  final bool checksWhatIsOff;

  /// What switches the whole system on and off, in the first row of its page
  /// (plan 6D, R13); null for a system that is always on. It is the setting that
  /// Settings' list shows the system by: the same `const`.
  final PrefValue<bool>? switched;

  /// What a person can do about [fault]; [offerGithubProxy] as in
  /// [namesGithubProxy].
  FaultWay wayOf(CatalogFault fault, {required bool offerGithubProxy}) =>
      faultWayOf(fault, system: system, offerGithubProxy: offerGithubProxy);

  @override
  bool operator ==(Object other) =>
      other is HubSystem &&
      other.system == system &&
      other.noun == noun &&
      other.hasRows == hasRows &&
      other.copies == copies &&
      other.installs == installs &&
      other.tests == tests &&
      other.keepsSources == keepsSources &&
      other.settings == settings &&
      other.windows == windows &&
      other.quotes == quotes &&
      other.checksWhatIsOff == checksWhatIsOff &&
      other.switched == switched;

  @override
  int get hashCode => Object.hash(
    system,
    noun,
    hasRows,
    copies,
    installs,
    tests,
    keepsSources,
    settings,
    windows,
    quotes,
    checksWhatIsOff,
    switched,
  );

  @override
  String toString() => 'HubSystem(${system.name})';
}
