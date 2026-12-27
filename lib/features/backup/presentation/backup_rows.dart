import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:nightfall/nightfall.dart'
    show NfIcons, NfToast, NfToastKind, NfToasts, confirmNf;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/common/sync/sync.dart' show syncProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/backup/application/backups.dart';
import 'package:skystream/features/backup/presentation/restore_backup.dart';
import 'package:skystream/features/backup/presentation/restore_outcome.dart';
import 'package:skystream/features/backup/presentation/save_backup.dart';
import 'package:skystream/features/profiles/profiles.dart' show mayChange;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Writes everything that the app knows of its people into a file.
final ActionRow backupSaveRow = ActionRow(
  id: 'backup.save',
  icon: NfIcons.download,
  title: (l10n) => l10n.backupSave,
  line: (l10n, _) => l10n.backupSaveLine,
  opens: true,
  // What opens takes over: the row waits for nothing.
  onPressed: (context, _) async => unawaited(saveBackup(context)),
);

/// Brings back what is in such a file, as far as a person wants it.
final ActionRow backupRestoreRow = ActionRow(
  id: 'backup.restore',
  icon: NfIcons.raise,
  title: (l10n) => l10n.backupRestoreFrom,
  line: (l10n, _) => l10n.backupRestoreFromLine,
  opens: true,
  onPressed: (context, ref) async => unawaited(restoreBackup(context, ref)),
);

/// Takes the last restore back, while there is one to take back.
final ActionRow backupUndoRow = ActionRow(
  id: 'backup.undo',
  icon: NfIcons.undo,
  title: (l10n) => l10n.backupUndo,
  line: (l10n, _) => l10n.backupUndoLine,
  shownWhen: (scope) => scope.watch(lastRestoreProvider) != null,
  onPressed: _undo,
);

Future<void> _undo(BuildContext context, WidgetRef ref) async {
  final last = ref.read(lastRestoreProvider);
  if (last == null) return;
  final toasts = NfToasts.of(context);
  final l10n = AppLocalizations.of(context)!;
  final backups = ref.read(backupsProvider);
  final isSure = await confirmNf(
    context,
    title: l10n.backupUndoTitle,
    body: [
      l10n.backupUndoBody,
      if (ref.read(syncProvider).others.isNotEmpty) l10n.backupOthersToo,
      if (last.leavesSecrets) l10n.backupUndoKeepsAccounts,
    ].join('\n\n'),
    confirmLabel: l10n.backupUndoConfirm,
  );
  if (!isSure || !context.mounted) return;
  try {
    // Somebody may have locked a profile since: then it is theirs to undo.
    final unlocked = <String>{};
    for (final profile in await backups.lockedFor(last)) {
      if (!context.mounted || !await mayChange(context, ref, profile)) return;
      unlocked.add(profile.id);
    }
    final outcome = await backups.undo(last, unlocked: unlocked);
    toasts.show(NfToast(l10n.backupUndone, kind: NfToastKind.success));
    // The row is gone with what it was for, and the page may be.
    if (context.mounted) await goOnAfterRestore(context, ref, outcome);
  } on Object catch (error) {
    // Its text could show what somebody watches.
    talker.warning('A restore was not undone (${error.runtimeType})');
    toasts.show(NfToast(l10n.generalError, kind: NfToastKind.error));
  }
}
