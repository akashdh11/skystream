import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show immutable, listEquals;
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
        NfToast,
        NfToastKind,
        NfToasts,
        afterFrameFocus,
        confirmNf;
import 'package:sky_core/sky_core.dart' show titleKeyOf;
import 'package:skystream/common/browse/bookmark_add.dart' show BookmarkAdds;
import 'package:skystream/common/browse/card_actions.dart';
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/tracking/synced_item.dart';
import 'package:skystream/common/tracking/synced_progress_feed.dart'
    show kSyncedMaxItems;
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/common/widgets/route_note.dart';
import 'package:skystream/features/home/application/home_controller.dart';
import 'package:skystream/features/home/application/home_entry.dart'
    show syncedCardOf, syncedPlaceOf;
import 'package:skystream/features/home/application/home_view_state.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The synced row's rail: its focus group's id, and the prefix of its cards'
/// stops, `home-synced.<i>` (plan 3H, Ruling 3H-11).
const String _railId = 'home-synced';

/// Where the synced row notes, in Home's page storage, the title of the card
/// its row remembers, as its view goes (plan 3H, Ruling 3H-13): the title's
/// key, `titleKeyOf`'s text.
const String _titleStorage = 'home.synced.title';

/// The title key of the item at [index] of [rows], or null past their end.
String? _titleAt(List<SyncedItem> rows, int index) =>
    index < rows.length ? titleKeyOf(rows[index].target) : null;

/// What joins the parts of a card's screen-reader name: a separator, as 3E's
/// names join their parts (Ruling 3E-50).
const String _comma = ', ';

/// What joins the parts of a menu's header: a separator, as Continue
/// watching's.
const String _dot = ' · ';

/// What the synced row reads of Home's state: its items, equal item by item,
/// so a landing that leaves them as they were builds nothing here (rule 8).
@immutable
final class _Items {
  const _Items(this.items);

  final List<SyncedItem> items;

  @override
  bool operator ==(Object other) =>
      other is _Items && listEquals(other.items, items);

  @override
  int get hashCode => Object.hashAll(items);
}

_Items _itemsOf(HomeViewState view) => _Items(view.synced);

/// The synced row on Home (plan 3H, Task 3H-6; Rulings 3H-8, 3H-10, 3H-11 and
/// 3H-14; R3-31 to R3-35, HOME-17): "Synced from Trakt", the titles the
/// person's Trakt account holds paused, over the kit's `NfRail`.
///
/// ## Its state and its place
///
/// It watches the view's synced items alone (`select`, equal item by item),
/// which Home's controller gives from the synced feed less the titles
/// Continue watching shows (`syncedRowOf`): none while Home loads, nor while
/// the feed holds no list. It draws nothing while there are none. It never
/// watches or listens to the synced feed itself: the controller's listen is
/// the feed's one, which the feed reads as "Home shows" (Ruling 3H-6).
///
/// Home's screen puts it in a slot of its own between Continue watching and
/// the provider rails, over every body but loading (Ruling 3H-10), a band of
/// its own on a TV (Ruling 3H-13). Its extent is [NfRail.heightOf] for a
/// poster rail of two caption lines with no end, fixed by the layout before
/// its items: a reserved slot holds the skeleton's row there until its list
/// lands.
///
/// ## The rail
///
/// - **Its id** is `home-synced`, its cards `home-synced.<i>`.
/// - **Its title** is "Synced from Trakt" (`syncedFromTrakt`).
/// - **Its cards**, one per item, newest paused first, at most
///   [kSyncedMaxItems], each the kit's poster card ([NfPosterCard]).
/// - **No end:** no chevron, no View all and no TV end tile (R3-33). The feed
///   holds no more items than the rail shows.
/// - **No generation** (Ruling 3E-9): its items are newest first, so a title
///   added at the front shifts every index, and a card kept at an index
///   would show another item. Each build builds its cards again.
///
/// ## A card
///
/// - **Its art** is the title's TMDB poster, or the kit's placeholder with
///   its title when it has none.
/// - **Its bar** shows the item's progress.
/// - **Its caption,** under the title: "S2 E5" for an episode whose season
///   and number are known (`playerSeasonEpisode`), else "62% watched", the
///   progress in whole percent (`percentWatched`).
/// - **Its name** to a screen reader is its title and its caption, "Harbor
///   Lights, 62% watched", and an episode's adds how much was watched, which
///   its bar alone shows: "Glass Coast, S2 E5, 40% watched".
/// - **No badge:** the row's title names the tracker (R3-34).
/// - **A tap** opens its TMDB title without auto-play, a film's as a
///   series' (Ruling 3H-8, M22), as View details does.
/// - **Its options,** the kit's for every input (a long press, a right click
///   at the pointer, Shift+F10, the Menu key, OK held on a TV, and the ⋯ beside
///   the title, named More options, which touch always shows, a desktop under
///   a pointer or with focus, and a TV never), open its menu through the one
///   presenter, one menu at a time (`showCardActions`): headed by its title,
///   its episode and how much was watched, then View details and Remove from
///   Trakt, destructive, which Delete picks too (R3-35).
///
/// **A card reads its strings through its own context** ([_SyncedCard]), so
/// a locale change builds it with the new words.
///
/// ## Remove from Trakt
///
/// It asks first, in the kit's destructive alert: "Remove Harbor Lights from
/// Trakt?", what goes and what stays, Cancel focused and the kit's own, as
/// no cancel label is passed (M23), and Remove in danger text; Back and Esc
/// cancel (AA:197). Confirmed, it asks [HomeController.removeSynced]. The
/// answer is said in a toast, once: "Removed Harbor Lights from Trakt" (plan
/// 3I, decision 21), or, the title left on Trakt, "Couldn't remove from
/// Trakt", an error's. It goes through Home's screen ([BookmarkAdds.host]),
/// which outlives the row: the list may empty, or the page let the row go,
/// while the remove runs. Nothing is said once Home has gone.
///
/// ## Its card is its title
///
/// The row's items are newest paused first, so a sync that lands a title at
/// the front moves every card on one, and the card the row remembers on a TV
/// is its title, not its place (plan 3H, Ruling 3H-13; 3E's rule for a
/// newest-first row, Ruling 3E-64(a)):
/// - **While the row is built,** when its rows change, the route's memory of
///   the card the row remembers follows its title
///   ([FocusMemory.replaceStop]); and with focus shown on a card, focus
///   follows it once the frame has laid the new rows out, a card the row
///   hasn't built brought in as an entry brings one back. The place is
///   [syncedPlaceOf]'s: the title's, else the card now at its place, else the
///   first.
/// - **As the view goes,** whether Home goes or the page lets the row go, as
///   TV-low's list does once it lies past the view, it notes the title of the
///   card the row remembers in Home's page storage, under
///   `'home.synced.title'`, from the rows it last built with cards: the slot
///   reserved again after its rows showed takes the view away while Home's
///   list is already empty (Ruling 3H-35).
/// - **As the view is built again,** at its first build (I6), as Home's screen
///   does at a Home built anew, [keepSyncedPlace] points the route's memory
///   at the noted title's place among the rows shown, so a sync that landed
///   while the row wasn't built, as with a TV's focus two provider rows
///   down, is followed when focus comes back up. Nothing listens to the feed
///   for it: the view reads Home's state alone.
/// - **A title the person removed** skips the rule (M10): the view knows the
///   titles it asked [HomeController.removeSynced] for, and leaves a card that
///   goes with one to the kit's recovery, the card now at its place, else the
///   previous (TVN-41). A Remove that empties the row drops its slot, and the
///   recovery climbs to the next row, the first provider row.
class HomeSyncedView extends ConsumerStatefulWidget {
  /// The synced row, from Home's state.
  const HomeSyncedView({super.key});

  @override
  ConsumerState<HomeSyncedView> createState() => _HomeSyncedViewState();

  /// Opens the menu of [item]'s card, as its options asked, at [at] for a
  /// pointer, else under the card, which has focus: headed by its title, its
  /// episode and how much was watched ([_headerOf]), then View details and
  /// Remove from Trakt. Then does what was picked; a remove notes its title in
  /// [removing] ([_remove]).
  static Future<void> _options(
    BuildContext context,
    WidgetRef ref,
    SyncedItem item,
    Offset? at, {
    required Set<String> removing,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final picked = await showCardActions(
      context,
      actions: cardActionsOf(CardKind.synced, l10n),
      title: item.title,
      subtitle: _headerOf(item, l10n),
      at: at,
    );
    if (!context.mounted) return;
    switch (picked) {
      case CardAction.viewDetails:
        unawaited(
          ref
              .read(homeControllerProvider.notifier)
              .open(TitleSeed.ofSynced(item)),
        );
      case CardAction.removeFromTrakt:
        await _remove(context, ref, item, removing: removing);
      case _:
        // Dismissed, or nothing the synced row's menu offers.
        break;
    }
  }

  /// Remove from Trakt: asks first, in the kit's destructive alert, and asks
  /// the controller to remove [item]'s title once the person confirms; its
  /// answer, that it worked (plan 3I, decision 21) or that it didn't, is said
  /// in a toast through Home's screen, once, while it is mounted. Cancel, Esc
  /// and Back remove nothing.
  ///
  /// The title's key goes in [removing], the row's own note of the titles
  /// the person removed, as the remove is asked, and leaves it again should
  /// the remove answer false: the row's place rule by title leaves a card
  /// that goes with a removed title to the kit's recovery (M10).
  static Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    SyncedItem item, {
    required Set<String> removing,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    // Read now, while the row is built: the row may go while the alert asks,
    // as its list empties, and Home's screen, which keeps the controller,
    // outlives it.
    final controller = ref.read(homeControllerProvider.notifier);
    final host = BookmarkAdds.maybeOf(context)?.host ?? context;
    final route = RouteNote.routeOf(context);
    final confirmed = await confirmNf(
      context,
      title: l10n.removeFromTraktTitle(inOwnDirection(context, item.title)),
      body: l10n.removeFromTraktBody,
      confirmLabel: l10n.cloudStreamRemove,
      danger: true,
    );
    if (!confirmed || !host.mounted) return;
    final title = titleKeyOf(item.target);
    if (title != null) removing.add(title);
    final removed = await controller.removeSynced(item);
    if (!removed && title != null) removing.remove(title);
    if (!host.mounted) return;
    if (removed) {
      sayCardActionDone(
        host,
        route,
        (l10n) => l10n.syncedRemoved(inOwnDirection(host, item.title)),
      );
      return;
    }
    NfToasts.of(host).show(
      NfToast(
        AppLocalizations.of(host)!.syncedRemoveFailed,
        kind: NfToastKind.error,
      ),
    );
  }
}

/// [HomeSyncedView]'s state: what its place rule by title keeps (plan 3H,
/// Ruling 3H-13), as Continue watching's does.
class _HomeSyncedViewState extends ConsumerState<HomeSyncedView> {
  /// The rows as last built with a card, or null before the first such
  /// build: what the title noted as the view goes is read from. A build with
  /// none leaves them, so the slot reserved again, which takes the view away
  /// once Home's list is empty, notes the title the row showed (Ruling
  /// 3H-35).
  List<SyncedItem>? _built;

  /// The rail's route, and the key the focus memory names it by, as the note
  /// round the rail last heard them ([RouteNote]), read without depending
  /// on the route (Ruling 3E-58).
  ModalRoute<Object?>? _route;
  Object? _routeKey;

  /// The focus engine's memory, which depends on nothing, and the page
  /// storage the rows were last built under: what [dispose] notes the title
  /// of the remembered card in, since it may look nothing up.
  FocusMemory? _memory;
  PageStorageBucket? _bucket;

  /// The title keys of the items the person asked to remove from Trakt, from
  /// the confirm until their titles leave the rows, or the remove answers
  /// false (M10).
  final Set<String> _removing = <String>{};

  /// Hears the rail's route from the note round it. Its first note is the
  /// view's first build with cards (I6): the route's memory is pointed at
  /// the place of the title the row remembered as its view last went, among
  /// the rows shown now ([keepSyncedPlace]).
  void _noteRoute(ModalRoute<Object?>? route, Object routeKey) {
    final first = _routeKey == null;
    _route = route;
    _routeKey = routeKey;
    final rows = _built;
    if (first && rows != null) keepSyncedPlace(context, routeKey, rows);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _memory = FocusMemory.of(context);
  }

  @override
  void dispose() {
    // As the view goes: the title of the card the row remembers, for the
    // view built again (keepSyncedPlace).
    final bucket = _bucket, memory = _memory, routeKey = _routeKey;
    final rows = _built;
    if (bucket != null && memory != null && routeKey != null && rows != null) {
      final card = syncedCardOf(memory.lastStop(routeKey, _railId));
      bucket.writeState(
        context,
        card == null ? null : _titleAt(rows, card),
        identifier: _titleStorage,
      );
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(homeControllerProvider.select(_itemsOf)).items;
    _bucket = PageStorage.maybeOf(context);
    if (items.isEmpty) return const SizedBox.shrink();
    // Built before the cards of the new rows, while focus is still on the
    // card it was on (Ruling 3E-4).
    final before = _built;
    _built = items;
    if (before != null && !listEquals(before, items)) {
      _followTitle(before, items);
    }
    final l10n = AppLocalizations.of(context)!;
    void open(SyncedItem item) => unawaited(
      ref.read(homeControllerProvider.notifier).open(TitleSeed.ofSynced(item)),
    );
    void options(SyncedItem item, Offset? at) => unawaited(
      HomeSyncedView._options(context, ref, item, at, removing: _removing),
    );
    return RouteNote(
      onRoute: _noteRoute,
      child: NfRail(
        id: _railId,
        title: l10n.syncedFromTrakt,
        itemCount: items.length,
        maxItems: kSyncedMaxItems,
        art: NfRailArt.poster,
        captionLines: 2,
        // The row gap above it is its own (plan 3I, decision 17).
        gap: context.nf.spacing.rowGap,
        // Clear of the chrome and the view's padding at the sides, on the
        // header's line, its view the page's width (Task 3F-13c).
        inset: ShellInsets.sidesOf(context),
        // No chevron, no View all and no TV end tile (R3-33). No generation:
        // a title added at the front shifts every index (Ruling 3E-9).
        end: null,
        itemBuilder: (context, i) => _SyncedCard(
          item: items[i],
          stopId: '$_railId.$i',
          order: i,
          onOpen: open,
          onOptions: options,
        ),
      ),
    );
  }

  /// The place rule by title (Ruling 3H-13): the rows, [before], are being
  /// replaced by [after], which hold a card. The route's memory of the card
  /// the row remembers follows its title; and with focus shown on a card,
  /// focus does, once the frame has laid the new rows out. A card whose title
  /// the person removed, now gone, is left to the kit's recovery (M10). See
  /// [HomeSyncedView]'s doc.
  void _followTitle(List<SyncedItem> before, List<SyncedItem> after) {
    // The titles removed by the person that have left the rows: once gone,
    // nothing more is waited for.
    final removed = {
      for (final title in _removing)
        if (!after.any((item) => titleKeyOf(item.target) == title)) title,
    };
    _removing.removeAll(removed);
    final routeKey = _routeKey;
    final memory = _memory;
    if (routeKey == null || memory == null) return;
    final remembered = syncedCardOf(memory.lastStop(routeKey, _railId));
    if (remembered != null) {
      final title = _titleAt(before, remembered);
      final place = syncedPlaceOf(after, title: title, index: remembered);
      if (place != remembered && !removed.contains(title)) {
        memory.replaceStop(
          routeKey,
          '$_railId.$remembered',
          '$_railId.$place',
          order: place,
        );
      }
    }
    final manager = FocusManager.instance;
    if (manager.highlightMode != FocusHighlightMode.traditional) return;
    final card = syncedCardOf(stopIdOf(manager.primaryFocus));
    if (card == null) return;
    final title = _titleAt(before, card);
    if (removed.contains(title)) return;
    final place = syncedPlaceOf(after, title: title, index: card);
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
      final stop = '$_railId.$place';
      if (engine.focusStop(routeKey, stop)) return;
      // A card the row hasn't built: brought back as an entry brings a
      // remembered card back (Ruling 3B-31).
      FocusMemory.of(context).remember(routeKey, _railId, stop, order: place);
      engine.requestEntry(_railId);
    });
  }
}

/// As the synced row's view is built again, at its first build (I6), and at
/// a Home built anew, as a tab return builds it: points what Home's route,
/// named by [routeKey], remembers of the synced row at the title the row
/// remembered as its view last went, at its place in [rows], the rows shown
/// now (plan 3H, Ruling 3H-13). A sync may have landed meanwhile: a title
/// paused since moves every card on one. The title is the one
/// [HomeSyncedView] noted in Home's page storage, under [context]'s; the
/// place is [syncedPlaceOf]'s, by the title, else the card now at its place,
/// else the first card.
///
/// Home's first focus on a TV calls it before it decides (`InitialFocus`,
/// which reads the route's memory as the route is entered), beside
/// `keepContinuePlace`, so the shell's entry, `InitialFocus` and a later
/// entry from the rail all come back to the title; and the view calls it at
/// its first build, so a sync that landed while the page didn't build the
/// row is followed as focus comes back up. Nothing is remembered of the row
/// after a drop or a reload: the shell forgets Home's place, and Home its
/// route's memory.
void keepSyncedPlace(
  BuildContext context,
  Object routeKey,
  List<SyncedItem> rows,
) {
  if (rows.isEmpty) return;
  final memory = FocusMemory.of(context);
  final card = syncedCardOf(memory.lastStop(routeKey, _railId));
  if (card == null) return;
  final title = PageStorage.maybeOf(context)
      ?.readState(context, identifier: _titleStorage);
  final place = syncedPlaceOf(
    rows,
    title: title is String ? title : null,
    index: card,
  );
  if (place == card) return;
  memory.replaceStop(
    routeKey,
    '$_railId.$card',
    '$_railId.$place',
    order: place,
  );
}

/// A card of the synced row (R3-34): [item]'s poster, its bar, its title and
/// its caption, stop [stopId] at [order] in its row. A tap opens its title
/// ([onOpen]) and its options open its menu ([onOptions]).
///
/// It reads its strings through its own context, so a locale change builds
/// it with the new words.
class _SyncedCard extends StatelessWidget {
  const _SyncedCard({
    required this.item,
    required this.stopId,
    required this.order,
    required this.onOpen,
    required this.onOptions,
  });

  final SyncedItem item;
  final String stopId;
  final int order;
  final void Function(SyncedItem item) onOpen;
  final void Function(SyncedItem item, Offset? at) onOptions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return NfPosterCard(
      artwork: NfArtwork.expand(
        url: item.posterUrl,
        kind: ArtworkKind.poster,
        fallbackTitle: item.title,
      ),
      title: item.title,
      subtitle: _captionOf(item, l10n),
      progress: item.progress,
      onTap: () => onOpen(item),
      onOptions: (at) => onOptions(item, at),
      moreLabel: l10n.moreOptions,
      moreBesideTitle: true,
      semanticLabel: _labelOf(item, l10n),
      stopId: stopId,
      order: order,
    );
  }
}

/// [item]'s episode, "S2 E5", when its season and number are both known;
/// else null, a film's, or a series' entry that names its season alone.
String? _episodeOf(SyncedItem item, AppLocalizations l10n) {
  final season = item.season, episode = item.episode;
  if (season == null || episode == null) return null;
  return l10n.playerSeasonEpisode(season, episode);
}

/// How much of [item] was watched, "62% watched": its progress in whole
/// percent.
String _percentOf(SyncedItem item, AppLocalizations l10n) =>
    l10n.percentWatched((item.progress * 100).round());

/// The caption under [item]'s title (R3-34): its episode, "S2 E5", else how
/// much was watched, "62% watched".
String _captionOf(SyncedItem item, AppLocalizations l10n) =>
    _episodeOf(item, l10n) ?? _percentOf(item, l10n);

/// The line under [item]'s title in its menu's header, which has the room a
/// poster's caption hasn't (plan 3I, SY2): "S2 E5 · 40% watched", or "62%
/// watched" with no episode.
String _headerOf(SyncedItem item, AppLocalizations l10n) =>
    [?_episodeOf(item, l10n), _percentOf(item, l10n)].join(_dot);

/// What a screen reader calls [item]'s card (Ruling 3H-11): its title and
/// its caption, "Harbor Lights, 62% watched", and an episode's how much was
/// watched too, which its bar alone shows: "Glass Coast, S2 E5, 40%
/// watched".
String _labelOf(SyncedItem item, AppLocalizations l10n) {
  final episode = _episodeOf(item, l10n);
  final percent = _percentOf(item, l10n);
  return episode == null
      ? '${item.title}$_comma$percent'
      : '${item.title}$_comma$episode$_comma$percent';
}
