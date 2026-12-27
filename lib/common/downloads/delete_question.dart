/// The question before a download is removed, in Library and on a title's page
/// (plan 5A, 5A-R12; plan 5B, 5B-R18): its words, its look, and for a title's
/// page all of it, to the end.
library;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show NfToast, NfToastKind, NfToasts, confirmNf;
import 'package:skystream/common/downloads/download_text.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How long a question that deletes takes no answer: a second quick press, or a
/// double click, was not meant for it.
const Duration deleteQuestionSettles = Duration(milliseconds: 500);

/// What the person is asked.
enum RemovalForm {
  /// To delete the downloads with what is on the disk of them.
  delete,

  /// To take them out of the list: none of their files is there any more.
  removeGone,

  /// To take them out of the list, and to leave their files, which can't be
  /// reached now, where they are.
  removeOutOfReach,
}

/// What a question says. [cancel] is the harmless answer, null for "Cancel".
typedef RemovalWords = ({
  String title,
  String body,
  String confirm,
  String? cancel,
  bool danger,
});

/// The words of the question [form] about [count] downloads.
///
/// [name] is what the download is called when it is about one
/// (`DownloadText.downloadNameInText`), and [areEpisodes] says that they are all
/// of one show. [bytes] is how much room the deleting makes, when that is known.
/// Of [isUnfinished] ones only what has arrived goes.
RemovalWords removalWordsOf(
  AppLocalizations l10n, {
  RemovalForm form = RemovalForm.delete,
  int count = 1,
  String name = '',
  int? bytes,
  bool isUnfinished = false,
  bool areEpisodes = false,
}) {
  final isNamed = count == 1 && name.isNotEmpty;
  return switch (form) {
    RemovalForm.delete => (
      title: count == 1
          ? l10n.libraryDeleteOne
          : areEpisodes
          ? l10n.libraryDeleteEpisodes(count)
          : l10n.libraryDeleteDownloads(count),
      body: [
        if (isUnfinished)
          isNamed
              ? l10n.libraryDeletePartBody(name)
              : l10n.libraryDeletePartsBody(count)
        else
          isNamed
              ? l10n.libraryDeleteOneBody(name)
              : l10n.libraryDeleteManyBody(count),
        if (bytes != null) l10n.libraryDeleteFrees(l10n.downloadSize(bytes)),
      ].join(' '),
      confirm: l10n.delete,
      cancel: null,
      danger: true,
    ),
    RemovalForm.removeGone => _rowOnly(l10n, l10n.libraryRemoveGone(count)),
    RemovalForm.removeOutOfReach => _rowOnly(
      l10n,
      l10n.libraryRemoveOutOfReach(count),
    ),
  };
}

RemovalWords _rowOnly(AppLocalizations l10n, String body) => (
  title: l10n.libraryRemoveQuestion,
  body: body,
  confirm: l10n.cloudStreamRemove,
  cancel: null,
  danger: false,
);

/// Whether anything can have arrived of a download that stands as [state]. Else
/// it is stopped without a question.
bool hasSomethingArrived(DownloadState state) => switch (state) {
  DownloadState(:final receivedBytes?) => receivedBytes > 0,
  // One that has never run has nothing, also where nobody counts.
  DownloadState(phase: DownloadPhase.queued || DownloadPhase.starting) => false,
  _ => true,
};

/// The words of the question before a download that is on its way is stopped,
/// with the [bytes] that have arrived of it, or null when nobody knows how many.
RemovalWords cancelWordsOf(AppLocalizations l10n, {int? bytes}) => (
  title: l10n.libraryCancelQuestion,
  body: bytes == null
      ? l10n.libraryDeletePartsBody(1)
      : l10n.libraryCancelBody(l10n.downloadSize(bytes)),
  confirm: l10n.libraryCancelDownload,
  // "Cancel" beside "Cancel download" would say nothing.
  cancel: l10n.libraryKeep,
  danger: true,
);

/// The words of the second question, about [count] downloads whose files the
/// system wouldn't delete: whether their rows go alone. [name] is what the one
/// is called.
RemovalWords refusedWordsOf(
  AppLocalizations l10n, {
  int count = 1,
  String name = '',
}) => (
  title: count == 1 && name.isNotEmpty
      ? l10n.libraryRefusedOne(name)
      : l10n.libraryRefusedMany(count),
  body: l10n.libraryRefusedBody(count),
  confirm: l10n.cloudStreamRemove,
  cancel: l10n.libraryKeep,
  danger: false,
);

/// Asks [words], and says whether the person wants it. Focus is on the harmless
/// answer, on a TV too, and Back, Esc and a tap outside give it as well.
Future<bool> askBeforeRemoval(BuildContext context, RemovalWords words) =>
    confirmNf(
      context,
      title: words.title,
      body: words.body,
      confirmLabel: words.confirm,
      cancelLabel: words.cancel ?? AppLocalizations.of(context)!.cancel,
      danger: words.danger,
      startOnCancel: true,
      settle: deleteQuestionSettles,
    );

/// Asks to delete the finished download [id], and does it. Completes with true
/// once it is gone, and with false when the person keeps it or it had to stay.
///
/// - [name] is what the dialogs call it, and [bytes] its size, when that is
///   known.
/// - [isReachable] is false when its card or drive is out
///   ([TitleDownloads.copyOf] gives null for one that is done). Then the
///   question is whether its entry goes alone: a title would say "Downloaded"
///   for ever.
/// - When the system won't delete the file, a second question offers the same.
///   If [context] is covered or gone by then, a toast says that it stayed.
Future<bool> deleteDownload(
  BuildContext context,
  TitleDownloads downloads,
  DownloadId id, {
  required String name,
  int? bytes,
  bool isReachable = true,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final toasts = NfToasts.of(context);
  final called = l10n.downloadNameInText(name);
  final yes = await askBeforeRemoval(
    context,
    isReachable
        ? removalWordsOf(l10n, name: called, bytes: bytes)
        : removalWordsOf(l10n, form: RemovalForm.removeOutOfReach),
  );
  if (!yes) return false;
  if (isReachable) {
    if (await downloads.delete(id)) return true;
    if (!context.mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) {
      toasts.show(NfToast(l10n.libraryStayRefused(1), kind: NfToastKind.error));
      return false;
    }
    final alone = await askBeforeRemoval(
      context,
      refusedWordsOf(l10n, name: called),
    );
    if (!alone) return false;
  }
  if (await downloads.delete(id, entryOnly: true)) return true;
  toasts.show(NfToast(l10n.libraryRemoveLater));
  return false;
}
