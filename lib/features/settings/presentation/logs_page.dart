import 'dart:async' show unawaited;

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show MaterialLocalizations;
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusGroup,
        FocusGroupKind,
        NfAction,
        NfButton,
        NfButtonStyle,
        NfContext,
        NfEmptyState,
        NfIcons,
        NfSpinner,
        NfTextPage,
        NfTextPart,
        NfTextTone,
        NfToast,
        NfToastKind,
        NfToasts;
import 'package:sky_core/sky_core.dart' show LogLevel;
import 'package:skystream/common/diagnostics/app_report.dart'
    show kCopiedReportChars;
import 'package:skystream/common/diagnostics/log_tail.dart'
    show LoggedEntry, logTailProvider;
import 'package:skystream/common/diagnostics/report_outlets.dart'
    show reportOutletsProvider;
import 'package:skystream/common/diagnostics/report_writer.dart'
    show reportWriterProvider;
import 'package:skystream/common/diagnostics/send_report.dart' show sendReport;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/widgets/fill_remaining_sliver.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The end of the log, to read, and the ways to send a report with it (plan 6F,
/// R2 and R4). Settings gives it its frame.
///
/// The newest entry stands first, under the day it is from. The text is the log
/// as it was when the page opened: it doesn't move under the eyes of the person
/// who reads it, and opening the page again shows what came since.
///
/// ## The report
///
/// Over the text stand **Copy**, for a message to somebody, and **Share** on a
/// phone and a tablet or **Save…** on a desktop, for all of it as a file. Each
/// sends the log that is shown, with what the app and the device are and the
/// newest crashes. The text's first lines say what is in it. Nothing is sent by
/// itself.
///
/// A TV has none of them: there it is the row "Save report" beside the one that
/// opens this page.
class LogsPage extends ConsumerStatefulWidget {
  /// The log's page. Its stops are named after [group], the page's own.
  const LogsPage({super.key, required this.group});

  /// The name of the page's focus group.
  final String group;

  @override
  ConsumerState<LogsPage> createState() => _LogsPageState();
}

/// What a press on a button set going.
enum _Doing { nothing, copying, sending }

class _LogsPageState extends ConsumerState<LogsPage> {
  final GlobalKey _send = GlobalKey();
  _Doing _doing = _Doing.nothing;

  /// The text for [_shown], in the language of [_l10n]: the same list for as
  /// long as those are the same.
  List<NfTextPart> _parts = const [];
  List<LoggedEntry>? _shown;
  AppLocalizations? _l10n;

  List<NfTextPart> _partsOf(List<LoggedEntry> entries, BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (!identical(entries, _shown) || l10n != _l10n) {
      _shown = entries;
      _l10n = l10n;
      _parts = logParts(entries, l10n, MaterialLocalizations.of(context));
    }
    return _parts;
  }

  Future<void> _copy(List<LoggedEntry> log) => _do(_Doing.copying, () async {
    final l10n = AppLocalizations.of(context)!;
    final report = await ref
        .read(reportWriterProvider)
        .write(log: log, most: kCopiedReportChars);
    await Clipboard.setData(ClipboardData(text: report));
    return l10n.extensionCopied;
  });

  Future<void> _handOver(List<LoggedEntry> log) =>
      _do(_Doing.sending, () async {
        final l10n = AppLocalizations.of(context)!;
        final box = _send.currentContext?.findRenderObject() as RenderBox?;
        final file = await sendReport(
          writer: ref.read(reportWriterProvider),
          outlets: ref.read(reportOutletsProvider),
          desktop: context.nf.device == DeviceClass.desktop,
          title: l10n.settingsReportSave,
          from: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
          log: log,
        );
        return file == null ? null : l10n.settingsReportSaved(file);
      });

  /// Does [work], whose button is busy meanwhile, and says what it answers with.
  Future<void> _do(_Doing what, Future<String?> Function() work) async {
    if (_doing != _Doing.nothing) return;
    setState(() => _doing = what);
    final toasts = NfToasts.of(context);
    final failed = AppLocalizations.of(context)!.settingsReportFailed;
    try {
      final said = await work();
      if (said != null) {
        toasts.show(NfToast(said, kind: NfToastKind.success));
      }
    } on Object catch (error) {
      talker.warning('The report was not sent (${error.runtimeType})');
      toasts.show(NfToast(failed, kind: NfToastKind.error));
    } finally {
      if (mounted) setState(() => _doing = _Doing.nothing);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final tv = tokens.device == DeviceClass.tv;
    final sides = ShellInsets.sidesOf(context);
    // The view's padding, not the media's (1E Ruling 31).
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    final log = ref.watch(logTailProvider);
    final entries = log.value;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        sides.start + spacing.gutter,
        tv ? 0 : spacing.s16,
        sides.end + spacing.gutter,
        spacing.s24 + bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!tv) ...[
            _buttons(context, l10n, entries),
            SizedBox(height: spacing.s16),
          ],
          Expanded(
            child: entries != null
                ? NfTextPage(
                    // By which its place is kept for a tab's return and for a
                    // tablet that is turned.
                    key: PageStorageKey<String>('${widget.group}-text'),
                    parts: _partsOf(entries, context),
                    label: l10n.settingsLogs,
                    mono: true,
                    stopId: '${widget.group}.text',
                    order: 1,
                  )
                : log.isLoading
                ? Center(child: NfSpinner(semanticLabel: l10n.loading))
                // A phone on its side, with large text, has less room than it
                // takes.
                : CustomScrollView(
                    slivers: [
                      FillRemainingSliver(
                        child: NfEmptyState(
                          // The first focus is the page's frame's to give.
                          claimFocus: false,
                          icon: NfIcons.alert,
                          title: l10n.generalError,
                          error: true,
                          primary: NfAction(
                            label: l10n.retry,
                            stopId: '${widget.group}.retry',
                            onPressed: () => ref.invalidate(logTailProvider),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buttons(
    BuildContext context,
    AppLocalizations l10n,
    List<LoggedEntry>? log,
  ) {
    final words = MaterialLocalizations.of(context);
    final desktop = context.nf.device == DeviceClass.desktop;
    final gap = context.nf.spacing.s8;
    // One at a time: the other waits, and keeps the focus if it has it.
    void Function()? press(Future<void> Function(List<LoggedEntry>) act) =>
        log == null ? null : () => unawaited(act(log));
    return FocusGroup(
      id: '${widget.group}.actions',
      kind: FocusGroupKind.row,
      order: 0,
      child: Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          NfButton(
            label: words.copyButtonLabel,
            icon: NfIcons.copy,
            style: NfButtonStyle.tonal,
            busy: _doing == _Doing.copying,
            stopId: '${widget.group}.copy',
            order: 0,
            onPressed: press(_copy),
          ),
          NfButton(
            key: _send,
            label: desktop ? l10n.settingsReportSaveAs : words.shareButtonLabel,
            icon: desktop ? NfIcons.download : NfIcons.send,
            style: NfButtonStyle.tonal,
            busy: _doing == _Doing.sending,
            stopId: '${widget.group}.send',
            order: 1,
            onPressed: press(_handOver),
          ),
        ],
      ),
    );
  }
}

/// The text of a log's page: what it is and what is in it, and then [entries],
/// each day of them under its name.
List<NfTextPart> logParts(
  List<LoggedEntry> entries,
  AppLocalizations l10n,
  MaterialLocalizations dates,
) {
  final parts = [
    NfTextPart(l10n.settingsLogsNote),
    if (entries.isEmpty) NfTextPart(l10n.settingsLogsEmpty, divided: true),
  ];
  DateTime? day;
  for (final entry in entries) {
    if (entry.day != day) {
      day = entry.day;
      parts.add(
        NfTextPart(
          dates.formatFullDate(day),
          tone: NfTextTone.heading,
          divided: true,
        ),
      );
    }
    parts.add(
      NfTextPart(
        entry.line,
        tone: switch (entry.level) {
          LogLevel.error => NfTextTone.error,
          LogLevel.warning => NfTextTone.warning,
          LogLevel.info || LogLevel.debug => NfTextTone.plain,
        },
      ),
    );
  }
  return parts;
}
