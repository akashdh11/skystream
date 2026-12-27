/// How one download is shown on a title's page and in its sources panel (plan 4E,
/// 4E-R6), as data: `download_look.dart` draws it.
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:skystream/common/downloads/title_downloads.dart';

/// How a download looks on a title's page and in its sources panel (plan 4E,
/// 4E-R6).
enum DownloadLook {
  /// There is none.
  none,
  queued,
  starting,
  running,
  paused,

  /// It goes on by itself, as once the network is back, or the site less busy.
  waiting,
  failed,
  done;

  /// How [state] looks; null is no download.
  static DownloadLook of(DownloadState? state) => switch (state?.phase) {
    null => none,
    DownloadPhase.queued => queued,
    DownloadPhase.starting => starting,
    DownloadPhase.running => running,
    DownloadPhase.paused => paused,
    DownloadPhase.waiting => waiting,
    DownloadPhase.failed => failed,
    DownloadPhase.done => done,
  };
}

/// All that is shown of one download. Two that are equal look the same, so
/// a control is built again only for a step that can be seen.
@immutable
final class DownloadShown {
  const DownloadShown(this.look, {this.percent});

  /// What [state] shows; null is no download.
  factory DownloadShown.of(DownloadState? state) =>
      DownloadShown(DownloadLook.of(state), percent: _percentOf(state));

  final DownloadLook look;

  /// How much has arrived, in percent, never more than is true; null while the
  /// size is unknown, and where [look] says it all.
  final int? percent;

  static int? _percentOf(DownloadState? state) => switch (state) {
    null ||
    DownloadState(
      phase: DownloadPhase.starting ||
          DownloadPhase.failed ||
          DownloadPhase.done,
    ) => null,
    // As Library counts it.
    DownloadState(:final receivedBytes?, :final totalBytes?)
        when totalBytes > 0 =>
      (receivedBytes * 100 ~/ totalBytes).clamp(0, 100),
    // 0.29 * 100 is a little less than 29.
    DownloadState(:final progress?) => (progress * 100 + 1e-6).floor(),
    _ => null,
  };

  @override
  bool operator ==(Object other) =>
      other is DownloadShown && other.look == look && other.percent == percent;

  @override
  int get hashCode => Object.hash(look, percent);

  @override
  String toString() => 'DownloadShown(${look.name}, $percent)';
}
