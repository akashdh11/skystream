/// One list of titles as U3's results (plan 3S, Task 3S-12), for a search on a
/// TV that has one: Explore's, and Search's from one provider (plan 3I, Task
/// 3I-7c).
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart' show FocusMemory, NfEmptyState;
import 'package:sky_core/sky_core.dart' show DeviceFacts, GridTarget;
import 'package:skystream/common/browse/grid_page_body.dart';
import 'package:skystream/common/browse/grid_page_controller.dart';
import 'package:skystream/common/browse/grid_page_state.dart';
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;

bool _tvLowOf(DeviceFacts facts) => facts.isTvLow;

/// The grid of [target] ([GridPageBody]) in the results column of a search on
/// a TV (`SearchU3`), under [heading]: four columns, as the column is wide.
///
/// It takes no focus as it lands: that is where the person types, on the keys
/// or the field. A press toward the column enters it
/// (`requestEntryNear(searchColumnGroup)`): the cards on the one focused last,
/// else on the first, or a state's button. A press at the column's edges is
/// `SearchU3.onColumnEdge`'s.
///
/// OK on page 0's Retry takes that button away, and so does a check that clears
/// while focus is on Verify beside it. Focus then goes where a press
/// toward the start would take it ([onLeave]), the key at the button's height,
/// and on to what lands, as on every grid page (Ruling 3B-44): the first card,
/// or the new Retry. A key pressed meanwhile leaves it where the person put it.
///
/// On a weak TV it builds nothing past its view, as Home, Explore and Search.
class SearchResultsGrid extends ConsumerWidget {
  const SearchResultsGrid({
    super.key,
    required this.target,
    required this.ids,
    required this.padding,
    required this.onLeave,
    this.heading,
    this.empty,
  });

  /// The list it shows.
  final GridTarget target;

  /// The ids of its focus groups and stops.
  final GridPageIds ids;

  /// The padding U3 lays its results out in (`SearchU3.results`). The bottom's
  /// is not used: the grid keeps its own room under it.
  final EdgeInsetsDirectional padding;

  /// Moves focus out of the column toward the page's start, while the stop it
  /// is on still stands.
  final VoidCallback onLeave;

  /// What stands over the grid and scrolls with it, with the gutters of its
  /// own that a section's heading has (`NfSectionHeader`), or null for none.
  final Widget? heading;

  /// What a list with no items says, or null for the grid's own words.
  final NfEmptyState? empty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tvLow = ref.watch(deviceFactsProvider.select(_tvLowOf));
    // Told as the state changes, so before the frame that drops the button.
    ref.listen(
      gridPageControllerProvider(
        target,
        FocusMemory.routeKeyOf(context),
      ).select((state) => state.phase),
      (_, phase) {
        if (phase != GridPhase.loading) return;
        final stop = stopIdOf(FocusManager.instance.primaryFocus);
        if (stop == ids.retry || stop == ids.verify) onLeave();
      },
      // Weak: the grid below is what keeps its list, and starts it.
      weak: true,
    );
    return Padding(
      padding: padding.copyWith(bottom: 0),
      child: GridPageBody(
        target: target,
        ids: ids,
        header: switch (heading) {
          final heading? => SliverToBoxAdapter(child: heading),
          null => null,
        },
        empty: empty,
        takesFirstFocus: false,
        scrollCacheExtent: tvLow ? const ScrollCacheExtent.pixels(0) : null,
      ),
    );
  }
}
