import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show confirmNf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Asks before the whole watch history is cleared, on Home and in Library's
/// History, and says whether the person wants it (R3-30). Cancel, Esc and Back
/// are no.
Future<bool> confirmClearHistory(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  return confirmNf(
    context,
    title: l10n.clearWatchHistoryTitle,
    body: l10n.clearWatchHistoryBody,
    confirmLabel: l10n.clearAll,
    danger: true,
  );
}
