/// What the four catalogs do alike in a pass (plan 6C-3): ask before each
/// fetch, look before each commit, count, tell, and report.
library;

import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show ExtensionRepository, ExtensionRepositoryStore;

import '../model/extension_failure.dart';
import '../scheduler/call.dart';
import '../scheduler/call_scope.dart';
import 'catalog_error.dart';
import 'catalog_fault.dart' show isHostUnreached, isNoSpaceLeft;
import 'catalog_reach.dart';
import 'catalog_report.dart';
import 'catalog_step.dart';
import 'extension_catalog.dart';

/// One run of a system's `ExtensionCatalog.update`.
///
/// A pass that is stopped ends with [ExtensionCancelled], thrown by
/// [beforeFetch] or [beforeCommit], or by a fetch under the pass's scope. What
/// it has committed by then stays, and its report tells it: a catalog adds to
/// [updated], [addedRepositories], [newPlugins], [changes] and [failures], and
/// calls [wrote], once a commit has landed, never before.
final class CatalogPassRun {
  CatalogPassRun._(this.pass, this.system);

  /// Runs [work] as one run of [pass] over [system], and answers its report,
  /// stopped or not. A throw that is no cancel goes on.
  static Future<CatalogSystemReport> of(
    CatalogPass pass,
    ExtensionSystem system,
    Future<void> Function(CatalogPassRun run) work,
  ) async {
    final run = CatalogPassRun._(pass, system);
    try {
      await work(run);
      return run._report(stopped: false);
    } on ExtensionCancelled {
      return run._report(stopped: true);
    } finally {
      run._ended = true;
    }
  }

  final CatalogPass pass;
  final ExtensionSystem system;

  /// What the pass did so far, as [CatalogSystemReport] has it.
  final List<String> updated = [];
  final Map<String, List<String>> addedRepositories = {};
  final Map<String, List<String>> newPlugins = {};
  final List<CatalogListChange> changes = [];
  final List<CatalogError> failures = [];

  int _checked = 0;
  int _total = 0;
  int _written = 0;
  int _unreached = 0;
  bool _ended = false;

  CallScope get scope => pass.scope;
  CallPriority get priority => pass.priority;

  /// Asks whether the pass goes on ([CatalogPass.beforeStep]), before anything
  /// is sent. It is called with no lock held: the answer may take as long as
  /// the person uses the app.
  Future<void> beforeFetch() async {
    if (!await pass.beforeStep()) throw _stopped;
  }

  /// Stops a pass that was cancelled: called first under the lock, before each
  /// commit, which may have waited for it.
  void beforeCommit() {
    if (scope.isCancelled) throw _stopped;
  }

  ExtensionCancelled get _stopped =>
      ExtensionCancelled(ExtensionId(system, 'update pass'));

  /// What the install of [id] failed with that could not be committed, for
  /// [error]: a folder that something holds, say. It is that extension's failure
  /// alone, and the pass goes on. A cancel ends the pass, and so does a full
  /// disk, which each next install would meet too: both are thrown on. After a
  /// closed database, writing the failure throws.
  CatalogError notCommitted(ExtensionId id, Object error, StackTrace stack) {
    if (error is ExtensionCancelled || isNoSpaceLeft(error)) {
      Error.throwWithStackTrace(error, stack);
    }
    return error is CatalogError
        ? error
        : CatalogUnexpected(system: system, subject: id.label, cause: error);
  }

  /// Notes that the check of a repository has been written, which failed with
  /// [error], or didn't. One that was dropped is none.
  void wrote(CatalogError? error) {
    _written++;
    if (error == null) return;
    if (isHostUnreached(error.fault)) _unreached++;
    failures.add(error);
  }

  /// Tells that the pass begins, with [total] repositories to look at.
  void begin(int total) {
    _total = total;
    tell(CatalogChecked(_checked, _total));
  }

  /// Tells that one more repository has been looked at, whatever came of it,
  /// and that [left] are still to be: more than before when a collection lists
  /// new ones.
  void checkedOne({required int left}) {
    _checked++;
    _total = _checked + left;
    tell(CatalogChecked(_checked, _total));
  }

  /// Hands [check] each of the active rows of [repositories] that the pass's
  /// reach covers, one after another, by its stored address, and tells of each.
  Future<void> cover(
    ExtensionRepositoryStore repositories,
    Future<void> Function(String url) check,
  ) async {
    final reach = pass.reach;
    if (reach is CatalogReachUnread) {
      return eachUnread(reach, repositories, check);
    }
    final urls = [
      for (final row in await repositories.list(system))
        if (row.state == ExtensionRepository.activeState &&
            (reach is! CatalogReachOne || row.url == reach.url))
          row.url,
    ];
    begin(urls.length);
    for (final (index, url) in urls.indexed) {
      await check(url);
      checkedOne(left: urls.length - index - 1);
    }
  }

  /// Hands [check] each list that [reach] covers, one after another, by its
  /// repository's stored address: those of the active rows of [repositories]
  /// that have none stored. Which is next is asked anew each time, so one that
  /// a person asks for meanwhile comes next, and one that is read or removed
  /// by then isn't asked again. A list counts as tried once [check] has ended
  /// with it, whatever came of it, not when the pass was stopped on it.
  Future<void> eachUnread(
    CatalogReachUnread reach,
    ExtensionRepositoryStore repositories,
    Future<void> Function(String url) check,
  ) async {
    // What each row was found to have: one with a list keeps it.
    final listed = <String, bool>{};
    for (var first = true; ; first = false) {
      final unread = <String, Object?>{};
      for (final row in await repositories.list(system)) {
        if (row.state != ExtensionRepository.activeState ||
            row.lastUpdatedAt != null) {
          continue;
        }
        // One that v2 left its list, which nobody has checked since, is read.
        final has = listed[row.url] ??= switch (await repositories.withListing(
          system,
          row.url,
        )) {
          final stored? => stored.listingJson != null,
          null => false,
        };
        // What stays of its row through a check and a new order: a dead host
        // isn't asked once more after either.
        if (!has) {
          unread[row.url] = (row.kind, row.name, row.enabled, row.addedAt);
        }
      }
      final left = reach.leftOf(unread);
      first ? begin(left.length) : checkedOne(left: left.length);
      final next = reach.next(left);
      if (next == null) return;
      try {
        await check(next);
      } on Object catch (error) {
        // What came of it couldn't be written, say: whoever asks again finds
        // it tried, and not the same end over and over.
        if (error is! ExtensionCancelled) reach.triedOne(next);
        rethrow;
      }
      reach.triedOne(next);
    }
  }

  /// Tells [step] to who listens, unless the pass has ended or was cancelled.
  /// A listener that throws stops nothing.
  void tell(CatalogStep step) {
    if (_ended || scope.isCancelled) return;
    try {
      pass.onStep?.call(step);
    } on Object {
      // The listener's own trouble.
    }
  }

  CatalogSystemReport _report({required bool stopped}) => CatalogSystemReport(
    system: system,
    updated: updated,
    addedRepositories: addedRepositories,
    newPlugins: newPlugins,
    changes: changes,
    failures: failures,
    checked: _written,
    unreached: _unreached,
    stopped: stopped,
  );
}
