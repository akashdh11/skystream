import 'package:flutter/widgets.dart' show BuildContext, VoidCallback;
import 'package:nightfall/nightfall.dart'
    show FormFactor, NfToast, NfToastAction, NfToastKind;
import 'package:skystream/common/extensions/debrid_service.dart'
    show DebridProvider;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What a title page says once [service] has called the saved code wrong
/// (6G-R16). The torrent plays all the same, without debrid, so it waits for the
/// player to close. Its button goes to where the code is entered, by
/// [openSettings]; a TV's toast has none, and names the way.
NfToast debridRefusedToast(
  BuildContext context,
  DebridProvider service, {
  required VoidCallback openSettings,
}) {
  final l10n = AppLocalizations.of(context)!;
  return FormFactor.of(context).isTv
      ? NfToast(
          l10n.titleDebridRefusedWay(l10n.settings, l10n.accounts, l10n.debrid),
          title: l10n.titleDebridRefused(service.label),
          kind: NfToastKind.error,
          // Two sentences, and a way to remember.
          duration: const Duration(seconds: 8),
          waits: true,
        )
      : NfToast(
          l10n.debridCodeRefused(service.label),
          kind: NfToastKind.error,
          action: NfToastAction(label: l10n.settings, onPressed: openSettings),
          waits: true,
        );
}
