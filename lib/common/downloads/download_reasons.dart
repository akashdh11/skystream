/// Why a download waits or has ended, in the words of its row (plan 5B, R15).
/// Only what is certain is said. An engine without a screen says it too, so
/// nothing here may lead to a plugin or to a store.
library;

import 'package:sky_core/sky_core.dart' show DownloadProblem;
import 'package:sky_downloads/sky_downloads.dart'
    show DiskTrouble, StopReason, WaitReason;

/// What a download waits for.
DownloadProblem problemOfWait(WaitReason reason) => switch (reason) {
  WaitReason.noNetwork => DownloadProblem.noNetwork,
  WaitReason.busy => DownloadProblem.siteBusy,
  // It is over as soon as the app has said that it is there, so hardly anybody
  // reads it.
  WaitReason.app => DownloadProblem.other,
};

/// Why a download has failed that the executor stopped for [reason], or null
/// when nobody knows.
///
/// An executor that can't tell says [StopReason.other]. Then the look at the
/// folder has the word: [isInReach], whether its drive answers, and [free], the
/// room there, against [missing], what is still to come.
DownloadProblem? problemOfStop(
  StopReason reason, {
  bool isInReach = true,
  int? free,
  int? missing,
}) => switch (reason) {
  // A bot check that is still there after all that could be tried
  // (`DownloadManager`) refuses the link.
  StopReason.refused || StopReason.botCheck => DownloadProblem.linkExpired,
  StopReason.busy => DownloadProblem.siteBusy,
  StopReason.noSpace => DownloadProblem.noSpace,
  StopReason.tooLarge => DownloadProblem.tooLarge,
  StopReason.noAccess => DownloadProblem.noPermission,
  StopReason.playlist => DownloadProblem.unsupported,
  StopReason.other when !isInReach => DownloadProblem.noPermission,
  StopReason.other when free != null && missing != null && free < missing =>
    DownloadProblem.noSpace,
  StopReason.other => null,
};

/// Why the disk didn't take a film, or null when nobody knows.
DownloadProblem? problemOfDisk(DiskTrouble trouble) => switch (trouble) {
  DiskTrouble.noSpace => DownloadProblem.noSpace,
  DiskTrouble.tooLarge => DownloadProblem.tooLarge,
  DiskTrouble.refused ||
  DiskTrouble.missing ||
  DiskTrouble.gone ||
  DiskTrouble.heldUp => DownloadProblem.noPermission,
  DiskTrouble.other => null,
};
