/// What an update pass did, per system and in all (Ruling 2H-12): one shape
/// for the four systems, and for the background pass and "Check for updates"
/// alike. It is data: what a toast shows of it is 2J's and Phase 6's to
/// decide. v2's `ExtensionUpdateReport` is ported here as far as needed,
/// never imported.
library;

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;

import 'catalog_error.dart';

/// Why a system's step of a pass did not run.
enum CatalogSkip {
  /// The system is switched off.
  switchedOff,

  /// Safe start runs no extension (`SafeStartDecision.skipExtensions`).
  safeStart,
}

/// What a check changed in one repository's list, for a system whose extensions
/// are brought up to date by their list alone: Nuvio's (plan 6G, 6G-R5).
@immutable
final class CatalogListChange {
  const CatalogListChange({
    required this.url,
    this.updated = const {},
    this.added = const {},
    this.removed = const {},
  });

  /// The repository's stored address. It can hold a key: it is never shown, and
  /// [toString] leaves it out.
  final String url;

  /// What has another version now and this device can run, and that version as
  /// the list writes it.
  final Map<ExtensionId, String> updated;

  /// What it lists for the first time and this device can run.
  final Set<ExtensionId> added;

  /// What it no longer lists and this device could have run.
  final Set<ExtensionId> removed;

  bool get isEmpty => updated.isEmpty && added.isEmpty && removed.isEmpty;

  /// This and what a check after it changed in the same list, as one.
  CatalogListChange followedBy(CatalogListChange later) => CatalogListChange(
    url: url,
    updated: {
      for (final MapEntry(key: id, value: version) in updated.entries)
        if (!later.removed.contains(id)) id: version,
      ...later.updated,
    },
    added: {
      ...added.difference(later.removed),
      ...later.added.difference(removed),
    },
    removed: {
      ...removed.difference(later.added),
      ...later.removed.difference(added),
    },
  );

  @override
  String toString() =>
      'CatalogListChange(${updated.length} updated, ${added.length} added, '
      '${removed.length} removed)';
}

/// What one system's step of a pass did.
@immutable
final class CatalogSystemReport {
  const CatalogSystemReport({
    required this.system,
    this.updated = const [],
    this.addedRepositories = const {},
    this.newPlugins = const {},
    this.changes = const [],
    this.failures = const [],
    this.checked = 0,
    this.unreached = 0,
    this.skipped,
    this.stopped = false,
  });

  final ExtensionSystem system;

  /// The names of the plugins brought up to date.
  final List<String> updated;

  /// The repositories added without anyone asking (a collection's, or those
  /// a CloudStream plugin adds): their names, under the name of what added
  /// them.
  final Map<String, List<String>> addedRepositories;

  /// The plugins a repository listed for the first time, offered and not
  /// installed: their names, under the repository's name (Ruling 2H-14).
  final Map<String, List<String>> newPlugins;

  /// What changed in the lists of Nuvio's repositories, one entry for each whose
  /// list did. The other systems have none: [updated] and [newPlugins] tell it.
  final List<CatalogListChange> changes;

  /// What failed, one error each, while the rest went on: checks of
  /// repositories, and installs.
  final List<CatalogError> failures;

  /// How many repositories were checked, well or not.
  final int checked;

  /// How many of those got no answer from their host (`isHostUnreached`), as
  /// without a network. A check that failed on an answer isn't one of them: a
  /// host that says 404, or shows a web page, was reached. [failures] has the
  /// errors of both.
  final int unreached;

  /// Whether nothing at all was reached: there was something to check, and no
  /// host answered.
  bool get reachedNothing => checked > 0 && unreached == checked;

  /// Why the step did not run, or null when it ran.
  final CatalogSkip? skipped;

  /// Whether the pass was given up before its end. What it did until then
  /// stays, and the rest of this report tells it (plan 6C-3).
  final bool stopped;
}

/// What a whole pass did: one report per system, in pass order.
@immutable
final class CatalogUpdateReport {
  const CatalogUpdateReport(this.systems);

  final List<CatalogSystemReport> systems;

  /// How many plugins were brought up to date, in every system.
  int get updatedCount =>
      systems.fold(0, (count, system) => count + system.updated.length);

  /// How many plugins were listed for the first time, in every system.
  int get newPluginCount =>
      systems.fold(0, (count, system) => count + _entries(system.newPlugins));

  /// How many repositories were added without anyone asking, in every
  /// system.
  int get addedRepositoryCount => systems.fold(
    0,
    (count, system) => count + _entries(system.addedRepositories),
  );

  /// Whether there is no news: nothing updated, added or new. Failures,
  /// skips and stops are not news.
  bool get isEmpty =>
      updatedCount == 0 && newPluginCount == 0 && addedRepositoryCount == 0;

  /// Whether every system's step ran to its end or was skipped: none was
  /// [CatalogSystemReport.stopped].
  bool get completed => !systems.any((system) => system.stopped);

  static int _entries(Map<String, List<String>> named) =>
      named.values.fold(0, (count, names) => count + names.length);
}
