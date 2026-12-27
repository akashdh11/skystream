/// What stands on Stremio's page (plan 6G, §4): the person's add-ons in the order
/// they are asked in, and what Stremio's directory lists. Values alone, whose
/// texts name an add-on by its token: its address can hold a key (R8).
library;

import 'package:flutter/foundation.dart'
    show immutable, listEquals, mapEquals, setEquals;
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CatalogFault,
        ShelfItem,
        ShelfRepository,
        StremioBuiltIns,
        StremioCommunityAddon,
        StremioDirectory;
import 'package:skystream/common/extensions/adult_types.dart' show isAdultType;
import 'package:skystream/features/extensions/domain/fault_way.dart'
    show faultNow;
import 'package:skystream/features/extensions/domain/hub_facts.dart'
    show HubSites, HubWork, HubWorkRuns;
import 'package:skystream/features/extensions/domain/hub_filter.dart'
    show hubKindOf;
import 'package:skystream/features/extensions/domain/hub_rows.dart'
    show HubAtSite;

/// How it stands with an add-on: the third line of its row, and the first thing
/// its detail says.
@immutable
sealed class StremioNote {
  const StremioNote();
}

/// It was removed in this visit, and can be added again.
final class StremioRemoved extends StremioNote {
  const StremioRemoved();

  @override
  bool operator ==(Object other) => other is StremioRemoved;

  @override
  int get hashCode => (StremioRemoved).hashCode;
}

/// It is being asked how it is.
final class StremioAsked extends StremioNote {
  const StremioAsked();

  @override
  bool operator ==(Object other) => other is StremioAsked;

  @override
  int get hashCode => (StremioAsked).hashCode;
}

/// It is switched off. With [helps] it is Cinemeta, which gives the others
/// details and search all the same (6G-R7). It can be asked how it is all the
/// same: [last] is what came of that, a [StremioNoAnswer] or a
/// [StremioAnswered], for its detail.
final class StremioOff extends StremioNote {
  const StremioOff({this.helps = false, this.last});

  final bool helps;
  final StremioNote? last;

  @override
  bool operator ==(Object other) =>
      other is StremioOff && other.helps == helps && other.last == last;

  @override
  int get hashCode => Object.hash(StremioOff, helps, last);
}

/// It answers nothing before it is set up on its website (6G-R10).
final class StremioNeedsSetup extends StremioNote {
  const StremioNeedsSetup();

  @override
  bool operator ==(Object other) => other is StremioNeedsSetup;

  @override
  int get hashCode => (StremioNeedsSetup).hashCode;
}

/// Its site wants to see a person first.
final class StremioAtSite extends StremioNote {
  const StremioAtSite(this.at);

  final HubAtSite at;

  @override
  bool operator ==(Object other) => other is StremioAtSite && other.at == at;

  @override
  int get hashCode => Object.hash(StremioAtSite, at);
}

/// The last check of it failed, for [fault], and when that was (6G-R12).
final class StremioNoAnswer extends StremioNote {
  const StremioNoAnswer(this.fault, {this.at});

  final CatalogFault fault;
  final DateTime? at;

  @override
  bool operator ==(Object other) =>
      other is StremioNoAnswer && other.fault == fault && other.at == at;

  @override
  int get hashCode => Object.hash(StremioNoAnswer, fault, at);
}

/// It answered the last check of it.
final class StremioAnswered extends StremioNote {
  const StremioAnswered(this.at);

  final DateTime at;

  @override
  bool operator ==(Object other) => other is StremioAnswered && other.at == at;

  @override
  int get hashCode => Object.hash(StremioAnswered, at);
}

/// One of the person's add-ons.
@immutable
final class StremioAddonRow {
  const StremioAddonRow({
    required this.token,
    required this.id,
    required this.name,
    required this.isOn,
    this.item,
    this.host,
    this.checkedAt,
    this.note,
    this.isGone = false,
    this.isBusy = false,
  });

  /// [one] as the page shows it.
  ///
  /// [switchedTo] is what the person has just switched it to, which the store
  /// doesn't say yet. [isAsked] says that it is being asked now,
  /// [cinemetaHelps] whether Cinemeta may help the others, and [wantsSignIn]
  /// whether the Wi-Fi wants a sign-in first ([faultNow]).
  factory StremioAddonRow.of(
    ShelfRepository one, {
    required HubSites sites,
    required bool cinemetaHelps,
    bool? switchedTo,
    bool isAsked = false,
    bool isBusy = false,
    bool wantsSignIn = false,
  }) {
    final item = one.items?.firstOrNull;
    final isOn = switchedTo ?? one.enabled;
    final site = sites.before(one);
    final last = switch ((one.fault, one.checkedAt)) {
      (final fault?, final at) => StremioNoAnswer(
        faultNow(fault, wantsSignIn: wantsSignIn),
        at: at,
      ),
      (null, final at?) => StremioAnswered(at),
      (null, null) => null,
    };
    return StremioAddonRow(
      token: one.token,
      id: ExtensionIds.stremio(one.url),
      name: item?.name ?? one.name ?? one.host ?? '',
      isOn: isOn,
      item: item,
      host: one.host,
      checkedAt: one.checkedAt,
      isBusy: isBusy || isAsked,
      note: switch (null) {
        _ when isAsked => const StremioAsked(),
        _ when !isOn => StremioOff(
          helps: cinemetaHelps && item?.builtIn == StremioBuiltIns.cinemeta.id,
          last: last,
        ),
        _ when item?.needsSetup ?? false => const StremioNeedsSetup(),
        _ when site != null => StremioAtSite(
          HubAtSite(
            host: site.host,
            state: site.state,
            elsewhere: site.elsewhere,
            canUpdate: site.canUpdate,
          ),
        ),
        _ => last,
      },
    );
  }

  /// `ShelfRepository.token`: its place, its stops and its key.
  final String token;

  /// What it is switched by. **It holds the address.**
  final ExtensionId id;

  final String name;

  /// Its switch.
  final bool isOn;

  /// What its manifest says; null as long as that was never read.
  final ShelfItem? item;

  /// Where it is, without what looks like a key.
  final String? host;
  final DateTime? checkedAt;

  /// Null while nothing is to be said but what it is.
  final StremioNote? note;

  /// Whether it was removed in this visit: its row stands on, where it stood,
  /// and offers it again.
  final bool isGone;

  /// Whether something is done with it, so that its control waits.
  final bool isBusy;

  /// The row's key in the list, and its stop.
  String get key => 'addon-$token';

  bool get needsSetup => item?.needsSetup ?? false;

  /// Whether its website has a page to set it up on.
  bool get isConfigurable => needsSetup || (item?.configurable ?? false);

  /// This one, as it was when it went.
  StremioAddonRow gone({bool isBusy = false}) => StremioAddonRow(
    token: token,
    id: id,
    name: name,
    isOn: isOn,
    item: item,
    host: host,
    checkedAt: checkedAt,
    note: const StremioRemoved(),
    isGone: true,
    isBusy: isBusy,
  );

  @override
  bool operator ==(Object other) =>
      other is StremioAddonRow &&
      other.token == token &&
      other.id == id &&
      other.name == name &&
      other.isOn == isOn &&
      identical(other.item, item) &&
      other.host == host &&
      other.checkedAt == checkedAt &&
      other.note == note &&
      other.isGone == isGone &&
      other.isBusy == isBusy;

  @override
  int get hashCode => Object.hash(token, isOn, checkedAt, note, isGone, isBusy);

  @override
  String toString() => 'StremioAddonRow($token${isGone ? ', gone' : ''})';
}

/// The two parts of Stremio's page, each a tab (the owner's word of 26 December
/// 2026, point 5).
enum StremioTab {
  /// The person's own, in the order they are asked in.
  addons,

  /// Stremio's directory: what anybody can add.
  discover,
}

/// Which kind of titles [type] is on Stremio's page (`hubKindOf`): its "tv" is
/// channels.
String? stremioKindOf(String type) => hubKindOf(type, tvIsLive: true);

/// The kinds that narrow [entries], each as an add-on names it, the one that most
/// of them bring first. Few entries need none, and neither does a kind that all of
/// them bring, or one of them alone. What is for adults is never offered.
List<String> stremioKindsOf(List<StremioCommunityAddon> entries) {
  if (entries.length <= _few) return const [];
  final named = <String, String>{}, counts = <String, int>{};
  for (final entry in entries) {
    for (final kind in {
      for (final type in entry.item.types)
        if (stremioKindOf(type) case final kind? when !isAdultType(type))
          if (named.putIfAbsent(kind, () => type).isNotEmpty) kind,
    }) {
      counts[kind] = (counts[kind] ?? 0) + 1;
    }
  }
  final kinds =
      [
        for (final MapEntry(key: kind, value: count) in counts.entries)
          if (count > 1 && count < entries.length) kind,
      ]..sort((a, b) {
        final byCount = counts[b]! - counts[a]!;
        return byCount != 0 ? byCount : a.compareTo(b);
      });
  return List.unmodifiable([for (final kind in kinds.take(8)) named[kind]!]);
}

/// How many a person sees at a glance.
const int _few = 10;

/// The key of the row of [entry], one of Discover's, and its stop.
String stremioEntryKey(StremioCommunityAddon entry) =>
    'found-${entry.item.token}';

/// What a search found, the best first: [addons] by their tokens, and Discover's
/// [entries].
@immutable
final class StremioFinds {
  const StremioFinds({
    required this.query,
    required this.addons,
    required this.entries,
  });

  final String query;
  final Set<String> addons;
  final List<StremioCommunityAddon> entries;

  bool get isEmpty => addons.isEmpty && entries.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is StremioFinds &&
      other.query == query &&
      setEquals(other.addons, addons) &&
      listEquals(other.entries, entries);

  @override
  int get hashCode => Object.hash(query, addons.length, entries.length);

  @override
  String toString() =>
      'StremioFinds(${addons.length} add-ons, ${entries.length} entries)';
}

/// The rows of the page, which its lines are made of: as long as this is the
/// same, no line comes, goes or takes another place.
@immutable
final class StremioRows {
  const StremioRows({
    this.addons = const [],
    this.isReading = true,
    this.directory,
    this.entries = const [],
    this.added = const {},
    this.finds,
    this.kinds = const [],
    this.kind,
    List<StremioCommunityAddon>? narrowed,
  }) : _narrowed = narrowed;

  /// The person's add-ons, those that were removed in this visit among them.
  final List<StremioAddonRow> addons;

  /// Whether nobody has read them yet.
  final bool isReading;

  /// What Stremio's directory came to; null while it isn't there: nobody has
  /// looked yet, or it loads.
  final StremioDirectory? directory;

  /// What Discover shows of it: the two starters first while they are missing,
  /// then what isn't installed. The order and what is in it stay as they are
  /// for the visit.
  final List<StremioCommunityAddon> entries;

  /// Which of [entries] are there by now: the token of each, with that of the
  /// person's add-on it is. The two are never the same, and the person's may be
  /// another setup, at another address.
  final Map<String, String> added;

  /// What a search found; null for everything.
  final StremioFinds? finds;

  /// What Discover can be narrowed to ([stremioKindsOf]).
  final List<String> kinds;

  /// The kind it is narrowed to ([stremioKindOf]); null for all of them.
  final String? kind;

  /// What [kind] leaves of the entries, or of those found; null for all.
  final List<StremioCommunityAddon>? _narrowed;

  /// The person's add-on with the token [token]; null when it isn't there.
  StremioAddonRow? addon(String token) {
    for (final one in addons) {
      if (one.token == token) return one;
    }
    return null;
  }

  /// The person's add-on that the entry of Discover with the token [token] is;
  /// null while it isn't there.
  StremioAddonRow? addonOfEntry(String token) => switch (added[token]) {
    final own? => addon(own),
    null => null,
  };

  /// How many add-ons are there.
  int get count => addons.where((one) => !one.isGone).length;

  /// The place of the add-on [token] among those that are there, from 1; null
  /// when it isn't.
  ({int place, int of})? placeOf(String token) {
    final there = [
      for (final one in addons)
        if (!one.isGone) one.token,
    ];
    final at = there.indexOf(token);
    return at < 0 ? null : (place: at + 1, of: there.length);
  }

  /// These, with the add-on [token] at the place [place] among those that are there,
  /// from 1. What was removed in this visit keeps its line. These themselves where
  /// it stands there already, or isn't there.
  StremioRows withAt(String token, int place) {
    final at = placeOf(token);
    if (at == null || at.place == place) return this;
    final there = [
      for (final one in addons)
        if (!one.isGone) one,
    ];
    final row = there.removeAt(at.place - 1);
    there.insert((place - 1).clamp(0, there.length), row);
    final next = there.iterator;
    return StremioRows(
      addons: [
        for (final one in addons) one.isGone ? one : (next..moveNext()).current,
      ],
      isReading: isReading,
      directory: directory,
      entries: entries,
      added: added,
      finds: finds,
      kinds: kinds,
      kind: kind,
      narrowed: _narrowed,
    );
  }

  /// How many Discover offers.
  int get offered => entries.length - added.length;

  /// Whether there are more add-ons than a person sees at a glance. Only then
  /// they have a search, off a TV, and what was typed in Discover's leaves out
  /// none of them.
  bool get isLong => addons.length > _few;

  /// What the tab [tab] counts: the add-ons that are there, or what Discover
  /// offers; null for what nobody knows yet. Where the part [isSearched] it
  /// counts what a search found.
  int? countIn(StremioTab tab, {required bool isSearched}) => switch (tab) {
    _ when isReading => null,
    StremioTab.addons when isSearched && finds != null => finds!.addons.length,
    StremioTab.addons => count,
    StremioTab.discover when finds != null =>
      finds!.entries.where((one) => !added.containsKey(one.item.token)).length,
    StremioTab.discover => directory == null ? null : offered,
  };

  /// How many a search looks through in [tab], as its number says: Discover's
  /// that were added in this visit are the add-ons' now.
  int searchableIn(StremioTab tab) => switch (tab) {
    _ when isReading => 0,
    StremioTab.addons => count,
    StremioTab.discover => offered,
  };

  /// Whether a search has found nothing in [tab].
  bool foundNothingIn(StremioTab tab) =>
      finds != null &&
      switch (tab) {
        StremioTab.addons => finds!.addons.isEmpty,
        StremioTab.discover => shownEntries.isEmpty,
      };

  /// The add-ons that a search leaves, or all of them.
  List<StremioAddonRow> get shownAddons => switch (finds) {
    final finds? => [
      for (final one in addons)
        if (finds.addons.contains(one.token)) one,
    ],
    null => addons,
  };

  /// Discover's entries that stand there: of what a search found, or of all, what
  /// is of [kind].
  List<StremioCommunityAddon> get shownEntries =>
      _narrowed ?? finds?.entries ?? entries;

  @override
  bool operator ==(Object other) =>
      identical(other, this) ||
      other is StremioRows &&
          listEquals(other.addons, addons) &&
          other.isReading == isReading &&
          identical(other.directory, directory) &&
          identical(other.entries, entries) &&
          mapEquals(other.added, added) &&
          other.finds == finds &&
          listEquals(other.kinds, kinds) &&
          other.kind == kind;

  @override
  int get hashCode => Object.hash(
    addons.length,
    isReading,
    directory,
    entries.length,
    added.length,
    finds,
    kinds.length,
    kind,
  );

  @override
  String toString() =>
      'StremioRows(${addons.length} add-ons, ${entries.length} entries'
      '${kind == null ? '' : ', $kind'}${finds == null ? '' : ', $finds'})';
}

/// How it stands with one of Discover's entries.
extension StremioWorks on Map<String, HubWork> {
  /// Whether the entry with the token [token] is being added.
  bool runs(String token) => this[token] is HubWorkRuns;
}
