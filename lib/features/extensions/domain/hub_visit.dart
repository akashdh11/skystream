import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_extensions/sky_extensions.dart'
    show ShelfInstalled, ShelfItem, ShelfView;
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_search.dart';

/// Whether the passes going from [before] to [now] end the visit (6C-R8): a
/// check the person started is over, and the page still stands [atTop]. They
/// asked for the new state. What else ends one the page knows by itself: the
/// query changes, a repository's page opens, the hub is left, the tab is
/// switched.
bool hubVisitEnds({
  required HubPass before,
  required HubPass now,
  required bool atTop,
}) {
  final last = now.last;
  return atTop &&
      last != null &&
      last != before.last &&
      last.asker == HubAsker.person &&
      !last.stopped;
}

/// What a visit has seen happen to an extension.
enum HubDone { installed, updated, removed, saved }

/// The last thing that happened to one extension in a visit, whoever did it.
@immutable
final class HubHappened {
  const HubHappened(this.done, {this.version, this.from});

  final HubDone done;

  /// The version it was updated to.
  final String? version;

  /// The token of the repository the copy came from, where it is known.
  final String? from;
}

/// One visit to the list of what is installed, to a repository's page or to what
/// a search found (6C-R8): which extensions stand where, and what has happened
/// since it began. **A row keeps its place:** what is installed, updated,
/// switched off or removed stays where it stands, and what is added goes to the
/// end of its section. The repositories have an order of their own (`HubOrder`).
///
/// What happened is read off the shelf: the difference between two steps of it.
/// So it is the same for a person's work and for a pass's. A person's work that
/// is done says so at once, for the shelf reads a moment longer.
///
/// Where nothing is installed one by one (`HubSystem.installs`), what is on
/// stands under Installed, and one that is switched off keeps its place there.
/// What a check brought there is the pass's to say (`HubFacts.changed`).
final class HubVisit {
  HubVisit._({
    required this.installed,
    required this.listed,
    required this.repositories,
    required this.now,
    required this._happened,
    required this._answered,
    required this._gone,
    required this._read,
    required this._work,
    required this._found,
    required this._installs,
  });

  /// The rows under Installed: what waits for the person first, then A to Z.
  final List<ExtensionId> installed;

  /// The rows a search found in the repositories.
  final List<HubListing> listed;

  /// The tokens of the repositories and the collections it found.
  final List<String> repositories;

  /// What is installed now.
  final Map<ExtensionId, ShelfInstalled> now;

  final Map<ExtensionId, HubHappened> _happened;

  /// What was installed when a person's work on it was done: as long as the
  /// shelf shows that very row, it hasn't read what the work changed.
  final Map<ExtensionId, ShelfInstalled?> _answered;
  final Map<ExtensionId, ShelfInstalled> _gone;
  final List<ShelfInstalled> _read;
  final Map<ExtensionId, HubWork> _work;
  final HubFound? _found;
  final bool _installs;

  /// What happened to [id] in this visit; null for nothing.
  HubHappened? happenedTo(ExtensionId id) => _happened[id];

  /// What [id] was before it was removed in this visit.
  ShelfInstalled? goneOf(ExtensionId id) => _gone[id];

  /// Whether the shelf still shows [one] as it was before a person's work on
  /// it, which is done.
  bool isBehind(ShelfInstalled one) =>
      _answered.isNotEmpty && identical(_answered[one.item.id], one);

  /// The visit one step on, or, without [last] or with another query, a new
  /// one. [found] is what a search found, null for all that is installed, and
  /// [installs] is the system's (`HubSystem.installs`).
  static HubVisit step({
    required ShelfView shelf,
    required HubFacts facts,
    required HubSites sites,
    HubVisit? last,
    HubFound? found,
    bool installs = true,
  }) => last == null || last._found?.query != found?.query
      ? _begin(shelf, facts, sites, found, installs)
      : last._next(shelf, facts, found);

  static HubVisit _begin(
    ShelfView shelf,
    HubFacts facts,
    HubSites sites,
    HubFound? found,
    bool installs,
  ) {
    final now = {for (final one in shelf.installed) one.item.id: one};
    return HubVisit._(
      installed: found?.installed ?? _byNeed(shelf.installed, facts, sites),
      listed: found?.listed ?? const [],
      repositories: found?.repositories ?? const [],
      now: now,
      happened: const {},
      answered: const {},
      gone: const {},
      read: shelf.installed,
      // What was done before the visit is not said in it.
      work: facts.work,
      found: found,
      installs: installs,
    );
  }

  HubVisit _next(ShelfView shelf, HubFacts facts, HubFound? found) {
    final read = identical(shelf.installed, _read);
    final now = read
        ? this.now
        : {for (final one in shelf.installed) one.item.id: one};
    final (:happened, :answered, :gone) = _whatHappened(
      now,
      facts.work,
      read: read,
    );
    return HubVisit._(
      installed: read && identical(found, _found)
          ? installed
          : _withInstalled(now, found),
      listed: found == null || identical(found, _found)
          ? listed
          : _withListed(now, found),
      repositories: found == null || identical(found, _found)
          ? repositories
          : _with(repositories, found.repositories),
      now: now,
      happened: happened,
      answered: answered,
      gone: gone,
      read: shelf.installed,
      work: facts.work,
      found: found,
      installs: _installs,
    );
  }

  ({
    Map<ExtensionId, HubHappened> happened,
    Map<ExtensionId, ShelfInstalled?> answered,
    Map<ExtensionId, ShelfInstalled> gone,
  })
  _whatHappened(
    Map<ExtensionId, ShelfInstalled> now,
    Map<ExtensionId, HubWork> work, {
    required bool read,
  }) {
    if (read && identical(work, _work)) {
      return (happened: _happened, answered: _answered, gone: _gone);
    }
    final happened = {..._happened};
    final answered = {..._answered};
    final gone = {..._gone};
    if (!read) {
      for (final MapEntry(key: id, value: one) in now.entries) {
        final before = this.now[id];
        final behind =
            _answered.containsKey(id) && identical(_answered[id], before);
        answered.remove(id);
        if (!_installs) {
          // Off and on again, it is what it was. A new version is the pass's to
          // tell.
          if (before == null) happened.remove(id);
          continue;
        }
        final from = one.fromOwn ? one.repository : null;
        if (before == null) {
          happened[id] = HubHappened(HubDone.installed, from: from);
        } else if (before.version != one.version) {
          // The shelf caught up with work that has said already what it was.
          if (behind && happened.containsKey(id)) continue;
          happened[id] =
              before.fromOwn && from != null && before.repository != from
              ? HubHappened(HubDone.installed, from: from)
              : HubHappened(HubDone.updated, version: one.version, from: from);
        } else if (before.enabled != one.enabled) {
          // The switch is the last thing that happened: its row says "Off".
          happened.remove(id);
        }
      }
      for (final MapEntry(key: id, value: one) in this.now.entries) {
        if (now.containsKey(id)) continue;
        answered.remove(id);
        gone[id] = one;
        if (!_installs) {
          happened.remove(id);
          continue;
        }
        happened[id] = HubHappened(
          HubDone.removed,
          from: one.fromOwn ? one.repository : null,
        );
      }
    }
    for (final MapEntry(key: id, value: work) in work.entries) {
      if (work is! HubWorkDone || work == _work[id]) continue;
      final one = now[id];
      if (!_shows(one, work)) answered[id] = one;
      final from =
          work.from ?? (one != null && one.fromOwn ? one.repository : null);
      switch (work.action) {
        case HubAction.install:
          happened[id] = HubHappened(HubDone.installed, from: from);
        case HubAction.update:
          final version = work.version ?? one?.version;
          happened[id] = HubHappened(
            HubDone.updated,
            version: version,
            from: from,
          );
        case HubAction.remove:
          happened[id] = HubHappened(HubDone.removed, from: from);
        case HubAction.load:
          happened.remove(id);
        case HubAction.save:
          happened[id] = HubHappened(HubDone.saved, from: from);
      }
    }
    return (happened: happened, answered: answered, gone: gone);
  }

  /// Whether the shelf has read what [work] did already: [one] is it.
  static bool _shows(ShelfInstalled? one, HubWorkDone work) =>
      switch (work.action) {
        HubAction.remove => one == null,
        HubAction.load => one?.failure == null,
        // The shelf says nothing of it.
        HubAction.save => true,
        HubAction.install || HubAction.update =>
          one != null &&
              !one.filesMissing &&
              one.version == work.version &&
              (work.from == null ||
                  (one.fromOwn && one.repository == work.from)),
      };

  List<ExtensionId> _withInstalled(
    Map<ExtensionId, ShelfInstalled> now,
    HubFound? found,
  ) {
    final standing = {
      ...installed,
      // Installed from where it stands: it says so there.
      for (final one in listed)
        if (now[one.id] case final copy?
            when copy.fromOwn && copy.repository == one.repository)
          one.id,
    };
    return _with(installed, found?.installed ?? now.keys, standing: standing);
  }

  List<HubListing> _withListed(
    Map<ExtensionId, ShelfInstalled> now,
    HubFound found,
  ) {
    // One that was removed in this visit stands under Installed, and offers
    // itself again in its detail.
    final gone = {
      for (final id in installed)
        if (!now.containsKey(id)) id,
    };
    return _with(
      listed,
      gone.isEmpty
          ? found.listed
          : found.listed.where((one) => !gone.contains(one.id)),
    );
  }

  /// [rows] as they stand, and at their end what of [now] stands nowhere, in
  /// [standing], which is [rows] when it isn't given; [rows] itself when that is
  /// nothing.
  static List<T> _with<T>(List<T> rows, Iterable<T> now, {Set<T>? standing}) {
    final there = standing ?? rows.toSet();
    final more = [
      for (final one in now)
        if (!there.contains(one)) one,
    ];
    return more.isEmpty ? rows : [...rows, ...more];
  }

  /// What waits for the person, then the rest, each by name.
  static List<ExtensionId> _byNeed(
    List<ShelfInstalled> installed,
    HubFacts facts,
    HubSites sites,
  ) {
    final waiting = <ShelfItem>[];
    final rest = <ShelfItem>[];
    for (final one in installed) {
      (facts.waitsForPerson(one, sites) ? waiting : rest).add(one.item);
    }
    return [
      for (final item in _byName(waiting)) item.id,
      for (final item in _byName(rest)) item.id,
    ];
  }

  /// [items] by name, then by id; the same list when it is in order already, as
  /// the shelf's are but for some of one name.
  static List<ShelfItem> _byName(List<ShelfItem> items) {
    if (items.length < 2) return items;
    final named = [for (final item in items) (hubSortName(item), item)];
    int compare((String, ShelfItem) a, (String, ShelfItem) b) =>
        compareHubNames(a.$1, a.$2.id, b.$1, b.$2.id);
    for (var i = 1; i < named.length; i++) {
      if (compare(named[i - 1], named[i]) > 0) {
        named.sort(compare);
        return [for (final (_, item) in named) item];
      }
    }
    return items;
  }
}
