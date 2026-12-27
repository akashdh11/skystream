import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:skystream/common/settings/settings.dart' show ActionRow;
import 'package:skystream/features/party/application/party_session.dart'
    show partyOfferedProvider, partySessionProvider;
import 'package:skystream/features/party/presentation/party_sheet.dart'
    show showParty;

/// "Join with a code", or the party that runs already.
final ActionRow partyJoinRow = ActionRow(
  id: 'party.join',
  icon: NfIcons.chat,
  title: (l10n) => l10n.partyJoin,
  line: (l10n, scope) => scope.watch(partySessionProvider) == null
      ? l10n.partyJoinLine
      : l10n.partyGoesOn,
  shownWhen: (scope) => scope.watch(partyOfferedProvider),
  opens: true,
  writes: const {'party_name'},
  onPressed: (context, ref) => showParty(context),
);
