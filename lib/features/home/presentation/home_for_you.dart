import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        NfArtwork,
        NfContext,
        NfPosterCard,
        NfRail,
        NfRailArt,
        NfRailEnd;
import 'package:sky_core/sky_core.dart' show TmdbTitle;
import 'package:sky_data/sky_data.dart' show ForYouTitle;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/poster_card_menu.dart';
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/for_you/for_you_items.dart';
import 'package:skystream/common/for_you/not_interested.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/widgets/row_walk.dart' show kRowHeadingOrder;
import 'package:skystream/features/home/application/home_controller.dart';
import 'package:skystream/features/home/application/home_view_state.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The row's focus group, and the prefix of its cards' stops, `home-for-you.<i>`.
const String _railId = 'home-for-you';

/// What the row reads of Home's state, equal title by title.
@immutable
final class _Titles {
  const _Titles(this.all);

  final List<ForYouTitle> all;

  @override
  bool operator ==(Object other) =>
      other is _Titles && listEquals(other.all, all);

  @override
  int get hashCode => Object.hashAll(all);
}

_Titles _titlesOf(HomeViewState view) => _Titles(view.forYou);

/// "For you" on Home (batch 2, part E): the first [kHomeRailMaxItems] of what the
/// profile is suggested, as a provider's row of posters looks, with View all,
/// which opens the page with all of them.
///
/// Each card opens its title as Explore's posters do, and has their menu with
/// "Not interested" after it. Then the title goes from the row, and the one that
/// takes its place has focus. So it passes no generation: a card kept at an index
/// would show another title.
class HomeForYouView extends ConsumerWidget {
  const HomeForYouView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final titles = ref.watch(homeControllerProvider.select(_titlesOf)).all;
    if (titles.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    HomeController home() => ref.read(homeControllerProvider.notifier);
    return NfRail(
      id: _railId,
      title: l10n.forYou,
      itemCount: titles.length,
      maxItems: kHomeRailMaxItems,
      art: NfRailArt.poster,
      captionLines: 1,
      gap: context.nf.spacing.rowGap,
      headingOrder: kRowHeadingOrder,
      inset: ShellInsets.sidesOf(context),
      end: NfRailEnd(
        label: l10n.viewAll,
        whenFits: false,
        onPressed: () => unawaited(home().openForYou()),
      ),
      itemBuilder: (context, i) => _ForYouCard(
        item: forYouBrowseItemOf(titles[i]),
        stopId: '$_railId.$i',
        order: i,
        onOpen: (item) => unawaited(home().open(TitleSeed(item))),
      ),
    );
  }
}

class _ForYouCard extends ConsumerWidget {
  const _ForYouCard({
    required this.item,
    required this.stopId,
    required this.order,
    required this.onOpen,
  });

  final BrowseItem item;
  final String stopId;
  final int order;
  final void Function(BrowseItem item) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) => NfPosterCard(
    artwork: NfArtwork.expand(
      url: item.posterUrl,
      kind: ArtworkKind.poster,
      fallbackTitle: item.title,
    ),
    title: item.title,
    onTap: () => onOpen(item),
    onOptions: (at) => unawaited(
      showPosterCardMenu(
        context,
        ref,
        item,
        at,
        onViewDetails: () => onOpen(item),
        onNotInterested: (host) => switch (item.target) {
          final TmdbTitle title => unawaited(notInterestedIn(host, ref, title)),
          _ => null,
        },
      ),
    ),
    moreLabel: AppLocalizations.of(context)!.moreOptions,
    stopId: stopId,
    order: order,
  );
}
