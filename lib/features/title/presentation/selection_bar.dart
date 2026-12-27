import 'package:clock/clock.dart' show clock;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:nightfall/nightfall.dart'
    show
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        FormFactor,
        NfContext,
        NfDock,
        NfIcons,
        NfToolbar,
        NfToolbarAction,
        WindowClass;
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/title/application/several_downloads.dart';
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_selection.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The bar's group, which its stops' ids begin with: `title-selection.close`,
/// `.all`, `.watched`, `.unwatched` and `.download`.
const String selectionBar = 'title-selection';

/// What the button that ticks everything says: [all] in words, and null when
/// there is nothing left to tick.
String? selectAllTextOf(SelectAll all, AppLocalizations l10n) => switch (all) {
  SelectNothing() => null,
  SelectSeason() => l10n.titleSelectAll,
  SelectTitle(:final count?) => l10n.titleSelectWhole(count),
  SelectTitle() => l10n.titleSelectSeasons,
};

/// What "Select all" on [page] ticks now, or nothing while nobody selects.
SelectAll selectAllOn(WidgetRef ref, TitlePageKey page) {
  final selection = ref.watch(page.selecting);
  final seasons = ref.watch(page.seasons);
  final shelf = ref.watch(page.shelf);
  return selection == null || seasons == null || shelf == null
      ? const SelectNothing()
      : SelectAll.of(selection, seasons: seasons, shelf: shelf);
}

/// What Download says of what is ticked. One that is off says why, where there
/// is more to say than that nothing is ticked.
String saveTextOf(SelectedSaves saves, AppLocalizations l10n) =>
    switch (saves) {
      SelectedSaves.some || SelectedSaves.none => l10n.download,
      SelectedSaves.onTheirWay => l10n.libraryInProgress,
      SelectedSaves.notOut => l10n.titleStatusNotReleased,
      SelectedSaves.saved => l10n.downloaded,
    };

/// What of the episodes ticked on [page] can be saved now (4E-R5); null where the
/// page offers no download, or nobody selects.
SelectedSaves? savesOn(
  T Function<T>(ProviderListenable<T> of) read,
  TitlePageKey page,
) {
  final selection = read(page.selecting), seasons = read(page.seasons);
  return selection == null || seasons == null
      ? null
      : read(
          page.saves.select(
            (saves) => saves == null || !saves.isKnown || !saves.offersNew
                ? null
                : SelectedSaves.of(
                    selection,
                    seasons: seasons,
                    saves: saves,
                    now: clock.now(),
                  ),
          ),
        );
}

/// What can be done with the episodes that are ticked on [page], while some may
/// be (plan 4E, 4E-R4): how many they are, or which season is waited for, the
/// rest of the season or of the title, watched, unwatched, Download where the
/// page has it (4E-R5), and an end to it. Nothing while nobody selects.
///
/// Off a TV it is docked at the page's bottom, in a narrow window in two lines.
/// On a TV it stands in the place of the episodes' tools, on their line.
class SelectionBar extends ConsumerWidget {
  const SelectionBar({
    super.key,
    required this.page,
    required this.seasonText,
    required this.onAll,
    required this.onMark,
    required this.onSave,
    required this.onEnd,
  });

  final TitlePageKey page;

  /// Names a season, "Season 3".
  final String Function(int season) seasonText;

  /// Ticks what "Select all" says.
  final VoidCallback onAll;

  /// Marks what is ticked as watched, or as unwatched.
  final ValueChanged<bool> onMark;

  /// Saves what is ticked.
  final VoidCallback onSave;

  /// Ends selecting.
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selection = ref.watch(page.selecting);
    if (selection == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final form = FormFactor.of(context);
    final all = selectAllTextOf(selectAllOn(ref, page), l10n);
    final hasSome = selection.count > 0;
    final saves = savesOn(ref.watch, page);
    // A remote reaches it there, so that somebody who looks for Download finds
    // the reason and not a gap.
    final saysWhy =
        form.isTv &&
        switch (saves) {
          null || SelectedSaves.some || SelectedSaves.none => false,
          _ => true,
        };
    final bar = NfToolbar.selecting(
      id: selectionBar,
      count: switch (selection.asking) {
        final season? => l10n.titleLoadingSeason(seasonText(season)),
        null => l10n.titleSelectedCount(selection.count),
      },
      closeLabel: l10n.titleStopSelecting,
      onClose: onEnd,
      stacked: form.window == WindowClass.compact,
      entry: hasSome ? 'watched' : 'all',
      actions: [
        NfToolbarAction(
          id: 'all',
          icon: NfIcons.select,
          label: all ?? l10n.titleSelectAll,
          keepsLabel: true,
          // With nothing left to tick a second press must do nothing, and not
          // what the button beside it does.
          focusableWhenOff: true,
          onPressed: all == null ? null : onAll,
        ),
        NfToolbarAction(
          id: 'watched',
          icon: NfIcons.eye,
          label: l10n.watched,
          onPressed: hasSome ? () => onMark(true) : null,
        ),
        NfToolbarAction(
          id: 'unwatched',
          icon: NfIcons.eyeOff,
          label: l10n.titleUnwatched,
          onPressed: hasSome ? () => onMark(false) : null,
        ),
        if (saves != null)
          NfToolbarAction(
            id: 'download',
            icon: NfIcons.download,
            label: saveTextOf(saves, l10n),
            glyphIsEnough: !saysWhy,
            keepsLabel: saysWhy,
            focusableWhenOff: saysWhy,
            onPressed: saves == SelectedSaves.some ? onSave : null,
          ),
      ],
    );
    if (!form.isTv) return NfDock(child: bar);
    final tokens = context.nf;
    return Padding(
      // What the bar draws lies in from its own ends.
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: tokens.spacing.gutter - tokens.sizes.mediaRowPadding,
      ),
      child: FocusGroup(
        id: 'title-tools',
        kind: FocusGroupKind.row,
        order: 1,
        // The bar says where: on what can be done with what is ticked now.
        entry: FocusEntry.first,
        // As high as the heading in whose place it is, so that the grid under it
        // stays where it is, with a large text too.
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: scaledLineHeight(
              MediaQuery.textScalerOf(context),
              tokens.typography.titleM,
            ),
          ),
          child: bar,
        ),
      ),
    );
  }
}
