/// One API per extension system for what a person does with its extensions,
/// and its step of the update pass (plan 2H, Ruling 2H-1).
///
/// SkyStream, CloudStream, Nuvio and Stremio each have one catalog. A catalog
/// writes files, and rows through `ExtensionCatalogStore.apply`, and never
/// registers into a runtime: the joins follow the rows.
library;

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;

import '../scheduler/call.dart';
import '../scheduler/call_scope.dart';
import 'catalog_fault.dart';
import 'catalog_reach.dart';
import 'catalog_removal.dart';
import 'catalog_report.dart';
import 'catalog_step.dart';

/// One extension system's repositories, installs and switches, and its step
/// of the update pass.
///
/// **The lock.** Every method that writes takes the system's one
/// `CatalogLock` for its rows and files alone. Nothing is fetched under it, an
/// add's list neither, so a person's action never waits for a host (plan 6C-3,
/// R6; Ruling 2H-10 held it for a step's fetch, and for all of an add). What
/// was fetched is looked at again under the lock before it is written: when
/// its repository was removed since, or its extension was removed or installed
/// by somebody else, it is dropped, without a word and without a failure
/// (`CatalogLedger`).
///
/// A pass writes only what it owns (checks and listings, versions, manifests,
/// seen marks and failure rows), never a switch or a position.
///
/// **Failures** are `CatalogError`s. A cancel is never one: an
/// `ExtensionCancelled` passes through untyped, and the step it ends writes
/// nothing (Ruling 2H-6).
///
/// **Reads** go through getters at each use, so a catalog is built once per
/// container while its runtime and stores may be rebuilt (Ruling 2H-1).
abstract interface class ExtensionCatalog {
  /// The system this catalog serves.
  ExtensionSystem get system;

  /// The system's active repositories, in position order, each with the
  /// packages its stored listing offers. It sends no request. Listings are
  /// parsed in `Isolate.run` when any is 16 KiB or more.
  Future<List<CatalogRepositoryView>> repositories();

  /// Adds the repository (or add-on) at [address], stored as v2 stored it,
  /// and fetches its listing under [scope], at `CallPriority.onScreen`.
  ///
  /// An address already active is `CatalogAlreadyAdded`. A removed one is
  /// added again in place, keeping its position and switch, by this address,
  /// and its listing is fetched afresh, with no conditional header, since its
  /// removal dropped it (Ruling 2H-82; plan 6C, 6C-R20). A new one is appended
  /// (Ruling 2H-11), and so is a Stremio add-on that was removed: nothing of it
  /// was kept (6G-R8).
  ///
  /// A file that is another system's, or an address that is another's by its
  /// form, is `CatalogNotARepository` with that system in it (plan 6C-R4),
  /// where it is sure (`whichSystem`).
  Future<CatalogRepositoryView> addRepository(
    String address, {
    required CallScope scope,
  });

  /// Sets the repository at [url] removed, so that no collection adds it
  /// back, with what its system's removal takes along (Ruling 2H-11). Its
  /// row keeps its position and switch. Its stored listing and every etag
  /// stored with it go, so it no longer counts toward its system's listings
  /// (Ruling 2H-82), and so do its name and its address, for which a hash
  /// stands from then on (plan 6C, 6C-R20). Of a Stremio add-on nothing stays
  /// (6G-R8).
  ///
  /// With [planned], what [planRemoval] said and a person agreed to, it does
  /// that or nothing: when the rows have changed since, so that it would do
  /// something else, it throws a [CatalogRemovalChanged] with what that is.
  Future<void> removeRepository(String url, {CatalogRemoval? planned});

  /// What [removeRepository] would do to the extensions now, for a confirm
  /// (plan 6C-R15), by the very rule that the removal goes by. It writes
  /// nothing, sends nothing and waits for no lock. Null when no repository is
  /// active at [url]: then there is nothing to remove.
  Future<CatalogRemoval?> planRemoval(String url);

  /// Puts the system's repositories in the order of [urls]: the system's
  /// full list.
  Future<void> reorderRepositories(List<String> urls);

  /// Installs [plugin], or updates it, from the repository at
  /// [repositoryUrl], fetching under [scope]. An install of the installed
  /// version from the same repository writes nothing, unless its files are
  /// gone, or a join found that what is stored of it can't be read (its `load`
  /// row says `badDownload`): then it is fetched again.
  ///
  /// It ends normally once [plugin] stands installed from that repository, or
  /// when the person took the wish back meanwhile: they removed the plugin, or
  /// the repository. What a pass installed from another repository meanwhile
  /// gives way to it. For anything else it throws; `ExtensionCancelled` when
  /// the person installed it from a third repository since, and that stands.
  ///
  /// With [turn] it reads and fetches nothing before that is done, for an app
  /// that has a few installs run at a time (plan 6C-7). It is the person's wish
  /// from the call on all the same: what they take back while it waits isn't
  /// fetched at all.
  Future<void> install(
    ExtensionId plugin, {
    required String repositoryUrl,
    required CallScope scope,
    Future<void>? turn,
  });

  /// Uninstalls [plugin]: its row first, its files after.
  Future<void> uninstall(ExtensionId plugin);

  /// Switches [plugin] on or off: for SkyStream and CloudStream the plugin
  /// row's switch, for Nuvio an explicit choice, for Stremio the add-on's
  /// repository row (Ruling 2H-1).
  Future<void> setEnabled(ExtensionId plugin, bool enabled);

  /// Marks every package the repository at [repositoryUrl] lists as seen
  /// (Ruling 2H-14).
  Future<void> markSeen(String repositoryUrl);

  /// The system's part of [pass], as far as [CatalogPass.reach] says: its
  /// repositories checked, and its installed plugins updated.
  ///
  /// Each repository's check, and each install, is written by itself, as it is
  /// done (plan 6C-3; Rulings 2H-8 and 2H-10 wrote them all at the end). So a
  /// pass holds one new list at a time, and what it tells
  /// ([CatalogPass.onStep]) is so.
  ///
  /// [CatalogPass.beforeStep] runs before each fetch, holding no lock; when it
  /// answers false, or a fetch ends `ExtensionCancelled`, or the pass's scope
  /// is cancelled, the pass ends there: what it staged is deleted, nothing more
  /// is written, what it wrote before stays, and the report tells that much and
  /// says [CatalogSystemReport.stopped]. A switched-off system is skipped and
  /// reported [CatalogSkip.switchedOff]. One repository's failure goes in its
  /// check, and the pass goes on.
  Future<CatalogSystemReport> update(CatalogPass pass);
}

/// A catalog with work of its own that takes no network, which the app has it do
/// once a day: a pass leaves out a system that is switched off, and may stop
/// before it has got to every one.
abstract interface class CatalogUpkeep {
  /// Does that work, until [stop] says so. It never throws, and nobody waits for
  /// it: a pass, an install or a removal may go on beside it.
  Future<void> upkeep({required bool Function() stop});
}

/// A catalog whose extensions keep things of their own that a removal leaves
/// there, so that they are found again after another install: what the person
/// set in them, their passwords among it, and what they stored themselves.
abstract interface class CatalogData {
  /// Whether [plugin] left anything that a person may want gone.
  Future<bool> keepsData(ExtensionId plugin);

  /// Those of [plugins] that left something with a repository that was removed,
  /// in one reading, however many they are: what [removeLeftData] would delete
  /// now. With [goesWith], the address of a repository that is there still, what
  /// it would delete once that one has gone and taken them along: and then of
  /// others too that aren't installed, and of which something was kept only
  /// because that repository was followed.
  Future<Set<ExtensionId>> leavingData(
    Iterable<ExtensionId> plugins, {
    String? goesWith,
  });

  /// Deletes all of it. It throws a [StateError] while [plugin] is installed, or
  /// a person's install of it is under way.
  Future<void> removeData(ExtensionId plugin);

  /// Deletes what [plugin] left that went with a removed repository: all but what
  /// belongs to one that is still followed, which comes back with its copy. It
  /// may have come back itself since a person was asked: it looks under its lock,
  /// answers false while [plugin] is installed or being installed, and deletes
  /// nothing then.
  Future<bool> removeLeftData(ExtensionId plugin);

  /// From which address the copy of [plugin] that is there is, the one that its
  /// settings come back with once another copy has taken its place, and the
  /// addresses whose copies left settings that it can't read (plan 6C, 6C-13):
  /// null, and an empty one, where nobody knows it. An address can hold a key: it
  /// is neither shown whole nor logged.
  Future<({String? code, String? home, List<String> of})> keptFrom(
    ExtensionId plugin,
  );

  /// Gives the copy of [plugin] that is from [code] what is kept for [address],
  /// both as [keptFrom] gave them, and deletes what it had. Its code can read
  /// them then, so only a person may ask for it, who was told from where it is.
  /// It answers false, and does nothing, where that copy isn't there any more, or
  /// nothing is kept for [address].
  Future<bool> useKept(
    ExtensionId plugin,
    String address, {
    required String? code,
  });
}

/// A catalog that follows collections: addresses that name repositories.
abstract interface class CatalogCollections {
  /// [ExtensionCatalog.addRepository]. [onStep] is told how far a collection is
  /// read, with a [CatalogChecked] for each repository it lists, from none on;
  /// of a repository it is told nothing. Nothing comes once [scope] is
  /// cancelled, and one that throws stops nothing.
  Future<CatalogRepositoryView> addRepository(
    String address, {
    required CallScope scope,
    void Function(CatalogStep step)? onStep,
  });
}

/// A repository that a collection lists and an add couldn't bring: its [host],
/// never its address, empty where none reads, and why.
typedef CatalogSkipped = ({String host, CatalogFault fault});

/// One repository as a screen shows it: an active row, with the packages its
/// stored listing offers.
@immutable
final class CatalogRepositoryView {
  const CatalogRepositoryView({
    required this.url,
    required this.kind,
    required this.position,
    required this.enabled,
    this.name,
    this.lastCheckedAt,
    this.lastError,
    this.packages = const [],
    this.brought = const [],
    this.skipped = const [],
    this.replaced = false,
    this.needsSetup = false,
    this.onlyBrowses = false,
  });

  /// The address as stored. It can hold a key: it is never logged.
  final String url;

  /// `repository`, `collection` or `addon`.
  final String kind;

  /// What the repository calls itself, when its listing says.
  final String? name;

  /// Where the person put it in the system's list.
  final int position;

  /// Whether it is switched on.
  final bool enabled;

  /// When it was last checked, whatever came of it.
  final DateTime? lastCheckedAt;

  /// The last failed check, or null: the error's `CatalogError.stored`, which
  /// `catalogFaultOf` reads back, and whose message is redacted. A check
  /// stored before plan 6C has no code, and one stored before plan 2J, or
  /// imported from v2, holds its message alone (Ruling 2J-18).
  final String? lastError;

  /// What its stored listing offers. A Stremio add-on, and a collection,
  /// have none.
  final List<CatalogPackageView> packages;

  /// Of a collection that was just added, the addresses of the repositories the
  /// add brought: neither those that were there already nor a collection in it.
  /// They can hold keys. Empty for everything else, and in every other view.
  final List<String> brought;

  /// Of a collection that was just added, what it lists and the add couldn't
  /// bring, in the order it lists them.
  final List<CatalogSkipped> skipped;

  /// Whether the add that gives this view put it in the place of another setup
  /// of the same Stremio add-on (6G-R9). False in every list.
  final bool replaced;

  /// Whether it is a Stremio add-on that answers nothing before it is set up on
  /// its website (6G-R10).
  final bool needsSetup;

  /// Whether it is a Stremio add-on that was just added and gives catalogs to go
  /// through, and nothing that is met elsewhere (`StremioManifest.onlyBrowses`).
  /// False in every list.
  final bool onlyBrowses;
}

/// One package a repository's listing offers.
@immutable
final class CatalogPackageView {
  const CatalogPackageView({
    required this.id,
    required this.name,
    required this.version,
    required this.enabled,
    required this.isNew,
    required this.updateAvailable,
    this.installedVersion,
  });

  final ExtensionId id;
  final String name;

  /// The version the listing offers.
  final String version;

  /// The version installed, or null when it is not installed.
  final String? installedVersion;

  /// The plugin row's switch. For Nuvio, the person's choice, else the
  /// manifest's default.
  final bool enabled;

  /// Whether the package is new: listed by an active repository, not
  /// installed, and never seen (Ruling 2H-14). A Nuvio scraper, whose switch is
  /// its installed state, is new whatever its switch says: a check brought it,
  /// this device can run it, and nobody has seen it (plan 6G, 6G-R4).
  final bool isNew;

  /// Whether it is installed and its source lists a version that Ruling
  /// 2H-4 calls an update.
  final bool updateAvailable;
}

/// One run of the update pass, as a system's [ExtensionCatalog.update] is given
/// it: the background pass's, "Check for updates"'s (Rulings 2H-8 and 2H-9), or
/// the reading of the lists nobody has read (plan 6C-3).
@immutable
final class CatalogPass {
  const CatalogPass({
    required this.scope,
    required this.priority,
    required this.beforeStep,
    this.retryFailed = false,
    this.reach = const CatalogReachAll(),
    this.onStep,
  });

  /// The scope every step's call shares; cancelling it stops the pass.
  final CallScope scope;

  /// The priority of every step's call: `background`, or `onScreen` for
  /// "Check for updates", where a person waits on bot checks.
  final CallPriority priority;

  /// Runs before each fetch, with no lock held, and answers whether the pass
  /// may go on. It stops the pass by answering false.
  final Future<bool> Function() beforeStep;

  /// Whether the pass also installs again the plugins whose install failed,
  /// those with an `install` failure row (EXR-11).
  final bool retryFailed;

  /// What the pass covers of the system.
  final CatalogReach reach;

  /// Is told each thing the pass did, as it happens and in order; nothing once
  /// the pass has ended or its scope is cancelled. One that throws stops
  /// nothing.
  final void Function(CatalogStep step)? onStep;
}
