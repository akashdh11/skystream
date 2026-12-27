import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ConsumerWidget, WidgetRef;
import 'package:nightfall/nightfall.dart'
    show ArtworkKind, NfArtwork, NfPosterCard, NfRail, NfRailArt, NfRailEndKind;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/poster_card_menu.dart';
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/widgets/route_note.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

const String _group = 'title-more';

/// What is like the title: a rail of posters, each of which opens its own page
/// over this one and has the menu every poster has (plan 4C, 4C-R9). The page
/// around it holds the menu's bookmark adds (`BookmarkAdds`). The stops are
/// `title-more.<index>`.
class TitleMore extends ConsumerWidget {
  const TitleMore({
    super.key,
    required this.items,
    required this.inset,
    required this.onOpen,
  });

  /// At least one, and no more than a rail shows.
  final List<BrowseItem> items;

  /// What the window keeps free at its sides (`NfRail.inset`).
  final EdgeInsetsDirectional inset;

  /// Opens a title, whose page begins with what its card showed.
  final ValueChanged<TitleSeed> onOpen;

  /// How high the section is.
  static double heightOf(BuildContext context) => NfRail.heightOf(
    context,
    art: NfRailArt.poster,
    captionLines: 1,
    end: NfRailEndKind.none,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    return RouteNote(
      // For the menu, which asks which route the card is on.
      onRoute: (_, _) {},
      child: NfRail(
        id: _group,
        title: l10n.titleMoreLikeThis,
        itemCount: items.length,
        art: NfRailArt.poster,
        captionLines: 1,
        inset: inset,
        itemBuilder: (context, i) {
          final item = items[i];
          void open() => onOpen(TitleSeed(item));
          return NfPosterCard(
            artwork: NfArtwork.expand(
              url: item.posterUrl,
              kind: ArtworkKind.poster,
              headers: item.artHeaders,
              fallbackTitle: item.title,
            ),
            title: item.title,
            onTap: open,
            onOptions: (at) => unawaited(
              showPosterCardMenu(context, ref, item, at, onViewDetails: open),
            ),
            moreLabel: l10n.moreOptions,
            stopId: '$_group.$i',
            order: i,
          );
        },
      ),
    );
  }
}
