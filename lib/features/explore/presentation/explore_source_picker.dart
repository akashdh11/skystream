/// The picker of Explore's source (plan 3S, decision 10): Movies & Shows from
/// TMDB, Anime from AniList, or the catalogs of the person's Stremio add-ons.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusGroup,
        FocusGroupKind,
        FormFactor,
        NfContext,
        NfIcons,
        NfMenuRow,
        OverlayIntent,
        OverlayKind,
        showNfAdaptive;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/features/explore/application/explore_controller.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The rows' focus group: their stops are `explore-sources.<mode>`.
const String _rowsGroup = 'explore-sources';

/// How the app names the source [mode] shows: its [label], in the header and in
/// the picker; the line that says where it comes from; and its glyph.
({String label, String from, IconData icon}) exploreSourceOf(
  ExploreMode mode,
  AppLocalizations l10n,
) => switch (mode) {
  ExploreMode.tmdb => (
    label: l10n.exploreSourceMovies,
    from: l10n.exploreSourceMoviesFrom,
    icon: NfIcons.film,
  ),
  ExploreMode.anime => (
    label: l10n.anime,
    from: l10n.exploreSourceAnimeFrom,
    icon: NfIcons.anime,
  ),
  ExploreMode.stremio => (
    label: l10n.stremioAddons,
    from: l10n.exploreSourceStremioFrom,
    icon: NfIcons.puzzle,
  ),
};

/// Opens the picker of Explore's source, and shows what the person picks: what a
/// press on the header's source does. [context] is that control's own, since a
/// popover opens under it.
///
/// `showNfAdaptive` with `OverlayIntent.menu`, titled "Explore source": a sheet on
/// a phone, a popover on a tablet and a desktop, as wide as a row's second line
/// needs, and the side panel on a TV. A row a source, each with its glyph, its
/// name and where it comes from; the one shown is the current one, with its
/// check, and focus starts on it.
///
/// A pick closes the picker and is the controller's `setMode`, which leaves the
/// source that shows as it is. It counts whether the control still stands or
/// not: a phone turned under the sheet has the header's other form by then.
/// Focus goes back to the control, as the kit's overlays give it back.
Future<void> showExploreSourcePicker(
  BuildContext context,
  WidgetRef ref,
) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final current = ref.read(exploreControllerProvider).mode;
  final popover =
      FormFactor.of(context).overlayFor(OverlayIntent.menu) ==
      OverlayKind.popover;
  final picked = await showNfAdaptive<ExploreMode>(
    context,
    intent: OverlayIntent.menu,
    title: AppLocalizations.of(context)!.exploreSource,
    popoverWidth: context.nf.sizes.menuWidthWide,
    builder: (_) => _Sources(current: current, popover: popover),
  );
  if (picked == null) return;
  container.read(exploreControllerProvider.notifier).setMode(picked);
}

/// What the picker holds: a row a source, [current]'s the one with focus.
class _Sources extends StatelessWidget {
  const _Sources({required this.current, required this.popover});

  /// The source shown as the picker opened.
  final ExploreMode current;

  /// Whether the rows are a popover's.
  final bool popover;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return FocusGroup(
      id: _rowsGroup,
      kind: FocusGroupKind.list,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, mode) in ExploreMode.values.indexed)
            _row(context, index, mode, exploreSourceOf(mode, l10n)),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    int index,
    ExploreMode mode,
    ({String label, String from, IconData icon}) source,
  ) => NfMenuRow(
    label: source.label,
    caption: source.from,
    icon: source.icon,
    selected: mode == current,
    autofocus: mode == current,
    popover: popover,
    stopId: '$_rowsGroup.${mode.name}',
    order: index,
    // Once: a second press in the same frame would close the page under it.
    onPressed: () {
      if (ModalRoute.isCurrentOf(context) ?? false) {
        Navigator.of(context).pop(mode);
      }
    },
  );
}
