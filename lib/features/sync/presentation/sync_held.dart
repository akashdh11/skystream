import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart' show NfToast, NfToasts;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Whether the sync rests in this launch, after failed starts. It says so then,
/// and what to do.
bool syncIsHeld(BuildContext context) {
  final read = ProviderScope.containerOf(context, listen: false).read;
  if (!read(safeStartDecisionProvider).skipExtensions) return false;
  final l10n = AppLocalizations.of(context)!;
  NfToasts.of(context).show(NfToast(l10n.syncHeld));
  return true;
}
