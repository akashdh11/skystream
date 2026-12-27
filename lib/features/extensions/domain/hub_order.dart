import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_data/sky_data.dart' show ExtensionRepository;
import 'package:sky_extensions/sky_extensions.dart'
    show ShelfRepository, ShelfView;
import 'package:skystream/features/extensions/domain/hub_facts.dart';

/// How the repositories stand on a hub: those that something is installed from,
/// or on, come first, then the others, then the collections, each A to Z by
/// name.
///
/// **It holds for as long as the hub is open,** also while the page of one
/// repository is: one that something is installed from now stands under
/// [inUse] the next time the person comes. One that is added meanwhile comes in
/// at its place, and one that goes keeps its own until the visit it went in
/// ends.
@immutable
final class HubOrder {
  const HubOrder._({
    required this.inUse,
    required this.more,
    required this.collections,
    required this._names,
    required this._of,
  });

  /// Before the first list was read.
  static const HubOrder none = HubOrder._(
    inUse: [],
    more: [],
    collections: [],
    names: {},
    of: null,
  );

  /// The tokens of the repositories that something was installed from as the
  /// hub was opened.
  final List<String> inUse;

  /// Those of the others, and of the collections.
  final List<String> more;
  final List<String> collections;

  /// What each was placed by. A list that is read later may name its repository
  /// in another way: that moves no row.
  final Map<String, String> _names;

  /// The repositories these were made of.
  final List<ShelfRepository>? _of;

  /// The order with [shelf] as it is now. With [dropsGone] one that isn't there
  /// any more goes, unless it [left] something that its row still offers to
  /// delete.
  HubOrder step(
    ShelfView shelf, {
    bool dropsGone = false,
    Map<String, HubLeft> left = const {},
  }) {
    final all = shelf.repositories;
    if (all == null || (identical(all, _of) && !dropsGone)) return this;
    final there = {for (final one in all) one.token};
    bool stays(String token) =>
        !dropsGone ||
        there.contains(token) ||
        (left[token]?.of.isNotEmpty ?? false);
    final isAsItWas =
        _names.length == there.length &&
        there.every(_names.containsKey) &&
        _of != null;
    if (isAsItWas) {
      return identical(all, _of)
          ? this
          : HubOrder._(
              inUse: inUse,
              more: more,
              collections: collections,
              names: _names,
              of: all,
            );
    }
    final names = {
      for (final MapEntry(:key, :value) in _names.entries)
        if (stays(key)) key: value,
    };
    final (used, others, sets) = (
      inUse.where(stays).toList(),
      more.where(stays).toList(),
      collections.where(stays).toList(),
    );
    final uses = {
      for (final one in shelf.installed)
        if (one.fromOwn) ?one.repository,
    };
    for (final one in all) {
      if (names.containsKey(one.token)) continue;
      final name = names[one.token] = (HubName.of(one).shown ?? '')
          .toLowerCase();
      final into = one.kind == ExtensionRepository.collectionKind
          ? sets
          : uses.contains(one.token)
          ? used
          : others;
      final before = into.indexWhere(
        (token) => switch (names[token]!.compareTo(name)) {
          0 => token.compareTo(one.token) > 0,
          final by => by > 0,
        },
      );
      into.insert(before < 0 ? into.length : before, one.token);
    }
    return HubOrder._(
      inUse: List.unmodifiable(used),
      more: List.unmodifiable(others),
      collections: List.unmodifiable(sets),
      names: names,
      of: all,
    );
  }
}
