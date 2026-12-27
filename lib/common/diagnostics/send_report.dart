import 'dart:ui' show Rect;

import 'package:skystream/common/diagnostics/log_tail.dart' show LoggedEntry;
import 'package:skystream/common/diagnostics/report_outlets.dart'
    show ReportOutlets;
import 'package:skystream/common/diagnostics/report_writer.dart'
    show ReportWriter, reportFileName;

/// Writes a report and hands it to the person, who decides where it goes: a
/// [desktop] asks where to save it, in a window called [title], any other device
/// opens the system's sheet, which hangs on [from] where it hangs on something.
///
/// The report's log is [log], or the one that is read now. It answers with the
/// name of the file that was saved, or with null when there is none to tell of:
/// the system's sheet says itself what became of it. It fails when the report
/// can't be written or handed over.
Future<String?> sendReport({
  required ReportWriter writer,
  required ReportOutlets outlets,
  required bool desktop,
  required String title,
  required Rect? from,
  List<LoggedEntry>? log,
}) async {
  final report = await writer.write(log: log);
  final name = reportFileName(DateTime.now());
  if (desktop) return outlets.save(name, report, title: title);
  await outlets.share(name, report, from: from);
  return null;
}
