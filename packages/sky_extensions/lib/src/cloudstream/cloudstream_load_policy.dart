/// Which loaded CloudStream plugins may be unloaded (plan 2F-4, Ruling 2F-5).
///
/// Pure bookkeeping: it makes no engine call. The runtime tells it what
/// happens, asks what may go, and acts on the answer, because the engine's
/// unload does not wait and closes a plugin's jar under a running call.
library;

import 'dart:collection';

import 'package:clock/clock.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, RamClass;

/// How many plugins stay loaded on a device of [ramClass]: 6, 12 or 24.
int cloudStreamLoadedPluginLimit(RamClass ramClass) => switch (ramClass) {
  RamClass.low => 6,
  RamClass.mid => 12,
  RamClass.high => 24,
};

/// The loaded set: least recently used, in-use rules, idle time and pressure.
///
/// A plugin is in use while it loads, a call is in flight for it, one of its
/// screens is open, a stream plays through its interceptor, or it is
/// extractor-only and a `loadLinks` is pending. A plugin in use is never
/// chosen, so the count may pass [maxLoaded] while it is busy.
///
/// The cap counts the plugins loaded or loading (Ruling 2F-93): a load under
/// way holds its place as a loaded plugin does. A call's load waits for room
/// ([fits]), and what passed the cap while busy comes back to it as its uses
/// end ([overCap]). A plugin kept in use only by calls that linger
/// ([callLingers]) holds no place under it (Ruling 2F-101), though it stays
/// in use.
final class CloudStreamLoadPolicy {
  /// [maxLoaded] is the cap. [idleUnload] is how long a plugin may go unused.
  /// The idle time reads [clock].
  CloudStreamLoadPolicy({
    required this.maxLoaded,
    this.idleUnload = const Duration(minutes: 10),
    Clock? clock,
  }) : _clock = clock ?? const Clock();

  /// The most plugins that stay loaded.
  final int maxLoaded;

  /// How long a loaded plugin may go unused before [idleExpired] names it.
  final Duration idleUnload;

  final Clock _clock;

  /// Every plugin used lately, least recently used first. A plugin not loaded
  /// may be here too, so a [touched] one keeps its place; it is never chosen.
  /// Keys move by removing and putting them back, never by `removeWhere`.
  final LinkedHashMap<ExtensionId, DateTime> _lastUsed =
      LinkedHashMap<ExtensionId, DateTime>();

  final Set<ExtensionId> _loaded = <ExtensionId>{};
  final Set<ExtensionId> _extractorOnly = <ExtensionId>{};
  final Map<ExtensionId, int> _loading = <ExtensionId, int>{};
  final Map<ExtensionId, int> _calls = <ExtensionId, int>{};
  final Map<ExtensionId, int> _sessions = <ExtensionId, int>{};
  int _links = 0;

  /// The calls among [_calls] that linger, and the pending links among
  /// [_links] that are theirs.
  final Map<ExtensionId, int> _lingering = <ExtensionId, int>{};
  int _lingeringLinks = 0;

  /// Nothing is loaded.
  bool get empty => _loaded.isEmpty;

  /// [id] is loaded now. That counts as a use.
  void loaded(ExtensionId id) {
    _loaded.add(id);
    touched(id);
  }

  /// [id] is unloaded. Its recency is forgotten, but its call and session
  /// counts survive, so a call or a screen still in flight when the engine
  /// unloads it (an engine death, say) balances when its end arrives later.
  void unloaded(ExtensionId id) {
    _loaded.remove(id);
    _lastUsed.remove(id);
  }

  /// [id] was used: it becomes the most recently used, and its idle time
  /// starts again. It need not be loaded.
  void touched(ExtensionId id) {
    _lastUsed.remove(id);
    _lastUsed[id] = _clock.now();
  }

  /// A load of [id] is under way: it is in use, and holds its place under
  /// the cap, until [loadEnded].
  void loadStarted(ExtensionId id) {
    _loading[id] = (_loading[id] ?? 0) + 1;
    touched(id);
  }

  /// A load of [id] ended, loaded or not. Its idle time starts now.
  void loadEnded(ExtensionId id) {
    if (!_decrement(_loading, id)) return;
    touched(id);
  }

  /// A call for [id] is in flight.
  void callStarted(ExtensionId id) {
    _calls[id] = (_calls[id] ?? 0) + 1;
    touched(id);
  }

  /// A call for [id] ended. Its idle time starts now.
  void callEnded(ExtensionId id) {
    if (!_decrement(_calls, id)) return;
    touched(id);
  }

  /// A call of [id] in flight lingers (Ruling 2F-101): its caller gave up on
  /// it, the scheduler's grace after that has passed, and the engine has not
  /// answered it. It stays in use, and so do the extractor-only plugins its
  /// [links] keep, but they hold no place under the cap for it until it ends
  /// ([lingerEnded], then its [callEnded]).
  void callLingers(ExtensionId id, {bool links = false}) {
    _lingering[id] = (_lingering[id] ?? 0) + 1;
    if (links) _lingeringLinks++;
  }

  /// A lingering call of [id] ended at last: before its [callEnded], and its
  /// [linksEnded] when it had [links].
  void lingerEnded(ExtensionId id, {bool links = false}) {
    if (!_decrement(_lingering, id)) return;
    if (links && _lingeringLinks > 0) _lingeringLinks--;
  }

  /// One of [id]'s screens opened, or a stream that plays through it began.
  void sessionOpened(ExtensionId id) {
    _sessions[id] = (_sessions[id] ?? 0) + 1;
    touched(id);
  }

  /// One of [id]'s screens closed, or such a stream ended. Its idle time
  /// starts now.
  void sessionClosed(ExtensionId id) {
    if (!_decrement(_sessions, id)) return;
    touched(id);
  }

  /// A `loadLinks` is pending.
  void linksStarted() => _links++;

  /// A `loadLinks` ended. When the last pending one ends, every loaded
  /// extractor-only plugin's idle time starts now, so one held through a long
  /// `loadLinks` is not idle the moment it ends.
  void linksEnded() {
    assert(_links > 0, 'linksEnded without linksStarted');
    if (_links <= 0) return;
    _links--;
    if (_links > 0) return;
    for (final id in _extractorOnly) {
      if (_loaded.contains(id)) touched(id);
    }
  }

  /// Marks [id] as extractor-only (or not). Only such a plugin is in use for
  /// a pending `loadLinks`.
  void markExtractorOnly(ExtensionId id, bool value) {
    if (value) {
      _extractorOnly.add(id);
    } else {
      _extractorOnly.remove(id);
    }
  }

  /// Whether [id] must stay loaded.
  bool inUse(ExtensionId id) =>
      (_loading[id] ?? 0) > 0 ||
      (_calls[id] ?? 0) > 0 ||
      (_sessions[id] ?? 0) > 0 ||
      (_links > 0 && _extractorOnly.contains(id));

  /// The least recently used plugins not in use, enough to bring the count of
  /// the others loaded or loading to `maxLoaded - 1` before [incoming] loads,
  /// oldest first. It is fewer when the rest are in use, and never holds
  /// [incoming].
  List<ExtensionId> evictFor(ExtensionId incoming) {
    final need = _held(except: incoming) - (maxLoaded - 1);
    if (need <= 0) return const [];
    return [
      for (final id in _idleCandidates())
        if (id != incoming) id,
    ].take(need).toList();
  }

  /// Whether a load of [incoming] fits under the cap now: there is room for
  /// it among the plugins loaded or loading, or [evictFor] makes it (Ruling
  /// 2F-93). A call's load that doesn't fit waits for a use to end.
  bool fits(ExtensionId incoming) {
    final need = _held(except: incoming) - (maxLoaded - 1);
    if (need <= 0) return true;
    return _idleCandidates().where((id) => id != incoming).take(need).length ==
        need;
  }

  /// The least recently used plugins not in use, enough to bring the plugins
  /// loaded or loading back to [maxLoaded], oldest first: what passed the cap
  /// while in use, once it no longer is (Ruling 2F-93).
  List<ExtensionId> overCap() {
    final need = _held() - maxLoaded;
    if (need <= 0) return const [];
    return _idleCandidates().take(need).toList();
  }

  /// How many plugins are loaded or loading, [except] one: a reload of a
  /// loaded plugin counts once, and one only lingering calls keep in use
  /// counts not at all.
  int _held({ExtensionId? except}) => {
    ..._loaded,
    ..._loading.keys,
  }.where((id) => id != except && !_lingersOnly(id)).length;

  /// Whether only lingering calls keep [id] in use: its calls, or the pending
  /// links that keep it when it is extractor-only, are theirs alone.
  bool _lingersOnly(ExtensionId id) {
    if ((_loading[id] ?? 0) > 0 || (_sessions[id] ?? 0) > 0) return false;
    final lingering = _lingering[id] ?? 0;
    if ((_calls[id] ?? 0) > lingering) return false;
    final linked = _links > 0 && _extractorOnly.contains(id);
    if (linked && _links > _lingeringLinks) return false;
    return lingering > 0 || linked;
  }

  /// Loaded plugins not in use and untouched for [idleUnload], oldest first.
  List<ExtensionId> idleExpired() {
    final now = _clock.now();
    return [
      for (final entry in _lastUsed.entries)
        if (_loaded.contains(entry.key) &&
            !inUse(entry.key) &&
            now.difference(entry.value) >= idleUnload)
          entry.key,
    ];
  }

  /// Every loaded plugin not in use, oldest first.
  List<ExtensionId> onCritical() => _idleCandidates().toList();

  /// Loaded plugins not in use, least recently used first. One loaded and
  /// never touched since sits where [loaded] put it, so ties keep load order.
  Iterable<ExtensionId> _idleCandidates() sync* {
    for (final id in _lastUsed.keys) {
      if (_loaded.contains(id) && !inUse(id)) yield id;
    }
  }

  bool _decrement(Map<ExtensionId, int> counts, ExtensionId id) {
    final n = counts[id] ?? 0;
    assert(n > 0, 'an end without a start for $id');
    if (n <= 0) return false;
    if (n == 1) {
      counts.remove(id);
    } else {
      counts[id] = n - 1;
    }
    return true;
  }
}
