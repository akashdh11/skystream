import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show MultimediaItem, StreamResult;
import 'package:skystream/common/downloads/download_shown.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/stremio_play.dart'
    show subtitleLanguageNameProvider;
import 'package:skystream/common/sources/source_link.dart';
import 'package:skystream/common/sources/source_row.dart';
import 'package:skystream/features/title/application/download_flow.dart';
import 'package:skystream/features/title/application/sources_view.dart'
    show LinkSave;

part 'sources_save.g.dart';

/// The link that is saved from an open sources panel (plan 4E, 4E-R9), or null.
///
/// It is checked, and starts as soon as that has passed. One at a time: another
/// link takes its place, and what was asked for the first ends then, as it does
/// with the panel. Once it has begun, its row shows how the download is doing,
/// for as long as the panel is open and there is one.
@riverpod
class SourcesSave extends _$SourcesSave {
  /// The one that is checked or about to start, and who waits for that.
  ({DownloadFlow flow, Completer<DownloadFlow?> done})? _asked;

  /// Until when the last one that was ended here may still start.
  Future<void>? _before;

  /// How the download is doing, as [heard] was told last.
  DownloadState? _download;

  /// Whether that of the link that was begun here has been seen.
  bool _isSeen = false;

  @override
  LinkSave? build(SourcesRequest request) {
    ref.onDispose(_drop);
    return null;
  }

  /// Checks [link] and saves it as [item], the title with the ids that are known
  /// of it. A torrent is saved from [direct], debrid's link to its file; or as it
  /// is, with [isFetched], while debrid still fetches that.
  ///
  /// Completes with what came of it: it has begun, it can't be saved, or the
  /// person is to say it once more, since the app went out of sight meanwhile or
  /// it only [asks]. Whoever gets that has to dispose of it. Null when nothing
  /// came of it: it is being checked already, or [cancel] or another link has
  /// ended it.
  Future<DownloadFlow?> save(
    SourceLink link, {
    StreamResult? direct,
    bool isFetched = false,
    bool asks = false,
    required TitleDownloads downloads,
    required MultimediaItem item,
    required bool Function() isInSight,
  }) {
    if (isAtWorkOn(link)) return Future.value();
    _drop();
    final stream =
        direct ??
        link.toStreamResult(
          languageName: ref.read(subtitleLanguageNameProvider),
        );
    if (stream == null) return Future.value();
    final done = Completer<DownloadFlow?>();
    final flow = DownloadFlow(
      downloads: downloads,
      item: item,
      episode: request.episode,
      link: stream,
      // Once it is a dialog's, that lies over whoever asked for it here.
      isInSight: () => isAppInSight() && (done.isCompleted || isInSight()),
      after: _before,
      isFetched: isFetched,
    );
    void look() {
      switch (flow.step) {
        case DownloadChecking() || DownloadStarting():
        // Debrid has been asked before it comes here ([direct]).
        case DownloadByDebrid() || DownloadFetching():
          return;
        case DownloadBegun(isNew: true):
          begun(link);
        case DownloadBegun() || DownloadReady() || DownloadStopped():
          state = null;
      }
      flow.removeListener(look);
      _asked = null;
      done.complete(flow);
    }

    flow.addListener(look);
    if (!asks) flow.download();
    _asked = (flow: flow, done: done);
    state = (link: link, shows: SourceDownload.checking);
    return done.future;
  }

  /// The download of [link] has begun: its row shows it from now on.
  void begun(SourceLink link) {
    // One that failed is begun anew.
    final now = _download?.phase == DownloadPhase.failed ? null : _download;
    _isSeen = now != null;
    state = (link: link, shows: _shownOf(now));
  }

  /// The title's download is doing as [download] says; null is none. The row of
  /// a link that was saved here shows that, and offers its link again once it has
  /// been deleted.
  void heard(DownloadState? download) {
    _download = download;
    final link = state?.link;
    if (link == null || _asked != null) return;
    if (download != null) {
      _isSeen = true;
    } else if (_isSeen) {
      state = null;
      return;
    }
    state = (link: link, shows: _shownOf(download));
  }

  /// Until the first word of a new one it waits for its turn.
  static SourceDownload _shownOf(DownloadState? download) =>
      SourceDownload.begun(
        download == null
            ? const DownloadShown(DownloadLook.queued)
            : DownloadShown.of(download),
      );

  /// Whether [link] is the one that is checked or about to start.
  bool isAtWorkOn(SourceLink link) =>
      _asked != null && (state?.link.isSameAs(link) ?? false);

  /// Whether a link is being given to the system: the download that is listed by
  /// then is its own.
  bool isStarting() => _asked?.flow.step is DownloadStarting;

  /// Ends the check that runs: nothing of it starts, not even later. What has
  /// begun goes on.
  void cancel() {
    if (_asked == null) return;
    _drop();
    state = null;
  }

  void _drop() {
    final asked = _asked;
    if (asked == null) return;
    _asked = null;
    _before = asked.flow.gone;
    asked.flow.dispose();
    asked.done.complete();
  }
}
