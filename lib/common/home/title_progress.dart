/// A title's progress by its history key (plan 3D, Ruling 3D-19; R3-8):
/// what a card draws under a title whose row holds that title's own
/// progress. Phase 5 draws it (HOME-23).
library;

import 'dart:async' show StreamTransformer;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show HistoryEntry;
import 'package:skystream/common/data/data_providers.dart'
    show historyStoreProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'title_progress.g.dart';

/// The progress of the title whose history key is [historyKey] (Ruling
/// 3D-19), as its row changes: its `positionMs` over its `durationMs`, held
/// to 0..1, so a position past the end reads 1.
///
/// - **Null** when there is no row, when its `durationMs` is not above 0, or
///   when its content type is `series`, `anime` or `livestream`: a series' or
///   an anime's title row holds one episode's progress (HOME-23's note), and
///   a live channel's is 0/0. Every other row holds its title's own, a film's
///   or an `other` row's (R3-8's "movie rows only").
/// - **One provider per title** (rule 8), dropped once nothing reads it.
/// - **Each value once:** a write that leaves the progress as it was, such
///   as a newer time alone, gives nothing.
/// - **A row that can't be read** has no progress either: null, and a line in
///   the log. A failure isn't handed on. A provider that watched it would be
///   built again, which rests this stream for a moment, and the database asks
///   anew after a rest: that would go round for as long as it fails.
@riverpod
Stream<double?> titleProgress(Ref ref, String historyKey) => ref
    .watch(historyStoreProvider)
    .watchTitle(historyKey)
    .transform(
      StreamTransformer<HistoryEntry?, double?>.fromHandlers(
        handleData: (row, said) => said.add(_progressOf(row)),
        handleError: (error, _, said) {
          // Nothing of the title: the kind of failure alone.
          talker.warning("A title's progress: no row (${error.runtimeType})");
          said.add(null);
        },
      ),
    )
    .distinct();

/// The content types whose title row holds no progress of the title's own.
const Set<String> _noTitleProgress = {'series', 'anime', 'livestream'};

/// [row]'s progress, held to 0..1, or null when it holds none of its
/// title's own.
double? _progressOf(HistoryEntry? row) {
  if (row == null ||
      row.durationMs <= 0 ||
      _noTitleProgress.contains(row.contentType)) {
    return null;
  }
  return (row.positionMs / row.durationMs).clamp(0.0, 1.0);
}
