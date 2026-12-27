/// The bar over Library's Downloads (plan 5A, 5A-R11; plan 5B, 5B-R17): the
/// list's name, which is that of a queue only while something in it isn't done,
/// with Pause all or Resume all and Select, and in its place, while somebody is
/// picking, how many are ticked and what can be done with them.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show NfIcons, NfToolbar, NfToolbarAction;
import 'package:riverpod_annotation/experimental/scope.dart';
import 'package:skystream/features/library/application/downloads_list.dart'
    show QueueAction;
import 'package:skystream/features/library/application/downloads_removal.dart';
import 'package:skystream/features/library/application/downloads_selection.dart';
import 'package:skystream/features/library/application/library_downloads.dart';
import 'package:skystream/features/library/presentation/downloads_host.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The bar, which hears by itself what is ticked: a tick builds it, and nothing
/// round it.
@Dependencies([DownloadsSelection])
class DownloadsBar extends ConsumerWidget {
  const DownloadsBar({super.key});

  /// Its id, which its stops' ids begin with, in both its forms.
  static const String id = 'library-downloads-bar';

  /// Pauses all, or goes on with all once nothing is left to pause: one button,
  /// so that focus stays on it.
  static const String queueStop = '$id.queue';

  /// Begins the picking, and has focus again when that ends in the bar.
  static const String selectStop = '$id.select';

  /// Ticks all. It gets focus when the picking has begun from [selectStop].
  static const String allStop = '$id.all';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final ticked = ref.watch(
      downloadsSelectionProvider.select((ticked) => ticked?.ids.length),
    );
    if (ticked == null) {
      final host = DownloadsHost.of(context);
      final (:queue, :isAllDone) = ref.watch(
        downloadsListProvider.select(
          (list) => (
            queue: list.value?.queueAction,
            isAllDone: list.value?.isAllDone ?? false,
          ),
        ),
      );
      return NfToolbar(
        id: id,
        icon: NfIcons.library,
        title: isAllDone ? l10n.libraryAllDownloads : l10n.libraryDownloadQueue,
        actions: [
          if (queue != null)
            NfToolbarAction(
              id: 'queue',
              icon: switch (queue) {
                QueueAction.pause => NfIcons.pause,
                QueueAction.resume => NfIcons.play,
              },
              label: switch (queue) {
                QueueAction.pause => l10n.libraryPauseAll,
                QueueAction.resume => l10n.libraryResumeAll,
              },
              glyphIsEnough: true,
              onPressed: host.goAll,
            ),
          NfToolbarAction(
            id: 'select',
            icon: NfIcons.select,
            label: l10n.librarySelect,
            onPressed: host.select,
          ),
        ],
      );
    }
    final areAll =
        ticked ==
        ref.watch(
          downloadsListProvider.select((list) => list.value?.tasks.length),
        );
    final isLooking = ref.watch(
      removalLookProvider.select((button) => button == RemovalLook.bar),
    );
    final selection = ref.read(downloadsSelectionProvider.notifier);
    return NfToolbar.selecting(
      id: id,
      count: l10n.librarySelectedCount(ticked),
      closeLabel: l10n.libraryCancelSelection,
      onClose: selection.end,
      actions: [
        NfToolbarAction(
          id: 'all',
          icon: NfIcons.select,
          label: areAll ? l10n.libraryDeselectAll : l10n.librarySelectAll,
          onPressed: selection.toggleAll,
        ),
        NfToolbarAction(
          id: 'delete',
          icon: NfIcons.trash,
          label: l10n.libraryDeleteSelected,
          danger: true,
          glyphIsEnough: true,
          busy: isLooking,
          onPressed: ticked == 0
              ? null
              : DownloadsHost.of(context).deleteTicked,
        ),
      ],
    );
  }
}
