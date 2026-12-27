/// Explore's rows (plan 3F, Ruling 3F-17; R3-46, SRCH-26 to SRCH-28,
/// TVN-10): a row of the shown mode's page, in its fixed slot, in its four
/// states, over the kit's `NfRail`.
library;

import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show VoidCallback, listEquals;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        DeviceClass,
        FocusGroup,
        FocusGroupKind,
        NfAction,
        NfArtwork,
        NfContext,
        NfFocusRing,
        NfInteractionKind,
        NfInteractive,
        NfPosterCard,
        NfRail,
        NfRailArt,
        NfRailEnd,
        NfRailEndKind,
        NfRailFrame,
        NfRingPlacement,
        NfSkeleton,
        NfWideCard;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/poster_card_menu.dart';
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/browsable_catalogs.dart'
    show BrowsableCatalog, browsableCatalogTitleOf;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/l10n/extension_failure_text.dart'
    show extensionFailureText;
import 'package:skystream/common/metadata/explore_items.dart'
    show exploreHoverLineOf;
import 'package:skystream/common/metadata/explore_row_titles.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/widgets/page_rest.dart';
import 'package:skystream/common/widgets/row_walk.dart' show kRowHeadingOrder;
import 'package:skystream/features/explore/application/explore_controller.dart';
import 'package:skystream/features/explore/application/explore_view_state.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How high the slot of a row of [shape] is on the layout of [context] (Ruling
/// 3F-17; plan 3S, decision 17): the row gap Home's rows take above it, then a
/// rail's height with its cards' caption lines and the heading that opens it,
/// `NfRail.heightOf`, at the text scale of [context]; and nothing for a row
/// that came back empty. So a row's extent is known before its data, and stays
/// as it lands or fails; only a catalog's changes once, when its first titles
/// show that its pictures are wide.
///
/// It is the one place that says it: the page's list, a TV's way into a row and
/// the page's lead over the rows all read it. It makes [context] depend on the
/// theme and the text scale, which it reads.
double exploreRowExtentOf(BuildContext context, ExploreRowShape shape) =>
    shape == ExploreRowShape.gone
    ? 0
    : NfRail.heightOf(
        context,
        art: _artOf(shape),
        captionLines: _captionLinesOf(shape),
        end: NfRailEndKind.page,
        gap: context.nf.spacing.rowGap,
      );

/// The cards of a row of [shape].
NfRailArt _artOf(ExploreRowShape shape) =>
    shape == ExploreRowShape.wide ? NfRailArt.wide : NfRailArt.poster;

/// How many lines stand under each: the title, and in the rows of Movies &
/// Shows and of Anime the year.
int _captionLinesOf(ExploreRowShape shape) =>
    shape == ExploreRowShape.posters ? 2 : 1;

/// A row of Explore's page (Ruling 3F-17): row [index] of [mode], in the
/// state [row], at the shown mode's feed generation [feedGeneration]. Below,
/// `<k>` is the row's name ([ExploreRowView.id]).
///
/// ## Its slot
///
/// It is [exploreRowExtentOf] high, the row gap at its top, so the page knows
/// every row's place before it builds one. It runs the page's
/// width, and each state keeps clear of the shell's chrome and the view's
/// padding at the sides itself (`ShellInsets.sidesOf`), the rail by its
/// inset: the row's title and its first stop lie on the header's line, and a
/// card scrolled under the chrome is drawn on to the window's edge (Task
/// 3F-13c). The screen holds the whole slot in the row's band,
/// `explore-<mode>.<k>.band`, on every device (Ruling 3F-19): the band stays
/// as the row's state changes, and its own group, `explore-<mode>.<k>`, is
/// the rail's, the skeletons' or Retry's in turn, so a loading row's first
/// card takes its skeleton's stop, id and place in the same group (Ruling
/// 3F-34).
///
/// ## Its states
///
/// Each but the empty one says the row's title, the words of its list or
/// section, on one line, where an answered rail's header does:
/// - **loading:** static skeleton posters at the poster card's size, where
///   the cards' art will lie, in the focus group `explore-<mode>.<k>`. On a
///   TV, of either class (`DeviceFacts.isTv`), the first skeleton is the
///   row's one stop, `explore-<mode>.<k>.0`, the id its first card takes
///   (Ruling 3F-34): a card's kind of control with no tap, so OK on it does
///   nothing, its spoken label the row's title, and ringed as a card rings
///   its art while it shows focus, and not at rest (Ruling 3F-39, N6). Off
///   a TV the row has no stop, and is called by that it loads (Ruling 3F-39,
///   N5), without being live: each would say it as the page is scrolled (7C);
/// - **shown:** the rail `explore-<mode>.<k>` of the row's first 20
///   posters, each with its year under it when it has one, and View all: the
///   heading itself off a TV and the row's end tile on one (TVN-10). The
///   route's page storage keeps its offset at [feedGeneration], so a rail
///   built again in that generation, as at a tab's return, comes back where
///   it was, and a new generation's rail starts at its start, never at the
///   offset of the generation gone (Ruling 3F-18). A catalog's cards say their
///   title alone, and are landscape ones where its pictures are (plan 3S,
///   decision 22);
/// - **empty:** nothing, 0 high: a row that came back empty goes, in every
///   source (plan 3S, decision 17). Its slot stays, so that the row is asked
///   again as any other is, after half an hour or at a pull;
/// - **failed:** the reason's line, two lines at most, or that the row couldn't
///   be loaded, and Retry, `explore-<mode>.<k>.retry`, heard with the row's
///   title, which asks this row again, and no other. A catalog's whose site
///   wants a check that the person can clear has Verify too
///   (`explore-stremio.<k>.verify`).
///
/// ## A card
///
/// Its tap opens its title, a `TmdbTitle`, an `AniListTitle` or a
/// `StremioTitle`. Its menu is every poster's (`showPosterCardMenu`), View
/// details and the bookmark, its adds held by the screen's `BookmarkAdds`. On a
/// desktop a TMDB card shows its hover line, "Series · 2025 · ★ 7.4" (SRCH-28);
/// the others have none.
///
/// ## Its asks (Ruling 3F-36; plan 3S, decision 14)
///
/// It says that it was built, and that it is gone (`slotBuilt`), and the feed
/// asks the rows that have a slot: this one now, unless its answer is young, and
/// again on a return after half an hour and at a pull. When [feedGeneration] or
/// [mode] changes, its slot is another one, and it says both again.
///
/// A catalog's row says so once the page rests ([rest]), since a person can
/// have any number of them, and an add-on answers one after the other: so a
/// held Down or a fling asks for none that it only passes (decision 21).
///
/// ## The rail's generation
///
/// It is the slot state's own (Ruling 3F-39, N4), and no input: it moves
/// when the row's items differ, by value, every field of each, its title
/// among them, and at a locale change. So a landing, a title-language change
/// and new words build every built card again, which the rail otherwise
/// keeps with what its builder gave it; and a refresh that brings equal
/// items keeps them, with nothing drawn again. A card's words are the
/// slot's, given to it as it is built.
class ExploreRowSlot extends ConsumerStatefulWidget {
  /// Row [index] of [mode], in the state [row], at the feed generation
  /// [feedGeneration].
  const ExploreRowSlot({
    super.key,
    required this.mode,
    required this.index,
    required this.row,
    required this.feedGeneration,
    required this.rest,
  });

  /// The shown mode, which the row is one of.
  final ExploreMode mode;

  /// The row's place in its mode's order, from 0.
  final int index;

  /// What the row shows.
  final ExploreRowView row;

  /// The shown mode's feed generation (`ExplorePage.feedGeneration`): the
  /// row asks again when it moves (Ruling 3F-36).
  final int feedGeneration;

  /// Whether the page rests, which a catalog's row waits for to ask.
  final PageRest rest;

  @override
  ConsumerState<ExploreRowSlot> createState() => _ExploreRowSlotState();
}

class _ExploreRowSlotState extends ConsumerState<ExploreRowSlot> {
  /// The rail's generation (Ruling 3F-39, N4): it moves when the row's
  /// items differ and at a locale change.
  int _railGeneration = 0;

  /// The locale the slot was last built in, or null before its first.
  Locale? _locale;

  /// Tells the feed that the slot is gone, for the mode and the generation that
  /// it was built in.
  late VoidCallback _gone;

  @override
  void initState() {
    super.initState();
    _gone = _built();
  }

  @override
  void dispose() {
    _gone();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Built cards keep the words they were given (Ruling 3E-34).
    final locale = Localizations.localeOf(context);
    if (_locale != null && locale != _locale) _railGeneration++;
    _locale = locale;
  }

  @override
  void didUpdateWidget(ExploreRowSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(widget.row.items, oldWidget.row.items)) _railGeneration++;
    if (widget.feedGeneration != oldWidget.feedGeneration ||
        widget.mode != oldWidget.mode) {
      _gone();
      _gone = _built();
    }
  }

  /// Tells the feed that the shown mode's row has a slot: the feed asks it by
  /// itself, once the frame's own work is done.
  VoidCallback _built() {
    final controller = ref.read(exploreControllerProvider.notifier);
    final row = widget.row;
    if (row.catalog == null) return controller.slotBuilt(widget.index);
    VoidCallback? gone;
    final forget = widget.rest.whenAtRest(
      () => gone = controller.catalogSlotBuilt(row.id),
    );
    return () {
      forget();
      gone?.call();
    };
  }

  /// View all: the page of [catalog], or of the shown mode's row.
  Future<void> _viewAll(BrowsableCatalog? catalog) {
    final controller = ref.read(exploreControllerProvider.notifier);
    return catalog == null
        ? controller.openViewAll(widget.index)
        : controller.openCatalog(catalog);
  }

  /// Opens [item]'s title.
  void _open(BrowseItem item) => unawaited(
    ref.read(exploreControllerProvider.notifier).open(TitleSeed(item)),
  );

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    if (row.shape == ExploreRowShape.gone) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final mode = widget.mode;
    final catalog = row.catalog;
    final group = 'explore-${mode.name}.${row.id}';
    final title = exploreRowTitleOf(
      mode,
      row,
      l10n,
      narrowed: ref.watch(
        exploreControllerProvider.select((view) => view.narrowed),
      ),
    );
    // The page's sides (Task 3F-13c): the slot runs the page's width, and
    // each state keeps clear of the chrome and the view's padding itself, by its
    // inset, so every state's first stop is on the header's line.
    final sides = ShellInsets.sidesOf(context);
    // The row gap above the row is its rail's own, and its frame's (plan 3I,
    // decision 17).
    final gap = context.nf.spacing.rowGap;
    return SizedBox(
      height: exploreRowExtentOf(context, row.shape),
      child: switch (row.status) {
        ExploreRowStatus.shown => _rail(
          context,
          l10n,
          group,
          title,
          row,
          sides,
        ),
        ExploreRowStatus.failed => NfRailFrame.message(
          id: group,
          title: title,
          end: NfRailEndKind.page,
          inset: sides,
          gap: gap,
          message: _reasonOf(row.reason, l10n),
          action: NfAction(
            label: l10n.retry,
            stopId: '$group.retry',
            onPressed: () {
              final controller = ref.read(exploreControllerProvider.notifier);
              catalog == null
                  ? controller.retryRow(widget.index)
                  : controller.retryCatalog(catalog.id);
            },
          ),
          secondAction: switch (row.host) {
            final host? => NfAction(
              label: l10n.clearanceVerify,
              stopId: '$group.verify',
              onPressed: () => unawaited(
                ref.read(exploreControllerProvider.notifier).verify(host),
              ),
            ),
            null => null,
          },
        ),
        _ => NfRailFrame(
          title: title,
          end: NfRailEndKind.page,
          inset: sides,
          gap: gap,
          child: FocusGroup(
            id: group,
            kind: FocusGroupKind.row,
            child: _Skeletons(
              group: group,
              title: title,
              wide: row.shape == ExploreRowShape.wide,
              loading: l10n.loading,
              tv: ref.watch(deviceFactsProvider.select(_tvOf)),
            ),
          ),
        ),
      },
    );
  }

  /// The row shown: the rail [group] titled [title] of [row]'s cards, in
  /// [l10n]'s words, and View all, [sides] in from the page's sides.
  Widget _rail(
    BuildContext context,
    AppLocalizations l10n,
    String group,
    String title,
    ExploreRowView row,
    EdgeInsetsDirectional sides,
  ) {
    final ExploreRowView(:items, :shape, :catalog) = row;
    final wide = shape == ExploreRowShape.wide;
    final captionLines = _captionLinesOf(shape);
    // SRCH-28: on a desktop, in TMDB's rows alone.
    final hover =
        widget.mode == ExploreMode.tmdb &&
        context.nf.device == DeviceClass.desktop;
    final moreLabel = l10n.moreOptions;
    // Its offset is kept in the route's page storage at the feed generation,
    // by a key of the generation above the rail's own (see the class doc): a
    // new generation's rail, built afresh as its row lands, reads no offset
    // that the generation gone kept.
    final rail = NfRail(
      id: group,
      title: title,
      itemCount: items.length,
      maxItems: kExploreRowItems,
      art: _artOf(shape),
      captionLines: captionLines,
      generation: _railGeneration,
      // Its view runs the page's width, so a card scrolled under the chrome
      // is drawn on to the window's edge (Task 3F-13a's review, M2).
      inset: sides,
      gap: context.nf.spacing.rowGap,
      headingOrder: kRowHeadingOrder,
      end: NfRailEnd(
        label: l10n.viewAll,
        onPressed: () => unawaited(_viewAll(catalog)),
      ),
      // The card's words are the slot's: a locale change moves the rail's
      // generation, which builds the card again with the new ones.
      itemBuilder: (_, i) {
        final item = items[i];
        final year = captionLines == 2 ? item.year : null;
        final artwork = NfArtwork.expand(
          url: wide ? item.wideUrl : item.posterUrl,
          kind: wide ? ArtworkKind.card : ArtworkKind.poster,
          headers: item.artHeaders,
          fallbackTitle: item.title,
        );
        void open() => _open(item);
        void options(Offset? at) => unawaited(
          showPosterCardMenu(this.context, ref, item, at, onViewDetails: open),
        );
        if (wide) {
          return NfWideCard(
            artwork: artwork,
            title: item.title,
            onTap: open,
            onOptions: options,
            moreLabel: moreLabel,
            stopId: '$group.$i',
            order: i,
          );
        }
        return NfPosterCard(
          artwork: artwork,
          title: item.title,
          subtitle: year == null ? null : '$year',
          hoverLine: hover ? exploreHoverLineOf(item, l10n) : null,
          onTap: open,
          onOptions: options,
          moreLabel: moreLabel,
          stopId: '$group.$i',
          order: i,
        );
      },
    );
    return KeyedSubtree(
      key: PageStorageKey<int>(widget.feedGeneration),
      child: rail,
    );
  }
}

/// The title of [row] of [mode] in [l10n]'s words: its catalog's, or its TMDB
/// list's or its AniList section's (Ruling 3F-17), [narrowed] when a filter or
/// a language narrows Movies & Shows (plan 3S, decision 18).
String exploreRowTitleOf(
  ExploreMode mode,
  ExploreRowView row,
  AppLocalizations l10n, {
  required bool narrowed,
}) => switch (row.catalog) {
  final catalog? => browsableCatalogTitleOf(catalog, l10n),
  null when mode == ExploreMode.tmdb => exploreTmdbRowTitleOf(
    kExploreTmdbRows[row.index],
    l10n,
    narrowed: narrowed,
  ),
  null => exploreAnimeRowTitleOf(kExploreAnimeRows[row.index], l10n),
};

/// Why a row failed, in [l10n]'s words: its [reason]'s own line where it is
/// known, else that the row couldn't be loaded.
String _reasonOf(FailureReason? reason, AppLocalizations l10n) =>
    switch (reason) {
      FailureReason.offline ||
      FailureReason.timeout ||
      FailureReason.needsCheck => extensionFailureText(l10n, reason),
      FailureReason.other || null => l10n.exploreRowFailed,
    };

/// Whether the device is a TV, of either class (Ruling 3F-39, N5).
bool _tvOf(DeviceFacts facts) => facts.isTv;

/// A loading row's skeletons, at the size and gap of a poster card, or of a
/// landscape one ([wide]), as many as reach past the window's end and no more
/// than a row's cards: the frame round them cuts them there, as a rail's cards
/// are (`NfRailFrame`). They draw once and ask for nothing after (spec §6).
///
/// On a TV ([tv]) the first is the row's one stop, `<group>.0`, named
/// [title], with no tap, ringed as a card's art is while it shows focus
/// (Ruling 3F-34; Ruling 3F-39, N6). Elsewhere none is a stop, and the
/// skeletons say [loading] (Ruling 3F-39, N5).
class _Skeletons extends StatelessWidget {
  const _Skeletons({
    required this.group,
    required this.title,
    required this.wide,
    required this.loading,
    required this.tv,
  });

  final String group;
  final String title;
  final bool wide;
  final String loading;
  final bool tv;

  @override
  Widget build(BuildContext context) {
    final sizes = context.nf.sizes;
    final card = wide ? sizes.wide : sizes.poster;
    final gap = wide ? sizes.railGapWide : sizes.railGapPoster;
    final count = math.min(
      (MediaQuery.sizeOf(context).width / (card.width + gap)).ceil() + 1,
      kExploreRowItems,
    );
    final skeleton = NfSkeleton.box(width: card.width, height: card.height);
    final Widget cards = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < count; index++)
          Padding(
            padding: EdgeInsetsDirectional.only(end: gap),
            child: index == 0 && tv ? _stop(skeleton) : skeleton,
          ),
      ],
    );
    if (tv) return cards;
    // What is loading is the row's to say, not the skeleton's shapes, as
    // the grid page says it (Ruling 3B-66). It isn't live: the rows are built as
    // the page is scrolled, and each would say it (7C). The hero says it once.
    return Semantics(container: true, label: loading, child: cards);
  }

  /// The row's one stop on a TV: [skeleton] as the first card's control,
  /// under its id, with no tap, ringed round as the card's art is.
  Widget _stop(Widget skeleton) => NfInteractive(
    kind: NfInteractionKind.artwork,
    stopId: '$group.0',
    order: 0,
    semanticLabel: title,
    builder: (context, state) => NfFocusRing(
      visible: state.artworkRing,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(context.nf.radii.card)),
      ),
      placement: NfRingPlacement.artwork,
      child: skeleton,
    ),
  );
}
