/// The rail items Home hands to the View all it opens (plan 3E, Rulings 3E-7
/// and 3E-16): one seed at a time, the last View all opened from Home; with the
/// shape of that View all's cards (plan 3I, decision 24), and where its section
/// goes on.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show ProviderSectionGrid, sectionNameOf;
import 'package:sky_data/sky_data.dart' show HomeSnapshotSection;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/row_shape.dart';
import 'package:skystream/common/data/data_providers.dart'
    show dataReadyProvider, homeSnapshotStoreProvider;
import 'package:skystream/common/home/section_paging.dart';

part 'provider_section_seeds.g.dart';

/// The titles Home holds for a section, handed to the View all it opens
/// (Ruling 3E-16): Home's controller puts a rail's items under the grid's
/// target before it opens the grid, and the grid's source takes them, once,
/// for its page 0. A CloudStream View all would otherwise walk every request
/// before its section, where Home already holds the section's first 40.
///
/// One seed at a time, the last: a seed put replaces the one before. A
/// restored grid, or one whose page came back from the kept lists, finds
/// none, its seed taken when it first opened.
final class ProviderSectionSeeds {
  /// The target of the seed held, or null for none.
  ProviderSectionGrid? _target;

  /// The seed held: the titles of [_target]'s section, as Home's rail held
  /// them.
  List<BrowseItem>? _items;

  /// What is known of the last seed's rail, and the target it was put for. It
  /// stays as the titles are taken: a page built anew asks for it again.
  ({ProviderSectionGrid target, RowShape shape, SectionPaging? paging})? _rail;

  /// Holds [items], a rail's titles, for the View all of [target], in place
  /// of any seed held before, with the [shape] of the rail's cards and its
  /// section's [paging].
  void put(
    ProviderSectionGrid target,
    List<BrowseItem> items, {
    RowShape shape = RowShape.posters,
    SectionPaging? paging,
  }) {
    _target = target;
    _items = items;
    _rail = (target: target, shape: shape, paging: paging);
  }

  /// The shape of the rail that the View all of [target] was opened from, or
  /// null when the last one opened was another's.
  RowShape? shapeOf(ProviderSectionGrid target) => _railOf(target)?.shape;

  /// Where that rail's section goes on, or null when nobody has said, or the
  /// last one opened was another's.
  SectionPaging? pagingOf(ProviderSectionGrid target) =>
      _railOf(target)?.paging;

  ({ProviderSectionGrid target, RowShape shape, SectionPaging? paging})?
  _railOf(ProviderSectionGrid target) => switch (_rail) {
    final last? when last.target == target => last,
    _ => null,
  };

  /// The titles held for [target], let go as they are given, so that a
  /// source takes them once; null for any other target, the seed held kept
  /// for its own.
  List<BrowseItem>? take(ProviderSectionGrid target) {
    if (_target != target) return null;
    final items = _items;
    _target = null;
    _items = null;
    return items;
  }
}

/// The seeds of Home's View alls (Ruling 3E-16): the app's, for the session
/// (keep-alive), so a seed put before a grid opens is there when its source
/// is built.
@Riverpod(keepAlive: true)
ProviderSectionSeeds providerSectionSeeds(Ref ref) => ProviderSectionSeeds();

/// The shape of the cards of [target]'s View all (plan 3I, decision 24): that
/// of the rail it was opened from, there at once; for a page that was restored,
/// that of the section's row as Home stored it; and posters when neither knows.
@riverpod
FutureOr<RowShape> providerSectionShape(Ref ref, ProviderSectionGrid target) =>
    ref.watch(providerSectionSeedsProvider).shapeOf(target) ??
    _storedShapeOf(ref, target);

/// The shape of [target]'s row in Home's saved rows. A read that fails knows
/// none, as a home that was never saved.
Future<RowShape> _storedShapeOf(Ref ref, ProviderSectionGrid target) async {
  try {
    await ref.watch(dataReadyProvider.future);
    if (!ref.mounted) return RowShape.posters;
    final home = await ref
        .read(homeSnapshotStoreProvider)
        .read(target.provider);
    for (final section in home?.sections ?? const <HomeSnapshotSection>[]) {
      if (sectionNameOf(section.key) == target.section) {
        return section.wide ?? false ? RowShape.wide : RowShape.posters;
      }
    }
  } on Object {
    // Nothing is known then.
  }
  return RowShape.posters;
}
