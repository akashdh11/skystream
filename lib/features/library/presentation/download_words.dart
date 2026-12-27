/// What Library's Downloads say, in the words of a language (plan 5A, §5).
library;

import 'package:sky_core/sky_core.dart' show DownloadProblem, DubStatus;
import 'package:sky_data/sky_data.dart' show DownloadRow;
import 'package:skystream/common/downloads/delete_question.dart';
import 'package:skystream/common/downloads/download_text.dart';
import 'package:skystream/features/library/application/downloads_list.dart';
import 'package:skystream/features/library/application/downloads_removal.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

export 'package:skystream/common/downloads/download_text.dart';

/// What stands between the parts of a line.
const String downloadDot = ' · ';

/// The words of the downloads in the language of [l10n].
extension DownloadWords on AppLocalizations {
  /// Which episode it is: "S2 E5: The Ash Road", "E12: Rainline", "S2 E5" or
  /// "Finale". The voice stands by the number, "S2 E5 (Dub): The Ash Road", since
  /// the end of a long name is cut off.
  String downloadEpisode(EpisodeLabel label) {
    final (:season, :number, :name, :voice) = label;
    final spoken = switch (voice) {
      DubStatus.dubbed => dub,
      DubStatus.subbed => sub,
      DubStatus.none => null,
    };
    String said(String episode) =>
        spoken == null ? episode : libraryEpisodeVoice(episode, spoken);
    if (number == null) return name == null ? spoken ?? '' : said(name);
    final short = said(
      season == null
          ? playerEpisodeNumber(number)
          : playerSeasonEpisode(season, number),
    );
    return name == null ? short : libraryEpisodeNamed(short, name);
  }

  /// How a download stands. Of a file that isn't there it is a whole sentence,
  /// and one that waits says for what when [problem] tells.
  String downloadStand(DownloadStand stand, [DownloadProblem? problem]) =>
      switch (stand) {
        DownloadStand.queued => libraryStatusQueued,
        DownloadStand.starting => libraryStatusStarting,
        DownloadStand.downloading => downloading,
        DownloadStand.waiting => switch (problem) {
          DownloadProblem.noNetwork => libraryWaitingNetwork,
          DownloadProblem.siteBusy => libraryWaitingBusy,
          DownloadProblem.linkExpired => libraryFindsLink,
          DownloadProblem.debridFetches => libraryDebridFetches,
          _ => libraryStatusWaiting,
        },
        DownloadStand.paused => statusPaused,
        DownloadStand.failed => statusFailed,
        DownloadStand.completed => completed,
        DownloadStand.gone => libraryFileGone,
        DownloadStand.outOfReach => libraryFileOutOfReach,
      };

  /// What a row's first button is called.
  String downloadAction(RowAction action) => switch (action) {
    RowAction.pause => pause,
    RowAction.resume => resume,
    RowAction.retry => retry,
    RowAction.play => play,
    RowAction.again => libraryDownloadAgain,
  };

  /// Why a download failed, or null when there is nothing to say.
  String? downloadReason(DownloadProblem? problem) => switch (problem) {
    DownloadProblem.other || null => null,
    final problem => downloadProblemText(this, problem),
  };

  /// What the download [row] is called in a sentence ([downloadFullName]), or ''
  /// for one without a name ([DownloadText.downloadNameInText]).
  String downloadName(DownloadRow row) =>
      downloadNameInText(downloadFullName(row));

  /// What the download [row] is called: "Glass Harbor · S1 E6: Low Tide".
  String downloadFullName(DownloadRow row) {
    final episode = switch (episodeLabelOf(row)) {
      final label? => downloadEpisode(label),
      null => '',
    };
    return [
      row.title.trim(),
      episode,
    ].where((part) => part.isNotEmpty).join(downloadDot);
  }

  /// The words of [question]. [name] is the download's when it is about one,
  /// and [areEpisodes] says that all it is about are of one show.
  RemovalWords removalWords(
    RemovalQuestion question, {
    String name = '',
    bool areEpisodes = false,
  }) => removalWordsOf(
    this,
    form: question.form,
    count: question.taskIds.length,
    name: name,
    bytes: question.bytes,
    isUnfinished: question.isUnfinished,
    areEpisodes: areEpisodes,
  );

  /// How many downloads stand how, without those there are none of: "2
  /// downloading · 1 queued".
  String downloadTally(DownloadsTally tally) => [
    if (tally.downloading > 0) libraryCountDownloading(tally.downloading),
    if (tally.queued > 0) libraryCountQueued(tally.queued),
    if (tally.waiting > 0) libraryCountWaiting(tally.waiting),
    if (tally.paused > 0) libraryCountPaused(tally.paused),
    if (tally.failed > 0) libraryCountFailed(tally.failed),
  ].join(downloadDot);

  /// How many episodes of [show] are saved, and, while not all are done, how
  /// many are and how many have failed.
  String downloadedEpisodes(ShowEntry show) => [
    episodeCountOnly(show.episodes),
    if (show.done > 0 && show.done < show.episodes) libraryCountDone(show.done),
    if (show.failed > 0) libraryCountFailed(show.failed),
  ].join(downloadDot);
}
