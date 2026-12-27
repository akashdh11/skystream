import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfToast, NfToasts;
import 'package:sky_core/sky_core.dart' show ExtensionSystem, redactAddresses;
import 'package:sky_extensions/sky_extensions.dart'
    show CatalogSystemReport, CatalogUpdateReport, shelfText;
import 'package:skystream/common/l10n/own_direction.dart'
    show keptInOwnDirection;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The most characters of a name in the toast: two of them, with the words
/// around them, fit its two lines.
const int _nameLength = 32;

/// Shows what a pass in the background brought ([extensionNews]) over the screen
/// of [context], the root navigator's; nothing without one.
void tellExtensionNews(BuildContext? context, CatalogUpdateReport? report) {
  if (context == null || !context.mounted || report == null) return;
  final toast = extensionNews(
    AppLocalizations.of(context)!,
    report,
    page: Directionality.of(context),
  );
  if (toast != null) NfToasts.of(context).show(toast);
}

/// The one toast about [report], a pass that nobody asked for (plan 6C, R14):
/// what it brought up to date and what it found new, by name for one or two and
/// by number beyond. Null when it brought nothing; what failed is told on the
/// hub alone.
///
/// It waits behind the player, and is seen once that closes. A name is what a
/// stranger calls their work: it is cut, stands on one line in its own
/// direction, and shows no address.
NfToast? extensionNews(
  AppLocalizations l10n,
  CatalogUpdateReport report, {
  required TextDirection page,
}) {
  String? told(
    Iterable<String> names, {
    required String Function(String name) one,
    required String Function(String first, String second) two,
    required String Function(int count) many,
  }) {
    final all = [
      for (final name in names) shelfText(name, max: _nameLength) ?? '',
    ];
    if (all.isEmpty) return null;
    final shown = [
      for (final name in all.take(2))
        if (name.isNotEmpty)
          keptInOwnDirection(redactAddresses(name), page: page),
    ];
    return switch (shown) {
      [final name] when all.length == 1 => one(name),
      [final first, final second] when all.length == 2 => two(first, second),
      _ => many(all.length),
    };
  }

  // CloudStream's are called extensions, and so are its and others' together.
  bool areExtensions(bool Function(CatalogSystemReport system) isAmong) =>
      report.systems.any(
        (one) => one.system == ExtensionSystem.cloudstream && isAmong(one),
      );
  final updatedAre = areExtensions((one) => one.updated.isNotEmpty);
  final freshAre = areExtensions(
    (one) => one.newPlugins.values.any((names) => names.isNotEmpty),
  );
  final updated = told(
    report.systems.expand((system) => system.updated),
    one: l10n.extNewsUpdatedOne,
    two: l10n.extNewsUpdatedTwo,
    many: updatedAre ? l10n.extNewsUpdatedExtensions : l10n.extNewsUpdated,
  );
  final fresh = told(
    report.systems
        .expand((system) => system.newPlugins.values)
        .expand((names) => names),
    one: freshAre ? l10n.extNewsFreshOneExtension : l10n.extNewsFreshOne,
    two: freshAre ? l10n.extNewsFreshTwoExtensions : l10n.extNewsFreshTwo,
    many: freshAre ? l10n.extNewsFreshExtensions : l10n.extNewsFresh,
  );
  final said = fresh ?? updated;
  if (said == null) return null;
  return NfToast(said, title: fresh == null ? null : updated, waits: true);
}
