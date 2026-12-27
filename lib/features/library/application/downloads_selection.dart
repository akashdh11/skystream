/// Picking downloads in Library (plan 5A, 5A-R11): which are ticked, and how the
/// picking ends.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderSubscription;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/features/library/application/downloads_list.dart';
import 'package:skystream/features/library/application/library_downloads.dart';

part 'downloads_selection.g.dart';

/// The downloads ticked, by task id. When the picking began [fromRow] it ends
/// with the last tick; from the toolbar it stays until it is ended.
///
/// It names downloads and never shows: how many episodes of a show are ticked is
/// worked out by whoever draws it.
typedef TickedDownloads = ({Set<String> ids, bool fromRow});

/// What is ticked under Library's Downloads, or null while nobody is picking.
///
/// Library's page watches it for as long as Downloads show, so it ends when they
/// are left. Library over a title has a picking of its own (`LibraryOverPage`).
@Riverpod(dependencies: [])
class DownloadsSelection extends _$DownloadsSelection {
  /// Hears of the list once somebody has begun: a tick goes with its row.
  ProviderSubscription<Object?>? _rows;

  @override
  TickedDownloads? build() => null;

  /// Begins: with [ids], from the menu of their row, or with nothing ticked,
  /// from the toolbar.
  void begin([Iterable<String>? ids]) {
    _rows ??= ref.listen(downloadsListProvider, (_, _) => _prune());
    state = (ids: {...?ids}, fromRow: ids != null);
    _prune();
  }

  /// Ticks all of [ids], or none of them any more when all are ticked: a
  /// download, or the episodes of a show.
  void toggle(Iterable<String> ids) {
    final ticked = state?.ids;
    if (ticked == null) return;
    _tick(
      ticked.containsAll(ids)
          ? ticked.difference(ids.toSet())
          : {...ticked, ...ids},
    );
  }

  /// Ticks every download, those in closed cards too, or none any more when all
  /// are ticked.
  void toggleAll() => toggle(_list?.tasks ?? const []);

  /// Ticks every download.
  void tickAll() {
    if (state != null) _tick({...?_list?.tasks});
  }

  void end() => state = null;

  DownloadsList? get _list => ref.read(downloadsListProvider).value;

  void _tick(Set<String> ids) => state = switch (state) {
    null => null,
    (ids: _, fromRow: true) when ids.isEmpty => null,
    (ids: _, :final fromRow) => (ids: ids, fromRow: fromRow),
  };

  /// Takes off the ticks of downloads that have gone. Without any left there is
  /// nothing to pick.
  void _prune() {
    final ticked = state?.ids;
    final list = _list;
    if (ticked == null || list == null) return;
    if (list.isEmpty) return end();
    final there = ticked.intersection(list.tasks.toSet());
    if (there.length < ticked.length) _tick(there);
  }
}
