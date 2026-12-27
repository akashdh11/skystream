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
        NfCardBadge,
        NfCardBadgeTone,
        NfContext,
        NfRail,
        NfRailArt,
        NfRailEnd,
        NfWideCard,
        NfWideCardSize,
        afterFrameFocus;
import 'package:sky_data/sky_data.dart' show HistoryEntry;
import 'package:skystream/common/browse/bookmark_add.dart' show BookmarkAdds;
import 'package:skystream/common/browse/card_actions.dart';
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/home/clear_history.dart';
import 'package:skystream/common/home/continue_watching.dart';
import 'package:skystream/common/home/watched_words.dart';
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/common/widgets/route_note.dart';
import 'package:skystream/features/home/application/home_controller.dart';
import 'package:skystream/features/home/application/home_entry.dart'
    show continueCardOf, continuePlaceOf;
import 'package:skystream/features/home/application/home_view_state.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Continue watching's rail: its focus group's id, and the prefix of its
/// stops, its cards' `home-continue.<i>` and Clear all's (Rulings 3E-9 and
/// 3E-14).
const String _railId = 'home-continue';

/// What Continue watching's rail reads of Home's state: its rows, equal item
/// by item, so a landing that leaves them as they were builds nothing here
/// (rule 8).
@immutable
final class _Rows {
  const _Rows(this.items);

  final List<ContinueWatchingItem> items;

  @override
  bool operator ==(Object other) =>
      other is _Rows && listEquals(other.items, items);

  @override
  int get hashCode => Object.hashAll(items);
}

_Rows _rowsOf(HomeViewState view) => _Rows(view.continueWatching);

/// Continue watching on Home (plan 3E, Task 3E-9a; Rulings 3E-11, 3E-13 and
/// 3E-15; R3-26 to R3-30, HOME-13 to HOME-16, HOME-20 to HOME-22, TVN-11,
/// TVN-13): the titles started and not finished, over the kit's `NfRail`.
///
/// ## Its state and its place
///
/// It watches Continue watching's rows alone (`select`), the view's, which
/// has none while Home loads, nor for a history that failed to read; and it
/// draws nothing while there are none. Home's screen puts it between the
/// hero and the provider rails, and over every state but loading, safe
/// start's among them (R3-69 amended, Ruling 3E-13; Ruling 3E-35): None
/// with rows shows the rows alone, and a state sits under them. Its extent
/// is [NfRail.heightOf] for a Continue watching rail of two caption lines
/// with its text button, fixed by the layout before its rows.
///
/// ## The rail
///
/// - **Its id** is `home-continue`, its cards `home-continue.<i>`.
/// - **Its title** is "Continue Watching", the app's existing words.
/// - **Its cards**, one per row, newest first, at most
///   [kContinueWatchingMax], each a Continue watching card ([NfWideCard] of
///   [NfWideCardSize.continueWatching]).
/// - **No generation** (Ruling 3E-9, I2): its rows are newest first, so a row
///   added at the front shifts every index, and a card kept at an index would
///   show another row's title. Each build builds its cards again.
/// - **Clear all** is its end, an action and no page (R3-26): off a TV the header's
///   text button, `home-continue.action`, and on a TV the row's end tile,
///   `home-continue.end`, its last stop (TVN-11). It asks first, in the kit's
///   destructive alert: "Clear watch history?", what goes and what stays,
///   Cancel focused and Clear All in danger text, Back being Cancel; once
///   confirmed, it clears the history (`HomeController.clearHistory`, R3-30).
///
/// ## A card
///
/// - **Its art** ([NfArtwork] at the card's box): the episode's still on a
///   series or anime row, else the banner, else the poster (R3-29), each a
///   blank address being none; with none, the kit's placeholder with the
///   title. A row keeps no art header.
/// - **Its bar** shows the row's progress, its position over its duration,
///   when the duration is above 0; none at 0, as live rows and a
///   rolled-forward episode store it (HOME-21), and none on a live row
///   (R3-28). Where another device has gone on with that film or episode since,
///   the bar and the time left are its place there (plan 6E, Ruling 6E-R19).
/// - **Its badges**, at the art's top start: the provider's tag when the row
///   has a label (HOME-13; none for a provider no longer installed, a
///   placeholder's row or a TMDB row's), then LIVE on a live row, in the
///   live colours (R3-29).
/// - **Its caption**, under the title: "S1 E4 · 23 min left · The
///   Lighthouse" when a series or anime row stores its episode, its season and
///   number (HOME-20), or "E4" when it stores the number with no season
///   (Ruling 3E-50), then the time left and the episode's title when it has
///   one, last, as a narrow card cuts the end (plan 3I, decision 20); else the
///   time left alone. The time is in whole minutes, a part minute counted
///   whole, and none at a duration of 0 or past its end (HOME-21). A live row
///   reads "Live channel · Lumen", the provider's name when it has one
///   (HOME-14).
/// - **Its name** to a screen reader (Ruling 3E-50): a row that isn't live is
///   heard as its title, then its menu's header line, "Glass Harbor, S1 E4 ·
///   The Lighthouse · 23 min left · Orbit", so its time left and its
///   provider's tag, which its bar and badges don't say, are heard; a live
///   row by its title and caption, as the kit names a card.
/// - **A tap** opens its title with auto-play, a live one too (R3-27,
///   TVN-13): the title page's own load finds the channel afresh.
/// - **Its options,** the kit's for every input (a long press, a right click
///   at the pointer, Shift+F10, the Menu key, OK held on a TV, and the ⋯ beside
///   the title, named More options, which touch always shows, a desktop under
///   a pointer or with focus, and a TV never), open its menu through the one
///   presenter, one menu at a time (`showCardActions`; Rulings 3E-11 and
///   3E-42): headed by the title and "S1 E4 · The Lighthouse · 23 min left ·
///   Orbit", each part hidden when absent (HOME-20 to HOME-22), then View
///   details, which opens the title, and
///   Remove from history, destructive, which Delete picks too and which takes
///   the row's title out of the history (`HomeController.removeFromHistory`),
///   both in sentence case (Ruling 3E-43(c)). Once it is out, and once Clear
///   all has cleared the history, a toast says so through Home's screen
///   (plan 3I, decision 21; `sayCardActionDone`).
///
/// **A card reads its strings through its own context** ([_ContinueCard]),
/// so a locale change builds it with the new words.
///
/// ## Its place, by the title (Ruling 3E-64(a))
///
/// The cards' stops are by index and the rows newest first, so a title
/// played moves to the front and every card before its old place moves on
/// one. A TV's place on the row is the title, not the slot: Ruling 3E-4's
/// place rule by the row's history key ([continuePlaceOf]), the title's new
/// place, else the card now at its place, else the first card.
///
/// - **While Home shows,** when the rows change, as they do a microtask after
///   Back from a title played from the row, the route's memory of the card
///   the row remembers follows its title (`FocusMemory.replaceStop`): the
///   row's, and the route's when it was focused last there, so an entry from
///   the rail or the hero comes back to the title. And with focus shown on a
///   card, focus follows its title once the frame has laid the new rows out,
///   with a jump, as the rails' place rule moves it; a card the row hasn't
///   built comes in as an entry brings a remembered card back (Ruling
///   3B-31). Nothing moves when focus doesn't show, as after a touch: the row
///   keeps its offset, clamped.
/// - **As Home goes,** as a tab switch takes it, the title of the card the
///   row remembers is noted in Home's page storage, which a drop forgets with
///   the rest of Home's place. A Home built again finds it there, and before
///   its first focus decides points the route's memory at that title's place
///   in the rows it shows then ([keepContinuePlace]), as a title played from
///   Search may have moved it.
///
/// It listens to nothing, and reads its route, the key the focus memory names
/// it by and whether it shows, through a note round the rail
/// ([RouteNote]), so a page pushed over Home or popped builds no rail
/// (Ruling 3E-58).
class HomeContinueView extends ConsumerStatefulWidget {
  /// Continue watching's rail, from Home's state.
  const HomeContinueView({super.key});

  @override
  ConsumerState<HomeContinueView> createState() => _HomeContinueViewState();

  /// Opens the menu of [item]'s card, as its options asked, at [at] for a
  /// pointer, else under the card, which has focus: headed by its title and
  /// its parts, then View details and Remove from history. Then does what
  /// was picked.
  static Future<void> _options(
    BuildContext context,
    WidgetRef ref,
    ContinueWatchingItem item,
    Offset? at,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final picked = await showCardActions(
      context,
      actions: cardActionsOf(CardKind.continueWatching, l10n),
      title: item.row.title,
      subtitle: watchedAbout(
        item.row,
        l10n,
        provider: item.providerLabel,
        elsewhere: item.elsewhere,
      ),
      at: at,
    );
    if (!context.mounted) return;
    final controller = ref.read(homeControllerProvider.notifier);
    switch (picked) {
      case CardAction.viewDetails:
        unawaited(controller.open(TitleSeed.ofHistory(item.row, item.target)));
      case CardAction.removeFromHistory:
        // The row goes with its last title; Home's screen stays.
        final host = BookmarkAdds.maybeOf(context)?.host ?? context;
        final route = RouteNote.routeOf(context);
        await controller.removeFromHistory(item);
        if (!host.mounted) return;
        sayCardActionDone(
          host,
          route,
          (l10n) =>
              l10n.removedFromHistory(inOwnDirection(host, item.row.title)),
        );
      case _:
        // Dismissed, or nothing Continue watching's menu offers.
        break;
    }
  }

  /// Clear all: asks first, in the kit's destructive alert, and clears the
  /// history once the person confirms (R3-30), and says so once it is
  /// cleared. Cancel, Esc and Back clear nothing.
  static Future<void> _clearAll(BuildContext context, WidgetRef ref) async {
    final host = BookmarkAdds.maybeOf(context)?.host ?? context;
    final route = RouteNote.routeOf(context);
    if (!await confirmClearHistory(context) || !context.mounted) return;
    await ref.read(homeControllerProvider.notifier).clearHistory();
    if (!host.mounted) return;
    sayCardActionDone(host, route, (l10n) => l10n.watchHistoryCleared);
  }
}

/// [HomeContinueView]'s state: the rows as last built, which the place rule
/// compares a change with, and what it notes as Home goes.
class _HomeContinueViewState extends ConsumerState<HomeContinueView> {
  /// The rows as last built, or null before the first build.
  List<ContinueWatchingItem>? _built;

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

  /// Hears the rail's route from the note round it.
  void _noteRoute(ModalRoute<Object?>? route, Object routeKey) {
    _route = route;
    _routeKey = routeKey;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _memory = FocusMemory.of(context);
  }

  @override
  void dispose() {
    // As Home goes: the title of the card the row remembers, for a Home built
    // again (keepContinuePlace).
    final bucket = _bucket, memory = _memory, routeKey = _routeKey;
    final rows = _built;
    if (bucket != null && memory != null && routeKey != null && rows != null) {
      final card = continueCardOf(memory.lastStop(routeKey, _railId));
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
    final items = ref.watch(homeControllerProvider.select(_rowsOf)).items;
    _bucket = PageStorage.maybeOf(context);
    // Built before the cards of the new rows, while focus is still on the
    // card it was on (Ruling 3E-4).
    final before = _built;
    _built = items;
    if (before != null && !listEquals(before, items)) {
      _followTitle(before, items);
    }
    if (items.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    void open(ContinueWatchingItem item) => unawaited(
      ref
          .read(homeControllerProvider.notifier)
          .open(TitleSeed.ofHistory(item.row, item.target), autoPlay: true),
    );
    void options(ContinueWatchingItem item, Offset? at) =>
        unawaited(HomeContinueView._options(context, ref, item, at));
    return RouteNote(
      onRoute: _noteRoute,
      child: NfRail(
        id: _railId,
        title: l10n.continueWatching,
        itemCount: items.length,
        maxItems: kContinueWatchingMax,
        art: NfRailArt.continueWatching,
        // The row gap above it is its own (plan 3I, decision 17).
        gap: context.nf.spacing.rowGap,
        // Clear of the chrome and the view's padding at the sides, on the
        // header's line, its view the page's width (Task 3F-13c).
        inset: ShellInsets.sidesOf(context),
        // No generation: a row added at the front shifts every index
        // (Ruling 3E-9, I2).
        end: NfRailEnd(
          label: l10n.clearAll,
          onPressed: () => unawaited(HomeContinueView._clearAll(context, ref)),
          isPage: false,
        ),
        itemBuilder: (context, i) => _ContinueCard(
          item: items[i],
          stopId: '$_railId.$i',
          order: i,
          onOpen: open,
          onOptions: options,
        ),
      ),
    );
  }

  /// The place rule by the title (Ruling 3E-64(a)): the rows, [before], are
  /// being replaced by [after]. The route's memory of the card the row
  /// remembers follows its title; and with focus shown on a card, focus does,
  /// once the frame has laid the new rows out. See [HomeContinueView]'s doc.
  void _followTitle(
    List<ContinueWatchingItem> before,
    List<ContinueWatchingItem> after,
  ) {
    final routeKey = _routeKey;
    final memory = _memory;
    if (after.isEmpty || routeKey == null || memory == null) return;
    final remembered = continueCardOf(memory.lastStop(routeKey, _railId));
    if (remembered != null) {
      final place = continuePlaceOf(
        after,
        title: _titleAt(before, remembered),
        index: remembered,
      );
      if (place != remembered) {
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
    final card = continueCardOf(stopIdOf(manager.primaryFocus));
    if (card == null) return;
    final place = continuePlaceOf(
      after,
      title: _titleAt(before, card),
      index: card,
    );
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

/// Where Continue watching notes, in Home's page storage, the title of the
/// card its row remembers, as Home goes (Ruling 3E-64(a)).
const String _titleStorage = 'home.continue.title';

/// The history key of the title at [index] of [rows], or null past their end.
String? _titleAt(List<ContinueWatchingItem> rows, int index) =>
    index < rows.length ? rows[index].row.titleUrl : null;

/// At a Home built anew, as a tab return builds it, points what Home's route,
/// named by [routeKey], remembers of Continue watching at the title the row
/// remembered as Home went, at its place in [rows], the rows the new Home
/// shows first (plan 3E, Ruling 3E-64(a)): a title played from another tab
/// may have moved it, as the newest row. The title is the one
/// [HomeContinueView] noted in Home's page storage, under [context]'s; the
/// place is [continuePlaceOf]'s, by the title, else the card now at its
/// place, else the first card.
///
/// Home's first focus on a TV calls it before it decides
/// (`InitialFocus`, which reads the route's memory as the route is entered),
/// so the shell's entry, `InitialFocus` and a later entry from the rail all
/// come back to the title. Nothing is remembered of Continue watching after
/// a drop: the shell forgets Home's place, page storage and memory alike.
void keepContinuePlace(
  BuildContext context,
  Object routeKey,
  List<ContinueWatchingItem> rows,
) {
  if (rows.isEmpty) return;
  final memory = FocusMemory.of(context);
  final card = continueCardOf(memory.lastStop(routeKey, _railId));
  if (card == null) return;
  final title = PageStorage.maybeOf(context)
      ?.readState(context, identifier: _titleStorage);
  final place = continuePlaceOf(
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

/// A card of Continue watching (R3-29): [item]'s art, its bar, its badges,
/// its title and its caption, stop [stopId] at [order] in its row. A tap
/// opens its title ([onOpen]) and its options open its menu ([onOptions]).
///
/// It reads its strings through its own context, so a locale change builds
/// it with the new words.
class _ContinueCard extends StatelessWidget {
  const _ContinueCard({
    required this.item,
    required this.stopId,
    required this.order,
    required this.onOpen,
    required this.onOptions,
  });

  final ContinueWatchingItem item;
  final String stopId;
  final int order;
  final void Function(ContinueWatchingItem item) onOpen;
  final void Function(ContinueWatchingItem item, Offset? at) onOptions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final row = item.row;
    final label = item.providerLabel;
    final art = _artOf(row);
    return NfWideCard(
      size: NfWideCardSize.continueWatching,
      artwork: NfArtwork.expand(
        url: art.url,
        kind: art.kind,
        fallbackTitle: row.title,
      ),
      title: row.title,
      subtitle: watchedCaption(
        row,
        l10n,
        provider: label,
        elsewhere: item.elsewhere,
        timeLeft: true,
      ),
      progress: item.elsewhere ?? watchedPart(row),
      badges: [
        if (label != null) NfCardBadge(label: label, caps: false),
        if (isLiveRow(row))
          NfCardBadge(label: l10n.live, tone: NfCardBadgeTone.live),
      ],
      onTap: () => onOpen(item),
      onOptions: (at) => onOptions(item, at),
      moreLabel: l10n.moreOptions,
      moreBesideTitle: true,
      semanticLabel: watchedName(
        row,
        l10n,
        provider: label,
        elsewhere: item.elsewhere,
      ),
      stopId: stopId,
      order: order,
    );
  }
}

/// [url], or null for none: a blank address is none, which the kit would
/// fetch.
String? _given(String? url) => url == null || url.trim().isEmpty ? null : url;

/// The art of [row]'s card (R3-29): the episode's still on a series or anime
/// row, else the banner, else the poster, a blank address being none; the
/// poster's kind with none at all, so the kit's placeholder shows its title.
({String? url, ArtworkKind kind}) _artOf(HistoryEntry row) {
  if (isEpisodicRow(row)) {
    if (_given(row.episodePosterUrl) case final still?) {
      return (url: still, kind: ArtworkKind.still);
    }
  }
  if (_given(row.bannerUrl) case final banner?) {
    return (url: banner, kind: ArtworkKind.backdrop);
  }
  return (url: _given(row.posterUrl), kind: ArtworkKind.poster);
}
