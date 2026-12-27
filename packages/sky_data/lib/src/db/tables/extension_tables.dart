import 'package:drift/drift.dart';

// The extension tables. `ExtensionData` holds what v2 kept in
// `extension_data_box`; the other three are new, and the extension system
// (Phase 2) fills them. The `system` column of each of those holds one of four
// texts: `skystream`, `cloudstream`, `nuvio` or `stremio`. It is plain text, and
// no SQL constraint checks it: the extension code names the systems, and adding
// a fifth later then changes no table.

/// One row per value an extension keeps, keyed by the key v2 stored it under in
/// `extension_data_box`, as it is (`storage_service.dart:329-339`).
///
/// v2 formed the key in three ways (`js_engine.dart:407-488`,
/// `plugin_settings_dialog.dart:116-145,378-401` at f5523ae0, the settings
/// dialog that left with v2's screens, and `extension_manager.dart:351-357`):
///
/// - `<storageNamespace>::<key>`, for a plugin's `get_storage` and
///   `set_storage`;
/// - `<packageName>:<key>`, for a plugin's `get_preference` and
///   `set_preference` and for its settings screen, and
///   `<packageName>:_provider_enabled_<id>` for the switch of a sub-provider;
/// - a flat key, from before keys were attributed to a plugin, which v2 never
///   reads back.
///
/// The v2 import adds a fourth, `nuvio/<scraperId>`, for a Nuvio scraper's
/// settings, which no SkyStream plugin can form: a `/` is in no package name or
/// storage namespace. v2 had them for every repository that lists the id; v3
/// makes no such row.
///
/// v3 adds, for the settings of Nuvio's scrapers (plan 6G, 6G-R18;
/// `NuvioSettingsStore`):
///
/// - `/nuvio/<slug>/<scraperId>`, a scraper's own, with the owner
///   `/nuvio/<slug>`, its repository;
/// - `/shared/` and `/shared/<slug>`, with the owner `/shared/`: that it is
///   noted which repositories go on sharing what v2 left, and which they are.
///
/// And four for a SkyStream plugin's (plan 6C, 6C-13;
/// `ExtensionDataStore.replacing`):
///
/// - `<packageName>/::<key>`, for the storage of a plugin whose v2 namespace is
///   another name's (`ExtensionDataStore.skyStreamOwners`);
/// - `/from/<packageName>`, the address that a SkyStream plugin's settings
///   belong to;
/// - `/kept/<packageName>/<address>/<the key it had>`, what is set aside of
///   them for another address. For the address of a repository that was removed
///   a hash stands in either (6C-R20, `removed_address.dart`);
/// - `/moved/<packageName>`, what the person is to be told of its source. The
///   last three have the owner `/<packageName>`, and none is ever read as a
///   setting.
///
/// And one for a repository that was removed (6C-R20,
/// `removed_repositories.dart`): `/unwiped`, its own owner, while the file's free
/// pages and its log may still hold the address.
///
/// [owner] is the text before the key's first `:`, when there is any, which is
/// the namespace or the package name (`ExtensionDataStore.ownerOf`); a flat key
/// has none. A row written with an explicit owner
/// (`ExtensionDataStore.setOwned`, and the v2 import's Nuvio settings) has
/// that owner instead: what v2 left of a Nuvio scraper is owned by its whole
/// key. It is indexed, so that removing an owner's keys finds all of them at
/// once.
///
/// [value] is any text, the empty string included, as v2's was. [updatedAtMs]
/// is new: v2 kept no time.
///
/// [value] is the last column, on purpose. SQLite keeps a row's columns in the
/// order they are declared, and a value of more than about 4 KiB continues on
/// overflow pages, so a column declared after it can only be reached by
/// following them.
@DataClassName('ExtensionDataRow')
@TableIndex(name: 'extension_data_owner', columns: {#owner})
class ExtensionData extends Table {
  TextColumn get key => text()();
  TextColumn get owner => text().nullable()();
  IntColumn get updatedAtMs => integer()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// One row per place extensions come from, in one system: a repository, a
/// collection of repositories, or a Stremio add-on, keyed by the system and
/// the address.
///
/// [kind] is `repository`, `collection` (a repository that lists other
/// repositories, which v2 follows) or `addon` (a Stremio add-on, by the
/// address of its manifest). [state] is `active`, or `removed` for an address
/// the user took away: v2 remembered those, so that a collection listing one
/// did not add it back. In the row of a removed one [url] holds a hash in the
/// address's place, and what the source says of itself is gone, its name, tag,
/// error and listing (plan 6C, 6C-R20; `removed_address.dart`). A row from
/// before that has them all until a repository of its system is written next.
///
/// [name] is what the source calls itself, once it has been read; the v2 import
/// sets it for CloudStream's repositories, whose names v2 kept. [etag] is the
/// validator of the last listing fetched from it, and [lastCheckedAtMs] is when
/// that was.
///
/// Schema version 2 added five columns, each written by the extension code
/// that refreshes the repository, by the user's own choice, or first by the
/// v2 import. [position] is where the repository is in its system's list,
/// which the user can change: an imported row's follows v2's order (for
/// Stremio's add-ons, their priority), and a row written without one is at
/// 0. [enabled] is whether it is in use (the user turns it off; it starts
/// on). [lastError] is the message of the last refresh that failed, and null
/// once one succeeds. [lastUpdatedAtMs] is when a refresh last succeeded.
///
/// [listingJson] is the repository's listing or manifest, kept as text so
/// that screens and the runtime parse it on demand, never at start-up; it can
/// be large, so it is declared last. A row the v2 import wrote holds what v2
/// kept, which is not always what the source served:
///
/// - a SkyStream `collection`: a JSON array of the repository URLs the
///   collection listed, which the import builds;
/// - a SkyStream `repository`: nothing, until 2H's update pass fetches its
///   listing;
/// - a CloudStream `repository`: v2's `CsRepository.toJson`, the repository
///   with its whole plugin list;
/// - a Nuvio `repository`: v2's re-encoding of the manifest (the `manifest`
///   of `NuvioRepo.toJson`);
/// - a Stremio `addon`: v2's `AddonManifest.toJson` re-encoding of the
///   manifest, in which a catalog's `extraSupported` and `extraRequired` have
///   become `extra`.
///
/// A later fetch replaces it with what that fetch returns, in the shape the
/// plan of the system that fetches it defines.
@DataClassName('ExtensionRepositoryRow')
class ExtensionRepositories extends Table {
  TextColumn get system => text()();
  TextColumn get url => text()();
  TextColumn get kind => text()();
  TextColumn get state => text()();
  TextColumn get name => text().nullable()();
  IntColumn get addedAtMs => integer()();
  IntColumn get lastCheckedAtMs => integer().nullable()();
  TextColumn get etag => text().nullable()();
  IntColumn get position => integer().withDefault(const Constant(0))();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  TextColumn get lastError => text().nullable()();
  IntColumn get lastUpdatedAtMs => integer().nullable()();
  TextColumn get listingJson => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {system, url};
}

/// What the app notes about a repository of [ExtensionRepositories] that isn't
/// the repository's own: one row per address, made when there is something to
/// note. It stands beside the repository's row and not in it, since a new column
/// there would mean copying every stored listing at the first start after an
/// update (schema version 5, plans 6D and 6G).
///
/// [addedBy] is the id of the extension that brought the repository, and null
/// for one that a person added, or of which nobody knows it: every repository
/// from before version 5. It goes when the repository is removed, and when a
/// person adds the same address.
///
/// [seenJson] is a JSON array of the ids a person has seen in the repository's
/// listing, and null while nobody has looked at it. Only Nuvio writes it: the
/// other systems keep a time in the extension's own row, which for a Nuvio
/// scraper means a choice. It outlives the repository's removal, for it says
/// which scrapers the repository had. It can grow with the listing, so it is
/// declared last.
///
/// Both go with the repository's row when that is deleted.
@DataClassName('ExtensionRepositoryNoteRow')
class ExtensionRepositoryNotes extends Table {
  TextColumn get system => text()();
  TextColumn get url => text()();
  TextColumn get addedBy => text().nullable()();
  TextColumn get seenJson => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {system, url};
}

/// One row per plugin the extension system knows, keyed by the system and the
/// plugin's id in it (`ExtensionId.id`, Ruling 2C-4), which [packageName]
/// holds: a SkyStream package name, or the `<slug>/<name>` of a CloudStream
/// plugin or a Nuvio scraper.
///
/// [repositoryUrl] is the address of the repository the plugin came from, and
/// [installedVersion] the version installed, as text because the systems
/// number versions differently (an integer for SkyStream and CloudStream, a
/// dotted string for Nuvio and Stremio). A plugin that is only listed, or
/// that only carries a choice of the user's (a Nuvio scraper's switch), is not
/// installed and has no version. [enabled] and [pinned] are the user's choices:
/// a plugin is enabled and not pinned until they say otherwise.
/// [customBaseUrl] is the address the user gave in place of the plugin's own.
/// [seenAtMs] is when the plugin first showed up in a listing, and
/// [lastCheckedAtMs] when it was last checked for an update.
///
/// Schema version 2 added two columns. [name] is what the plugin calls
/// itself, written when its listing or its files have been read (null until
/// then). [detailsJson] holds the details the plugin's system keeps about an
/// install, written by that system's extension code; it can be large, so it
/// is declared last. A row the v2 import wrote holds v2's: SkyStream's is the
/// plugin folder's `meta.json` (or its `plugin.json`, when it has no
/// `meta.json`) as read; CloudStream's is v2's installed entry, in the shape
/// of `CsInstalledPlugin.toJson` (the plugin's info, its repository, its file
/// relative to the CloudStream folder, its providers and extractors, and
/// whether it has settings), without `loadError` and `loadErrorVersion`, which
/// became a failure row. What that system's code writes next replaces it, in
/// the shape the plan of that system defines.
@DataClassName('ExtensionPluginRow')
class ExtensionPlugins extends Table {
  TextColumn get system => text()();
  TextColumn get packageName => text()();
  TextColumn get repositoryUrl => text().nullable()();
  TextColumn get installedVersion => text().nullable()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  BoolColumn get pinned => boolean().withDefault(const Constant(false))();
  TextColumn get customBaseUrl => text().nullable()();
  IntColumn get seenAtMs => integer().nullable()();
  IntColumn get lastCheckedAtMs => integer().nullable()();
  TextColumn get name => text().nullable()();
  TextColumn get detailsJson => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {system, packageName};
}

/// One row per kind of failure a plugin has had, keyed by the system, the
/// plugin's package name and the kind, so that the same failure repeating is
/// one row that counts: [attempts] says how many times, and [failedAtMs] when
/// it last happened. [message] is what to tell the user.
///
/// Schema version 2 added [appVersion], the version of the app that
/// recorded the failure, written with the row, so that a failure from an
/// older build can be told from one the current build had (null on a row
/// made before that).
///
/// v2 had no such table. The v2 import fills it from one place: each
/// CloudStream load error v2 kept in `installed.json` becomes a `load` row,
/// with its message redacted and cut (`redactAndCut`), one attempt, and the
/// app version v2 recorded with it.
@DataClassName('ExtensionFailureRow')
class ExtensionFailures extends Table {
  TextColumn get system => text()();
  TextColumn get packageName => text()();
  TextColumn get kind => text()();
  TextColumn get message => text()();
  IntColumn get failedAtMs => integer()();
  IntColumn get attempts => integer()();
  TextColumn get appVersion => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {system, packageName, kind};
}
