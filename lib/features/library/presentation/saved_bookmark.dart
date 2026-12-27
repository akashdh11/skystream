/// A bookmark in one of Library's grids: its card, and taking it away (plan 5A,
/// task 5A-6).
library;

import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfContext, NfToast, NfToastAction, NfToasts;
import 'package:sky_data/sky_data.dart' show ListedBookmark;
import 'package:skystream/common/data/data_providers.dart'
    show bookmarkStoreProvider;
import 'package:skystream/common/data/try_write.dart';
import 'package:skystream/features/library/presentation/bookmark_undo.dart';
import 'package:skystream/features/library/presentation/library_write.dart';
import 'package:skystream/features/library/presentation/saved_grid.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The card of [row]: its name alone under its poster, and a bar on a film that was
/// begun.
SavedCard bookmarkCardOf(ListedBookmark row, AppLocalizations l10n) {
  final (:bookmark, :progress) = row;
  final poster = bookmark.posterUrl;
  return SavedCard(
    title: bookmark.title,
    artUrl: poster.trim().isEmpty ? null : poster,
    progress: progress,
    // The bar isn't said.
    label: progress == null
        ? null
        : '${bookmark.title}, '
              '${l10n.percentWatched((progress * 100).round())}',
  );
}

/// Removes the title's bookmark, and with it the title from every collection. A TV's
/// message has no button, so there it stays removed; elsewhere Undo brings the very
/// same one back to its places, wherever the person is by then. No key reaches a
/// message, so the page has a shortcut for it ([BookmarkUndo]).
Future<void> removeBookmark(
  BuildContext context,
  WidgetRef ref,
  ListedBookmark row,
) async {
  final l10n = AppLocalizations.of(context)!;
  final toasts = NfToasts.of(context);
  final tv = context.nf.device == DeviceClass.tv;
  final store = ref.read(bookmarkStoreProvider);
  final shortcut = BookmarkUndo.of(context);
  final removed = await tryRemoval(
    context,
    () => store.removeTitle(row.bookmark),
  );
  if (removed == null) return;
  // One that was added again meanwhile stays as it is.
  void undo() => unawaited(
    tryWrite(
      toasts,
      () => Future.wait(removed.map(store.addOrKeep)),
      refused: l10n.bookmarkAddFailed,
    ),
  );
  shortcut.offer(undo);
  toasts.show(
    NfToast(
      l10n.bookmarkRemoved,
      action: tv
          ? null
          : NfToastAction(label: l10n.libraryUndo, onPressed: undo),
    ),
  );
}
