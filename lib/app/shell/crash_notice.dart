import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfContext, NfToast, NfToastAction, NfToastKind, NfToasts;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/diagnostics/report_outlets.dart'
    show ReportOutlets, reportOutletsProvider;
import 'package:skystream/common/diagnostics/report_writer.dart'
    show ReportWriter, reportWriterProvider;
import 'package:skystream/common/diagnostics/send_report.dart' show sendReport;
import 'package:skystream/common/navigation/root_navigator_key.dart'
    show rootNavigatorKey;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/l10n/generated/app_localizations.dart';

part 'crash_notice.g.dart';

/// The app's notice of a crash, over the app's own navigator.
@Riverpod(keepAlive: true)
CrashNotice crashNotice(Ref ref) => CrashNotice(
  context: () => rootNavigatorKey.currentContext,
  writer: () => ref.read(reportWriterProvider),
  outlets: () => ref.read(reportOutletsProvider),
);

/// Says that the app closed unexpectedly the last time it was used, in one toast
/// on whatever screen shows (plan 6F, R18).
///
/// - **Beside the words** stands the button that sends a report: "Share report",
///   or "Save report…" on a desktop. The report is the one of the log's page,
///   with the log of the run that ended. Nothing is sent without that press.
/// - **A TV's toast has no button,** so its words name the way to the row that
///   saves a report.
/// - **It waits to be seen** ([NfToast.waits]): a film that was opened at once
///   hides it, and it comes when the player has closed.
///
/// When to tell is start-up's to know, which looks at how the last runs ended.
class CrashNotice {
  /// A notice over [context], the root navigator's, which lies under the app's
  /// toast host, or null while there is none. [writer] and [outlets] are asked
  /// for when a report is wanted.
  CrashNotice({
    required this._context,
    required this._writer,
    required this._outlets,
  });

  final BuildContext? Function() _context;
  final ReportWriter Function() _writer;
  final ReportOutlets Function() _outlets;

  /// Tells it. While a start-up screen stands in the app's place it waits for
  /// the app.
  void tell() {
    final context = _context();
    if (context == null || !context.mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => tell());
      return;
    }
    NfToasts.of(context).show(_toast(context));
  }

  NfToast _toast(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final device = context.nf.device;
    if (device == DeviceClass.tv) {
      return NfToast(
        l10n.settingsCrashNoticeWay(
          l10n.settings,
          l10n.settingsApp,
          l10n.developerOptions,
        ),
        title: l10n.settingsCrashNotice,
        // Two sentences, and a way to remember.
        duration: const Duration(seconds: 8),
        waits: true,
      );
    }
    final desktop = device == DeviceClass.desktop;
    return NfToast(
      l10n.settingsCrashNotice,
      action: NfToastAction(
        label: desktop
            ? l10n.settingsCrashNoticeSave
            : l10n.settingsCrashNoticeShare,
        onPressed: () => unawaited(_send(context, desktop: desktop)),
      ),
      waits: true,
    );
  }

  Future<void> _send(BuildContext context, {required bool desktop}) async {
    if (!context.mounted) return;
    final toasts = NfToasts.of(context);
    final l10n = AppLocalizations.of(context)!;
    final window = MediaQuery.sizeOf(context);
    try {
      final file = await sendReport(
        writer: _writer(),
        outlets: _outlets(),
        desktop: desktop,
        title: l10n.settingsReportSave,
        // Where the toast was: an iPad's sheet hangs on it.
        from: Rect.fromLTWH(window.width / 2, window.height - 100, 1, 1),
      );
      if (file != null) {
        _say(toasts, l10n.settingsReportSaved(file), NfToastKind.success);
      }
    } on Object catch (error) {
      talker.warning('The report was not sent (${error.runtimeType})');
      _say(toasts, l10n.settingsReportFailed, NfToastKind.error);
    }
  }

  static void _say(NfToasts toasts, String text, NfToastKind kind) =>
      toasts.show(NfToast(text, kind: kind));
}
