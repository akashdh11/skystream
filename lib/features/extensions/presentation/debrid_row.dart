import 'package:flutter/widgets.dart' show TextDirection;
import 'package:intl/intl.dart' show Bidi;
import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:skystream/common/extensions/debrid_settings.dart';
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/settings/settings.dart' show ActionRow;
import 'package:skystream/features/extensions/presentation/debrid_form.dart'
    show showDebridForm;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The id of [debridRow], for whoever sends somebody there: the row itself is
/// made when Settings opens, and not before.
const String debridRowId = 'accounts.debrid';

/// Accounts: the person's debrid service, whose torrents may come from any
/// extension (plan 6G, R14 to R17). A press opens its form.
///
/// It is named after the services there are, as the rows of the subtitle services
/// are, and its line says which of them is set up, for whom, and what is wrong
/// with it. The group's caption says that they are debrid.
final ActionRow debridRow = ActionRow(
  id: debridRowId,
  icon: NfIcons.cloud,
  title: (l10n) => l10n.debridServiceNames,
  searchText: (l10n) => l10n.debridAbout,
  opens: true,
  writes: const {'debrid_mark'},
  line: (l10n, scope) {
    scope.watch(debridLookProvider);
    return _lineOf(l10n, scope.watch(debridStandingProvider));
  },
  onPressed: (context, _) => showDebridForm(context),
);

/// How debrid stands. While nobody knows, nothing: a code may be there, and "Not
/// set up" would be wrong.
String? _lineOf(AppLocalizations l10n, DebridStanding standing) =>
    switch (standing) {
      DebridNotKnown() => null,
      DebridOff() => l10n.accountNotSet,
      // Which service it is only the store says.
      DebridOn(:final premium) =>
        premium == false ? l10n.debridNotPremium : l10n.accountKeySaved,
      DebridConnected(:final service, :final name, :final premium) => [
        service.label,
        if (name != null && name.isNotEmpty)
          keptInOwnDirection(
            name,
            page: Bidi.isRtlLanguage(l10n.localeName)
                ? TextDirection.rtl
                : TextDirection.ltr,
          ),
        if (premium == false) l10n.debridNotPremium,
      ].join(' · '),
      DebridRefused(:final service) => l10n.debridCodeRefused(service.label),
      DebridUnreadable(:final wasSetUp) =>
        wasSetUp ? l10n.debridCodeUnread : l10n.debridStoreUnread,
    };
