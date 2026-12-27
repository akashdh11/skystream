import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Focus,
        FocusManager,
        FocusNode,
        ModalRoute,
        TextDirection,
        TraversalDirection;
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusEngineController,
        FocusMemory,
        FocusStop,
        NavChrome,
        afterFrameFocus;
import 'package:sky_core/sky_core.dart' show AppDestination;

/// The stop focus came from when it went to the rail: the key of its route
/// ([FocusMemory.routeKeyOf]) and its id.
typedef _RailReturn = ({Object routeKey, String stopId});

/// The focus of the TV rail, or of the pill in its place: the nodes of its items,
/// where focus goes when it enters it, and the stop it comes back to from the rail.
///
/// The shell owns one for as long as it lives and hands its [nodes] to the kit's
/// rail or pill (`NfNavItem.focusNode`), which makes each of them the stop
/// `rail.<name>` or `nav.<name>` and never disposes them. A node is in the focus
/// tree only while the rail or the pill is: they show at a branch root, and a page
/// that was pushed on the tab has none.
///
/// ## A node that is not in the tree
///
/// `FocusNode.requestFocus` on a node with no parent is not refused: Flutter
/// keeps the request and applies it when the node is next attached. A request
/// made while the rail is not there would put focus on the rail when it comes
/// back, at the next Back from the pushed page. So [enterFromContent] and [park]
/// ask a node for focus only while it has a parent.
///
/// ## The stop it comes back to
///
/// [enterFromContent] stores the stop that had focus, `railReturn`, and
/// [returnToContent] gives it focus again, so Right from the rail (Left in
/// right-to-left) is the way back to where Left came from. The route is named by
/// its key, so a stop that is built anew under the same page key is found. A
/// stop the page moved to another of the same group while focus was on the
/// rail, as a row whose card is its title moves it when a sync lands, is
/// followed through the route's memory (plan 3H, Ruling 3H-13; R1).
class RailFocus {
  /// A rail focus with a node for each destination.
  RailFocus()
    : _nodes = Map.unmodifiable(<AppDestination, FocusNode>{
        for (final d in AppDestination.values)
          d: FocusNode(debugLabel: 'rail.${d.name}'),
      });

  final Map<AppDestination, FocusNode> _nodes;

  /// The stop focus came from, or null when it came from no stop, or has gone
  /// back.
  _RailReturn? _railReturn;

  /// How many [focusItem]s are waiting for their frame.
  int _waiting = 0;

  bool _disposed = false;

  /// The nodes of the rail's items, one for each destination. Never changes.
  Map<AppDestination, FocusNode> get nodes => _nodes;

  /// Whether focus is on the rail: one of its nodes has it.
  bool get hasFocus => _nodes.values.any((node) => node.hasFocus);

  /// Whether a [focusItem] is waiting for its frame.
  ///
  /// The shell reads it when the tab changes. The Back ladder changes the tab
  /// and parks focus on the new tab's item in one go, and the item is the rail's
  /// to park: the shell's first-focus rule ([TvShellFocus.firstFocus]) would
  /// move focus into the new tab, and leaves such a change alone.
  ///
  /// That precedence holds only in the same call. A [focusItem] asked in the
  /// call that changes the tab is pending when the shell reads this, and the rule
  /// stands aside. One asked after that call, a frame later say, finds the rule
  /// run already, with focus in the new tab's page: the park still comes, but
  /// focus visits the page for a frame first.
  bool get parkPending => _waiting > 0;

  /// Moves focus from the page to the rail's item for [current], and keeps the
  /// stop it moves from. Says whether it did.
  ///
  /// It says false, and moves nothing, when the item is not in the focus tree
  /// or cannot take focus: the rail is not there under a page that was pushed,
  /// and the press stays. When focus is on the rail already, the stop kept is
  /// not replaced by a stop of the rail.
  bool enterFromContent(AppDestination current) {
    final node = _nodes[current]!;
    if (!_takesFocus(node)) return false;
    if (!hasFocus) _railReturn = _stopWithFocus();
    node.requestFocus();
    return true;
  }

  /// Moves focus from the rail back to the page, and says whether it moved.
  ///
  /// The stop that [enterFromContent] kept gets focus while it is still
  /// mounted. Given the focus engine's [memory], the way back goes instead
  /// to the stop focused last on that stop's route
  /// ([FocusMemory.lastFocused]) when it is another stop of the kept stop's
  /// group, the text before each one's last dot (plan 3H, Ruling 3H-13; R1):
  /// the page moved it there while focus was on the rail, as a row whose card
  /// is its title points its memory at the title's new place when a sync
  /// lands ([FocusMemory.replaceStop], which keeps the route's lastFocused
  /// current). A stop focused last of another group, or no memory, leaves the
  /// kept stop.
  ///
  /// A stop so picked that isn't built, as a card the title moved to past
  /// the cards a row builds, is entered by its group instead
  /// ([FocusEngineController.requestEntry] with the group's id), whose
  /// memory names that stop with its order, as [FocusMemory.replaceStop]
  /// left it: the group brings the stop back by its order, and focus lands
  /// on it a frame later, the call saying false (Ruling 3B-31; plan 3H,
  /// Ruling 3H-39). A group not mounted then either, as a row a second sync
  /// emptied while focus was on the rail, is waited for as any entry waits,
  /// and the next key drops the wait.
  ///
  /// Otherwise focus goes where a request to enter the page's group puts it,
  /// as [FocusEngineController.requestEntry] does, which says false while
  /// the page has no stop to take it, and waits for one.
  bool returnToContent(FocusEngineController engine, {FocusMemory? memory}) {
    final back = _railReturn;
    _railReturn = null;
    if (back != null) {
      final stop = _returnStopOf(back, memory);
      if (engine.focusStop(back.routeKey, stop)) return true;
      // The picked stop is another stop of the kept stop's group, so it
      // names a group.
      if (stop != back.stopId) return engine.requestEntry(_groupOf(stop)!);
    }
    return engine.requestEntry('shell-content');
  }

  /// The stop the way back from the rail leads to for [back]: the stop
  /// focused last on its route in [memory] when that is another stop of
  /// [back]'s group, else [back]'s own (R1).
  static String _returnStopOf(_RailReturn back, FocusMemory? memory) {
    final last = memory?.lastFocused(back.routeKey);
    if (last == null || last == back.stopId) return back.stopId;
    final group = _groupOf(back.stopId);
    return group != null && group == _groupOf(last) ? last : back.stopId;
  }

  /// The group a stop's id names, the text before its last dot: `home-synced`
  /// for `home-synced.2`, `home-row.0` for `home-row.0.end`. Null for an id
  /// with no dot, which names none.
  static String? _groupOf(String stopId) {
    final dot = stopId.lastIndexOf('.');
    return dot > 0 ? stopId.substring(0, dot) : null;
  }

  /// Puts focus on the rail's item for [d] now, and forgets the stop focus came
  /// from: the rail is parked for a tab that has no stop to take focus, or that
  /// is not the tab focus came from. It does nothing when the item is not in
  /// the focus tree or cannot take focus.
  void park(AppDestination d) {
    final node = _nodes[d]!;
    if (!_takesFocus(node)) return;
    _railReturn = null;
    node.requestFocus();
  }

  /// [park]s on the rail's item for [d] once the frame is done. It waits as the
  /// focus engine's own entries do ([afterFrameFocus]), so that it comes after
  /// the branch navigator's own grab of focus when a tab has just changed, and
  /// asks for that frame: it is asked for outside a frame, from a key's Back, and
  /// an app at rest draws none that nobody asked for. [parkPending] is true until
  /// then.
  ///
  /// To park on the item of a tab that is changing, ask in the same call as the
  /// change, as the Back ladder does: only then does the shell's first-focus rule
  /// leave the park alone ([parkPending]). Asked later, the park comes after the
  /// rule, and focus has visited the page by then.
  void focusItem(AppDestination d) {
    _waiting++;
    afterFrameFocus(() {
      _waiting--;
      park(d);
    }, requestFrame: true);
  }

  /// Disposes the nodes. The rail must be out of the tree by then, as it is when
  /// the shell goes.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _railReturn = null;
    for (final node in _nodes.values) {
      node.dispose();
    }
  }

  /// Whether a request for focus on [node] would be met now: it is in the focus
  /// tree and can take focus.
  static bool _takesFocus(FocusNode node) =>
      node.parent != null && node.canRequestFocus;

  /// The stop that has focus, or null when focus is in no stop: the nearest
  /// stop up the focus tree from the node that has it. A control inside a stop,
  /// a text field say, has the focus when the stop is typed into.
  static _RailReturn? _stopWithFocus() {
    for (
      FocusNode? node = FocusManager.instance.primaryFocus;
      node != null;
      node = node.parent
    ) {
      final id = FocusStop.idOf(node);
      if (id == null) continue;
      final context = node.context;
      return context == null
          ? null
          : (routeKey: FocusMemory.routeKeyOf(context), stopId: id);
    }
    return null;
  }
}

/// What the shell does with focus: how it crosses between the page and the rail or
/// the pill, and, on a TV, where it goes when the first frame is drawn and whenever
/// another tab is shown.
///
/// The shell owns one for as long as it lives, with the [RailFocus] it hands the
/// rail or the pill, and wires its parts: the page's group hands [enterNavigation]
/// its edge presses, the rail's group returns by [RailFocus.returnToContent] and the
/// pill's by [leavePill], and the shell calls [firstFocus] once a frame has drawn the
/// tab.
///
/// ## Crossing
///
/// At the page's edge, the press towards the navigation enters it on the current
/// tab's item, and the other directions stay in the page: the start direction (Left,
/// or Right in right-to-left) the rail, Up a pill at the top and Down one at the
/// bottom. The rail's group needs no check of its own: the kit's rail kind hands the
/// edge rule the end direction alone (the start direction and Up and Down stay in
/// the rail), so a press that reaches the group goes back to the page. A pill's hands
/// it the start direction too, at its first item, which stays. Under a page that was
/// pushed there is neither in the tree, and the press stays.
///
/// ## The first-focus rule, on a TV
///
/// Focus on a TV is never nowhere. [firstFocus] runs when the first frame has
/// been drawn and whenever another tab is on show, whatever changed it: the
/// rail's OK, the router, a link or the app navigator. It moves focus into the
/// page, as a request to enter the `shell-content` group does, which lands on
/// the stop focused last in the tab, else on the one its screen names, else on
/// its first.
///
/// A tab that has no stop cannot take it, and the request would wait for one.
/// At a branch root, while the shell's route is the one on show, focus parks on
/// the tab's own item in the rail at once, and the request is dropped
/// (`FocusEngineController.cancelEntry`, 1D Ruling 55), so that a stop that
/// mounts later does not take focus from the item.
///
/// At once matters. The new tab's navigator has asked for focus for its route in
/// the frame that drew it, and a park one frame later leaves the item without
/// focus for that frame, with its look gone and its label hint torn down, to
/// fade in again.
///
/// Anywhere else the request stays and lands when the page is shown. Under a
/// page that was pushed the page has its own stops to come. Under a dialog, or a
/// player restored over the page, the shell is covered, and focus parked on its
/// rail would sit behind what covers it.
///
/// When what covers the shell closes, focus goes back to the stop it had in
/// the shell's route. A route that had none to go back to, a player restored
/// over a tab with no stop say, leaves focus on the route's scope, on no stop,
/// where the arrows move nothing. So the shell runs the rule again then
/// ([regainFocus]), and only then (1E Ruling 57).
///
/// A tab change that the rail is parking itself, [RailFocus.focusItem], keeps
/// that park: the shell does not run the rule for it.
class TvShellFocus {
  /// A TV shell's focus, with a [RailFocus] of its own.
  TvShellFocus() : rail = RailFocus();

  /// The rail's nodes and the stop focus comes back to.
  final RailFocus rail;

  /// The page's edge, as the focus engine's edge rule asks it: [direction] is
  /// the press that reached the edge, and [chrome] says at which of the page's
  /// sides the navigation is. Says whether it moved focus.
  bool enterNavigation(
    TraversalDirection direction, {
    required NavChrome chrome,
    required TextDirection textDirection,
    required AppDestination current,
  }) =>
      direction == _sideOf(chrome, textDirection) &&
      rail.enterFromContent(current);

  /// The edge of a pill, [chrome], as the edge rule asks it: the press away from
  /// it goes back into the page, to the stop focused last in the tab, as a request
  /// to enter the `shell-content` group does. Says whether it moved focus.
  bool leavePill(
    TraversalDirection direction, {
    required NavChrome chrome,
    required FocusEngineController engine,
  }) =>
      direction ==
          (chrome == NavChrome.bottomPill
              ? TraversalDirection.up
              : TraversalDirection.down) &&
      engine.requestEntry('shell-content');

  /// The side of the page that the navigation is at.
  static TraversalDirection _sideOf(NavChrome chrome, TextDirection text) =>
      switch (chrome) {
        NavChrome.tvRail =>
          text == TextDirection.ltr
              ? TraversalDirection.left
              : TraversalDirection.right,
        NavChrome.bottomPill => TraversalDirection.down,
        NavChrome.landscapeTopPill ||
        NavChrome.iconTopPill ||
        NavChrome.labelledTopPill => TraversalDirection.up,
      };

  /// Runs the first-focus rule for the tab [current], which has been drawn;
  /// [atBranchRoot] says whether it shows its own root, and not a page pushed
  /// on it. [context] is the shell's, and mounted.
  void firstFocus(
    BuildContext context, {
    required AppDestination current,
    required bool atBranchRoot,
  }) {
    final engine = FocusEngine.of(context);
    if (engine.requestEntry('shell-content')) return;
    if (atBranchRoot && _onShow(context)) {
      engine.cancelEntry();
      rail.park(current);
    }
  }

  /// Runs the first-focus rule for the tab [current] when focus is on no stop,
  /// and leaves focus alone when it is on one. The shell calls it once the
  /// frame is done in which its route is on show again, as a route over it
  /// has closed: the player, or a dialog. Focus has gone back to the stop it
  /// had in the shell's route by then, when there was one (1E Ruling 57).
  /// The arguments are [firstFocus]'s.
  void regainFocus(
    BuildContext context, {
    required AppDestination current,
    required bool atBranchRoot,
  }) {
    if (_focusIsOnAStop()) return;
    firstFocus(context, current: current, atBranchRoot: atBranchRoot);
  }

  /// Whether the node that has focus is a stop, or is inside one.
  static bool _focusIsOnAStop() {
    for (
      FocusNode? node = FocusManager.instance.primaryFocus;
      node != null;
      node = node.parent
    ) {
      if (FocusStop.idOf(node) != null) return true;
    }
    return false;
  }

  /// Whether the shell's route is the one on show, and its focus scope knows
  /// it. A route is current as soon as the route above it has been popped, but
  /// its scope takes traversal back when it is next built, a frame later, and
  /// until then the stops of its tab cannot be entered. A dialog that closes
  /// after the frame that drew the tab would make a tab that has its stops look
  /// like one that has none, and focus would be parked on the rail instead of
  /// entering the page. A route pushed over the shell after that build has not
  /// reached the scope either, and is told by the route.
  ///
  /// Asking for the route subscribes [context] to it (`ModalRoute.of` has no
  /// form that does not), so a shell that has asked is rebuilt once as a dialog
  /// opens and once as it closes. Its page is the same widget each time, so
  /// nothing under it is.
  bool _onShow(BuildContext context) {
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    final scope = Focus.maybeOf(
      context,
      scopeOk: true,
      createDependency: false,
    )?.nearestScope;
    return scope == null || !scope.skipTraversal;
  }

  /// Disposes the rail's nodes.
  void dispose() => rail.dispose();
}
