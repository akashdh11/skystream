/// Library's History on the screen (plan 5A, task 5A-7): the frame of the tab
/// and its grid.
library;

import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfContext,
        NfIcons,
        NfToast,
        NfToastKind,
        NfToasts,
        NfToolbar,
        NfToolbarAction;
import 'package:sky_core/sky_core.dart' show LibraryTab;
import 'package:sky_data/sky_data.dart' show PrefKeys, WatchedTitle;
import 'package:skystream/common/browse/card_actions.dart' show CardKind;
import 'package:skystream/common/browse/saved_title_target.dart'
    show SavedTitle;
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/data/data_providers.dart'
    show historyStoreProvider;
import 'package:skystream/common/home/clear_history.dart';
import 'package:skystream/common/home/continue_watching.dart'
    show historyLabelOf;
import 'package:skystream/common/home/watched_words.dart';
import 'package:skystream/common/settings/setting_value.dart'
    show storedPrefProvider;
import 'package:skystream/features/library/application/library_history.dart';
import 'package:skystream/features/library/application/library_tab.dart'
    show libraryHasHistoryProvider;
import 'package:skystream/features/library/application/once_ready.dart';
import 'package:skystream/features/library/application/saved_limit.dart';
import 'package:skystream/features/library/presentation/library_frame.dart';
import 'package:skystream/features/library/presentation/library_write.dart';
import 'package:skystream/features/library/presentation/saved_grid.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The grid's focus group: its cards' stops are `library-history.<place>`.
const String _grid = 'library-history';

/// The frame of the History tab: everything that was watched and not removed,
/// finished titles too, under a bar that clears all of it.
///
/// It watches only whether there is anything, as [LibraryFrame] asks.
LibraryFrame historyFrame(BuildContext context, WidgetRef ref) {
  const tab = LibraryTab.history;
  final (:some, :failed) = ref.watch(
    libraryHistoryProvider.select(
      (state) => (some: state.hasSome, failed: state.hasError),
    ),
  );
  if (some ?? false) {
    final l10n = AppLocalizations.of(context)!;
    return LibraryFrame(
      tab: tab,
      toolbar: NfToolbar(
        id: '$_grid-bar',
        icon: NfIcons.history,
        title: l10n.historyTitle,
        actions: [
          NfToolbarAction(
            id: 'clear',
            icon: NfIcons.trash,
            label: l10n.clearAll,
            onPressed: () => unawaited(_clearAll(context, ref)),
          ),
        ],
      ),
      entryStop: '$_grid.0',
      slivers: const [_RecordingOff(), _History()],
    );
  }
  return LibraryFrame(
    tab: tab,
    state: switch (some) {
      _ when failed => LibraryFailed(
        onRetry: () => ref
          ..invalidate(libraryHistoryProvider)
          ..invalidate(libraryHasHistoryProvider),
      ),
      null => const LibraryLoading(shapes: [SavedGridShapes()]),
      _ => const LibraryEmpty(),
    },
  );
}

Future<void> _clearAll(BuildContext context, WidgetRef ref) async {
  if (!await confirmClearHistory(context) || !context.mounted) return;
  final store = ref.read(historyStoreProvider);
  await _remove(
    context,
    store.clear,
    done: AppLocalizations.of(context)!.watchHistoryCleared,
  );
}

/// Runs [remove] and says [done], as Home does, or that the store refused it.
/// The grid may be gone by then: the message outlives it.
Future<void> _remove(
  BuildContext context,
  Future<void> Function() remove, {
  required String done,
}) async {
  final toasts = NfToasts.of(context);
  if (await tryRemoval(context, () => remove().then((_) => true)) == null) {
    return;
  }
  toasts.show(NfToast(done, kind: NfToastKind.success));
}

/// The line that says why nothing new comes, while the person has switched the
/// watch history off. Else it has no height.
class _RecordingOff extends ConsumerWidget {
  const _RecordingOff();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final records = ref.watch(storedPrefProvider(PrefKeys.watchHistoryEnabled));
    final tokens = context.nf;
    return SliverToBoxAdapter(
      child: records
          ? null
          : Padding(
              padding: EdgeInsets.fromLTRB(
                tokens.spacing.gutter,
                0,
                tokens.spacing.gutter,
                tokens.spacing.s16,
              ),
              child: Text(
                AppLocalizations.of(context)!.historyOff,
                style: tokens.typography.body.copyWith(
                  color: tokens.colors.text2,
                ),
              ),
            ),
    );
  }
}

/// The grid of what was watched. A title that was begun has its bar, and one
/// that was finished says so on its poster.
class _History extends ConsumerWidget {
  const _History();

  static SavedCard _cardOf(WatchedTitle row, AppLocalizations l10n) {
    final (:entry, :isFinished) = row;
    final poster = entry.posterUrl;
    final line = watchedCaption(entry, l10n, finished: isFinished);
    return SavedCard(
      title: entry.title,
      line: line,
      artUrl: poster.trim().isEmpty ? null : poster,
      progress: isFinished ? null : watchedPart(entry),
      mark: isFinished ? l10n.watched : null,
      // The mark and the bar aren't said.
      label: isFinished
          ? [entry.title, l10n.watched, ?line].join(', ')
          : watchedName(entry, l10n),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows =
        ref.watch(libraryHistoryProvider.select((state) => state.value)) ??
        const [];
    final limit = savedLimitProvider(LibraryTab.history);
    return SavedGrid<WatchedTitle>(
      id: _grid,
      rows: rows,
      keyOf: (row) => row.entry.titleUrl,
      cardOf: _cardOf,
      titleOf: (row) => SavedTitle.ofHistory(row.entry),
      seedOf: (row, target) => TitleSeed.ofHistory(row.entry, target),
      menu: CardKind.continueWatching,
      aboutOf: (row, l10n, target, view) => watchedAbout(
        row.entry,
        l10n,
        finished: row.isFinished,
        provider: view == null
            ? null
            : historyLabelOf(row.entry, target: target, view: view),
      ),
      playsOn: (row) => !row.isFinished,
      onRemove: (row) {
        final store = ref.read(historyStoreProvider);
        return _remove(
          context,
          () => store.remove(row.entry.titleUrl),
          done: AppLocalizations.of(context)!
              .removedFromHistory(row.entry.title),
        );
      },
      onNearEnd: rows.length < ref.watch(limit)
          ? null
          : ref.read(limit.notifier).grow,
    );
  }
}
