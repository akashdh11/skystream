/// How many of one slot's fetches are in flight at once (Ruling 2E-82), for
/// a slot of either kind: a SkyStream package's `http_request` and each of
/// its `http_parallel`'s, and every `fetch` of a Nuvio run.
///
/// Each body is read whole on the main isolate before it crosses to the
/// worker, so a plugin that fans out to many hosts would hold every partial
/// body there at once, and one that sends many requests to one host would
/// take every connection the app's client keeps for it. A slot's fetches go
/// through one [FetchLimiter], which keeps at most [kSlotFetchesInFlight] of
/// them in flight, [kHostFetchesInFlight] to one host.
library;

import 'dart:async';

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;

import '../../model/extension_failure.dart';
import '../../scheduler/call_scope.dart';

/// The most of one slot's fetches in flight at once.
const int kSlotFetchesInFlight = 8;

/// The most of one slot's fetches in flight to one host at once: the app's
/// client keeps 6 connections a host (`SkyHttpConfig`), so the app keeps 2.
const int kHostFetchesInFlight = 4;

/// One slot's fetches in flight (Ruling 2E-82): at most [maxInFlight] at
/// once, and [maxPerHost] to one host.
///
/// A fetch with no room waits, in arrival order: when a place frees, the
/// first waiter whose host has room goes first, so a waiter for a full host
/// never holds back one for another. A waiter holds nothing while it waits,
/// a run clock's hold included: it has sent nothing yet. Its scope's cancel
/// takes it out at once, and [close] fails every waiter, both as
/// [ExtensionCancelled].
final class FetchLimiter {
  /// The limiter of [owner]'s slot.
  FetchLimiter(
    this.owner, {
    this.maxInFlight = kSlotFetchesInFlight,
    this.maxPerHost = kHostFetchesInFlight,
  });

  /// The package, or the scraper, whose slot this is.
  final ExtensionId owner;

  final int maxInFlight;
  final int maxPerHost;

  /// The fetches in flight, all hosts together and by host.
  int _inFlight = 0;
  final _byHost = <String, int>{};

  /// The fetches waiting for a place, in arrival order.
  final _waiting = <_Waiter>[];

  bool _closed = false;

  /// The fetches in flight now, for tests.
  @visibleForTesting
  int get debugInFlight => _inFlight;

  /// The fetches waiting now, for tests.
  @visibleForTesting
  int get debugWaiting => _waiting.length;

  /// Runs [fetch] once it has a place among the slot's fetches in flight, to
  /// [host], and gives the place back however it ends. While it waits for
  /// one, a cancel of [scope], or [close], ends it as [ExtensionCancelled],
  /// and [fetch] never runs. A closed limiter runs nothing.
  Future<T> run<T>(
    String host,
    CallScope scope,
    Future<T> Function() fetch,
  ) async {
    await _take(host, scope);
    try {
      return await fetch();
    } finally {
      _give(host);
    }
  }

  /// Fails every fetch still waiting as [ExtensionCancelled], and every later
  /// one: the slot has closed. The fetches in flight end with their own
  /// scopes. Closing again does nothing.
  void close() {
    if (_closed) return;
    _closed = true;
    final waiting = [..._waiting];
    _waiting.clear();
    for (final waiter in waiting) {
      waiter.fail(ExtensionCancelled(owner));
    }
  }

  /// A place for a fetch to [host]: at once when there is room, else once a
  /// place frees and no waiter before it can take one.
  Future<void> _take(String host, CallScope scope) {
    if (_closed || scope.isCancelled) {
      return Future.error(ExtensionCancelled(owner));
    }
    // Every waiter is held back by a full slot or a full host, so a fetch
    // with room in both overtakes none that could go.
    if (_inFlight < maxInFlight && (_byHost[host] ?? 0) < maxPerHost) {
      _hold(host);
      return Future.value();
    }
    // Its own scope, detached once it is answered: [scope] can be a whole
    // slot's, and keeps nothing of a waiter that is over.
    final waiter = _Waiter(host, CallScope(parent: scope));
    _waiting.add(waiter);
    unawaited(
      waiter.scope.whenCancelled.then((_) {
        if (_waiting.remove(waiter)) waiter.fail(ExtensionCancelled(owner));
      }),
    );
    return waiter.done.future;
  }

  void _hold(String host) {
    _inFlight++;
    _byHost[host] = (_byHost[host] ?? 0) + 1;
  }

  /// Gives back a place of [host]'s, and lets the waiters that now have room
  /// go, the first first.
  void _give(String host) {
    _inFlight--;
    final left = (_byHost[host] ?? 1) - 1;
    if (left <= 0) {
      _byHost.remove(host);
    } else {
      _byHost[host] = left;
    }
    for (var i = 0; i < _waiting.length && _inFlight < maxInFlight;) {
      final waiter = _waiting[i];
      // Cancelled, and not yet told: a scope's cancel reaches its waiter a
      // moment later, and the place must not go to it meanwhile.
      if (waiter.scope.isCancelled) {
        _waiting.removeAt(i);
        waiter.fail(ExtensionCancelled(owner));
        continue;
      }
      if ((_byHost[waiter.host] ?? 0) >= maxPerHost) {
        i++;
        continue;
      }
      _waiting.removeAt(i);
      _hold(waiter.host);
      waiter.go();
    }
  }
}

/// A fetch waiting for a place.
final class _Waiter {
  _Waiter(this.host, this.scope);

  final String host;

  /// The waiter's own scope, a child of its fetch's.
  final CallScope scope;

  final done = Completer<void>();

  void go() {
    scope.detach();
    if (!done.isCompleted) done.complete();
  }

  void fail(ExtensionFailure failure) {
    scope.detach();
    if (!done.isCompleted) done.completeError(failure);
  }
}
