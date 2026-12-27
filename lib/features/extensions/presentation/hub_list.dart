import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/foundation.dart'
    show
        defaultTargetPlatform,
        SynchronousFuture,
        TargetPlatform,
        ValueListenable,
        listEquals;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderSliver;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:nightfall/nightfall.dart';
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/home/home_choice.dart'
    show HomeChoiceState, homeChoiceProvider;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/settings/settings.dart' show SettingsBodyPlace;
import 'package:skystream/common/widgets/focus_follow.dart';
import 'package:skystream/common/widgets/page_place.dart';
import 'package:skystream/common/widgets/route_note.dart';
import 'package:skystream/common/widgets/row_list.dart';
import 'package:skystream/common/widgets/rows_kept.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/application/hub_state.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/presentation/extension_menu.dart'
    show ExtensionActs, isPageOnTop;
import 'package:skystream/features/extensions/presentation/hub_columns.dart';
import 'package:skystream/features/extensions/presentation/hub_layout.dart';
import 'package:skystream/features/extensions/presentation/hub_opens.dart';
import 'package:skystream/features/extensions/presentation/hub_place.dart';
import 'package:skystream/features/extensions/presentation/hub_row.dart';
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/features/extensions/presentation/hub_tv.dart';
import 'package:skystream/features/extensions/presentation/where_it_shows.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Where a page's column lies: its width, the padding at its sides, and what the
/// page has to keep clear of below.
typedef HubColumn = ({
  double width,
  EdgeInsetsDirectional insets,
  double bottom,
});

/// What [HubListPage] does with the row it goes to: opens what stands for it, if
/// anything does, shows it alone, or shows what is under it.
enum _Going { open, show, under }

/// Where a page stands: the line at the top of what is seen, and how much of it
/// lies over that top, as a share of its height. The line can have another height
/// in the next page, and is the one at the top there too.
typedef _Rest = ({String line, double past});

/// The stop that had the focus in a page as it went, and how many keys had been
/// pressed by then (`FocusEngineController.keyDowns`).
typedef _Left = ({String stop, int keys});

/// What a page's rows are laid by.
typedef _LaidBy = ({HubRows rows, String? resultOf, HubHalf half});

/// A page whose list is rows of a hub (plan 6C): the hub itself, and the page of
/// one repository or of all that is installed. It has their search, their list,
/// their focus and their keys; what stands above the list is the page's own.
///
/// ## Nothing waits, nothing jumps
///
/// The page builds again only when a row comes, goes or takes another height: a
/// step of a check draws the lines that show it. Where that happens above what
/// the person looks at, it stays where it is on screen ([PagePlace.keepRows]).
///
/// ## The search
///
/// It stands on the page all the time ([canSearch]), or only while it is asked
/// for ([asksForSearch], [openSearch]): from the page's header, or by a key. One
/// that is asked for stays as long as it holds something.
///
/// ## Beside another
///
/// A page of a hub may be one half of what is on the screen ([half]): the
/// repositories, or what is open beside them. Its rows lie in a card round all of
/// it then, and the keys for the search are for both (`ExtensionPages`).
///
/// ## The keys
///
/// `/` and Ctrl+F (⌘F) go to the search from anywhere on the page. Esc empties
/// it, then leaves it for the first row, and closes one that was asked for; and
/// Back empties and closes it before it leaves the page. When the row with focus goes, the next one takes
/// it, else the one before, else [handOnTo].
///
/// A TV's remote walks the page as [HubTvWalk] says. There the search isn't
/// pinned: it stands in a band over the rows, with [bandButtons] after it, and
/// scrolls away with them.
mixin HubListPage<W extends ConsumerStatefulWidget>
    on ConsumerState<W>, PagePlace<W>, HubTvWalk<W> {
  /// The hub whose rows they are.
  HubSystem get hub;

  /// The group Settings gives the page, which its stops and its scroll place are
  /// named by.
  @override
  String get group;

  @override
  late final bool onTv = ref.read(deviceFactsProvider).isTv;

  /// The page's rows in [state]. A page that lays its lines itself
  /// ([followLayout]) has none here.
  HubRows rowsIn(HubState state);

  /// What [rowsIn] were searched for; empty for everything.
  String queryIn(HubState state);

  /// How many a search looks through.
  int searchableIn(HubState state);

  /// [searchableIn] and [queryIn] as they stand now, for the search's field and
  /// for a page that has them from elsewhere.
  ProviderListenable<int> get searchableNow => _provider.select(searchableIn);
  ProviderListenable<String> get queryNow => _provider.select(queryIn);

  /// Whether rows are still to come that nobody has read yet.
  bool get isReading => rowsIn(ref.read(_provider)).isReading;

  /// The token of the page this is of the hub's
  /// (`HubRepositoryPage.token`); null for the hub.
  String? get repository => null;

  /// That nothing matches [query].
  String noMatch(AppLocalizations l10n, String query) =>
      HubTexts.of(l10n, hub).noMatch(query);

  /// The hint of the search, over [count].
  String searchHint(AppLocalizations l10n, int count) =>
      HubTexts.of(l10n, hub).searchHint(count);

  /// What stands beside the search, off a TV, and scrolls no more than that does:
  /// chips that need little room, say. [width] is what the two share, and [order]
  /// is its place in the group.
  Widget? besideSearch(BuildContext context, double width, int order) => null;

  /// What stands between the search and the rows, and scrolls with them: the
  /// chips that narrow these. [order] is its place in the group.
  Widget? overRowsOf(BuildContext context, int order) => null;

  /// What "Add repository" does, on a page that has it.
  Future<void> addRepository(BuildContext context) async {}

  /// What the search has as the page opens.
  String get typedBefore;

  /// Looks for [typed].
  void look(String typed);

  /// The search's place in the group. What stands beside it or under it has the
  /// next ([_overOrder]), and the rows go on from there.
  int get searchOrder;

  int get _overOrder => searchOrder + 1;
  int get _rowsOrder => searchOrder + 2;

  /// The stop that takes the focus when no row is left to.
  String get handOnTo => searchStop;

  /// The page was scrolled, or is another height.
  void scrolled({required bool atTop}) {}

  /// Whether the search stands on the page now.
  bool get canSearch => !asksForSearch || _isAsked || query.text.isNotEmpty;

  /// Whether the search stands there only while it is asked for ([openSearch]).
  bool get asksForSearch => false;

  /// Whether there is anything to search now, for a key that asks for it.
  bool get hasSearch => true;

  /// Whether the search was asked for, and not closed since.
  bool _isAsked = false;

  /// Which half of what is on the screen this is.
  HubHalf get half => _half;
  HubHalf _half = HubHalf.whole;

  /// What holds the page and answers for it; null for Stremio's.
  HubPages? get pages => HubPlace.read(context)?.pages;

  /// Whether the page's rows lie in a card round all of it.
  bool get isCarded => _half != HubHalf.whole;

  /// What a row draws of its card.
  NfRowFrame get _frame => switch (_half) {
    HubHalf.whole => NfRowFrame.group,
    HubHalf.list => NfRowFrame.none,
    HubHalf.open => NfRowFrame.line,
  };

  /// Whether "All installed" goes on with the card of what stands over the list
  /// ([overRowsOf]).
  bool get goesOnOver => false;

  /// How high each [HubLineKind.own] is, at its place in a column [width] wide,
  /// and what stands there. What it says must fit into that height at any text
  /// size: the list asks for all heights at once, and builds what is seen.
  double Function(HubLine line, int index) ownHeights(
    BuildContext context,
    double width,
  ) =>
      (line, _) => throw UnimplementedError('$line');

  /// How many columns the rows stand in, where the list is [width] wide: never
  /// more than one on a TV. A [HubLineKind.own] is one of them too, and is as high
  /// as the highest beside it; [ownHeights] has the width of a column then. One that
  /// is wide ([HubLine.isWide]) has the whole width.
  ///
  /// In a page with a card round all of its rows ([isCarded]) they have lines
  /// between them there, and else each is a card of its own.
  int columnsFor(double width) => 1;

  /// What else [ownHeights] go by, beside the layout, the width, the text's size
  /// and the language: as long as this is equal, the list keeps its heights.
  Object? get ownHeightsFor => null;

  Widget ownLine(
    BuildContext context,
    HubLine line, {
    required String stop,
    required int order,
  }) => throw UnimplementedError('$line');

  /// What stands beside the search in a TV's band. [ref] is the band's own, so
  /// what it watches draws the band alone.
  List<HubTvButton> bandButtons(AppLocalizations l10n, WidgetRef ref) =>
      const [];

  late final HubController controller = ref.read(_provider.notifier);

  /// What is typed in the page's search, which starts with [typedBefore]. It is
  /// the page's own, which disposes of it.
  TextEditingController get query;
  final FocusNode _field = FocusNode(debugLabel: 'hub search');

  /// Round the whole page: whether the focus is on it.
  final FocusNode _within = FocusNode(debugLabel: 'hub page');
  HubLayout _layout = HubLayout.none;

  /// What the page's search found when [_layout] was made, by its query; null
  /// for everything.
  String? _resultOf;

  /// What the list was last built with, and the heights it had.
  ({
    HubLayout layout,
    List<PlacedRow> placed,
    HubColumns? columns,
    String? resultOf,
  })?
  _built;

  /// Which half it was then.
  HubHalf? _builtAs;

  /// What those heights were made by.
  _HubHeights? _heights;

  /// How much of the page's end the bars and the edge cover.
  double _coveredBelow = 0;

  /// The line that a finger or a pointer has last done something with, and how
  /// long it counts; without an end while that is still going on ([holdStill]).
  ({String key, DateTime? until})? _held;

  /// How often the person has done something here ([touched]).
  int _touches = 0;

  /// The row [goTo] still waits for, by its key, and since when; or those whose
  /// first one [goToFirstOf] waits for, or the caption whose first row [goUnder]
  /// does.
  ({Set<String> keys, DateTime since, _Going way})? _wanted;

  /// How long [goTo] waits. Whoever has added something and looks at the page
  /// for longer has turned to something else on it: the row just stands there.
  static const Duration _waitsFor = Duration(seconds: 30);

  @override
  final GlobalKey pageHeader = GlobalKey(debugLabel: 'hub page head');

  @override
  ModalRoute<Object?>? pageRoute;
  @override
  Object? pageRouteKey;

  HubControllerProvider get _provider => hubControllerProvider(hub);

  @override
  String get searchStop => '$group.search';

  /// The stop of the row with the key [key].
  String stopOfRow(String key) => '$group.$key.open';

  @override
  HubLayout get rowsNow => _layout;

  @override
  GlobalKey get rowList => _list;

  @override
  bool get isDrawn => identical(_built?.layout, _layout);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final before = _half;
    _half = HubPlace.maybeOf(context)?.half ?? HubHalf.whole;
    if (before == _half) return;
    halfChanged();
    _isAsked = false;
    _keepsSearch();
    relay();
  }

  /// The page is another half of what is on the screen than before.
  void halfChanged() {}

  /// A search that has something typed already stays for as long as one that was
  /// asked for: emptying it letter by letter doesn't take it from the person.
  void _keepsSearch() =>
      _isAsked = _isAsked || asksForSearch && query.text.isNotEmpty;

  /// [query] got what was typed before the system ended the app.
  void searchIsRestored() => _keepsSearch();

  /// Follows the page's rows from now on. For [State.initState], once the
  /// controller knows of the page.
  void followRows() {
    _keepsSearch();
    followLayout();
    ref.listenManual(_provider.select((state) => state.isOff), (_, isOff) {
      if (isOff) _leaveControl();
    });
    ref.listenManual(homeChoiceProvider, _homeChoice);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  /// Says that Home is filled, as the first extension fills it. The page that is
  /// on the screen says it: none under another page, also while that one comes or
  /// goes and both can be seen, and none of a tab that isn't shown.
  void _homeChoice(HomeChoiceState? from, HomeChoiceState to) {
    if (!mounted ||
        !TickerMode.getValuesNotifier(context).value.enabled ||
        !isPageOnTop(context)) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final toast = homeIsFilled(
      from,
      to,
      container: ProviderScope.containerOf(context, listen: false),
      root: Navigator.of(context, rootNavigator: true),
      l10n: l10n,
      named: HubTexts.of(l10n, hub).named,
    );
    if (toast != null) NfToasts.of(context).show(toast);
  }

  /// Takes each new layout of the page's rows to the list ([lay]), the one there
  /// is at once. The hub's are laid by [HubLayout.of]; a page with lines of its
  /// own lays them itself.
  void followLayout() => ref.listenManual(
    _provider.select(_laidBy),
    (_, next) => _layBy(next),
    fireImmediately: true,
  );

  /// Lays the page's rows anew, where what they go by isn't the hub's state.
  void relay() {
    if (_layout.lines.isNotEmpty || _built != null) {
      _layBy(_laidBy(ref.read(_provider)));
    }
  }

  /// What the rows are laid by. The half is in it for what follows the hub's state
  /// ([followLayout]): what it last heard was another half's.
  _LaidBy _laidBy(HubState state) {
    final query = queryIn(state).trim();
    return (
      rows: rowsIn(state),
      resultOf: query.isEmpty ? null : query,
      half: _half,
    );
  }

  void _layBy(_LaidBy next) => lay(
    HubLayout.of(
      next.rows,
      list: repository != null
          ? HubList.page
          : _half == HubHalf.list
          ? HubList.beside
          : next.resultOf != null || _half == HubHalf.open
          ? HubList.results
          : HubList.hub,
      before: _layout,
      goesOnOver: goesOnOver,
    ),
    resultOf: next.resultOf,
  );

  @override
  void deactivate() {
    _noteLeft();
    super.deactivate();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _field.dispose();
    _within.dispose();
    super.dispose();
  }

  /// Takes [next] to the list, which builds again only when a line comes or
  /// goes, or takes another height. [resultOf] is what it was searched for, null
  /// for everything.
  void lay(HubLayout next, {required String? resultOf}) {
    _resultOf = resultOf;
    final before = _layout;
    final built = _built;
    if (next == before) {
      // Another query that found the same is the list that stands, unless one
      // is still to be drawn in between: that begins at its top.
      if (built != null && identical(built.layout, before)) {
        _built = (
          layout: built.layout,
          placed: built.placed,
          columns: built.columns,
          resultOf: resultOf,
        );
      }
      return;
    }
    _layout = next;
    if (!mounted || built == null) return;
    if (resultOf == built.resultOf && _isAsHigh(next, built.placed)) {
      _built = (
        layout: next,
        placed: built.placed,
        columns: built.columns,
        resultOf: resultOf,
      );
      mend(before);
      return;
    }
    _handOn(before, next);
    mend(before);
    setState(() {});
  }

  /// Whether [layout] has the lines the list was built with, each as high as it
  /// was: "Update" turned into a spinner, say. Its row draws that by itself.
  bool _isAsHigh(HubLayout layout, List<PlacedRow> placed) {
    final heights = _heights;
    if (heights == null || !layout.hasSameLinesAs(_built!.layout)) return false;
    final now = heights.stepsOf(layout);
    for (var i = 0; i < now.length; i++) {
      if (now[i] != placed[i].height) return false;
    }
    return true;
  }

  // The focus.

  /// Gives the focus on, when it was on a row of [before] that is not in [now]:
  /// to the next one that stayed, else to the one before, else to [handOnTo].
  /// [left] is the row that something opened from, which has closed, and whose
  /// focus went with it.
  void _handOn(HubLayout before, HubLayout now, {String? left}) {
    if (left == null && !focusShowsIn<HubListPage>(this)) return;
    final at = left == null
        ? lineWithFocus(before)
        : before.lines.indexWhere(
            (line) => line.id == left && HubTvWalk.isStop(line),
          );
    if (at < 0) return;
    final gone = before.lines[at];
    bool isGone(HubLine line) => line.id == gone.id && HubTvWalk.isStop(line);
    if (now.lines.any(isGone)) return;
    final to = HubTvWalk.nextOf(before, at, now);
    final stop = to < 0 ? handOnTo : stopOf(now.lines[to]);
    afterFrameFocus(() {
      if (!mounted || focusStop(stop) || !onTv) return;
      // It isn't built: a search has other rows, say.
      if (lineOf(_layout, stop) case final at?) goToLine(at.index);
    });
  }

  /// The system's switch dims the control of each row, which is no stop then:
  /// one who left the page from it comes back to its row.
  void _leaveControl() {
    final route = pageRouteKey;
    if (!onTv || route == null) return;
    final left = FocusMemory.of(context).lastStop(route, tvGroup);
    final at = lineOf(_layout, left);
    if (at != null && at.part == HubPart.control) {
      leaveAt(_layout.lines[at.index].id);
    }
  }

  /// Gives the focus to the page's stop [stop]; whether it is there.
  @override
  bool focusStop(String stop) {
    final route = pageRouteKey;
    return route != null && FocusEngine.of(context).focusStop(route, stop);
  }

  /// The person does something here: no row changes its place, and none is
  /// brought to them any more.
  void touched() {
    _touches++;
    _back = null;
    waitsNoMore();
    controller.touched();
  }

  /// A Back has reached the page. From Android 13 on no key comes with it
  /// ([_onPageKey]), and the person has done something all the same.
  void _onAnyBack() {
    goesNoFurther();
    touched();
  }

  /// Whether the person does nothing here from now on: asked for now, and called
  /// later.
  bool Function() get isLeftAlone {
    final touches = _touches;
    final engine = FocusEngine.of(context), keys = engine.keyDowns;
    return () => mounted && _touches == touches && engine.keyDowns == keys;
  }

  /// Keeps the line with the key [key], which a finger or a pointer does [act]
  /// with, where it is on screen while it is in view, whatever comes or goes above
  /// it: until [act] has ended and what it did has come to the page, or the page
  /// is touched again.
  Future<void> holdStill(String key, Future<void> Function() act) async {
    _held = (key: key, until: null);
    try {
      await act();
    } finally {
      if (_held?.key == key) {
        _held = (key: key, until: clock.now().add(_waitsFor));
      }
    }
  }

  /// Whether a row goes to another place under the person's own hand: the page moves
  /// nothing for its rows then.
  bool get goByHand => false;

  /// The rows that are drawn over the others now, by their index
  /// ([SliverRowList.isRaised]); null for none ever.
  bool Function(int index)? get raised => null;

  /// The line that a pointer or a finger rests on: what comes in above it moves
  /// the rows over it, and not the one under the hand.
  String? _under;

  /// The line that [holdStill] keeps now; null for none.
  String? get _heldNow {
    final (:key, :until) = _held ?? (key: null, until: null);
    return until != null && clock.now().isAfter(until) ? null : key;
  }

  /// A finger, a pointer or a wheel is on the page.
  void _byPointer() {
    _held = null;
    _storage?.writeState(context, _keyDowns, identifier: _pointedKept);
    touched();
  }

  /// The page is covered, or in a tab that isn't shown: nothing that [goTo]
  /// waits for may open or move by itself once it is seen again.
  void waitsNoMore() => _wanted = null;

  @override
  bool get isGoing => _wanted != null || isOnTheWay;

  /// Goes to the row with the key [key] once the list has it: the shelf reads
  /// what was added a moment after the add. The row comes into sight and takes
  /// the focus, unless something opens in its place ([opensInstead]).
  ///
  /// It waits as long as the person does: a press, a key or a scroll ends that,
  /// and so does leaving the page.
  void goTo(String key) => _goSoon({key}, _Going.open);

  /// Goes to the first row that has one of [keys], as [goTo] does to a row, and
  /// opens nothing in its place.
  void goToFirstOf(Iterable<String> keys) => _goSoon(keys.toSet(), _Going.show);

  /// Goes to the first row under the caption with the id [caption], as [goTo]
  /// does to a row. The caption comes to the page's top at once; the focus, when
  /// its rows are still to come, waits on the row over it.
  void goUnder(String caption) => _goSoon({caption}, _Going.under);

  void _goSoon(Set<String> keys, _Going way) {
    _back = null;
    _wanted = (keys: keys, since: clock.now(), way: way);
    afterFrameFocus(_goToWanted, requestFrame: true);
  }

  /// Whether [goTo] has opened something for [row], and needn't show it.
  bool opensInstead(HubRow row) => false;

  void _goToWanted() {
    final wanted = _wanted, built = _built;
    if (!mounted || wanted == null || built == null) return;
    // On its way out, under another page, or long after.
    if (!(pageRoute?.isCurrent ?? false) ||
        clock.now().difference(wanted.since) > _waitsFor) {
      return waitsNoMore();
    }
    if (!identical(built.layout, _layout)) return;
    final at = _layout.lines.indexWhere(
      (line) =>
          wanted.keys.contains(line.id) &&
          (line.kind == HubLineKind.row || line.kind == HubLineKind.own),
    );
    final position = pageScrollable()?.position;
    final above = _above;
    if (at < 0 || position == null || above == null) return;
    if (wanted.way == _Going.under) {
      return _goUnder(at, built.placed, above, position);
    }
    _wanted = null;
    final line = _layout.lines[at];
    final rows = switch (line.section) {
      final section? => rowsIn(ref.read(_provider)).section(section)?.rows,
      null => null,
    };
    if (wanted.way == _Going.open &&
        rows != null &&
        line.index < rows.length &&
        rows[line.index].key == line.id &&
        opensInstead(rows[line.index])) {
      return;
    }
    // What comes into the page from outside comes to it too.
    leaveOn(stopOf(line));
    // One in the upper half of what is seen stays there. One below comes to the
    // middle, or higher where the page's end needs more: the toast that names it
    // stands at the end of a phone's screen, and is high in large text.
    final (:first, :middle, :over) = _placesOf(
      at,
      built.placed,
      above,
      position,
    );
    final to = math.min(
      first,
      math.max(position.pixels, math.max(middle, over)),
    );
    position.jumpTo(
      to.clamp(position.minScrollExtent, position.maxScrollExtent),
    );
    // A row far down the list is built by the frame that shows it.
    afterFrameFocus(() {
      if (mounted) focusStop(stopOf(line));
    }, requestFrame: true);
  }

  /// Puts the line [at], a caption, at the page's top, and the focus on the first
  /// row under it. While there is none, it is on the row before, and this comes
  /// again with each new layout.
  void _goUnder(
    int at,
    List<PlacedRow> placed,
    double above,
    ScrollPosition position,
  ) {
    final (:first, middle: _, over: _) = _placesOf(at, placed, above, position);
    position.jumpTo(
      (onTv ? first - hubTvSafeArea : first).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
    final lines = _layout.lines;
    final to = lines.indexWhere(HubTvWalk.isStop, at);
    final isThere = to >= 0;
    if (isThere) _wanted = null;
    final line = isThere
        ? lines[to]
        : lines.take(at).lastWhere(HubTvWalk.isStop, orElse: () => lines[at]);
    if (!HubTvWalk.isStop(line)) return;
    // What comes into the page from outside comes to it too.
    leaveOn(stopOf(line));
    if (!isThere && !focusShows) return;
    afterFrameFocus(() {
      if (mounted) focusStop(stopOf(line));
    }, requestFrame: true);
  }

  /// Where the page stands with the line [at] of [placed], which start [above]
  /// down the page, right under what covers its top, with it in the middle of
  /// what nothing covers, and with it as far over the page's end as the last row.
  ({double first, double middle, double over}) _placesOf(
    int at,
    List<PlacedRow> placed,
    double above,
    ScrollPosition position,
  ) {
    final cover = coverOf(context);
    var first = above - cover;
    for (var i = 0; i < at; i++) {
      first += placed[i].height;
    }
    final room = position.viewportDimension - cover - _coveredBelow;
    // Of some beside each other the last one has the height (HubColumns.steps).
    var foot = at;
    while (placed[foot].height == 0 && foot + 1 < placed.length) {
      foot++;
    }
    final height = placed[foot].height;
    return (
      first: first,
      middle: first - (room - height) / 2,
      over: first - (room - height - _underRows(context)),
    );
  }

  @override
  double? middleOf(int index) {
    final position = pageScrollable()?.position;
    final above = _above, built = _built;
    if (position == null || above == null || built == null || !isDrawn) {
      return null;
    }
    return _placesOf(
      index,
      built.placed,
      above,
      position,
    ).middle.clamp(position.minScrollExtent, position.maxScrollExtent);
  }

  // The keys.

  /// `/`, Ctrl+F and ⌘F, wherever the focus is while the page is on top: a
  /// click leaves it on nothing at all.
  bool _onKey(KeyEvent event) {
    if (!mounted || _half != HubHalf.whole || !asksToSearch(event)) {
      return false;
    }
    if (!_isShown || _built == null || !hasSearch) return false;
    if (canSearch) {
      toSearch();
    } else {
      openSearch();
    }
    return true;
  }

  /// Whether [event] is a press of `/`, but in a text, or of Ctrl+F or ⌘F.
  static bool asksToSearch(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (event.character == '/' && !_isTyping) return true;
    final keys = HardwareKeyboard.instance;
    return event.logicalKey == LogicalKeyboardKey.keyF &&
        (defaultTargetPlatform == TargetPlatform.macOS ||
                defaultTargetPlatform == TargetPlatform.iOS
            ? keys.isMetaPressed
            : keys.isControlPressed) &&
        !keys.isAltPressed &&
        !keys.isShiftPressed;
  }

  /// Whether the page is on the screen, with nothing over it.
  bool get isOnShow => _isShown;

  /// Whether something on it has the focus.
  bool get hasFocus => _within.hasFocus;

  /// Whether the page is on the screen, with nothing over it, and in the tab that
  /// shows.
  bool get _isShown =>
      mounted &&
      _isOnTop &&
      TickerMode.getValuesNotifier(context).value.enabled;

  /// Whether nothing stands over the page: nothing in its own place, and no sheet
  /// and no question over the whole app.
  bool get _isOnTop {
    final own = pageRoute;
    if (own == null || !own.isCurrent) return false;
    // Settings' body has a navigator of its own, inside the app's.
    for (var at = own.navigator; at != null;) {
      if (!(ModalRoute.isCurrentOf(at.context) ?? true)) return false;
      at = at.context.findAncestorStateOfType<NavigatorState>();
    }
    return true;
  }

  static bool get _isTyping {
    final focused = FocusManager.instance.primaryFocus?.context;
    return focused != null &&
        focused.mounted &&
        focused.findAncestorStateOfType<EditableTextState>() != null;
  }

  /// Takes the focus off the search as something opens over the page, for whoever
  /// uses it by touch. Android closes the keyboard and leaves the field its
  /// focus: it would come back to it with the page, and open the keyboard.
  void letGoOfSearch() {
    if (focusShows || !_field.hasFocus) return;
    _field.unfocus();
    // At once: what opens notes who has the focus, to give it back as it closes.
    FocusManager.instance.applyFocusChangesIfNeeded();
  }

  void toSearch() {
    if (!_field.canRequestFocus || _field.context == null) return;
    _field.requestFocus();
    query.selection = TextSelection(
      baseOffset: 0,
      extentOffset: query.text.length,
    );
  }

  /// Puts the search on the page, which has it only while it is asked for, and
  /// the focus in it.
  void openSearch() {
    if (!asksForSearch || !hasSearch) return toSearch();
    touched();
    if (!_isAsked) setState(() => _isAsked = true);
    // It comes to the page's top, and stays there.
    final position = pageScrollable()?.position;
    afterFrameFocus(() {
      if (mounted) toSearch();
    }, requestFrame: true);
    if (position != null && position.pixels > 0) {
      position.jumpTo(position.minScrollExtent);
    }
  }

  /// Opens the search, or closes the one that is open.
  void toggleSearch() =>
      asksForSearch && canSearch ? closeSearch() : openSearch();

  /// Takes the search off the page again, empty. The focus goes from it to the
  /// first row.
  void closeSearch() {
    final had = _field.hasFocus;
    if (query.text.isNotEmpty) clearSearch();
    if (!asksForSearch) return;
    if (_half == HubHalf.open && pages != null && repository == null) {
      return pages!.endSearch(returns: had);
    }
    if (_isAsked) setState(() => _isAsked = false);
    if (had) _leaveField();
  }

  void _leaveField() {
    final first = entryStop;
    if (first == null || !focusStop(first)) _field.unfocus();
  }

  /// Any key is the person at work. Esc empties the search, then leaves the
  /// field; a remote's Back empties it, and is Settings' after that. From Android
  /// 13 on a Back never comes as a key: [_BackEmpties] takes it.
  KeyEventResult _onPageKey(FocusNode _, KeyEvent event) {
    if (event is KeyDownEvent) touched();
    if (walk(event) == KeyEventResult.handled) return KeyEventResult.handled;
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final isEscape = event.logicalKey == LogicalKeyboardKey.escape;
    if (!isEscape && event.logicalKey != LogicalKeyboardKey.goBack) {
      return KeyEventResult.ignored;
    }
    if (query.text.isNotEmpty) {
      clearSearch();
      return KeyEventResult.handled;
    }
    if (asksForSearch && canSearch) {
      closeSearch();
      return KeyEventResult.handled;
    }
    if (!isEscape || !_field.hasFocus) return KeyEventResult.ignored;
    _leaveField();
    return KeyEventResult.handled;
  }

  /// The stop that a TV's focus comes to first: the first row's; null without
  /// one, for the first stop of the page.
  @override
  String? get entryStop =>
      switch (_layout.lines.where(HubTvWalk.isStop).firstOrNull) {
        final line? => stopOf(line),
        null => null,
      };

  // The search.

  void clearSearch() {
    query.clear();
    look('');
  }

  /// Takes back whatever leaves no row: the search, and what else a page narrows
  /// its rows by.
  void clearAll() => clearSearch();

  // The scroll.

  bool _onScroll(Notification notification) {
    final metrics = switch (notification) {
      ScrollMetricsNotification(:final metrics, depth: 0) => metrics,
      ScrollNotification(:final metrics, depth: 0) => metrics,
      _ => null,
    };
    if (metrics == null || metrics.axis != Axis.vertical) return false;
    if (notification is ScrollEndNotification) _noteRest();
    scrolled(atTop: metrics.pixels < metrics.minScrollExtent + 1);
    return false;
  }

  /// How far down the page its rows start, as it was last laid out; null before
  /// that.
  double? get _above {
    final list = _list.currentContext?.findRenderObject();
    return list is RenderSliver && list.geometry != null
        ? list.constraints.precedingScrollExtent
        : null;
  }

  final GlobalKey _list = GlobalKey(debugLabel: 'hub list');

  /// Where this page has to stand once its rows are there; null for where it is.
  _Rest? _back;

  String get _restKept => '$group.rest';

  /// Notes where the page stands, where Settings keeps what it is scrolled to. A
  /// tablet that turns has another page, whose offset tells nothing when it has
  /// another number of columns.
  void _noteRest() {
    if (onTv || !mounted) return;
    PageStorage.maybeOf(context)
        ?.writeState(context, _restNow, identifier: _restKept);
  }

  /// Where Settings keeps what the pages are scrolled to, as this one was built.
  PageStorageBucket? _storage;

  String get _leftKept => '$group.left';

  /// How many keys had been pressed as a pointer last did something on the page.
  String get _pointedKept => '$group.pointed';

  int get _keyDowns => FocusEngine.of(context).keyDowns;

  /// Notes the row with the focus as the page goes, for one that takes its place:
  /// a window that grows has another page for the same rows. Without a key since a
  /// finger or a wheel was on the page it isn't what the person looks at.
  void _noteLeft() {
    if (onTv || !focusShows || !_within.hasFocus) return;
    final stop = stopIdOf(FocusManager.instance.primaryFocus);
    final keys = _keyDowns;
    if (stop == null ||
        lineOf(_layout, stop) == null ||
        _storage?.readState(context, identifier: _pointedKept) == keys) {
      return;
    }
    final _Left left = (stop: stop, keys: keys);
    _storage?.writeState(context, left, identifier: _leftKept);
  }

  /// The stop that had the focus in the page whose place this one has taken; null
  /// for none. It has taken it when no key came between them, which opens a page,
  /// and nothing else has the focus.
  String? _takeLeft() {
    final left = _storage?.readState(context, identifier: _leftKept) as _Left?;
    if (left == null) return null;
    _storage?.writeState(context, null, identifier: _leftKept);
    return focusShows &&
            left.keys == _keyDowns &&
            stopIdOf(FocusManager.instance.primaryFocus) == null
        ? left.stop
        : null;
  }

  /// Null at the page's very top, where it stays in any width and with any rows,
  /// and while something over the rows shows: that is what stays then.
  _Rest? get _restNow {
    final position = pageScrollable()?.position;
    final above = _above, built = _built;
    if (position == null || above == null || built == null || !isDrawn) {
      return null;
    }
    if (position.pixels < position.minScrollExtent + 1) return null;
    final line = position.pixels + coverOf(context) - above;
    if (line < 0) return null;
    return _restAt(built.placed, built.columns, line);
  }

  /// The line that lies [at] far down the list, which stands as [placed] and
  /// [columns] say; of some beside each other the first.
  static _Rest? _restAt(
    List<PlacedRow> placed,
    HubColumns? columns,
    double at,
  ) {
    var top = 0.0;
    for (final (index, row) in placed.indexed) {
      final height = columns?.places[index].height ?? row.height;
      // Less than a pixel of a line is none of it.
      if (top + height > at + 1) {
        return (line: row.id, past: (at - top) / height);
      }
      top += row.height;
    }
    return null;
  }

  /// The list has been drawn anew. It goes to the line that the page before it
  /// stood at ([_back]), wherever that lies here: with another number of columns,
  /// in a width that gives a long name a second line, or under a higher top. That
  /// page may also have been gliding still, and nobody has kept its offset then.
  void _drawn(Duration _) {
    if (!mounted) return;
    final left = _takeLeft();
    // The kit's recovery gives the lost focus to a row that is built where the
    // page stands now, and shows that one: before the page goes to its place.
    if (left != null) FocusManager.instance.applyFocusChangesIfNeeded();
    if (_back case final back?) {
      final built = _built;
      final at = built?.placed.indexWhere((row) => row.id == back.line) ?? -1;
      if (at < 0 && isReading) return;
      _back = null;
      final position = pageScrollable()?.position;
      final above = _above;
      if (at >= 0 && position != null && above != null) {
        final height =
            built!.columns?.places[at].height ?? built.placed[at].height;
        final to = built.placed
            .take(at)
            .fold(
              above - coverOf(context) + back.past * height,
              (sum, row) => sum + row.height,
            )
            .clamp(position.minScrollExtent, position.maxScrollExtent);
        if ((position.pixels - to).abs() > 1) position.jumpTo(to);
      }
    }
    if (left != null) _goBackTo(left);
    _noteRest();
  }

  /// Gives the focus back to the row with the stop [stop], where the page stands,
  /// or with that row in the middle when not all of it shows there.
  void _goBackTo(String stop) {
    final position = pageScrollable()?.position;
    final above = _above, built = _built;
    final at = built == null ? null : lineOf(built.layout, stop)?.index;
    if (position == null || above == null || at == null) return;
    final (:first, :middle, over: _) = _placesOf(
      at,
      built!.placed,
      above,
      position,
    );
    final room = position.viewportDimension - coverOf(context) - _coveredBelow;
    final height = built.columns?.places[at].height ?? built.placed[at].height;
    if (first < position.pixels || first + height > position.pixels + room) {
      position.jumpTo(
        middle.clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    }
    final stands = position.pixels;
    // A row far down the list is built by the frame that shows it. The one that
    // the recovery took is out of reach by then, and it has shown another.
    afterFrameFocus(() {
      if (!mounted || !focusStop(stop)) return;
      final position = pageScrollable()?.position;
      if (position != null && position.pixels != stands) {
        position.jumpTo(stands);
      }
    }, requestFrame: true);
  }

  /// Keeps what the person looks at where it is, in the frame being built, as
  /// the rows go from the ones it was last built with to [placed]: to others, or
  /// to the same ones in another width or number of columns.
  ///
  /// Another query's results are another list: they start right under the search,
  /// or where the page stands when that is further up.
  void _keep(List<PlacedRow> placed, HubColumns? columns, double covered) {
    final built = _built;
    _storage = PageStorage.maybeOf(context);
    _built = (
      layout: _layout,
      placed: placed,
      columns: columns,
      resultOf: _resultOf,
    );
    mendOnce(isReading: isReading);
    if (_wanted != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _goToWanted());
    }
    final builtAs = _builtAs;
    _builtAs = _half;
    if (!onTv) {
      if ((built == null || builtAs != _half) && _wanted == null) {
        _back = PageStorage.maybeOf(
          context,
        )?.readState(context, identifier: _restKept) as _Rest?;
      }
      WidgetsBinding.instance.addPostFrameCallback(_drawn);
    }
    if (built == null || goByHand) return;
    if (identical(built.layout, _layout) && listEquals(built.placed, placed)) {
      return;
    }
    // The list goes from one frame into another in this very build, and stands
    // nowhere yet.
    if (builtAs != _half) return;
    final above = _above;
    if (above == null) return;
    if (built.resultOf != _resultOf) {
      if (pageScrollable() case final scrollable?) {
        final position = scrollable.position;
        final to = math.min(position.pixels, above - covered);
        movePage(
          scrollable,
          _withFocus(to, built.layout, placed, above, position) -
              position.pixels,
        );
      }
      return;
    }
    final at = focusShowsIn<HubListPage>(this)
        ? lineWithFocus(built.layout)
        : -1;
    var kept = at < 0 ? _heldNow ?? _under : built.layout.lines[at].id;
    if (kept != null &&
        !rowShows(built.placed, kept, above: above, covered: covered)) {
      kept = null;
    }
    // A page that stands at its very top shows what comes in there.
    if (kept == null) {
      final position = pageScrollable()?.position;
      if (position == null || position.pixels <= position.minScrollExtent) {
        return;
      }
      // Of two beside each other the first stays: only the second takes room.
      final line = position.pixels + covered - above;
      if (built.columns != null && line >= 0) {
        kept = _restAt(built.placed, built.columns, line)?.line;
      }
    }
    keepRows(
      before: built.placed,
      after: placed,
      aboveBefore: above,
      above: above,
      covered: covered,
      kept: kept,
      end: _endOf(placed, above),
    );
  }

  /// How far the page can be scrolled with the rows [placed], which start [above]
  /// down it; [listSlivers] has what stands under them.
  double? _endOf(List<PlacedRow> placed, double above) {
    final view = pageScrollable()?.position.viewportDimension;
    return view == null
        ? null
        : placed.fold(above, (sum, row) => sum + row.height) +
              _coveredBelow +
              _underRows(context) -
              view;
  }

  /// The gap between the last row and what the page's end covers.
  double _underRows(BuildContext context) => isCarded
      ? context.nf.sizes.hairline + context.nf.sizes.groupPadding
      : context.nf.spacing.s24 + endRoom;

  /// What the page leaves free under its last row beyond that.
  double get endRoom => 0;

  /// Where the page stands for another query's rows, which are [placed]: at [to],
  /// but on a TV where the row that had the focus in [before] shows, when it is
  /// still there. Back out of a search leaves the person on it, and the page
  /// builds no row that lies elsewhere.
  double _withFocus(
    double to,
    HubLayout before,
    List<PlacedRow> placed,
    double above,
    ScrollPosition position,
  ) {
    final had = onTv && focusShowsIn<HubListPage>(this)
        ? lineWithFocus(before)
        : -1;
    if (had < 0) return to;
    final id = before.lines[had].id;
    final at = _layout.lines.indexWhere(
      (line) => line.id == id && HubTvWalk.isStop(line),
    );
    if (at < 0) return to;
    final (:first, :middle, over: _) = _placesOf(at, placed, above, position);
    final room = position.viewportDimension - _coveredBelow;
    final shows = first >= to && first + placed[at].height <= to + room;
    if (shows) return to;
    // Not past the page's end, which its scroll doesn't know yet.
    final end = placed.fold(above, (sum, row) => sum + row.height) - room;
    return math.max(0, math.min(middle, end));
  }

  /// The page: [builder]'s, which gets its width, with the keys and the Back that
  /// every such page has.
  Widget pageWith(
    Widget Function(BuildContext context, double width) builder,
  ) => RouteNote(
    onRoute: (route, routeKey) {
      pageRoute = route;
      pageRouteKey = routeKey;
    },
    child: Focus(
      focusNode: _within,
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onPageKey,
      child: Listener(
        onPointerDown: (_) {
          goesNoFurther();
          _byPointer();
        },
        // A wheel, and two fingers on a trackpad.
        onPointerSignal: (_) => _byPointer(),
        onPointerPanZoomStart: (_) => _byPointer(),
        child: _BackEmpties(
          query: query,
          within: _within,
          backStop: '$group.back',
          isShown: () => _isShown,
          isOpen: asksForSearch && _isAsked,
          onBack: asksForSearch ? closeSearch : clearSearch,
          onAnyBack: _onAnyBack,
          child: tvPage(
            first: entryStop,
            page: LayoutBuilder(
              builder: (context, constraints) =>
                  builder(context, constraints.maxWidth),
            ),
          ),
        ),
      ),
    ),
  );

  /// Where the column of a page of [width] lies: from gutter to gutter. How wide a
  /// page may be is Settings' (`SettingsPageSpec.wide`), whose title stands over
  /// the same edge.
  static HubColumn columnOf(BuildContext context, double width) {
    final sides = ShellInsets.sidesOf(context);
    final gutter = context.nf.spacing.gutter;
    return (
      width: width - sides.start - sides.end - 2 * gutter,
      insets: EdgeInsetsDirectional.only(
        start: sides.start + gutter,
        end: sides.end + gutter,
      ),
      // The view's padding, not the media's (1E Ruling 31).
      bottom: math.max(
        context.nf.device == DeviceClass.tv
            ? hubTvSafeArea
            : ShellInsets.of(context).bottom,
        MediaQuery.viewPaddingOf(context).bottom,
      ),
    );
  }

  /// Where the column of this page lies: that of a page by itself ([columnOf]), or
  /// all of the card of one that stands beside another.
  HubColumn columnIn(BuildContext context, double width) {
    if (!isCarded) return columnOf(context, width);
    final rim = context.nf.sizes.hairline + context.nf.sizes.groupPadding;
    return (
      width: width - 2 * rim,
      insets: EdgeInsetsDirectional.symmetric(horizontal: rim),
      bottom: 0,
    );
  }

  /// The search, the rows or [instead] of them, and the page's end.
  List<Widget> listSlivers(
    BuildContext context,
    HubColumn column, {
    required bool foundNothing,
  }) {
    _coveredBelow = column.bottom;
    final field = _SearchField(
      // The field scrolls too. Without a key of its own it keeps its place as the
      // list's, and the list comes back at its top.
      key: PageStorageKey<String>('$group.search'),
      hint: searchHint,
      count: searchableNow,
      controller: query,
      focusNode: _field,
      stopId: searchStop,
      order: onTv ? 0 : searchOrder,
      onChanged: look,
    );
    return [
      if (canSearch && onTv)
        SliverPadding(
          key: const ValueKey<String>('band'),
          padding: column.insets.add(
            EdgeInsets.only(bottom: _SearchField.gapOf(context.nf)),
          ),
          sliver: SliverToBoxAdapter(
            child: Consumer(
              builder: (context, ref, field) => HubTvBand(
                id: bandId,
                order: searchOrder,
                width: column.width,
                field: field!,
                fieldStop: searchStop,
                buttons: bandButtons(AppLocalizations.of(context)!, ref),
              ),
              child: field,
            ),
          ),
        )
      else if (canSearch)
        PinnedHeaderSliver(
          key: const ValueKey<String>('search'),
          child: ColoredBox(
            color: isCarded
                ? context.nf.colors.surface1
                : context.nf.colors.base,
            child: Padding(
              padding: column.insets.add(
                EdgeInsets.fromLTRB(
                  _fieldInset,
                  _fieldInset,
                  _fieldInset,
                  _SearchField.gapOf(context.nf) - _fieldInset,
                ),
              ),
              child: switch (besideSearch(context, column.width, _overOrder)) {
                final beside? => Row(
                  spacing: context.nf.spacing.s12,
                  children: [
                    Expanded(child: field),
                    beside,
                  ],
                ),
                null => field,
              },
            ),
          ),
        ),
      if (overRowsOf(context, _overOrder) case final over?)
        SliverPadding(
          key: const ValueKey<String>('over'),
          padding: column.insets.add(
            EdgeInsets.only(
              // In a card a line ends it.
              bottom: isCarded || goesOnOver && !foundNothing
                  ? 0
                  : _SearchField.gapOf(context.nf),
            ),
          ),
          sliver: SliverToBoxAdapter(child: over),
        ),
      if (foundNothing)
        SliverPadding(
          key: const ValueKey<String>('no-match'),
          padding: column.insets,
          sliver: SliverToBoxAdapter(
            child: _NoMatch(
              says: noMatch,
              query: queryNow,
              group: group,
              order: _rowsOrder,
              onClear: () {
                clearAll();
                // The button goes with what it cleared.
                if (!focusShows) return;
                if (canSearch) return toSearch();
                afterFrameFocus(() {
                  if (mounted) _leaveField();
                }, requestFrame: true);
              },
            ),
          ),
        )
      else
        SliverPadding(
          key: const ValueKey<String>('list'),
          padding: column.insets,
          sliver: _rows(
            context,
            AppLocalizations.of(context)!,
            column.width,
            coverOf(context),
          ),
        ),
      SliverPadding(
        key: const ValueKey<String>('end'),
        padding: EdgeInsets.only(bottom: column.bottom + _underRows(context)),
      ),
    ];
  }

  /// The first of the page's slivers where nothing else is always there to find
  /// its scrollable by ([pageHeader]).
  Widget get pageStart => SliverToBoxAdapter(
    key: const ValueKey<String>('start'),
    child: SizedBox.shrink(key: pageHeader),
  );

  /// How far the search lies inside the rows at its sides, and under the card's
  /// top.
  double get _fieldInset => isCarded ? 4 : 0;

  /// How much of the page's top the search covers: nothing on a TV, where it
  /// goes with the rows.
  double coverOf(BuildContext context) =>
      canSearch && !onTv ? _SearchField.heightOf(context) : 0;

  /// The page's scrollable with [slivers], which can be pulled for [onPull].
  Widget scrollWith(
    List<Widget> slivers, {
    VoidCallback? onPull,
    String? pullLabel,
  }) {
    final view = NotificationListener<Notification>(
      onNotification: _onScroll,
      child: CustomScrollView(
        key: PageStorageKey<String>(group),
        restorationId: group,
        // So a page of three rows can be pulled too.
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: slivers,
      ),
    );
    // A TV has nothing to pull with. There the switch, which takes the pull away,
    // would have the whole list built anew, and lose the person's place in it.
    if (onPull == null || onTv) return view;
    return NfPullToRefresh(
      // The page's own line shows how it goes: the pull is over at once.
      onRefresh: () async => onPull(),
      semanticLabel: pullLabel!,
      child: view,
    );
  }

  HubShape _shapeOf(String key) => _layout.shapeOf(key);

  /// Opens the page with the token [token], in this one's place or beside it.
  void openPage(String token) => switch (pages) {
    final pages? => pages.open(token),
    null => SettingsBodyPlace.of(context).open(token),
  };

  /// Opens all that is installed, from its row.
  void openInstalled() {
    if (isOnTheWay) return;
    controller.touched();
    openPage(HubLayout.installedLine);
  }

  /// How high all the lines are in a column [width] wide.
  double linesHeight(BuildContext context, double width) => _measure(
    context,
    AppLocalizations.of(context)!,
    width,
  ).placed.fold(0, (sum, one) => sum + one.height);

  /// Opens something from the row with the key [key], and puts the focus on the
  /// next one if that row has gone by the time it closes: also after a click that
  /// closes it, when the row had the focus, as the overlay gives it back to a row
  /// that is there.
  Future<void> openFrom(String key, Future<void> Function() open) async {
    letGoOfSearch();
    final before = _layout;
    final at = lineWithFocus(before);
    final had = at >= 0 && before.lines[at].id == key;
    await open();
    if (mounted && (had || focusShows)) _handOn(before, _layout, left: key);
  }

  /// What a press on a row does: nothing while another is on its way to the
  /// focus ([isOnTheWay]).
  late final HubRowActions _actions = (
    onOpen: (context, row) {
      if (isOnTheWay) return;
      unawaited(openFrom(row.key, () => HubOpens(context, ref, hub).open(row)));
    },
    onOptions: (context, row, at) {
      if (isOnTheWay) return;
      unawaited(
        openFrom(
          row.key,
          () => HubOpens(context, ref, hub).options(row, at: at),
        ),
      );
    },
    onControl: (row) {
      if (!isOnTheWay) HubOpens(context, ref, hub).control(row);
    },
    onSwitch: (row, isOn) {
      if (isOnTheWay) return;
      unawaited(ExtensionActs(context, ref, hub).setEnabled(row.item.id, isOn));
    },
  );

  /// The list as it was last measured.
  _Measured? _measured;

  /// The heights and the places of the lines in a column [width] wide. The page is
  /// built in each frame in which its size changes, as a keyboard comes up or a
  /// window is dragged, and a list of 2,000 is measured once for all of them.
  _Measured _measure(
    BuildContext context,
    AppLocalizations l10n,
    double width,
  ) {
    final by = (
      context,
      width,
      MediaQuery.textScalerOf(context),
      // What else a text's height goes by (`nfTextHeightOf`).
      MediaQuery.boldTextOf(context),
      MediaQuery.maybeLineHeightScaleFactorOverrideOf(context),
      MediaQuery.maybeLetterSpacingOverrideOf(context),
      MediaQuery.maybeWordSpacingOverrideOf(context),
      FormFactor.of(context).window,
      context.nf,
      l10n.localeName,
      hub,
      _frame,
      onTv ? 1 : columnsFor(width),
      ownHeightsFor,
    );
    final layout = _layout;
    final last = _measured;
    final isSame = last != null && last.by == by;
    if (isSame && identical(last.layout, layout)) return last;
    final heights = isSame
        ? _heights!
        : _heights = _HubHeights(
            context,
            HubTexts.of(l10n, hub),
            width,
            frame: _frame,
            columns: onTv ? 1 : columnsFor(width),
            isCarded: isCarded,
            ownIn: (width) => ownHeights(context, width),
          );
    return _measured = _Measured(by, layout, heights);
  }

  Widget _rows(
    BuildContext context,
    AppLocalizations l10n,
    double width,
    double covered,
  ) {
    final layout = _layout;
    final measured = _measure(context, l10n, width);
    _keep(measured.placed, measured.columns, covered);
    int? indexOf(Key key) => measured.places[(key as ValueKey<String>).value];
    final columns = measured.columns;
    final areApart = columns != null && !isCarded;
    Widget build(BuildContext context, int index) {
      final line = areApart ? layout.lines[index].apart : layout.lines[index];
      final row = _line(
        context,
        l10n,
        line,
        index,
        frame: columns == null || areApart ? _frame : NfRowFrame.none,
      );
      return KeyedSubtree(
        key: ValueKey<String>(line.id),
        child: onTv
            ? row
            : _Under(
                onRest: (rests) => _rests(line.id, rests),
                child: columns == null
                    ? row
                    : areApart
                    ? _Apart(line, child: row)
                    : _InColumn(columns.places[index], child: row),
              ),
      );
    }

    if (columns == null) {
      return SliverRowList(
        key: _list,
        heights: measured.heights,
        isRaised: raised,
        findChildIndexCallback: indexOf,
        itemBuilder: build,
      );
    }
    return FocusGroup(
      id: '$group.rows',
      kind: FocusGroupKind.columns,
      order: _rowsOrder,
      child: SliverGrid(
        key: _list,
        gridDelegate: HubColumnsDelegate(columns, gap: context.nf.spacing.s16),
        delegate: SliverChildBuilderDelegate(
          build,
          childCount: layout.lines.length,
          findChildIndexCallback: indexOf,
          addAutomaticKeepAlives: false,
        ),
      ),
    );
  }

  void _rests(String id, bool rests) {
    if (rests) {
      _under = id;
    } else if (_under == id) {
      _under = null;
    }
  }

  Widget _line(
    BuildContext context,
    AppLocalizations l10n,
    HubLine line,
    int index, {
    required NfRowFrame frame,
  }) {
    final order = _rowsOrder + index;
    final stop = stopOf(line);
    return switch (line.kind) {
      HubLineKind.caption => Align(
        alignment: AlignmentDirectional.bottomStart,
        child: _Caption(hub: hub, section: line.section!, rowsIn: rowsIn),
      ),
      HubLineKind.row => HubRowView(
        hub: hub,
        section: line.section!,
        index: line.index,
        rowKey: line.id,
        shapeOf: _shapeOf,
        place: line.place,
        stopId: stop,
        order: order,
        actions: _actions,
        rowsIn: rowsIn,
        repository: repository,
        frame: frame,
      ),
      HubLineKind.still => _StillRow(
        place: line.place,
        shape: line.shape,
        frame: frame,
      ),
      HubLineKind.installed => HubInstalledRow(
        hub: hub,
        stopId: stop,
        order: order,
        onTap: openInstalled,
        place: line.place,
      ),
      HubLineKind.nothing => Align(
        alignment: AlignmentDirectional.topStart,
        child: NfInfoNote(HubTexts.of(l10n, hub).nothingInstalled),
      ),
      HubLineKind.own => ownLine(context, line, stop: stop, order: order),
    };
  }
}

/// A row in one of its list's columns: at the top of its place, over the line to
/// the next one, which stands as high as beside it.
class _InColumn extends StatelessWidget {
  const _InColumn(this.place, {required this.child});

  final HubPlaceInColumns place;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (place.column == null) return child;
    final tokens = context.nf;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        child,
        const Spacer(),
        if (!place.isLast)
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: tokens.sizes.rowDividerInset,
            ),
            child: SizedBox(
              height: tokens.sizes.hairline,
              child: ColoredBox(color: tokens.colors.rowDivider),
            ),
          ),
      ],
    );
  }
}

/// A card of its own in one of its list's columns, as high as it is by itself, at
/// the top of its place.
class _Apart extends StatelessWidget {
  const _Apart(this.line, {required this.child});

  final HubLine line;
  final Widget child;

  /// How far a card is from the one under it: as far as from the one beside it.
  static double gapOf(NfTokens tokens, HubLine line) =>
      HubColumns.isOneOfMany(line) ? tokens.spacing.s16 : 0;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: gapOf(context.nf, line)),
    // A row that stands still has no height of its own.
    child: line.kind == HubLineKind.still
        ? child
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [child],
          ),
  );
}

/// The lines of [layout], measured for [by].
final class _Measured {
  _Measured(this.by, this.layout, _HubHeights measure)
    : columns = measure.columnsOf(layout),
      heights = measure.of(layout) {
    final steps = columns?.steps ?? heights;
    placed = [
      for (final (at, line) in layout.lines.indexed)
        (id: line.id, height: steps[at]),
    ];
  }

  final Object by;
  final HubLayout layout;

  /// The places of the lines in more than one column; null in one.
  final HubColumns? columns;
  final List<double> heights;

  /// How far each line takes the list on.
  late final List<PlacedRow> placed;

  /// The place of each line, by its id.
  late final Map<String, int> places = {
    for (final (at, line) in layout.lines.indexed) line.id: at,
  };
}

/// How high each line of a hub's list is.
final class _HubHeights {
  _HubHeights(
    this._context,
    this._texts,
    this._all, {
    required NfRowFrame frame,
    required this.columns,
    required bool isCarded,
    required this._ownIn,
  }) : areApart = columns > 1 && !isCarded,
       frame = columns == 1 || !isCarded ? frame : NfRowFrame.none,
       _tokens = _context.nf,
       _scaler = MediaQuery.textScalerOf(_context),
       _window = FormFactor.of(_context).window;

  final BuildContext _context;
  final HubTexts _texts;

  /// The width of the whole list.
  final double _all;
  final int columns;

  /// Whether each row is a card of its own ([HubListPage.columnsFor]).
  final bool areApart;

  final NfRowFrame frame;

  /// The heights of the page's own lines, at their places in a width.
  final double Function(HubLine line, int index) Function(double width) _ownIn;
  late final _ownInColumn = _ownIn(
    HubColumnsDelegate.widthOf(_all, columns, _tokens.spacing.s16),
  );
  late final _ownInAll = columns == 1 ? _ownInColumn : _ownIn(_all);
  final NfTokens _tokens;
  final TextScaler _scaler;
  final WindowClass _window;

  /// A thousand rows have a handful of shapes.
  final Map<(HubShape, NfRowPlace), double> _known = {};

  List<double> of(HubLayout layout) => [
    for (final (at, line) in layout.lines.indexed)
      areApart
          ? _of(line.apart, at) + _Apart.gapOf(_tokens, line)
          : _of(line, at),
  ];

  double _of(HubLine line, int at) => switch (line.kind) {
    HubLineKind.caption => (at == 0 ? 0 : _tokens.sizes.groupsApart) + _caption,
    HubLineKind.nothing => _note,
    HubLineKind.row ||
    HubLineKind.still ||
    HubLineKind.installed => _row(line.shape, line.place),
    HubLineKind.own =>
      HubColumns.isOneOfMany(line)
          ? _ownInColumn(line, at)
          : _ownInAll(line, at),
  };

  late final double _caption =
      scaledLineHeight(
        _scaler,
        _tokens.device == DeviceClass.tv
            ? _tokens.typography.label.copyWith(height: 28 / 22)
            : _tokens.typography.label,
      ) +
      _tokens.sizes.rowCaptionPadding.vertical;

  late final double _note = NfInfoNote(_texts.nothingInstalled)
      .heightIn(_context, _all);

  /// Where the lines of [layout] lie in more than one column; null in one.
  HubColumns? columnsOf(HubLayout layout) => columns == 1
      ? null
      : HubColumns.of(
          layout.lines,
          of(layout),
          columns: columns,
          divider: areApart ? 0 : _tokens.sizes.hairline,
        );

  /// How far each line takes the list on ([_Measured.placed]).
  List<double> stepsOf(HubLayout layout) =>
      columnsOf(layout)?.steps ?? of(layout);

  double _row(HubShape shape, NfRowPlace place) => _known[(shape, place)] ??=
      shape.extentIn(_tokens, _scaler, _window, place, frame: frame) +
      _tokens.sizes.rowsApart;
}

/// Takes a Back while the search holds something: it empties it.
///
/// Settings guards the same route while the focus shows on the page, and a route
/// asks all of its guards: a Back that comes from Android and not as a key would
/// empty the search and leave the page at once. So such a Back is taken before
/// the route hears of it, where the app's router hands it out. The guard here
/// tells Android that the app wants the Back, and takes it where there is no
/// router.
///
/// With the focus in the list of the sections, beside the page, the person is on
/// the way out: that Back takes nothing off the page, and is Settings'.
class _BackEmpties extends StatefulWidget {
  const _BackEmpties({
    required this.query,
    required this.within,
    required this.backStop,
    required this.isShown,
    required this.isOpen,
    required this.onBack,
    required this.onAnyBack,
    required this.child,
  });

  final TextEditingController query;

  /// The node round the page.
  final FocusNode within;

  /// The stop of the page's own Back, which stands over it.
  final String backStop;

  /// Whether the page is on the screen, with nothing over it that closes first.
  final bool Function() isShown;

  /// Whether the search is open and closes at a Back, also while it is empty.
  final bool isOpen;
  final VoidCallback onBack;

  /// Hears of each Back that comes to the page's route, whoever takes it.
  final VoidCallback onAnyBack;
  final Widget child;

  @override
  State<_BackEmpties> createState() => _BackEmptiesState();
}

/// It holds its route by itself and not with a `PopScope`, which is told in the
/// next frame: a Back may come in the one that moved the focus.
class _BackEmptiesState extends State<_BackEmpties>
    implements PopEntry<Object?> {
  BackButtonDispatcher? _router;

  /// Ours, while there is something to empty.
  ChildBackButtonDispatcher? _ours;

  ModalRoute<Object?>? _route;

  /// Whether a Back goes by, to whatever is above.
  final ValueNotifier<bool> _passes = ValueNotifier(true);

  @override
  ValueListenable<bool> get canPopNotifier => _passes;

  @override
  void initState() {
    super.initState();
    widget.query.addListener(_follow);
    FocusManager.instance
      ..addListener(_follow)
      ..addHighlightModeListener(_followHighlight);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != _route) {
      _route?.unregisterPopEntry(this);
      _route = route?..registerPopEntry(this);
    }
    final router = Router.maybeOf(context)?.backButtonDispatcher;
    if (!identical(router, _router)) {
      _leave();
      _router = router;
    }
    _follow();
  }

  @override
  void didUpdateWidget(_BackEmpties oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isOpen != widget.isOpen) _follow();
    if (identical(oldWidget.query, widget.query)) return;
    oldWidget.query.removeListener(_follow);
    widget.query.addListener(_follow);
    _follow();
  }

  @override
  void dispose() {
    FocusManager.instance
      ..removeListener(_follow)
      ..removeHighlightModeListener(_followHighlight);
    widget.query.removeListener(_follow);
    _leave();
    _route?.unregisterPopEntry(this);
    _passes.dispose();
    super.dispose();
  }

  void _followHighlight(FocusHighlightMode _) => _follow();

  void _follow() {
    _passes.value = !_takes;
    if (!_isUp) return _leave();
    if (_ours != null) return;
    _ours = _router?.createChildBackButtonDispatcher()
      ?..addCallback(_onBack)
      ..takePriority();
  }

  void _leave() {
    _ours?.removeCallback(_onBack);
    _ours = null;
  }

  /// Whether the search holds something, or closes empty.
  bool get _isUp => widget.isOpen || widget.query.text.isNotEmpty;

  /// Whether a Back empties the search as things are now.
  bool get _takes => _isUp && !_isBeside;

  /// Whether the person is beside the page: on the list of the sections, say.
  /// With the focus on nothing they aren't: Enter takes it off the field.
  bool get _isBeside {
    if (!focusShows || widget.within.hasFocus) return false;
    final stop = stopIdOf(FocusManager.instance.primaryFocus);
    return stop != null && stop != widget.backStop;
  }

  Future<bool> _onBack() {
    final takes = widget.isShown() && _takes;
    if (takes) {
      widget.onAnyBack();
      widget.onBack();
    }
    return SynchronousFuture<bool>(takes);
  }

  @override
  void onPopInvoked(bool didPop) {}

  @override
  void onPopInvokedWithResult(bool didPop, Object? _) {
    widget.onAnyBack();
    // Settings' own guard may be the one that held it.
    if (!didPop && _takes) widget.onBack();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// What a page says when the shelf can't be read at all, with "Retry" as its one
/// stop in [group].
class HubGroupFailed extends StatelessWidget {
  const HubGroupFailed({required this.group, required this.onRetry, super.key});

  final String group;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return NfEmptyState(
      claimFocus: false,
      icon: NfIcons.alert,
      title: l10n.generalError,
      error: true,
      primary: NfAction(
        label: l10n.retry,
        onPressed: onRetry,
        stopId: '$group.retry',
      ),
    );
  }
}

/// What stands over a section, with how many it has. It reads that by itself, so
/// one more builds this and its row, and not the list.
class _Caption extends ConsumerWidget {
  const _Caption({
    required this.hub,
    required this.section,
    required this.rowsIn,
  });

  final HubSystem hub;
  final HubSectionKind section;
  final HubRows Function(HubState state) rowsIn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (:count, :isAll) = ref.watch(
      hubControllerProvider(hub).select((state) {
        final rows = rowsIn(state);
        return (
          count: HubLayout.countOf(rows, section),
          isAll: rows.section(HubSectionKind.inUse) == null,
        );
      }),
    );
    final texts = HubTexts.of(AppLocalizations.of(context)!, hub);
    // Its place is one line high.
    return DefaultTextStyle.merge(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      child: NfRowCaption(texts.caption(section, count, isAll: isAll)),
    );
  }
}

/// The row that opens all that is installed: how many that is, and how many of
/// them wait for the person.
class HubInstalledRow extends ConsumerWidget {
  const HubInstalledRow({
    super.key,
    required this.hub,
    required this.stopId,
    required this.order,
    required this.onTap,
    this.place = NfRowPlace.only,
    this.isBeside = false,
  });

  final HubSystem hub;
  final String stopId;
  final int order;
  final VoidCallback onTap;
  final NfRowPlace place;

  /// Whether what it opens stands beside it, and it is chosen while that is open
  /// (`HubPlace.openToken`).
  final bool isBeside;

  /// What it has room for.
  static const HubShape shape = HubShape();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final texts = HubTexts.of(AppLocalizations.of(context)!, hub);
    final line = ref.watch(
      hubControllerProvider(hub)
          .select((state) => texts.installedLine(state.hub)),
    );
    return NfExtensionRow(
      name: texts.installedTitle,
      picture: Icon(NfIcons.layers, size: context.nf.sizes.rowEndIcon),
      line: NfExtensionLine(line),
      chevron: !isBeside,
      chosen: isBeside
          ? HubPlace.maybeOf(context)?.openToken == HubLayout.installedLine
          : null,
      place: place,
      frame: isBeside ? NfRowFrame.none : NfRowFrame.group,
      onTap: onTap,
      stopId: stopId,
      order: order,
      leavesAtEnd: isBeside,
    );
  }
}

/// Says when a pointer or a finger comes to rest on [child], and when it leaves.
class _Under extends StatelessWidget {
  const _Under({required this.onRest, required this.child});

  final ValueChanged<bool> onRest;
  final Widget child;

  @override
  Widget build(BuildContext context) => MouseRegion(
    opaque: false,
    onEnter: (_) => onRest(true),
    onExit: (_) => onRest(false),
    // Inside: a region that isn't opaque says it was not hit, and a listener
    // round it hears nothing.
    child: Listener(
      onPointerDown: (_) => onRest(true),
      onPointerUp: (event) {
        // A mouse is still there.
        if (event.kind != PointerDeviceKind.mouse) onRest(false);
      },
      onPointerCancel: (_) => onRest(false),
      child: child,
    ),
  );
}

/// A row that isn't known yet: its card, and grey where its texts will be.
class _StillRow extends StatelessWidget {
  const _StillRow({
    required this.place,
    required this.shape,
    required this.frame,
  });

  final NfRowPlace place;
  final NfRowFrame frame;
  final HubShape shape;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final isTv = tokens.device == DeviceClass.tv;
    final corner = Radius.circular(
      isTv ? tokens.radii.tvRowTile : tokens.radii.group,
    );
    return ExcludeSemantics(
      child: Padding(
        padding: EdgeInsets.only(bottom: sizes.rowsApart),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.colors.surface1,
            borderRadius: frame != NfRowFrame.group
                ? null
                : BorderRadius.vertical(
                    top: isTv || place.opens ? corner : Radius.zero,
                    bottom: isTv || place.closes ? corner : Radius.zero,
                  ),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spacing.s16),
            child: Row(
              children: [
                if (shape.tile) ...[
                  NfSkeleton.box(
                    width: NfExtensionTile.sideOf(tokens.device),
                    height: NfExtensionTile.sideOf(tokens.device),
                  ),
                  SizedBox(width: tokens.spacing.s12),
                ],
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: tokens.spacing.s12,
                    children: const [
                      NfSkeleton.text(width: 120),
                      NfSkeleton.text(width: 180, caption: true),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "No provider matches “zeta”", and the way back.
class _NoMatch extends ConsumerWidget {
  const _NoMatch({
    required this.says,
    required this.query,
    required this.group,
    required this.order,
    required this.onClear,
  });

  final String Function(AppLocalizations l10n, String query) says;
  final ProviderListenable<String> query;
  final String group;
  final int order;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final query = ref.watch(this.query);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          container: true,
          liveRegion: true,
          child: Text(
            says(l10n, inOwnDirection(context, query.trim())),
            key: ValueKey<String>('$group.no-match'),
            style: tokens.typography.body.copyWith(color: tokens.colors.text2),
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        SizedBox(height: tokens.spacing.s16),
        NfButton(
          label: l10n.searchClearQuery,
          icon: NfIcons.close,
          onPressed: onClear,
          stopId: '$group.clear',
          order: order,
        ),
      ],
    );
  }
}

/// The search over a hub's list, which stays at the page's top as the list goes
/// under it; on a TV it stands in the band.
class _SearchField extends ConsumerWidget {
  const _SearchField({
    super.key,
    required this.hint,
    required this.count,
    required this.controller,
    required this.focusNode,
    required this.stopId,
    required this.order,
    required this.onChanged,
  });

  final String Function(AppLocalizations l10n, int count) hint;
  final ProviderListenable<int> count;
  final TextEditingController controller;
  final FocusNode focusNode;
  final String stopId;
  final int order;
  final ValueChanged<String> onChanged;

  /// The band's height: the field's, which grows with its line of text, and the
  /// gap to the first row.
  static double heightOf(BuildContext context) {
    final tokens = context.nf;
    final body = tokens.typography.body;
    final least = tokens.sizes.searchField;
    final around = math.max(0.0, least - body.fontSize! * body.height!);
    return around +
        scaledLineHeight(MediaQuery.textScalerOf(context), body) +
        gapOf(tokens);
  }

  static double gapOf(NfTokens tokens) => tokens.spacing.s16;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    return NfTextField(
      controller: controller,
      focusNode: focusNode,
      hint: hint(l10n, ref.watch(count)),
      leading: NfIcons.search,
      search: true,
      clearLabel: l10n.searchClearQuery,
      textInputAction: TextInputAction.search,
      onChanged: onChanged,
      stopId: stopId,
      order: order,
    );
  }
}
