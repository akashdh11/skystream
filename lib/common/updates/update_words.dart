import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import 'package:skystream/common/l10n/byte_size.dart';
import 'package:skystream/common/l10n/clock_text.dart';
import 'package:skystream/common/updates/app_update.dart' show UpdateState;
import 'package:skystream/common/updates/release.dart' show versionOfTag;
import 'package:skystream/common/updates/update_check.dart' show UpdateProblem;
import 'package:skystream/common/updates/update_download.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What the app says of a newer version of itself, in the dialog, the toasts and
/// the row in About (plan 6F, rulings R14 to R16).
extension UpdateWords on AppLocalizations {
  /// How far a download is: "42%".
  String updatePercent(int percent) =>
      NumberFormat.percentPattern(localeName).format(percent / 100);

  /// Why the file didn't come.
  String updateFileProblem(UpdateFileFailed failed) => switch (failed.why) {
    UpdateFileProblem.noNetwork => updateNoNetwork,
    UpdateFileProblem.stopped => updateStopped,
    UpdateFileProblem.damaged => updateDamaged,
    UpdateFileProblem.noRoom => switch (failed.size) {
      final int size => updateNoRoom(byteSize(size)),
      null => updateStopped,
    },
  };

  /// Why GitHub couldn't say whether there is a newer version.
  String updateCheckProblem(UpdateProblem problem) => switch (problem) {
    UpdateProblem.noNetwork => updateCheckNoNetwork,
    UpdateProblem.noAnswer => updateCheckNoAnswer,
    UpdateProblem.tooMany => updateCheckTooMany,
    UpdateProblem.unreadable => updateCheckUnread,
  };

  /// Where things stand, in one line. [now] says whether the last check was
  /// today: then it is told by its time, else by its day.
  String updateLine(UpdateState update, UpdateFile file, DateTime now) {
    if (file case UpdateFileComing(:final percent)) {
      return percent == null
          ? downloadingUpdate
          : updateComing(updatePercent(percent));
    }
    if (update.checking) return updateChecking;
    if (update.newer case final newer?) {
      return switch (file) {
        UpdateFileReady(:final tag) when tag == newer => updateReadyLine,
        _ => updateIsAvailable(versionText(newer)),
      };
    }
    return switch (update.problem) {
      final problem? => updateCheckProblem(problem),
      null => switch (update.checkedAt) {
        null => updateNeverChecked,
        final at => updateUpToDate(
          at.year == now.year && at.month == now.month && at.day == now.day
              ? clockTextOf(at, localeName)
              : DateFormat.MMMd(localeName).format(at),
        ),
      },
    };
  }
}

/// The version a release's [tag] names, without its `v`.
String versionText(String tag) => '${versionOfTag(tag) ?? tag}';
