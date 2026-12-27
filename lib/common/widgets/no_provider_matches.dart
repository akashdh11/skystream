import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfContext, NfMenuRow;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What a provider picker's list says in place of its rows when no provider
/// has the typed name, or has it among the chosen kind (plan 3I, Task 3I-4):
/// "No provider matches". Home's picker and Search's both show it, in the slot
/// of their first row, starting where the rows' labels start.
class NoProviderMatches extends StatelessWidget {
  const NoProviderMatches({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: NfMenuRow.insetOf(context)),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          AppLocalizations.of(context)!.searchProvidersNone,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: tokens.typography.body.copyWith(color: tokens.colors.text2),
        ),
      ),
    );
  }
}
