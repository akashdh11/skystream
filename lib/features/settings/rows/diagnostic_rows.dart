import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:nightfall/nightfall.dart'
    show NfIcons, NfToast, NfToastKind, NfToasts;
import 'package:skystream/common/diagnostics/report_outlets.dart'
    show reportOutletsProvider;
import 'package:skystream/common/diagnostics/report_writer.dart'
    show reportFileName, reportWriterProvider;
import 'package:skystream/common/files/user_files.dart' show FilesNotAllowed;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/settings/presentation/logs_page.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Where the log's page is.
const String _logsPlace = 'app/developer/logs';

/// The log, on a page of its own.
final PageRow logsRow = PageRow(
  id: 'app.logs',
  icon: NfIcons.code,
  title: (l10n) => l10n.viewLogs,
  line: (l10n, _) => l10n.viewLogsSubtitle,
  page: SettingsPageSpec.body(
    id: 'logs',
    title: (l10n) => l10n.settingsLogs,
    body: (_) => LogsPage(group: 'settings-${_logsPlace.replaceAll('/', '-')}'),
  ),
);

/// Writes a report where a file manager or a USB stick finds it. For a TV, whose
/// log page has no way to send one (plan 6F, R4).
final ActionRow saveReportRow = ActionRow(
  id: 'app.report',
  icon: NfIcons.download,
  title: (l10n) => l10n.settingsReportSave,
  line: (l10n, _) => l10n.settingsReportSaveLine,
  shownWhen: onTv,
  onPressed: _saveReport,
);

Future<void> _saveReport(BuildContext context, WidgetRef ref) async {
  // Taken at the press: the page may be gone by the time the file is written.
  final toasts = NfToasts.of(context);
  final l10n = AppLocalizations.of(context)!;
  final outlets = ref.read(reportOutletsProvider);
  final writer = ref.read(reportWriterProvider);
  try {
    final file = await outlets.keep(
      reportFileName(DateTime.now()),
      await writer.write(),
    );
    toasts.show(
      NfToast(l10n.settingsReportSaved(file), kind: NfToastKind.success),
    );
  } on FilesNotAllowed {
    toasts.show(
      NfToast(l10n.settingsReportNotAllowed, kind: NfToastKind.error),
    );
  } on Object catch (error) {
    talker.warning('The report was not saved (${error.runtimeType})');
    toasts.show(NfToast(l10n.settingsReportFailed, kind: NfToastKind.error));
  }
}
