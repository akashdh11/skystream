/// One provider's section of a search's results (plan 3G, Task 3G-12b;
/// Rulings 3G-16 and 3G-64): a rail of its hits under its provider's name,
/// its system's tag and its count, or, while it searches, that header over
/// still skeleton posters.
library;

import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        DeviceClass,
        NfArtwork,
        NfContext,
        NfPosterCard,
        NfRail,
        NfRailArt,
        NfRailEnd,
        NfRailEndKind,
        NfRailFrame,
        NfSkeleton;
import 'package:sky_core/sky_core.dart' show MultimediaContentType;
import 'package:skystream/common/browse/poster_card_menu.dart';
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSection, SearchSectionStatus;
import 'package:skystream/common/extensions/search_sources.dart' show SearchHit;
import 'package:skystream/common/l10n/extension_system_name.dart';
import 'package:skystream/common/l10n/own_direction.dart' show inOwnDirection;
import 'package:skystream/common/search/search_section_grid_source.dart'
    show browseItemOfHit;
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The caption of [hit]'s card (Ruling 3G-16; R3-5): its type's word in
/// [l10n]'s words and its year, joined by `searchHitCaption` when it has both
/// ("Series · 2025"), either alone where it has one, and null where it has
/// neither. A livestream's word is `searchTypeLive`; `other` has none.
///
/// The year is written as it is, never grouped ("2025", never "2,025"), so it
/// reads the same in every locale (Ruling 3G-64(3)).
String? searchCaptionOf(SearchHit hit, AppLocalizations l10n) {
  final type = switch (hit.type) {
    MultimediaContentType.movie => l10n.movie,
    MultimediaContentType.series => l10n.series,
    MultimediaContentType.anime => l10n.anime,
    MultimediaContentType.livestream => l10n.searchTypeLive,
    MultimediaContentType.other || null => null,
  };
  return switch ((type, hit.year)) {
    (final String type, final int year) => l10n.searchHitCaption(type, '$year'),
    (final String type, null) => type,
    (null, final int year) => '$year',
    (null, null) => null,
  };
}

/// The id of the group of the section of the provider [sectionId]: its
/// rail's, `search-<id>`, whose stops are one level under it. A TV's entry
/// rule enters it (plan 3G, Task 3G-15b; Ruling 3G-68(2)).
String searchSectionGroup(String sectionId) => 'search-$sectionId';

/// The id of the first stop [section]'s view has (Ruling 3G-64(5)): its first
/// card while it stands with hits, with results or cut short with some, or
/// null while it searches, when it has no stop. A section's stops are its
/// cards and its View all: it has no line and no Retry, as its chip carries
/// its state and its Retry (Ruling 3G-16).
///
/// The sections' list moves focus to it when the stop that held focus goes
/// (Ruling 3G-63).
String? searchSectionFirstStop(SearchSection section) =>
    section.status == SearchSectionStatus.searching || section.hits.isEmpty
    ? null
    : '${searchSectionGroup(section.provider.id)}.0';

/// The parts of the id of a section's stop, `search-<id>.<part>`: the
/// section's provider's id, and the stop's part, a card's place (`<j>`) or
/// its View all (`end` on a TV, `viewAll` off one). A section's stops are
/// one level under its group, and a provider's id may hold dots, so the id
/// is cut at its last dot. Null for an id of no such shape.
///
/// Every section's id starts with its system's tag and a colon (Ruling 2J-6:
/// `skystream:com.r`, or a CloudStream provider's `cs3:`), so none can be
/// `chips`, `chips.<x>` or `checks`, what a chip's stop (`search-chips.<id>`)
/// or a check row's (`search-checks.<n>`) is cut to.
///
/// The one parse of a section's stop: the card or the tile a TV's route
/// remembers ([searchCardAt]), and the stop that holds focus as the
/// sections' list reads it.
({String section, String part})? searchStopParts(String stop) {
  const prefix = 'search-';
  final dot = stop.lastIndexOf('.');
  if (!stop.startsWith(prefix) || dot <= prefix.length) return null;
  return (
    section: stop.substring(prefix.length, dot),
    part: stop.substring(dot + 1),
  );
}

/// The stop the stop [stop] leads to among [shown], the standing sections,
/// when it names a card of one that stands with hits, or its View all tile
/// (Ruling 3G-131): the section's provider's id, and the stop. A card,
/// `search-<id>.<j>`, leads to [stop] itself while the section holds a card
/// at its place, as a card keeps its id by place, else to the section's
/// first card; the tile, `search-<id>.end`, a TV's View all, to itself. Null
/// for any other stop, and for a section that searches or no longer stands.
/// The stop is read by [searchStopParts].
///
/// The one reading of the card or the tile a TV's results column focused
/// last, its group's memory (plan 3T, Ruling 3T-8): a TV's entry into the
/// route lands on the stop it gives (the screen's `InitialFocus`), and the
/// sections' list, as it leaves the tree, keeps its place by that stop's
/// section (Rulings 3G-122 and 3G-131).
({String section, String stop})? searchCardAt(
  List<SearchSection> shown,
  String stop,
) {
  final parts = searchStopParts(stop);
  if (parts == null) return null;
  final place = int.tryParse(parts.part);
  if (parts.part != 'end' && (place == null || place < 0)) return null;
  for (final section in shown) {
    if (section.provider.id != parts.section) continue;
    final first = searchSectionFirstStop(section);
    if (first == null) return null;
    // The tile, with no place, stands while the section does: one search's
    // hits only grow, so a row that had it still holds more than its view.
    final stands = place == null || place < section.hits.length;
    return (section: parts.section, stop: stands ? stop : first);
  }
  return null;
}

/// The first card of the section whose View all tile [stop] is, a TV's; null
/// for any other stop. It stands in for the tile where all the titles of its
/// section are in sight, as the row then has none (`NfRailEnd.whenFits`): a
/// search asked again, or another title filter, may leave fewer of them.
String? searchTileStandIn(String stop) => switch (searchStopParts(stop)) {
  (:final section, part: 'end') => '${searchSectionGroup(section)}.0',
  _ => null,
};

/// The room above a section that is its rail's own (`NfRail.gap`), on the
/// layout of [context]: what the list keeps between the sections and what lies
/// over them, the chips or the box of site checks, so that the tap target of
/// the first section's heading has its room too (plan 3I, decision 17). The
/// rest of the row gap lies under a section. On a TV, whose View all is a tile
/// of the row, all of it does, and a section starts with its heading.
double searchSectionGapOf(BuildContext context) {
  final tokens = context.nf;
  return tokens.device == DeviceClass.tv ? 0 : tokens.spacing.s16;
}

/// One provider's section of a search (Rulings 3G-16 and 3G-64), [height]
/// high in every state: the sections' one extent, a poster rail's with two
/// caption lines and the heading that opens it (`NfRail.heightOf`), under its own room
/// above ([searchSectionGapOf]), which the sections' list reads once.
///
/// ## With hits
///
/// With results, or cut short with some, it is an `NfRail` of posters:
/// - **its header** (plan 3I, decision 7) the provider's name on one line, cut
///   with an ellipsis and heard whole, the system's tag, an outlined badge in
///   capitals heard as written ([extensionSystemNameBeside]: Nuvio's own
///   section has none), and "N results", the hits it holds
///   (`searchSectionResults`);
/// - **View all,** which opens the section whole (the controller's
///   `viewAll`): the heading itself off a TV, the row's end tile on a TV. It
///   goes where all the hits are in sight already (`NfRailEnd.whenFits`);
/// - **its cards,** a hit's poster, its title, and its caption, its type and
///   its year ([searchCaptionOf]), never a progress bar. A tap opens the
///   hit's title ([onOpen]). Its menu is every poster's (`showPosterCardMenu`,
///   Ruling 3G-85): View details, which opens the title too, then Add to
///   bookmarks, or Remove from bookmarks when a bookmark was made from the
///   address the card lists its title by. An add runs under a scope of its
///   own made from the screen's (`BookmarkAdds`), which the screen cancels as
///   it goes; one that fails says so in a toast through the screen.
///
/// ## Searching
///
/// The same header, with no note and no View all, over still skeleton posters
/// where its cards will be, at the poster card's size and gap (Ruling
/// 3G-64(1)), in the kit's frame of a row that loads (`NfRailFrame`), so the
/// titles that come in move neither. Nothing moves while it searches (spec §6),
/// and nothing asks for a frame, on screen or off (spec §7).
///
/// A section that doesn't stand (none, a failure, or cut short with no hits)
/// is never handed over: its chip says what it came to.
///
/// ## Focus
///
/// The section is known by its provider's id, `<id>`, never its place: its
/// rail's group is `search-<id>`, its cards `search-<id>.<j>`, its View all
/// `search-<id>.viewAll` off a TV and `search-<id>.end` on one. So a section
/// that comes or goes above it leaves its stops' ids as they were (Ruling
/// 2J-23, I6). A provider's id may hold dots (`skystream:com.r`): a stop's
/// section is read by cutting its id at the last dot ([searchStopParts]). A
/// searching section has no stop ([searchSectionFirstStop]).
class SearchSectionView extends ConsumerWidget {
  const SearchSectionView({
    super.key,
    required this.section,
    required this.height,
    required this.onOpen,
  });

  /// The section.
  final SearchSection section;

  /// How high it is: the sections' one extent.
  final double height;

  /// Opens a card's title: its tap's, and its menu's View details.
  final void Function(TitleSeed seed) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final provider = section.provider;
    final group = searchSectionGroup(provider.id);
    final tag = extensionSystemNameBeside(l10n, provider.system, provider.name);
    final hits = section.hits;
    final gap = searchSectionGapOf(context);
    return SizedBox(
      height: height,
      child: searchSectionFirstStop(section) == null
          ? NfRailFrame(
              title: provider.name,
              tag: tag,
              end: NfRailEndKind.page,
              gap: gap,
              child: const _Skeletons(),
            )
          : NfRail(
              id: group,
              title: provider.name,
              tag: tag,
              note: inOwnDirection(
                context,
                l10n.searchSectionResults(hits.length),
              ),
              art: NfRailArt.poster,
              captionLines: 2,
              gap: gap,
              itemCount: hits.length,
              end: NfRailEnd(
                label: l10n.viewAll,
                whenFits: false,
                onPressed: () => unawaited(
                  ref
                      .read(searchScreenControllerProvider.notifier)
                      .viewAll(provider.id),
                ),
              ),
              itemBuilder: (_, index) {
                final hit = hits[index];
                return NfPosterCard(
                  artwork: NfArtwork.expand(
                    url: hit.posterUrl,
                    kind: ArtworkKind.poster,
                    headers: hit.posterHeaders,
                    fallbackTitle: hit.title,
                  ),
                  title: hit.title,
                  subtitle: searchCaptionOf(hit, l10n),
                  onTap: () => onOpen(TitleSeed(browseItemOfHit(hit))),
                  onOptions: (at) => unawaited(
                    showPosterCardMenu(
                      context,
                      ref,
                      browseItemOfHit(hit),
                      at,
                      onViewDetails: () =>
                          onOpen(TitleSeed(browseItemOfHit(hit))),
                    ),
                  ),
                  moreLabel: l10n.moreOptions,
                  stopId: '$group.$index',
                  order: index,
                );
              },
            ),
    );
  }
}

/// Still skeleton posters in a row, at the poster card's size and gap, as many
/// as reach past the window's end, where the frame cuts them, as a rail's cards
/// are. They draw once and ask for nothing after (spec §6), and are no stop and
/// not read: the section's chip says it searches.
class _Skeletons extends StatelessWidget {
  const _Skeletons();

  @override
  Widget build(BuildContext context) {
    final sizes = context.nf.sizes;
    final poster = sizes.poster;
    final gap = sizes.railGapPoster;
    final count =
        (MediaQuery.sizeOf(context).width / (poster.width + gap)).ceil() + 1;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: gap,
      children: [
        for (var index = 0; index < count; index++)
          NfSkeleton.box(width: poster.width, height: poster.height),
      ],
    );
  }
}
