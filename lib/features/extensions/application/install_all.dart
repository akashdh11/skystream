import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderSubscription;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show ShelfItem, ShelfRepository, ShelfView;
import 'package:skystream/common/data/data_providers.dart'
    show extensionPluginStoreProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/extension_shelves.dart';
import 'package:skystream/features/extensions/application/extension_installs.dart';
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';

part 'install_all.g.dart';

/// How far an "Install all" is, or how it ended.
@immutable
final class InstallAllCount {
  const InstallAllCount({
    required this.total,
    this.installed = 0,
    this.failed = 0,
    this.elsewhere = 0,
    this.isStopped = false,
    this.isOver = false,
  });

  /// How many it is about: those it installed, those that failed, and those it
  /// still has before it.
  final int total;

  final int installed;
  final int failed;

  /// How many it left alone because they are another repository's, or left
  /// settings from there: to install one of those is a question for the person.
  final int elsewhere;

  /// Whether the person stopped it. Those that ran by then finish.
  final bool isStopped;

  /// Whether nothing of it runs any more.
  final bool isOver;

  /// "Installing 3 of 12": the one it is at.
  int get at => math.min(installed + failed + 1, total);

  @override
  bool operator ==(Object other) =>
      other is InstallAllCount &&
      other.total == total &&
      other.installed == installed &&
      other.failed == failed &&
      other.elsewhere == elsewhere &&
      other.isStopped == isStopped &&
      other.isOver == isOver;

  @override
  int get hashCode =>
      Object.hash(total, installed, failed, elsewhere, isStopped, isOver);

  @override
  String toString() =>
      'InstallAllCount($installed installed and $failed failed of $total, '
      '$elsewhere elsewhere${isStopped ? ', stopped' : ''}'
      '${isOver ? ', over' : ''})';
}

/// How an extension stands as "Install all" comes to it.
enum InstallAllTurn {
  /// It is there to install.
  take,

  /// It stands installed from this repository: somebody was faster.
  installed,

  /// A person's own press on it has just failed, and its row says so.
  failed,

  /// It stands installed from another repository.
  elsewhere,

  /// The person took it off, or wants it otherwise.
  leave,

  /// Its repository has gone: there is nothing to go on with.
  gone,
}

/// What a run asks of the app.
typedef InstallAllAsks = ({
  /// How the extension stands now, as its turn comes in the run.
  Future<InstallAllTurn> Function(ExtensionId id) look,

  /// Whether nobody else did anything to it since the run took it. It is asked
  /// at the very moment the install would begin.
  bool Function(ExtensionId id) isFree,

  /// Installs it, unless `isWanted` says no as its turn comes in the app's
  /// queue.
  Future<InstallEnd> Function(
    ExtensionId id, {
    required bool Function() isWanted,
  })
  install,
});

/// One "Install all", from the press until nothing of it runs any more.
///
/// ## Nothing is lost, and nothing is counted twice
///
/// Each extension is in one place at a time, by its id: it waits, is at work, or
/// has ended, in one way. So one that a person installs meanwhile is one install
/// with one end, and what the queue gave up because the run was stopped goes
/// back to those that wait.
///
/// ## A little at a time
///
/// It hands the app's queue no more than runs at once
/// ([ExtensionInstalls.atOnce]), and the next as one ends. So four hundred
/// extensions are four hundred small steps, and as each comes up it is looked at
/// as it stands then, not as it stood at the press.
final class InstallAllRun {
  InstallAllRun(this._asks, {required void Function(InstallAllCount) onStep})
    : _onStep = onStep;

  final InstallAllAsks _asks;
  final void Function(InstallAllCount count) _onStep;

  /// In the page's order.
  List<ExtensionId> _waiting = [];
  Map<ExtensionId, int> _order = const {};
  final Set<ExtensionId> _atWork = {};
  final Set<ExtensionId> _installed = {};
  final Set<ExtensionId> _failed = {};
  final Set<ExtensionId> _elsewhere = {};

  /// How many the page left out by itself.
  int _leftOut = 0;

  bool _isStopped = false;
  bool _isOver = false;
  bool _isGone = false;
  final Completer<InstallAllCount?> _end = Completer();

  /// How it ended; null when there is nothing to tell of it: the repository was
  /// removed under it, or the app closes.
  Future<InstallAllCount?> get end => _end.future;

  bool get isOver => _isOver;

  InstallAllCount get count => InstallAllCount(
    total:
        _installed.length + _failed.length + _atWork.length + _waiting.length,
    installed: _installed.length,
    failed: _failed.length,
    elsewhere: _leftOut + _elsewhere.length,
    isStopped: _isStopped,
    isOver: _isOver,
  );

  /// Takes on [all], what stands to install now, in the page's order: at the
  /// start, and again when "Install all" is pressed after "Stop" while the last
  /// ones still run. What is at work stays so, and what failed is tried again.
  /// [leftOut] are those that aren't among them because another repository's copy
  /// stands there.
  void take(Iterable<ExtensionId> all, {int leftOut = 0}) {
    if (_isOver) return;
    _isStopped = false;
    _leftOut = leftOut;
    _order = {for (final (at, id) in all.indexed) id: at};
    _waiting = [
      for (final id in _order.keys)
        if (!_atWork.contains(id) && !_installed.contains(id)) id,
    ];
    _waiting.forEach(_failed.remove);
    // [leftOut] has them, but for those that wait again.
    _elsewhere.clear();
    _goOn();
  }

  /// [id] was installed after it had failed here, by the person's own Retry: it
  /// is no failure any more, also once this is over.
  void mended(ExtensionId id) {
    if (!_failed.remove(id)) return;
    _installed.add(id);
    _onStep(count);
  }

  bool hasFailed(ExtensionId id) => _failed.contains(id);

  /// Begins nothing more. What runs finishes.
  void stop() {
    if (_isOver || _isStopped) return;
    _isStopped = true;
    _goOn();
  }

  /// The app closes, and with it the queue: nobody is told.
  void close() => _finish(null);

  void _goOn() {
    while (!_isStopped &&
        !_isOver &&
        _atWork.length < ExtensionInstalls.atOnce &&
        _waiting.isNotEmpty) {
      final id = _waiting.removeAt(0);
      _atWork.add(id);
      unawaited(_install(id));
    }
    if (_isOver) return;
    if (_atWork.isEmpty && (_isStopped || _waiting.isEmpty)) {
      return _finish(_isGone ? null : count);
    }
    _onStep(count);
  }

  void _finish(InstallAllCount? told) {
    if (_isOver) return;
    _isOver = true;
    if (told == null) {
      _waiting = [];
      _end.complete(null);
      return;
    }
    final last = count;
    _onStep(last);
    _end.complete(last);
  }

  Future<void> _install(ExtensionId id) async {
    var turn = await _look(id);
    // Whether the queue gave it up because the run was stopped, not because of
    // something that happened to it.
    var isHeld = _isStopped;
    if (turn == InstallAllTurn.take && !isHeld && !_isOver) {
      bool isWanted() {
        isHeld = _isStopped;
        return !_isStopped && !_isOver && _asks.isFree(id);
      }

      switch (await _asks.install(id, isWanted: isWanted)) {
        case InstallDone():
          turn = InstallAllTurn.installed;
        case InstallFailed():
          turn = InstallAllTurn.failed;
        case InstallDropped():
          if (!isHeld && !_isOver) {
            turn = await _look(id);
            // It could be had, and nobody wants it: the person took it back.
            if (turn == InstallAllTurn.take) turn = InstallAllTurn.leave;
          }
      }
    }
    if (_isOver) return;
    _atWork.remove(id);
    switch (turn) {
      case InstallAllTurn.take:
        _putBack(id);
      case InstallAllTurn.installed:
        _installed.add(id);
      case InstallAllTurn.failed:
        _failed.add(id);
      case InstallAllTurn.elsewhere:
        _elsewhere.add(id);
      case InstallAllTurn.leave:
        break;
      case InstallAllTurn.gone:
        _isGone = true;
        _waiting = [];
    }
    _goOn();
  }

  Future<InstallAllTurn> _look(ExtensionId id) async {
    try {
      return await _asks.look(id);
    } on Object {
      // What can't be read can't be installed either.
      return InstallAllTurn.failed;
    }
  }

  /// [id] waits again, at its place.
  void _putBack(ExtensionId id) {
    final at = _order[id];
    // Another list was taken on meanwhile, without it.
    if (at == null) return;
    final next = _waiting.indexWhere((one) => _order[one]! > at);
    _waiting.insert(next < 0 ? _waiting.length : next, id);
  }
}

/// "Install all" on the pages of [system]'s repositories (plan 6C-8): what each
/// is at, by the repository's token, from the press until its page has gone and
/// it is over.
///
/// It belongs to no page: it goes on when the page or the tab is left, and ends
/// with the app. Whoever started it tells the person how it ended
/// ([start]), if the page isn't there to say so ([isShown]).
///
/// It takes what isn't installed from anywhere. **It asks nothing:** what stands
/// installed from another repository it leaves alone and counts
/// ([InstallAllCount.elsewhere]), for taking that over is a swap. What an
/// extension left that was from elsewhere is no reason to leave it out: the
/// install sets it aside, and the new copy can't read it (plan 6C, 6C-13).
///
/// A person's own Install, Remove or Refresh goes before it. An extension that
/// anybody has touched since the press is theirs: installed or failed it counts
/// as that, and removed again it is left alone.
@Riverpod(keepAlive: true)
class InstallAll extends _$InstallAll {
  @override
  Map<String, InstallAllCount> build(ExtensionSystem system) {
    ref.onDispose(() {
      _runs.values.toList().forEach((run) => run.close());
      _runs.clear();
      _ended.clear();
    });
    ref.listen(hubWorksProvider(system), (_, works) => _mend(works));
    return const {};
  }

  final Map<String, InstallAllRun> _runs = {};

  /// The last one of each repository, while its page still says how it ended.
  final Map<String, InstallAllRun> _ended = {};

  /// Tells the runs what the person has put right by themselves.
  void _mend(Map<ExtensionId, HubWork> works) {
    for (final MapEntry(key: repository, value: run)
        in <MapEntry<String, InstallAllRun>>[
          ..._runs.entries,
          ..._ended.entries,
        ]) {
      if (run.count.failed == 0) continue;
      for (final MapEntry(key: id, value: work) in works.entries) {
        if (work is HubWorkDone &&
            work.action == HubAction.install &&
            (work.from == null || work.from == repository) &&
            run.hasFailed(id)) {
          run.mended(id);
        }
      }
    }
  }

  /// The pages that show each repository now.
  final Map<String, Set<Object>> _shownOn = {};

  /// Holds the shelf while something runs: it says whether the repository is
  /// still there.
  ProviderSubscription<AsyncValue<ShelfView>>? _shelf;

  /// Installs [of], what stands to install of the repository with the token
  /// [repository], whose stored address is [url], in the page's order. It
  /// completes when that is over, with how it ended; at once with null when there
  /// is nothing to do or it went on with the one that hasn't ended yet, whose
  /// first caller tells of it. [leftOut] as in [InstallAllRun.take].
  Future<InstallAllCount?> start({
    required String repository,
    required String url,
    required Iterable<ExtensionId> of,
    int leftOut = 0,
  }) async {
    if (ref.read(safeStartDecisionProvider).skipExtensions || of.isEmpty) {
      return null;
    }
    final works = ref.read(hubWorksProvider(system).notifier);
    // What each had to say at the press: anything else is news, and theirs.
    final before = _before[repository] ??= {};
    final now = ref.read(hubWorksProvider(system));
    for (final id in of) {
      before[id] = now[id];
    }
    final running = _runs[repository];
    if (running != null && !running.isOver) {
      running.take(of, leftOut: leftOut);
      return null;
    }
    // The lint warns that a provider kept alive keeps an auto-dispose one alive
    // through this: that is what is wanted here, until nothing runs any more.
    // ignore: riverpod_lint/only_use_keep_alive_inside_keep_alive
    _shelf ??= ref.listen(extensionShelfProvider(system), (_, _) {});
    _ended.remove(repository);
    final run = _runs[repository] = InstallAllRun((
      look: (id) => _look(id, repository: repository, url: url, before: before),
      isFree: (id) => _isUntouched(id, before),
      install: (id, {required isWanted}) => works.install(
        id,
        url: url,
        from: repository,
        version: _versionOf(id, repository),
        isOwn: false,
        isWanted: isWanted,
      ),
    ), onStep: (count) => _tell(repository, count));
    run.take(of, leftOut: leftOut);
    final end = await run.end;
    if (!ref.mounted) return null;
    // With no page of it open, nobody has told what a person mended meanwhile.
    _mend(ref.read(hubWorksProvider(system)));
    // Unless the next one has begun since.
    if (identical(_runs[repository], run)) {
      _runs.remove(repository);
      _before.remove(repository);
      if (end == null || !isShown(repository)) {
        _forget(repository);
      } else {
        _ended[repository] = run;
      }
    }
    if (_runs.isEmpty) {
      _shelf?.close();
      _shelf = null;
    }
    return end == null ? null : run.count;
  }

  /// "Stop": the two that run finish.
  void stop(String repository) => _runs[repository]?.stop();

  /// The repository with the token [repository] was removed: nothing goes on, and
  /// nobody is told how far it had come.
  void giveUp(String repository) => _runs[repository]?.close();

  /// [page] shows the repository with the token [repository] to the person now,
  /// or doesn't any more. How an "Install all" ended is said there until no page
  /// does.
  void shows(Object page, String repository, {required bool isShown}) {
    final pages = _shownOn[repository] ??= {};
    if (isShown) {
      pages.add(page);
      return;
    }
    pages.remove(page);
    if (pages.isNotEmpty) return;
    // A page that takes this one's place in the same moment, as a window turns,
    // goes on with the visit.
    scheduleMicrotask(() {
      if (!ref.mounted || this.isShown(repository)) return;
      _shownOn.remove(repository);
      if (state[repository]?.isOver ?? false) _forget(repository);
    });
  }

  bool isShown(String repository) => _shownOn[repository]?.isNotEmpty ?? false;

  final Map<String, Map<ExtensionId, HubWork?>> _before = {};

  /// Whether nobody is at [id], or was since the press.
  bool _isUntouched(ExtensionId id, Map<ExtensionId, HubWork?> before) {
    if (!ref.mounted) return false;
    final work = ref.read(hubWorksProvider(system))[id];
    return work is! HubWorkRuns && work == before[id];
  }

  Future<InstallAllTurn> _look(
    ExtensionId id, {
    required String repository,
    required String url,
    required Map<ExtensionId, HubWork?> before,
  }) async {
    if (!ref.mounted) return InstallAllTurn.gone;
    final lists = _shelf?.read().value?.repositories;
    if (lists != null && !lists.any((one) => one.token == repository)) {
      return InstallAllTurn.gone;
    }
    if (!_isUntouched(id, before)) {
      final said = _saidBy(ref.read(hubWorksProvider(system))[id], repository);
      if (said != null) return said;
    }
    final row = await ref.read(extensionPluginStoreProvider).get(id);
    if (row?.installedVersion == null) return InstallAllTurn.take;
    return row?.repositoryUrl == url
        ? InstallAllTurn.installed
        : InstallAllTurn.elsewhere;
  }

  /// What a person's [work] on an extension since the press makes of it here;
  /// null when the store has to say.
  static InstallAllTurn? _saidBy(HubWork? work, String repository) {
    if (work == null) return null;
    final isInstall =
        work.action == HubAction.install || work.action == HubAction.update;
    final isFromHere = work.from == null || work.from == repository;
    return switch (work) {
      // It is the same install, with one end for both.
      HubWorkRuns() when isInstall && isFromHere => InstallAllTurn.take,
      HubWorkFailed() when isInstall && isFromHere => InstallAllTurn.failed,
      HubWorkDone(action: HubAction.remove) => InstallAllTurn.leave,
      HubWorkDone() => null,
      HubWorkRuns() || HubWorkFailed() =>
        isInstall ? InstallAllTurn.elsewhere : InstallAllTurn.leave,
    };
  }

  String? _versionOf(ExtensionId id, String repository) {
    for (final one
        in _shelf?.read().value?.repositories ?? const <ShelfRepository>[]) {
      if (one.token != repository) continue;
      for (final item in one.items ?? const <ShelfItem>[]) {
        if (item.id == id) return item.version;
      }
    }
    return null;
  }

  void _tell(String repository, InstallAllCount count) {
    if (!ref.mounted || state[repository] == count) return;
    state = Map.unmodifiable({...state, repository: count});
  }

  void _forget(String repository) {
    _ended.remove(repository);
    if (!state.containsKey(repository)) return;
    state = Map.unmodifiable({...state}..remove(repository));
  }
}
