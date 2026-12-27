/// The glyph, the ring and the words of a download (plan 4E, 4E-R6), wherever a
/// title's page or its sources panel shows one.
library;

import 'package:flutter/widgets.dart' show IconData;
import 'package:nightfall/nightfall.dart' show NfIcons, NfRing, NfRingTone;
import 'package:skystream/common/downloads/download_shown.dart';
import 'package:skystream/common/downloads/download_text.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How a download looks and what it is called (4E-R6's table).
extension DownloadShownLook on DownloadShown {
  IconData get icon => switch (look) {
    DownloadLook.none ||
    DownloadLook.queued ||
    DownloadLook.starting ||
    DownloadLook.running => NfIcons.download,
    DownloadLook.paused => NfIcons.pause,
    DownloadLook.waiting => NfIcons.clock,
    DownloadLook.failed => NfIcons.alert,
    DownloadLook.done => NfIcons.check,
  };

  /// What is round [icon]: nothing while there is no download, so that a press
  /// shows at once, also in one that has to wait for its turn.
  NfRing? ringOn(AppLocalizations l10n) => switch (look) {
    DownloadLook.none => null,
    DownloadLook.starting => const NfRing(progress: null),
    DownloadLook.running => switch (percent) {
      null => const NfRing(progress: null),
      final percent => NfRing(progress: percent / 100, text: _percentOn(l10n)),
    },
    DownloadLook.queued ||
    DownloadLook.paused ||
    DownloadLook.waiting => NfRing(progress: (percent ?? 0) / 100),
    DownloadLook.failed => const NfRing(tone: NfRingTone.danger),
    DownloadLook.done => const NfRing(tone: NfRingTone.success),
  };

  String? _percentOn(AppLocalizations l10n) => switch (percent) {
    null => null,
    final percent => l10n.downloadPercent(percent, 100),
  };

  /// The word on a button that has room for one: "Paused", "37%".
  String wordOn(AppLocalizations l10n) => switch (look) {
    DownloadLook.none => l10n.download,
    DownloadLook.queued => l10n.libraryStatusQueued,
    DownloadLook.starting => l10n.libraryStatusStarting,
    DownloadLook.running => _percentOn(l10n) ?? l10n.downloading,
    DownloadLook.paused => l10n.statusPaused,
    DownloadLook.waiting => l10n.libraryStatusWaiting,
    DownloadLook.failed => l10n.failed,
    DownloadLook.done => l10n.downloaded,
  };

  /// What it is called where nothing else says that it is a download, as in a
  /// menu: "Downloading 37%", "Download paused".
  String nameOn(AppLocalizations l10n) => switch ((look, _percentOn(l10n))) {
    (DownloadLook.running, final percent?) => l10n.downloadIsRunning(percent),
    _ => _stateOn(l10n),
  };

  /// What a screen reader says of the download of [name], "S1 E4":
  /// "Downloading, 37 percent, S1 E4".
  String spokenOn(AppLocalizations l10n, {String? name}) => [
    _stateOn(l10n),
    if (percent case final percent?) l10n.downloadPercentSpoken(percent),
    ?name,
  ].join(', ');

  String _stateOn(AppLocalizations l10n) => switch (look) {
    DownloadLook.none => l10n.download,
    DownloadLook.queued => l10n.downloadIsQueued,
    DownloadLook.starting => l10n.downloadIsStarting,
    DownloadLook.running => l10n.downloading,
    DownloadLook.paused => l10n.downloadIsPaused,
    DownloadLook.waiting => l10n.downloadIsWaiting,
    DownloadLook.failed => l10n.libraryDownloadFailed,
    DownloadLook.done => l10n.downloaded,
  };
}
