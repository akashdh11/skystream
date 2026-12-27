import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart' show NfFaceLook, confirmNf;
import 'package:sky_data/sky_data.dart' show PinNeeded, Profile;
import 'package:skystream/common/l10n/own_direction.dart' show inOwnDirection;
import 'package:skystream/common/profiles/last_restore.dart' show LastRestore;
import 'package:skystream/common/profiles/profiles.dart';
import 'package:skystream/common/sync/sync.dart' show syncProvider;
import 'package:skystream/features/profiles/presentation/pin_page.dart';
import 'package:skystream/features/profiles/presentation/profile_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Opens [profile], after its PIN where it has one. The app's pages start anew
/// then, so nothing may follow this.
Future<void> openProfile(
  BuildContext context,
  WidgetRef ref,
  Profile profile,
) async {
  final profiles = ref.read(profilesProvider.notifier);
  final answer = await profiles.open(profile.id);
  if (answer is! PinNeeded || !context.mounted) return;
  await _ask(
    context,
    ref,
    profile,
    check: (pin) => profiles.open(profile.id, pin: pin),
  );
}

/// Whether somebody may change [profile], or take it along in a backup: at once
/// without a PIN, else once they have typed it.
Future<bool> mayChange(
  BuildContext context,
  WidgetRef ref,
  Profile profile,
) async =>
    !profile.hasPin ||
    await _ask(
      context,
      ref,
      profile,
      check: (pin) => ref.read(profileStoreProvider).checkPin(profile.id, pin),
    );

Future<bool> _ask(
  BuildContext context,
  WidgetRef ref,
  Profile profile, {
  required PinCheck check,
}) {
  final l10n = AppLocalizations.of(context)!;
  final name = profileNameOf(l10n, profile);
  return askForPin(
    context,
    look: NfFaceLook.named(profile.picture),
    title: l10n.profilePinOf(inOwnDirection(context, name)),
    check: check,
    onForgotten: (context) => _forget(context, ref, profile),
  );
}

/// For somebody who has forgotten the PIN of [profile]: takes the profile off
/// this device, once they have said yes. Answers whether it did, and fails when
/// it couldn't.
Future<bool> _forget(
  BuildContext context,
  WidgetRef ref,
  Profile profile,
) async {
  final l10n = AppLocalizations.of(context)!;
  final name = inOwnDirection(context, profileNameOf(l10n, profile));
  final profiles = ref.read(profilesProvider.notifier);
  final sync = ref.read(syncProvider);
  final endsSync = sync.isOn ? ref.read(syncProvider.notifier).endHere : null;
  final isSure = await confirmNf(
    context,
    title: profile.isFirst
        ? l10n.profileEmptyTitle(name)
        : l10n.profileForgetTitle(name),
    body: [
      l10n.profileForgetBody,
      if (sync.others.isNotEmpty) l10n.settingsResetEndsSync,
    ].join('\n\n'),
    confirmLabel: profile.isFirst ? l10n.profileEmpty : l10n.profileForget,
    danger: true,
  );
  if (!isSure) return false;
  // First, or the others would bring the profile back. When it fails, nothing is
  // deleted.
  await endsSync?.call();
  // An undo could bring back what is deleted now, and it would stand open.
  LastRestore.leaveOut(profile.id);
  await profiles.forget(profile.id);
  return true;
}
