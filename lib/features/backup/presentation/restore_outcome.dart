import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:nightfall/nightfall.dart'
    show NfAlert, NfAlertAction, NfAlertRole, showNfAlert;
import 'package:sky_data/sky_data.dart' show MergeOutcome;
import 'package:skystream/common/l10n/own_direction.dart' show inOwnDirection;
import 'package:skystream/common/profiles/profiles.dart' show profilesProvider;
import 'package:skystream/core/utils/app_utils.dart' show AppUtils;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Says what became of a backup that was restored, until somebody has read it.
Future<void> tellRestored(BuildContext context, MergeOutcome outcome) {
  final l10n = AppLocalizations.of(context)!;
  final names = [
    for (final name in outcome.addonsWithoutAddress)
      if (name.isNotEmpty) inOwnDirection(context, name),
  ]..sort();
  final added = outcome.added.values.fold(0, (sum, count) => sum + count);
  final counts = [
    if (added > 0) l10n.backupAdded(added),
    if (outcome.changed > 0) l10n.backupChanged(outcome.changed),
    if (outcome.removed > 0) l10n.backupRemoved(outcome.removed),
  ];
  final unread = outcome.unknown + outcome.refused;
  return showNfAlert<void>(
    context,
    builder: (context) => NfAlert(
      title: l10n.backupRestored,
      body: [
        counts.isEmpty ? l10n.backupNothingNew : counts.join(' · '),
        if (unread > 0) l10n.backupUnread(unread),
        if (names.isNotEmpty) l10n.backupAddonsByHand(names.join(', ')),
        if (counts.isNotEmpty) l10n.backupCanUndo,
        if (outcome.haveSecretsChanged) l10n.backupStartsAnew,
      ].join('\n\n'),
      actions: [
        NfAlertAction(
          id: 'ok',
          label: l10n.ok,
          role: NfAlertRole.main,
          onPressed: () => NfAlert.close(context),
        ),
      ],
    ),
  );
}

/// What has to follow a restore, or the undoing of one, once it was read about.
/// The app's pages may start anew, so nothing may come after this that needs
/// them.
Future<void> goOnAfterRestore(
  BuildContext context,
  WidgetRef ref,
  MergeOutcome outcome,
) async {
  if (outcome.isOpenProfileGone) {
    await ref.read(profilesProvider.notifier).leaveDeleted();
  } else if (outcome.haveSecretsChanged) {
    // What is signed in is in the memory of the app's parts.
    await AppUtils.restartApp(context);
  }
}
