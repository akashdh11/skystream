import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        FocusEngine,
        FocusMemory,
        NfArtwork,
        NfContext,
        NfPosterCard,
        NfRail,
        NfRailArt,
        NfRailEnd,
        NfRailEndKind,
        afterFrameFocus;
import 'package:sky_core/sky_core.dart' show sectionNameOf;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/kept_place.dart';
import 'package:skystream/common/browse/poster_card_menu.dart';
import 'package:skystream/common/browse/row_shape.dart';
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/common/widgets/route_note.dart';
import 'package:skystream/common/widgets/row_walk.dart' show kRowHeadingOrder;
import 'package:skystream/common/widgets/row_shape_probe.dart';
import 'package:skystream/features/home/application/home_controller.dart';
import 'package:skystream/features/home/application/home_view_state.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How high the slot of a provider rail of [shape] is on the layout of
/// [context]: a rail of its cards, with one caption line and the heading that opens it,
/// and the row gap above it, which is the rail's own (plan 3I, decisions 17 and
/// 24). So a row's extent is known before the row is built, and changes only
/// with its shape.
///
/// It is the one place that says it: the page's list, a TV's way into a row and
/// what keeps the page in its place all read it.
double homeRowExtentOf(BuildContext context, RowShape shape) => NfRail.heightOf(
  context,
  art: _artOf(shape),
  captionLines: 1,
  end: NfRailEndKind.page,
  gap: context.nf.spacing.rowGap,
);

/// The cards of a rail of [shape].
NfRailArt _artOf(RowShape shape) => switch (shape) {
  RowShape.posters => NfRailArt.poster,
  RowShape.wide => NfRailArt.wide,
};

/// The rail at [index] of [view]'s rows, or null when it shows none there:
/// what a rail's view reads of Home's state, its own slice alone (rule 8).
HomeRail? _railAt(HomeViewState view, int index) => switch (view.body) {
  HomeRowsBody(:final rails) when index < rails.length => rails[index],
  _ => null,
};

/// A provider rail of Home's rows (plan 3E, Ruling 3E-9; R3-13, R3-24,
/// R3-25, TVN-10): the section at [index] of the shown feed, the hero's
/// included, over the kit's `NfRail`.
///
/// ## Its state
///
/// It watches its own rail alone (`select`), so a section that lands builds
/// its rail again and no other, and a landing that leaves it as it was
/// builds nothing here (rule 8).
///
/// ## The rail
///
/// - **Its id** is `home-row.<k>`, k its [index] among the provider rails, 0
///   first (M11): an id made from a provider's text would carry it into the
///   focus guard and the page storage, where the rail keeps its offset
///   (`'nf.rail.home-row.<k>'`). Its cards are `home-row.<k>.<i>`.
/// - **Its title** is the section's key as the provider wrote it, on one line
///   and heard whole (the kit's, Ruling 3E-10).
/// - **Its cards** are posters with one caption line, the title's: a provider
///   row shows no year (R3-25). The first [kHomeRailMaxItems] of the section's
///   titles show. Where the section's pictures are wide, they are wide cards,
///   each with the same picture, the poster's (plan 3I, decision 24). What the
///   source doesn't say, the first picture does, read once the rail is built
///   ([RowShapeProbe]); until then the rail is as it was, a new one posters.
/// - **Its generation** is the rail's (`HomeRail.generation`), drawn by
///   position from one counter that only grows (Rulings 3E-28 N2 and 3E-36
///   M2): it moves when another section takes the rail's place, as a live
///   section inserted above does to every rail below it, or the same section
///   lands again with a change. So the rail keeps its built cards only while
///   the same section sits there unchanged (I2), and a landing builds the
///   new section's cards, its titles and art, whatever its count.
/// - **Its end** is View all (R3-24; its heading off a TV, on one the row's end tile, TVN-10, which
///   Right stays on), but where all its cards are in sight already
///   (`NfRailEnd.whenFits`), as the grid would show the same: it opens the
///   section's grid, the rail's items seeded under it
///   (`HomeController.openSection`). A
///   section whose name is blank, empty, spaces only or U+FEFF only
///   (`sectionNameOf`'s name, trimmed), has none, nor a tile on a TV: its
///   grid's location would name no section, so the press would open nothing
///   (Ruling 3E-64(c), M2). Its rail shows its first titles, as any does.
///
/// ## Its place, as its section lands
///
/// When the rail's list is replaced in place, its generation moving as its
/// section lands live (a stale return's refresh, the snapshot's section
/// landing live), and focus shows on a card of it, focus follows the card's
/// title into the new list (Rulings 3E-4 and 3E-5; [keptPlaceOf], over the
/// cards the rail shows): to its new place, else to the card now at its
/// place, else to the rail's first card, as when the card it had is past the
/// new list's end. It moves once the frame has laid the new list out, with a
/// jump, and a card the row hasn't built comes in as an entry brings a
/// remembered card back (Ruling 3B-31).
///
/// It follows at every landing while focus shows on a card of the rail,
/// whatever the viewer pressed while the section was on its way: Home's
/// sections land one by one, at a return, after the snapshot or at a
/// registration's refresh, and following the title keeps the person on the
/// title they chose (Ruling 3E-55(b), which amends Ruling 3E-4's key guard
/// for Home's rails). A person mid-move as the section lands is carried with
/// their title to its new place. The grid page keeps the guard, counting the
/// keys since the page was made, as its list is replaced once. Nothing moves
/// when focus doesn't show, as after a touch, nor on a Home the viewer
/// doesn't see: the row's offset then stays, clamped to the new list.
///
/// The view notes the rail it built last, and the build of a rail whose
/// generation moved is the landing, before the cards of the new list are
/// built, while focus is still on the card it was on. It listens to
/// nothing: a listener of Home's controller would keep it, and so the feed,
/// active while a page covers Home, as a page's pause of Home's watches
/// leaves listeners alone (3D's rules for 3E). And it reads its route, the
/// key the focus memory names it by and whether it shows, through a note
/// round the rail ([RouteNote]), so a page pushed over Home or popped
/// builds no rail (Ruling 3E-58).
///
/// ## A card
///
/// A tap opens its title. Its options, the kit's for every input (a long
/// press, a right click, Shift+F10, the Menu key, OK held on a TV, the ⋯ a
/// pointer shows, named More options), open its menu through the one
/// presenter, one menu at a time (`showCardActions`; Rulings 3E-11 and
/// 3E-42): View details, then Add to bookmarks, or Remove from bookmarks
/// when a bookmark was made from the address the card lists its title by,
/// read once as the menu opens (`listingAddressOf`, Ruling 3E-41(a)), which
/// for an AniList title is `anilist:<id>`, so its card offers the bookmark
/// too (plan 3F, Ruling 3F-6). A card with no such address, a blank one,
/// offers View details alone: every poster's menu (`showPosterCardMenu`,
/// Ruling 3G-85).
/// An add goes through the bookmark toggle, its load under a scope of its
/// own made from Home's (`BookmarkAdds`), which Home cancels as it goes
/// (rule 11); one that fails says so in a toast, by the one helper every
/// browse surface adds through (`addBookmarkWithToast`), through Home's
/// screen, so it reaches the person after the page let the rail go (Ruling
/// 3E-46).
///
/// **A card reads its strings through its own context** ([_RailCard]), so a
/// locale change builds every built card again, with the new words, though
/// the rail keeps its cards while its generation holds (Ruling 3E-33(b)):
/// a kept card keeps what its builder gave it, and the builder gives it no
/// string.
class HomeRailView extends ConsumerStatefulWidget {
  /// The provider rail at [index] among Home's rows.
  const HomeRailView({super.key, required this.index});

  /// The rail's place among the provider rails, 0 first.
  final int index;

  @override
  ConsumerState<HomeRailView> createState() => _HomeRailViewState();
}

/// [HomeRailView]'s state: the rail as last built, which a landing's new list
/// replaces in place.
class _HomeRailViewState extends ConsumerState<HomeRailView> {
  /// The rail as last built, or null before the first build.
  HomeRail? _built;

  /// The rail's route, and the key the focus memory names it by, as the
  /// note round the rail last heard them ([RouteNote]), read without
  /// depending on the route (Ruling 3E-58).
  ModalRoute<Object?>? _route;
  Object? _routeKey;

  /// Hears the rail's route from the note round it.
  void _noteRoute(ModalRoute<Object?>? route, Object routeKey) {
    _route = route;
    _routeKey = routeKey;
  }

  @override
  void didUpdateWidget(HomeRailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Another index is another rail: no list of its was replaced.
    if (widget.index != oldWidget.index) _built = null;
  }

  @override
  Widget build(BuildContext context) {
    final index = widget.index;
    final rail = ref.watch(
      homeControllerProvider.select((view) => _railAt(view, index)),
    );
    // Built before the cards of the new list, while focus is still on the
    // card it was on (Ruling 3E-4).
    final before = _built;
    _built = rail;
    if (before != null &&
        rail != null &&
        before.generation != rail.generation) {
      _followPlace(before, rail);
    }
    if (rail == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final id = 'home-row.$index';
    final items = rail.items;
    // The title's page is told that a wide row's picture is no poster.
    void open(BrowseItem item) => unawaited(
      ref
          .read(homeControllerProvider.notifier)
          .open(
            TitleSeed(rail.shape == RowShape.wide ? item.inLandscape() : item),
          ),
    );
    void options(BrowseItem item, Offset? at) => unawaited(
      showPosterCardMenu(
        context,
        ref,
        item,
        at,
        onViewDetails: () => open(item),
      ),
    );
    // A section whose name is blank has no View all: its grid's location
    // would name no section, and the press would open nothing (Ruling
    // 3E-64(c), M2).
    final viewAll = sectionNameOf(rail.key).trim().isNotEmpty;
    return RouteNote(
      onRoute: _noteRoute,
      child: RowShapeProbe(
        toJudge: () => ref.read(homeControllerProvider.notifier).toJudge(rail),
        // The poster card's box, which the picture is asked for in, whatever
        // the rail's shape is by now.
        size: context.nf.sizes.poster,
        onTold: (picture, shape) => ref
            .read(homeControllerProvider.notifier)
            .judged(rail, picture: picture, shape: shape),
        child: NfRail(
          id: id,
          title: rail.key,
          // With no end, the first titles the rail shows, and no way past them.
          itemCount: viewAll
              ? items.length
              : math.min(items.length, kHomeRailMaxItems),
          maxItems: kHomeRailMaxItems,
          art: _artOf(rail.shape),
          captionLines: 1,
          // The row gap above it is its own (plan 3I, decision 17).
          gap: context.nf.spacing.rowGap,
          headingOrder: kRowHeadingOrder,
          generation: rail.generation,
          // Clear of the chrome and the view's padding at the sides, on the
          // header's line, its view the page's width (Task 3F-13c).
          inset: ShellInsets.sidesOf(context),
          end: viewAll
              ? NfRailEnd(
                  label: l10n.viewAll,
                  whenFits: false,
                  onPressed: () => unawaited(
                    ref.read(homeControllerProvider.notifier).openSection(rail),
                  ),
                )
              : null,
          itemBuilder: (context, i) => _RailCard(
            item: items[i],
            wide: rail.shape == RowShape.wide,
            stopId: '$id.$i',
            order: i,
            onOpen: open,
            onOptions: options,
          ),
        ),
      ),
    );
  }

  /// The place rule (Ruling 3E-4): the rail's list, [before], is being
  /// replaced in place by [after], its generation moving. With focus shown on
  /// a card of the rail, focus goes to the card's title in [after], else to
  /// the card now at its place, else to the first card, once the frame has
  /// laid the new list out; see [HomeRailView]'s doc.
  void _followPlace(HomeRail before, HomeRail after) {
    if (after.items.isEmpty) return;
    final manager = FocusManager.instance;
    if (manager.highlightMode != FocusHighlightMode.traditional) return;
    final railId = 'home-row.${widget.index}';
    final card = _cardIndexOf(railId, stopIdOf(manager.primaryFocus));
    if (card == null) return;
    // Over the cards the rail shows.
    final place =
        keptPlaceOf(
          before.items.take(kHomeRailMaxItems).toList(),
          after.items.take(kHomeRailMaxItems).toList(),
          card,
        ) ??
        0;
    if (place == card) return;
    final engine = FocusEngine.of(context);
    afterFrameFocus(() {
      final routeKey = _routeKey;
      if (!mounted ||
          routeKey == null ||
          manager.highlightMode != FocusHighlightMode.traditional ||
          !engine.isShown(_route)) {
        return;
      }
      final stop = '$railId.$place';
      if (engine.focusStop(routeKey, stop)) return;
      // A card the row hasn't built: brought back as an entry brings a
      // remembered card back (Ruling 3B-31).
      FocusMemory.of(context).remember(routeKey, railId, stop, order: place);
      engine.requestEntry(railId);
    });
  }

  /// The index of the card of the rail [railId] whose stop is [stopId],
  /// `<railId>.<index>`, or null for a stop that is no card of it, its end
  /// tile among them.
  static int? _cardIndexOf(String railId, String? stopId) {
    final prefix = '$railId.';
    if (stopId == null || !stopId.startsWith(prefix)) return null;
    return int.tryParse(stopId.substring(prefix.length));
  }
}

/// A card of a provider rail (Ruling 3E-9): [item]'s poster, or the same
/// picture on a [wide] card, its title on one caption line, stop [stopId] at
/// [order] in its row. A tap opens its title ([onOpen]) and its options open
/// its menu ([onOptions]).
///
/// It reads its strings through its own context, so a locale change builds
/// it again with the new words while its rail keeps it (Ruling 3E-33(b)).
class _RailCard extends StatelessWidget {
  const _RailCard({
    required this.item,
    required this.wide,
    required this.stopId,
    required this.order,
    required this.onOpen,
    required this.onOptions,
  });

  final BrowseItem item;
  final bool wide;
  final String stopId;
  final int order;
  final void Function(BrowseItem item) onOpen;
  final void Function(BrowseItem item, Offset? at) onOptions;

  @override
  Widget build(BuildContext context) {
    final artwork = NfArtwork.expand(
      url: item.posterUrl,
      kind: wide ? ArtworkKind.card : ArtworkKind.poster,
      headers: item.artHeaders,
      fallbackTitle: item.title,
    );
    // One widget for both shapes, so that the card keeps its focus as its row
    // turns wide.
    return NfPosterCard(
      wide: wide,
      artwork: artwork,
      title: item.title,
      onTap: () => onOpen(item),
      onOptions: (at) => onOptions(item, at),
      moreLabel: AppLocalizations.of(context)!.moreOptions,
      stopId: stopId,
      order: order,
    );
  }
}
