// Explore's header as its screen stacks it (plan 3S, Task 3S-6), and its
// controls by their stops, which Explore's tests share.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusStop,
        FormFactor,
        NavChrome,
        NfButton,
        NfFieldButton,
        NfIconButton,
        NfPagePill,
        NfPickerPill,
        NfPickerTitle,
        NfPillAction;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/features/explore/application/explore_controller.dart';
import 'package:skystream/features/explore/presentation/explore_chip_row.dart';
import 'package:skystream/features/explore/presentation/explore_header.dart';
import 'package:skystream/features/explore/presentation/explore_header_layout.dart';

/// Explore's header, and its chips on their own line under it where they have
/// one and it shows, as the screen stacks them, each reading the view Explore's
/// controller shows itself, inside the room the shell's chrome takes round a
/// page: a top pill's from the status bar down, or a TV rail's at the start.
///
/// Where the shell's pill lies at the top the header is the page's own pill, the first
/// sliver of a page that has nothing else here.
class ExploreHeaderStack extends StatelessWidget {
  /// The header and the chips at the top of the page.
  const ExploreHeaderStack({super.key});

  /// The header's box, as high as the header, on every layout.
  static const Key header = ValueKey<String>('header');

  @override
  Widget build(BuildContext context) {
    final bar = MediaQuery.viewPaddingOf(context).top;
    return ShellInsets(
      insets: switch (FormFactor.of(context).navChrome) {
        NavChrome.bottomPill => EdgeInsetsDirectional.zero,
        NavChrome.landscapeTopPill ||
        NavChrome.iconTopPill => EdgeInsetsDirectional.only(top: bar + 78),
        NavChrome.labelledTopPill => EdgeInsetsDirectional.only(top: bar + 80),
        NavChrome.tvRail => const EdgeInsetsDirectional.only(start: 40),
      },
      child: Align(
        alignment: Alignment.topLeft,
        child: Consumer(
          builder: (context, ref, _) {
            final layout = ExploreHeaderLayout.of(context);
            final view = ref.watch(exploreControllerProvider);
            final chips = layout.showsChips(
              any: view.chips.isNotEmpty,
              filtered: !view.filters.isEmpty,
            );
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  key: header,
                  height: layout.extent,
                  child: switch (layout.place) {
                    final place? => CustomScrollView(
                      physics: const NeverScrollableScrollPhysics(),
                      clipBehavior: Clip.none,
                      slivers: [ExplorePillBand(place: place)],
                    ),
                    null => const ExploreHeader(),
                  },
                ),
                if (chips)
                  Padding(
                    padding: EdgeInsets.only(
                      top: layout.chipsTop - layout.extent,
                    ),
                    child: SizedBox(
                      height: layout.chipsLine,
                      child: const ExploreChipRow(),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The control of Explore's header or chips whose stop is [stop], as the box
/// that takes a tap, whichever of the kit's parts it is on the window's form, or its
/// part of the page's own pill: the source, `explore-source`; Search,
/// `explore-search`; Filters, `explore-filters`; or a chip's Clear,
/// `explore-chips.clear`.
Finder exploreControlAt(String stop) => find.byElementPredicate(
  (element) =>
      stop ==
      switch (element.widget) {
        NfPickerTitle(:final stopId) ||
        NfPickerPill(:final stopId) ||
        NfIconButton(:final stopId) ||
        NfFieldButton(:final stopId) ||
        NfButton(:final stopId) => stopId,
        FocusStop(:final id)
            when element.findAncestorWidgetOfExactType<NfPagePill>() != null =>
          id,
        _ => null,
      },
  description: 'the control "$stop"',
);

/// The page's own pill, in a window that has one.
final Finder explorePill = find.byType(NfPagePill);

/// Filters' count on the page, and the name a screen reader hears for it in
/// place of its label.
(int?, String?) exploreFiltersShow(WidgetTester tester) => switch (tester
    .widget(exploreControlAt('explore-filters'))) {
  NfIconButton(:final count, :final name) => (count, name),
  NfButton(:final count, :final semanticLabel) => (count, semanticLabel),
  FocusStop(:final id) => switch (tester
      .widget<NfPagePill>(explorePill)
      .actions
      .singleWhere((action) => action.stopId == id)) {
    NfPillAction(:final count, :final semanticLabel) => (count, semanticLabel),
  },
  final other => throw StateError('Filters is a ${other.runtimeType}'),
};
