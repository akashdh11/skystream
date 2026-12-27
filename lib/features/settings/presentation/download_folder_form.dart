import 'dart:async' show unawaited;

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show NfAlertAction, NfAlertRole, NfContext, NfForm, showNfForm;
import 'package:skystream/common/downloads/download_folder.dart'
    show FolderAnswer, downloadFolderProvider;
import 'package:skystream/common/downloads/folder_chooser.dart'
    show folderChooserProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Has the person choose a folder for new downloads in the system's own window,
/// and answers with one that the app can write into, or with null when they leave
/// it as it was (plan 5B, R22).
///
/// **It is tried before it is kept.** Mostly that is done before anybody could
/// read a word, and nothing more is shown. If it takes longer, since a hard disk
/// has to wake up or the system asks for a leave, a form says so, and it closes
/// by itself when the folder is good. If the folder isn't, the form says why, and
/// another one can be chosen there. The folder of before stays until then.
Future<String?> chooseDownloadFolder(
  BuildContext context,
  WidgetRef ref,
) async {
  final first = await _Choice.asked(ref, AppLocalizations.of(context)!);
  if (first == null) return null;
  final outcome = await first.outcome
      .then<_Outcome?>((outcome) => outcome)
      .timeout(_aMoment, onTimeout: () => null);
  if (outcome == _Outcome.good) return first.path;
  if (!context.mounted) return null;
  return showNfForm<String>(
    context,
    title: AppLocalizations.of(context)!.libraryFolder,
    builder: (_) => _DownloadFolderForm(first: first),
  );
}

/// How long a folder is tried before anything is said of it.
const Duration _aMoment = Duration(milliseconds: 400);

/// What came of a choice.
enum _Outcome { good, full, notAllowed, unwritable, gone, noWindow }

/// A folder that was chosen, and what comes of trying it.
final class _Choice {
  _Choice(this.path, this.outcome);

  /// Opens the system's window. Null when the person chose nothing.
  static Future<_Choice?> asked(WidgetRef ref, AppLocalizations l10n) async {
    final folder = ref.read(downloadFolderProvider);
    final String? path;
    try {
      path = await ref.read(folderChooserProvider)(title: l10n.libraryFolder);
    } on Object catch (error) {
      // Its text could show a path.
      talker.warning('Settings: no window for a folder (${error.runtimeType})');
      final code = error is PlatformException ? error.code : null;
      // A second press, and the window of the first one still stands there.
      if (code == 'already_active') return null;
      // The window was there, but Android doesn't say where the folder lies:
      // some below its own "Downloads", on 9 and 10.
      final isTheFolder = code == 'unknown_path';
      return _Choice(
        '',
        Future.value(isTheFolder ? _Outcome.unwritable : _Outcome.noWindow),
      );
    }
    if (path == null) return null;
    return _Choice(
      path,
      folder
          .tryOut(path)
          .then(
            (answer) => switch (answer) {
              FolderAnswer.ready => _Outcome.good,
              FolderAnswer.full => _Outcome.full,
              FolderAnswer.notAllowed => _Outcome.notAllowed,
              FolderAnswer.unwritable => _Outcome.unwritable,
              FolderAnswer.gone => _Outcome.gone,
            },
          )
          .onError((error, _) {
            talker.warning(
              'Settings: a folder was not tried (${error.runtimeType})',
            );
            return _Outcome.unwritable;
          }),
    );
  }

  final String path;
  final Future<_Outcome> outcome;
}

class _DownloadFolderForm extends ConsumerStatefulWidget {
  const _DownloadFolderForm({required this.first});

  final _Choice first;

  @override
  ConsumerState<_DownloadFolderForm> createState() =>
      _DownloadFolderFormState();
}

class _DownloadFolderFormState extends ConsumerState<_DownloadFolderForm> {
  /// What came of the last choice, or null while it is tried.
  _Outcome? _outcome;

  /// Whether the system's window is open.
  bool _isChoosing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_follow(widget.first));
  }

  Future<void> _follow(_Choice choice) async {
    final outcome = await choice.outcome;
    if (!mounted) return;
    if (outcome == _Outcome.good) return NfForm.close(context, choice.path);
    setState(() => _outcome = outcome);
  }

  Future<void> _chooseAnother() async {
    if (_isChoosing || _outcome == null) return;
    _isChoosing = true;
    final choice = await _Choice.asked(ref, AppLocalizations.of(context)!);
    _isChoosing = false;
    if (choice == null || !mounted) return;
    setState(() => _outcome = null);
    await _follow(choice);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final outcome = _outcome;
    final tokens = context.nf;
    return NfForm(
      fields: [
        Padding(
          padding: EdgeInsetsDirectional.only(bottom: tokens.spacing.s16),
          // Said as it changes: nothing else tells what came of the folder.
          // Merged, since what says nothing itself isn't read out, and only
          // this, or the whole form would be read once more.
          child: MergeSemantics(
            child: Semantics(
              liveRegion: true,
              child: Text(
                switch (outcome) {
                  null || _Outcome.good => l10n.libraryFolderTrying,
                  _Outcome.full => l10n.libraryFolderFull,
                  _Outcome.notAllowed => l10n.libraryFolderNotAllowed,
                  _Outcome.unwritable => l10n.libraryFolderUnwritable,
                  _Outcome.gone => l10n.libraryFolderGone,
                  _Outcome.noWindow => l10n.libraryFolderNoWindow,
                },
                style: tokens.typography.body.copyWith(
                  color: tokens.colors.text2,
                ),
              ),
            ),
          ),
        ),
      ],
      actions: [
        NfAlertAction(
          id: 'cancel',
          label: l10n.cancel,
          onPressed: () => NfForm.close(context),
        ),
        // Where there is no such window, there is none the second time.
        if (outcome != _Outcome.noWindow)
          NfAlertAction(
            id: 'another',
            label: l10n.libraryFolderOther,
            role: NfAlertRole.main,
            busy: outcome == null,
            onPressed: () => unawaited(_chooseAnother()),
          ),
      ],
    );
  }
}
