/// Several episodes that a person saves at once (plan 4E, 4E-R5).
library;

import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaItem, StreamResult;
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/features/title/application/title_download.dart';
import 'package:skystream/features/title/application/title_seasons.dart'
    show TitleSeasonsState;
import 'package:skystream/features/title/application/title_selection.dart'
    show TitleSelection;
import 'package:skystream/features/title/domain/air_date.dart' show hasAired;

/// What a download of the episodes that are ticked can do (4E-R5).
enum SelectedSaves {
  /// It can begin for one or more of them.
  some,

  /// Nothing yet: none is ticked, or a season is waited for.
  none,

  /// Nothing more: some of them are on their way, or stand still on it, and no
  /// other can begin.
  onTheirWay,

  /// Nothing yet: none of those that aren't saved is out.
  notOut,

  /// Nothing: all of them are saved.
  saved;

  /// What it can do with what is ticked in [selection] at [now].
  static SelectedSaves of(
    TitleSelection selection, {
    required TitleSeasonsState seasons,
    required TitleSavesState saves,
    required DateTime now,
  }) {
    if (episodesToSave(
      selection,
      seasons: seasons,
      saves: saves,
      now: now,
    ).isNotEmpty) {
      return some;
    }
    if (selection.isWaiting) return none;
    var why = none;
    for (final episode in seasons.numbers.expand(
      (number) => seasons.here[number] ?? const <Episode>[],
    )) {
      if (!selection.has(episode)) continue;
      switch (saves.stateOf(episode)?.phase) {
        case null:
          why = notOut;
        case DownloadPhase.done:
          if (why == none) why = saved;
        default:
          return onTheirWay;
      }
    }
    return why;
  }
}

/// Which of the episodes that are ticked in [selection] a download can begin for
/// at [now], in the title's order: those that are out, and have none, or one that
/// failed. None where the page offers no new download, or while a season is waited
/// for, whose episodes are ticked as it comes.
Iterable<Episode> episodesToSave(
  TitleSelection selection, {
  required TitleSeasonsState seasons,
  required TitleSavesState saves,
  required DateTime now,
}) => selection.isWaiting || !saves.isKnown || !saves.offersNew
    ? const []
    : seasons.numbers
          .expand((number) => seasons.here[number] ?? const <Episode>[])
          .where(
            (episode) =>
                selection.has(episode) &&
                switch (saves.stateOf(episode)?.phase) {
                  null => hasAired(episode, now),
                  final phase => phase == DownloadPhase.failed,
                },
          );

/// Queues [episodes], one after the other, so that they come in this order. Each
/// finds a link of its own as its turn is near, one that is [like] the one the
/// person picked for the episode before them all: a link that is looked for now
/// would be dead by then. [item] is the title as an episode of it is saved.
///
/// Gives how many of them are in the queue, those among them that were there
/// already.
Future<int> queueLike(
  StreamResult like,
  List<Episode> episodes, {
  required TitleDownloads downloads,
  required MultimediaItem Function(Episode episode) item,
}) async {
  var queued = 0;
  for (final episode in episodes) {
    final answer = await downloads.start(
      DownloadRequest(item: item(episode), episode: episode, like: like),
    );
    switch (answer) {
      case DownloadStart.started || DownloadStart.alreadyThere:
        queued++;
      case DownloadStart.noPermission ||
          DownloadStart.noSpace ||
          DownloadStart.failed:
        break;
    }
  }
  return queued;
}
