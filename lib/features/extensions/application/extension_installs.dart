import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, CatalogFault, ExtensionCancelled;

part 'extension_installs.g.dart';

/// What came of an install that somebody asked for (plan 6C-7).
@immutable
sealed class InstallEnd {
  const InstallEnd();
}

/// It stands installed at [version], from the repository that was asked for.
final class InstallDone extends InstallEnd {
  const InstallDone(this.version);

  final String version;

  @override
  bool operator ==(Object other) =>
      other is InstallDone && other.version == version;

  @override
  int get hashCode => version.hashCode;

  @override
  String toString() => 'InstallDone()';
}

/// Nobody wants it any more: the person took it back, or wished for another copy
/// since, "Install all" was stopped, or the app closes. It is neither done nor a
/// failure, and nobody is told of it.
final class InstallDropped extends InstallEnd {
  const InstallDropped();

  @override
  String toString() => 'InstallDropped()';
}

/// It couldn't be installed, for [fault].
final class InstallFailed extends InstallEnd {
  const InstallFailed(this.fault);

  final CatalogFault fault;

  @override
  bool operator ==(Object other) =>
      other is InstallFailed && other.fault == fault;

  @override
  int get hashCode => fault.hashCode;

  @override
  String toString() => 'InstallFailed(${fault.code?.name})';
}

/// The app's one queue of installs, for every system and every page (plan
/// 6C-7): [atOnce] run at a time, the others wait.
///
/// - **A person's own press goes first:** before all that "Install all" still
///   has waiting ([run], `isOwn`), and after what they pressed before.
/// - **Two presses are one install:** an extension that waits or runs from the
///   same repository isn't fetched twice. Pressed while "Install all" has it
///   waiting, it becomes the person's own, and moves up.
/// - **It belongs to no page** (Ruling 2J-62): each runs under one scope that
///   the app keeps. So leaving a page stops nothing.
/// - **Nothing is fetched for a repository that went** ([giveUp]): its installs
///   give their turns back at once.
/// - **[close] stops everything,** and no failure is told.
///
/// An install begins when it is asked for, and waits for its turn itself
/// (`ExtensionCatalog.install`): so a removal between the two holds.
///
/// A person's add is not one of them: it stays under its form's own scope, which
/// any close of the form cancels (Ruling 2J-23, M13).
final class ExtensionInstalls {
  /// How many run at a time.
  static const int atOnce = 2;

  final CallScope _scope = CallScope();
  bool _isClosed = false;

  /// In the order in which their turn came, and in which it will come. One that
  /// is given up is in neither, though it may not have ended yet: so nobody
  /// joins it.
  final List<_Install> _running = [];
  final List<_Install> _waiting = [];

  /// Runs [install] of [plugin] from the repository stored at [from] when it is
  /// its turn, and completes as it does, its failure included; as cancelled when
  /// it was given up, whatever it failed with then.
  ///
  /// [isOwn] is a person's own press; without it, it waits behind all of those,
  /// and is given up at its turn when [isWanted] says no by then. Asked for by
  /// more than one, it is given up when none of them wants it any more. [onTurn]
  /// is called as its turn comes, which may be at once.
  Future<void> run(
    ExtensionId plugin,
    Future<void> Function(CallScope scope, Future<void> turn) install, {
    required String from,
    bool isOwn = true,
    bool Function()? isWanted,
    void Function()? onTurn,
  }) {
    if (_isClosed) {
      return Future<void>.error(ExtensionCancelled(plugin))..ignore();
    }
    for (final one in [..._running, ..._waiting]) {
      if (one.plugin != plugin || one.from != from) continue;
      one.wishes.add(isWanted);
      if (isOwn && !one.isOwn) {
        one.isOwn = true;
        if (_waiting.remove(one)) _line(one);
      }
      one.tellTurn(onTurn);
      return one.end;
    }
    final one = _Install(
      plugin,
      from,
      scope: CallScope(parent: _scope),
      isOwn: isOwn,
    )..wishes.add(isWanted);
    one.tellTurn(onTurn);
    // For one whose asker doesn't wait for it.
    one.end = _runs(one, install)..ignore();
    _line(one);
    _next();
    return one.end;
  }

  Future<void> _runs(
    _Install one,
    Future<void> Function(CallScope scope, Future<void> turn) install,
  ) async {
    try {
      await Future<void>.sync(() => install(one.scope, one.turn.future));
    } on Object {
      // Nobody wants it any more: that it failed as well is no news.
      if (one.scope.isCancelled) throw ExtensionCancelled(one.plugin);
      rethrow;
    } finally {
      // The app's scope keeps none that is over.
      one.scope.detach();
      _running.remove(one);
      _waiting.remove(one);
      _next();
    }
  }

  /// Puts [one] behind the last of its kind that waits.
  void _line(_Install one) => _waiting.insert(
    one.isOwn
        ? _waiting.takeWhile((other) => other.isOwn).length
        : _waiting.length,
    one,
  );

  void _next() {
    while (!_isClosed && _running.length < atOnce && _waiting.isNotEmpty) {
      final one = _waiting.removeAt(0);
      if (!one.isWanted) {
        one.giveUp();
        continue;
      }
      _running.add(one);
      one.turn.complete();
    }
  }

  /// Gives up every install of [system] from the repository stored at [from],
  /// which has just been removed: those that wait, and those that run, whose
  /// turns go to the next at once. They end as cancelled. Asked for again, it is
  /// another install.
  void giveUp(ExtensionSystem system, {required String from}) {
    for (final one in [..._running, ..._waiting]) {
      if (one.plugin.system != system || one.from != from) continue;
      _running.remove(one);
      _waiting.remove(one);
      one.giveUp();
    }
    _next();
  }

  /// Ends every install, those that wait too: the app is going.
  void close() {
    _isClosed = true;
    _scope.cancel();
    for (final one in _waiting.toList()) {
      one.giveUp();
    }
    _waiting.clear();
  }
}

/// One install that waits or runs.
final class _Install {
  _Install(this.plugin, this.from, {required this.scope, required this.isOwn});

  final ExtensionId plugin;

  /// The stored address of the repository it comes from: it can hold a key.
  final String from;
  final CallScope scope;

  /// Whether each who asked for it still wants it; null for one who always does.
  final List<bool Function()?> wishes = [];

  /// Whether a person pressed it themselves.
  bool isOwn;

  /// Whether anybody still wants it. What a person pressed they do.
  bool get isWanted => isOwn || wishes.any((wish) => wish?.call() ?? true);

  final Completer<void> turn = Completer();
  late final Future<void> end;

  /// Has [onTurn] called when its turn comes; never when it is given up.
  void tellTurn(void Function()? onTurn) {
    if (onTurn == null) return;
    unawaited(
      turn.future.then((_) {
        if (!scope.isCancelled) onTurn();
      }),
    );
  }

  /// Ends it as cancelled: its install wakes, and finds that.
  void giveUp() {
    scope.cancel();
    if (!turn.isCompleted) turn.complete();
  }
}

/// The app's one [ExtensionInstalls], kept alive for the container, so an
/// install outlives the page that started it. It is closed when the container
/// goes, which cancels what still runs.
@Riverpod(keepAlive: true)
ExtensionInstalls extensionInstalls(Ref ref) {
  final installs = ExtensionInstalls();
  ref.onDispose(installs.close);
  return installs;
}
