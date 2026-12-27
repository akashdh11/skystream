/// Search's bot checks on its page (plan 3G, Task 3G-13; plan 3I, decisions 13
/// and 14): the box of the sites a query's providers met a check of, between
/// the chips and the sections.
library;

import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart' show NfContext;
import 'package:skystream/common/search/search_checks.dart' show SearchCheck;
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/common/widgets/site_checks_box.dart';
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/application/search_view_state.dart';
import 'package:skystream/features/search/presentation/search_section_view.dart'
    show searchSectionGapOf;

/// The check section's group, `search-checks`, a list ([SiteChecksBox]). A
/// TV's order enters it from the results (plan 3G, Task 3G-15b; Ruling
/// 3G-68(4)).
const String searchChecksGroup = 'search-checks';

/// The line of its header, Verify and the chevron, which a TV's order enters
/// it by from the bar and the chips: on Verify while it stands, else on the
/// chevron (TVN-15).
const String searchChecksHeadGroup = '$searchChecksGroup.head';

/// The check section of a query, while a site's row stands
/// (`SearchViewState.checks`): [SiteChecksBox], a gutter in from the sides,
/// with 16 dp of room round it: [above] it, and the rest under it. Over the
/// sections that is all above, or on a TV all under it, as what follows has its
/// own ([searchSectionGapOf]). It hands the box the view state's rows, whether
/// they are open and the sections' names, and the controller what a press
/// asks.
///
/// Its height is known in the build that draws it ([extentOf]), which the
/// results count above the sections: a row that comes or goes above the view
/// moves nothing in it (rule 5).
///
/// The box always has a stop, its chevron, so one that goes under focus is the
/// kit's focus recovery's, within the box. The whole box gone under focus, as
/// no provider left in the scope met a check, tells [onStopsGone] in the
/// build that drops it, and the results move focus on (Ruling 3G-120).
///
/// It draws nothing while no row stands. It watches what the box shows alone
/// (`select`), so an answer that leaves that as it was builds nothing here.
class SearchChecksView extends ConsumerWidget {
  const SearchChecksView({
    super.key,
    required this.width,
    required this.onStopsGone,
    this.above,
  });

  /// How wide the check section is, its gutters included.
  final double width;

  /// How much of its room lies above the box, at most 16 dp, or null for what
  /// the sections' list gives it.
  final double? above;

  /// Told when the stop that held focus went with the whole box, in the build
  /// that drops it (Ruling 3G-120).
  final VoidCallback onStopsGone;

  /// How high the check section is on the page of [context], [width] wide with
  /// its gutters, for [size]: the box and its room; none without a row.
  static double extentOf(
    BuildContext context,
    SearchChecksSize size, {
    required double width,
  }) {
    if (!size.stands) return 0;
    final spacing = context.nf.spacing;
    return SiteChecksBox.heightOf(
          context,
          width: width - 2 * spacing.gutter,
          openRows: size.openRows,
          names: size.names,
        ) +
        spacing.s16;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = ref.watch(searchScreenControllerProvider.select(_Shown.new));
    if (shown.rows.isEmpty) {
      // The stop that holds focus goes with the box.
      if (_holdsFocus()) onStopsGone();
      return const SizedBox.shrink();
    }
    final spacing = context.nf.spacing;
    SearchScreenController controller() =>
        ref.read(searchScreenControllerProvider.notifier);
    final above = this.above ?? searchSectionGapOf(context);
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        spacing.gutter,
        above,
        spacing.gutter,
        spacing.s16 - above,
      ),
      child: SiteChecksBox(
        groupId: searchChecksGroup,
        rows: shown.rows,
        open: shown.open,
        names: shown.names,
        width: width - 2 * spacing.gutter,
        onOpen: (open) => controller().setChecksOpen(open: open),
        onVerify: (host) => unawaited(controller().verify(host)),
        onVerifyAll: () => unawaited(
          controller().verifyAll(stands: () => siteChecksStillShow(context)),
        ),
        onUnsilence: (host) => controller().unsilence(host),
      ),
    );
  }
}

/// The check section's stops as [state] stands, line by line, top to bottom,
/// by the rules the box builds them by ([siteCheckStops]). A TV's order reads
/// them (plan 3G, Task 3G-15b; Ruling 3G-68(4)).
List<List<String>> searchCheckStops(SearchViewState state) =>
    siteCheckStops(searchChecksGroup, state.checks, open: state.checksOpen);

/// Whether focus is on one of the check section's stops,
/// `search-checks.<part>`, read by the stop's id: in the build that drops it,
/// the stop still holds focus.
bool _holdsFocus() =>
    stopIdOf(FocusManager.instance.primaryFocus)
        ?.startsWith('$searchChecksGroup.') ??
    false;

/// The names of the sections [state]'s checks name, by their ids, in the order
/// the sections stand in.
Map<String, String> _namesOf(SearchViewState state) {
  final named = {for (final row in state.checks) ...row.sectionIds};
  return {
    for (final section in state.sections)
      if (named.contains(section.provider.id))
        section.provider.id: section.provider.name,
  };
}

/// What the check section's height hangs on in a view state, a value: whether
/// it stands, and, while it is open, its rows and the names in them. A closed
/// box is as high whatever its rows say, so a closed one's is equal as they
/// change, and the results are not built again for them.
@immutable
final class SearchChecksSize {
  SearchChecksSize(SearchViewState state)
    : stands = state.checks.isNotEmpty,
      openRows = state.checksOpen ? state.checks : null,
      names = state.checksOpen ? _namesOf(state) : const {};

  /// Whether a site's row stands, and so the box.
  final bool stands;

  /// The rows of an open box, or null for a closed one.
  final List<SearchCheck>? openRows;

  /// The names in [openRows], by their sections' ids.
  final Map<String, String> names;

  @override
  bool operator ==(Object other) =>
      other is SearchChecksSize &&
      other.stands == stands &&
      listEquals(other.openRows, openRows) &&
      _sameNames(other.names, names);

  @override
  int get hashCode =>
      Object.hash(stands, Object.hashAll(openRows ?? const []), names.length);
}

/// What the box shows of a view state: a value equal by its rows, whether they
/// are open, and the names in them, so the box is built again only when one of
/// them changes.
@immutable
final class _Shown {
  _Shown(SearchViewState state)
    : rows = state.checks,
      open = state.checksOpen,
      names = state.checksOpen ? _namesOf(state) : const {};

  final List<SearchCheck> rows;
  final bool open;
  final Map<String, String> names;

  @override
  bool operator ==(Object other) =>
      other is _Shown &&
      other.open == open &&
      listEquals(other.rows, rows) &&
      _sameNames(other.names, names);

  @override
  int get hashCode => Object.hash(open, Object.hashAll(rows), names.length);
}

/// Whether [a] and [b] are the same names in the same order, which a row lists
/// them in.
bool _sameNames(Map<String, String> a, Map<String, String> b) =>
    listEquals([...a.keys], [...b.keys]) &&
    listEquals([...a.values], [...b.values]);
