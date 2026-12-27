/// The note over Stremio's rows that none of the person's add-ons finds a
/// stream (plan 3S, decision 24).
library;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfContext, NfInfoNote;
import 'package:skystream/features/explore/presentation/explore_header_layout.dart'
    show exploreSidesOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Between the hero and the rows, a row's gap under the hero, on the page's
/// line. Text alone: it says what to do, and the header's Manage add-ons does
/// it.
class ExploreNotice extends StatelessWidget {
  const ExploreNotice({super.key});

  /// How much of the page of [context] it takes, the gap over it included,
  /// which the page counts before it builds.
  static double extentOf(BuildContext context) =>
      context.nf.spacing.rowGap +
      NfInfoNote(AppLocalizations.of(context)!.exploreNoStreams).heightIn(
        context,
        MediaQuery.sizeOf(context).width - exploreSidesOf(context).horizontal,
      );

  @override
  Widget build(BuildContext context) => SizedBox(
    height: extentOf(context),
    child: Padding(
      padding: exploreSidesOf(context)
          .add(EdgeInsets.only(top: context.nf.spacing.rowGap)),
      child: NfInfoNote(AppLocalizations.of(context)!.exploreNoStreams),
    ),
  );
}
