/// Kept lists (plan 3E, Ruling 3E-2; the owner's decision of 2026-11-25): a
/// pushed grid's loaded list, kept by its page's route key across a tab
/// return, so that the grid comes back from it with no fetch.
library;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show GridTarget, MemoryPressureLevel, redactAddresses;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;

part 'kept_lists.g.dart';

/// The most lists [KeptLists] keeps (Ruling 3E-2): a handful of grids in the
/// tabs' histories.
const int kKeptListsMax = 8;

/// The most items [KeptLists] keeps across its lists, and the most one list
/// may hold (Ruling 3E-2): about 1 KB a card, so about 1 MB in all, in D7's
/// resident row, and about 2 MB while a stale list's background refresh holds
/// the new list beside the old.
const int kKeptListsMaxItems = 1000;

/// The age at which a kept list is stale (Ruling 3E-3): one this old or more
/// is shown, and fetched again in the background, and a younger one comes
/// back as it is. 3D's feed refreshes at `kHomeFeedMaxAge` the same way, one
/// rule for Home and the grids (Ruling 3E-30(a)).
const Duration kKeptListMaxAge = Duration(minutes: 30);

/// One grid's list as [KeptLists] keeps it: what the grid showed, and what
/// it needs to page on from it.
///
/// No widget and no decode: a grid's offset is kept already, by the same page
/// key, in the shell's `TabMemory` bucket, and its focused card in the focus
/// engine's `FocusMemory`.
///
/// A hand-written value (Ruling 2J-11): equal by every field, its [items] by
/// `listEquals`. Its [toString] counts the items and names none, nor the
/// target.
@immutable
final class KeptList {
  const KeptList({
    required this.target,
    required this.items,
    required this.pages,
    required this.more,
    this.filter,
    required this.fetchedAt,
    this._sent,
  });

  /// The grid the list is of: a list comes back only for the same target.
  final GridTarget target;

  /// Every item the grid had loaded, in order: the state's own list, never a
  /// copy.
  final List<BrowseItem> items;

  /// The next page's number: how many pages had landed since page 0 was last
  /// asked for.
  final int pages;

  /// Whether another page may be asked for. A later page that was loading or
  /// had failed counts as more, so the grid asks for it again once shown.
  final bool more;

  /// The filter in force: a `GridFilter.id`, or null for All.
  final String? filter;

  /// When page 0, or the last background refresh, landed, by package:clock.
  final DateTime fetchedAt;

  final int? _sent;

  /// How many entries the list's service sent for its pages, where the next
  /// page starts (`GridRequest.sent`; plan 3S, decision 25). As many as its
  /// [items], unless given.
  int get sent => _sent ?? items.length;

  @override
  bool operator ==(Object other) =>
      other is KeptList &&
      other.target == target &&
      other.pages == pages &&
      other.more == more &&
      other.filter == filter &&
      other.fetchedAt == fetchedAt &&
      other.sent == sent &&
      listEquals(other.items, items);

  @override
  int get hashCode => Object.hash(
    target,
    Object.hashAll(items),
    pages,
    more,
    filter,
    fetchedAt,
    sent,
  );

  @override
  String toString() => redactAddresses(
    'KeptList(${target.runtimeType}, ${items.length} items, pages: $pages, '
    'more: $more${filter == null ? '' : ', filter: $filter'}, '
    'fetchedAt: ${fetchedAt.toIso8601String()})',
  );
}

/// Each pushed grid's loaded list, kept by its page's route key (Ruling 3E-2),
/// `FocusMemory.routeKeyOf`: unique to each push, the same across a tab switch
/// and a restore, and the key the grid's controller is keyed on.
///
/// - **The grid's controller** keeps each loaded state here, forgets any
///   other, and starts from the list a fresh element finds (Ruling 3E-3).
/// - **[keep]** replaces the key's list and makes it the newest. A list of more
///   than [kKeptListsMaxItems] items is not kept, and the key's older list
///   goes with it. Then the least recently kept lists go while there are more
///   than [kKeptListsMax], or more than [kKeptListsMaxItems] items in all. A
///   [read] is no keep.
/// - **[forget]** when the page ends: the shell's `TabPage` forgets the page's
///   list beside its bucket and its focus memory when it is popped or
///   replaced while its tab is current. A tab switch ends no page, so only
///   pages in a tab's history keep a list.
/// - **A critical memory warning clears every list** ([keptListsProvider]);
///   one at `background` keeps them.
///
/// A key is compared by value where it is a `ValueKey`, as go_router's page
/// keys are. Its [toString] counts lists and items, and names none.
final class KeptLists {
  /// The lists, least recently kept first.
  final Map<Object, KeptList> _lists = <Object, KeptList>{};

  /// How many items the lists hold in all.
  int _itemCount = 0;

  /// The list kept for [routeKey], or null for none.
  KeptList? read(Object routeKey) => _lists[routeKey];

  /// Keeps [list] for [routeKey], within the bounds: see [KeptLists].
  void keep(Object routeKey, KeptList list) {
    forget(routeKey);
    if (list.items.length > kKeptListsMaxItems) return;
    // Put last: it is now the one kept most recently.
    _lists[routeKey] = list;
    _itemCount += list.items.length;
    // The list just kept fits alone, so only older ones go.
    while (_lists.length > kKeptListsMax || _itemCount > kKeptListsMaxItems) {
      _itemCount -= _lists.remove(_lists.keys.first)!.items.length;
    }
  }

  /// Forgets the list kept for [routeKey]. It does nothing for a key that has
  /// none.
  void forget(Object routeKey) {
    final list = _lists.remove(routeKey);
    if (list != null) _itemCount -= list.items.length;
  }

  /// Forgets every list.
  void clear() {
    _lists.clear();
    _itemCount = 0;
  }

  /// How many lists are kept.
  int get length => _lists.length;

  /// How many items the kept lists hold in all.
  int get itemCount => _itemCount;

  @override
  String toString() => 'KeptLists($length lists, $itemCount items)';
}

/// The app's [KeptLists] (Ruling 3E-2), for the life of the app: keep-alive,
/// since a tab return builds a fresh grid controller, and the store must
/// outlive every page that keeps a list in it.
///
/// **A critical memory warning clears every list** (Android's trims and iOS's
/// warning, as 3D's feed drops: Ruling 3D-16); `background`, no sign the
/// process goes, keeps them. The store registers with the memory-pressure bus
/// itself, a plain callback Riverpod never pauses, since nothing watches the
/// store: the controllers read it.
@Riverpod(keepAlive: true)
KeptLists keptLists(Ref ref) {
  final lists = KeptLists();
  ref.onDispose(
    ref.read(memoryPressureBusProvider).register((level) {
      if (level == MemoryPressureLevel.critical) lists.clear();
    }),
  );
  return lists;
}
