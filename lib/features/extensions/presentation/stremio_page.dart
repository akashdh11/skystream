import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:nightfall/nightfall.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show StremioCommunityAddon, StremioDirectoryFailed, mayWantSignIn;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/settings/settings.dart'
    show SettingsBodyLink, SettingsBodyPlace, SettingsBodyRow, SettingsPageHead;
import 'package:skystream/common/widgets/fill_remaining_sliver.dart';
import 'package:skystream/common/widgets/focus_follow.dart' show focusShows;
import 'package:skystream/common/widgets/page_place.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/common/widgets/text_size.dart' show buttonHeightOf;
import 'package:skystream/common/widgets/wifi_sign_in_or.dart'
    show AsksForSignIn, openWifiSignIn;
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/application/hub_state.dart';
import 'package:skystream/features/extensions/application/stremio_page_controller.dart';
import 'package:skystream/features/extensions/application/stremio_page_state.dart';
import 'package:skystream/features/extensions/domain/fault_way.dart'
    show signInFault;
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/stremio_rows.dart';
import 'package:skystream/features/extensions/presentation/add_repository_form.dart'
    show TakesAddressInHand;
import 'package:skystream/features/extensions/presentation/after_turn.dart';
import 'package:skystream/features/extensions/presentation/hub_columns.dart';
import 'package:skystream/features/extensions/presentation/hub_layout.dart';
import 'package:skystream/features/extensions/presentation/hub_list.dart';
import 'package:skystream/features/extensions/presentation/hub_status_line.dart';
import 'package:skystream/features/extensions/presentation/row_drag.dart';
import 'package:skystream/features/extensions/presentation/hub_tv.dart';
import 'package:skystream/features/extensions/presentation/stremio_acts.dart';
import 'package:skystream/features/extensions/presentation/stremio_kinds.dart';
import 'package:skystream/features/extensions/presentation/stremio_lines.dart';
import 'package:skystream/features/extensions/presentation/stremio_row.dart';
import 'package:skystream/features/extensions/presentation/stremio_texts.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Stremio's page in Settings (plan 6G, §4; its two tabs: the owner's word of 26
/// December 2026, point 5): how its add-ons stand, and under that either the
/// person's add-ons in the order they are asked in, or Discover, what Stremio's
/// own directory lists ([StremioTab]).
///
/// It is no hub of repositories, for an add-on is its own. It has a hub's list,
/// focus, keys and search ([HubListPage]) over lines of its own
/// ([stremioLayoutOf]), and two controllers: every system's for the status line
/// and the checks (`HubController`), and [StremioPageController] for the rest.
///
/// ## The tabs
///
/// Which one is open the controller keeps for a while, as it keeps the search.
/// Each is a list of its own, which begins at its top. A start without extensions
/// has the add-ons alone: nothing can be added.
///
/// The search looks through both, and each tab counts what it found there.
/// Discover always has its field; the person's add-ons only where they are many
/// ([StremioRows.isLong]), and else a search leaves out none of them. On a TV it
/// stands in the band with the buttons, over the tabs. A long Discover has chips
/// over it for the kinds of titles ([StremioKinds]).
///
/// Where there is room, Discover's add-ons are cards in two columns ([HubColumns]).
///
/// ## Discover
///
/// It is asked for once the page is the chosen place, whichever tab is open, so
/// that its tab can say how many there are; and not when the page is only drawn
/// beside a focused list (6G-R13). The person's add-ons work whatever comes of it.
///
/// ## The stops
///
/// `settings-stremio.` with `check` and `add`, which are the header's, or on a TV
/// the band's, `search`, `addon-<token>` and `found-<token>`, each of these with
/// `.control` for its button, an add-on with `.toggle` for its switch, and the ids
/// of [StremioLine]. The tabs are `settings-stremio-tabs.` with the name of one.
/// None holds an address (6G-R8).
class StremioPage extends ConsumerStatefulWidget {
  const StremioPage({super.key});

  /// The rows Settings asks for ([SettingsBodyRow]) to open the page at the
  /// person's add-ons, whichever tab was open last, and at Discover.
  static const String addonsRow = 'addons', discoverRow = 'discover';

  /// What Settings' header has beside the page's name: "Check for updates" and
  /// "Add add-on". On a TV both are in the page's band.
  static SettingsPageHead head(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final (:canCheck, :isChecking, :canAdd) = ref.watch(_buttons);
    final link = SettingsBodyPlace.of(context).link;
    _StremioPageState? page() => link?.page as _StremioPageState?;
    void add() {
      if (page() case final page?) unawaited(page.addRepository(page.context));
    }

    return SettingsPageHead(
      end: [
        if (canCheck)
          NfPageHeaderPart.iconButton(
            NfIconButton(
              key: const ValueKey<String>('check'),
              icon: NfIcons.refresh,
              tooltip: l10n.checkForUpdates,
              style: NfIconButtonStyle.floating,
              busy: isChecking,
              // The bar under the name moves already.
              spins: false,
              onPressed: () => page()?._check(),
              stopId: '$_group.check',
            ),
          ),
        if (canAdd)
          if (FormFactor.of(context).window == WindowClass.compact)
            NfPageHeaderPart.iconButton(
              NfIconButton(
                key: const ValueKey<String>('add'),
                icon: NfIcons.add,
                tooltip: l10n.addAddon,
                style: NfIconButtonStyle.tonal,
                onPressed: add,
                stopId: '$_group.add',
              ),
            )
          else
            NfPageHeaderPart(
              NfButton(
                key: const ValueKey<String>('add'),
                label: l10n.addAddon,
                icon: NfIcons.add,
                style: NfButtonStyle.filled,
                onPressed: add,
                stopId: '$_group.add',
              ),
            ),
      ],
    );
  }

  static const String _group = 'settings-stremio';

  /// What the buttons of the page go by.
  static final _buttons = hubControllerProvider(HubSystem.stremio).select(
    (hub) => (
      canCheck: hub.canCheck,
      isChecking: hub.isChecking,
      canAdd: !hub.isSafeStart && !hub.hasFailed,
    ),
  );

  @override
  ConsumerState<StremioPage> createState() => _StremioPageState();
}

class _StremioPageState extends ConsumerState<StremioPage>
    with
        PagePlace<StremioPage>,
        HubTvWalk<StremioPage>,
        HubListPage<StremioPage>,
        TickerProviderStateMixin<StremioPage>,
        RowDrag<StremioPage>,
        AsksForSignIn<StremioPage> {
  late final TextEditingController _query = TextEditingController(
    text: typedBefore,
  );

  late final StremioPageController _addons = ref.read(
    stremioPageControllerProvider.notifier,
  );

  static StremioPageControllerProvider get _page =>
      stremioPageControllerProvider;

  static HubControllerProvider get _hub =>
      hubControllerProvider(HubSystem.stremio);

  @override
  TextEditingController get query => _query;

  @override
  HubSystem get hub => HubSystem.stremio;

  @override
  String get group => StremioPage._group;

  /// The tab that is open.
  StremioTab get _tab => _isSafeStart ? StremioTab.addons : ref.read(_page).tab;

  /// Whether a search leaves out what doesn't match in the open tab, which has
  /// its field then.
  @override
  bool get canSearch => _isSearched(_tab, ref.read(_page).rows);

  bool _isSearched(StremioTab tab, StremioRows rows) =>
      onTv || tab == StremioTab.discover || rows.isLong;

  // Its lines are its own.
  @override
  HubRows rowsIn(HubState state) => const HubRows();
  @override
  String queryIn(HubState state) => '';
  @override
  int searchableIn(HubState state) => 0;

  @override
  ProviderListenable<int> get searchableNow =>
      _page.select((page) => page.searchable);

  @override
  ProviderListenable<String> get queryNow => _page.select((page) => page.query);

  @override
  bool get isReading => ref.read(_page).rows.isReading;

  @override
  String get typedBefore => ref.read(_page).query;

  @override
  void look(String typed) => _addons.search(typed);

  @override
  int get searchOrder => 1;

  @override
  String get overRows => _hasKinds
      ? _kinds
      : _isSafeStart
      ? bandId
      : _tabs;

  // "Retry" goes as it is pressed, and Discover may have no other row.
  @override
  String get handOnTo => _isSafeStart ? searchStop : '$_tabs.${_tab.name}';

  /// The kinds' chips, their group.
  static const String _kinds = 'settings-stremio-kinds';

  bool get _hasKinds =>
      _tab == StremioTab.discover && ref.read(_page).rows.kinds.isNotEmpty;

  /// Whether they stand beside the search, which has at least half of the line
  /// there; else they stand under it.
  bool _areKindsBeside = false;

  @override
  Widget? besideSearch(BuildContext context, double width, int order) =>
      _hasKinds && _areKindsBeside
      ? ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width / 2),
          child: StremioKinds(id: _kinds, order: order),
        )
      : null;

  /// The chips for the kinds, and on a TV the tabs over them. Off one these stand
  /// over the search.
  @override
  Widget? overRowsOf(BuildContext context, int order) {
    final tabs = onTv && !_isSafeStart ? _tabsOf(0) : null;
    final kinds = _hasKinds && !_areKindsBeside
        ? const StremioKinds(id: _kinds, order: 1)
        : null;
    if (tabs == null && kinds == null) return null;
    return FocusGroup(
      id: '$group.over',
      kind: FocusGroupKind.list,
      // As the band over it, it brings the page to its start.
      bandReveal: onTv ? RevealPolicy.nearPageStart(hubTvSafeArea) : null,
      order: order,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: context.nf.spacing.s12,
        children: [?tabs, ?kinds],
      ),
    );
  }

  @override
  void scrolled({required bool atTop}) => controller.scrolled(atTop: atTop);

  bool get _isSafeStart => ref.read(_hub).isSafeStart;

  @override
  void initState() {
    super.initState();
    controller.opened();
    _addons.opened();
    followRows();
  }

  @override
  void followLayout() {
    ref
      ..listenManual(
        _page.select((page) => (page.rows, page.tab)),
        (_, _) => _lay(),
      )
      ..listenManual(_hub.select((hub) => hub.isSafeStart), (_, _) => _lay());
    _lay();
  }

  void _lay() {
    final hasGrips = _hasGrips;
    if (hasGrips != _hadGrips) {
      _hadGrips = hasGrips;
      if (isDrawn) setState(() {});
    }
    var rows = ref.read(_page).rows;
    final tab = _tab;
    _movable = {
      if (hasGrips)
        for (final one in rows.addons)
          if (!one.isGone) one.key,
    };
    if (inHand case (:final id, :final place)?) {
      // Its row went, or the page shows something else.
      if (!_movable.contains(id)) return dropHand();
      rows = rows.withAt(_tokenOf(id), place + 1);
    }
    lay(
      stremioLayoutOf(
        rows,
        tab: tab,
        before: rowsNow,
        isSearched: canSearch,
        isSafeStart: _isSafeStart,
        // A TV has no browser.
        opensSites: !onTv,
      ),
      // Another tab is another list, as another search's results are.
      resultOf:
          '${tab.name} ${rows.kind} '
          '${canSearch ? rows.finds?.query ?? '' : ''}',
    );
  }

  /// Whether the add-ons' rows have their grips: where they stand in their order.
  /// A TV moves them from their detail.
  bool get _hasGrips =>
      !onTv &&
      _tab == StremioTab.addons &&
      ref.read(_page).rows.count > 1 &&
      !(canSearch && ref.read(_page).rows.finds != null);

  /// Whether the rows were built with their grips: with their heights as they were,
  /// the list isn't built again by itself.
  bool _hadGrips = false;

  /// The keys of the rows that can go to another place now.
  Set<String> _movable = const {};

  @override
  bool canMove(HubLine line) => _movable.contains(line.id);

  @override
  void layLines() => _lay();

  @override
  int? placeOf(String id) =>
      switch (ref.read(_page).rows.placeOf(_tokenOf(id))) {
        (:final place, of: _) => place - 1,
        null => null,
      };

  @override
  void droppedAt(BuildContext context, String id, int place) {
    final at = placeOf(id);
    if (at == null || at == place) return;
    unawaited(_acts.moveBy(context, _tokenOf(id), place - at));
  }

  /// How much the shell covers at the view's foot.
  double _foot = 0;

  @override
  ({double top, double foot}) get covered =>
      (top: coverOf(context), foot: _foot);

  /// The token of the add-on whose row has the key [key].
  static String _tokenOf(String key) => key.substring('addon-'.length);

  /// Whether the page is on the screen: its tickers rest in a tab that isn't
  /// shown.
  ValueListenable<TickerModeData>? _ticking;

  /// How the header's buttons get here.
  SettingsBodyLink? _link;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final place = SettingsBodyPlace.of(context);
    _link = place.link?..attach(this);
    if (place.chosen) {
      controller.choose();
      _addons.choose();
    }
    final row = SettingsBodyRow.of(context);
    if (row == StremioPage.addonsRow || row == StremioPage.discoverRow) {
      // The page may be told while it builds.
      afterFrameFocus(() {
        if (!mounted) return;
        // A search leaves out what somebody looks for here.
        if (query.text.isNotEmpty) clearSearch();
        switch (row) {
          case StremioPage.addonsRow:
            _addons.show(StremioTab.addons);
            if (focusShows) _intoTab();
          case StremioPage.discoverRow when !_isSafeStart:
            _addons.show(StremioTab.discover);
            if (focusShows) focusStop('$_tabs.${StremioTab.discover.name}');
        }
      }, requestFrame: true);
    }
    final ticking = TickerMode.getValuesNotifier(context);
    if (!identical(ticking, _ticking)) {
      _ticking?.removeListener(_tellShown);
      _ticking = ticking..addListener(_tellShown);
    }
  }

  void _tellShown() {
    if (!(_ticking?.value.enabled ?? false)) waitsNoMore();
  }

  @override
  void dispose() {
    _ticking?.removeListener(_tellShown);
    _link?.detach(this);
    final hub = controller;
    final addons = _addons..goes();
    afterTurn(() {
      hub.closed();
      addons.left();
    });
    _query.dispose();
    super.dispose();
  }

  /// "Check for updates" asks for the directory anew as well (6G-R13).
  void _check() {
    unawaited(controller.check());
    _addons.refresh();
  }

  /// "Retry", in Discover. It goes as it is pressed: a remote and the keys are on
  /// the row above, or on the search, until the new ones come, or Retry again.
  void _askAgain() {
    if (isOnTheWay) return;
    final moves = focusShows;
    _doing(() async {
      final isLeftAlone = this.isLeftAlone;
      await _addons.askDirectory(refresh: true);
      if (!moves) return;
      // Nobody has gone on by themselves: to the first that is there now, or back
      // to Retry.
      afterFrameFocus(() {
        if (!isLeftAlone() || _tab != StremioTab.discover) return;
        final lines = rowsNow.lines.where(HubTvWalk.isStop);
        final to =
            lines.where((line) => line.id == StremioLine.retry).firstOrNull ??
            lines.firstOrNull;
        if (to != null) goTo(to.id);
      }, requestFrame: true);
    });
  }

  StremioActs get _acts => StremioActs(context, ref);

  /// "Add add-on", with [address] in its form. Then the add-on's row comes into
  /// sight and takes the focus.
  @override
  Future<void> addRepository(
    BuildContext context, {
    String address = '',
  }) async {
    touched();
    letGoOfSearch();
    final token = await StremioActs(
      context,
      ref,
    ).add(context, address: address);
    if (token == null || !mounted) return;
    // Another's results may leave it out.
    if (query.text.isNotEmpty) clearSearch();
    _addons.show(StremioTab.addons);
    goTo('addon-$token');
  }

  @override
  List<HubTvButton> bandButtons(AppLocalizations l10n, WidgetRef ref) {
    final (:canCheck, :isChecking, :canAdd) = ref.watch(StremioPage._buttons);
    return [
      if (canCheck)
        (
          label: l10n.checkForUpdates,
          icon: NfIcons.refresh,
          stopId: '$group.check',
          busy: isChecking,
          onPressed: _check,
        ),
      if (canAdd)
        (
          label: l10n.addAddon,
          icon: NfIcons.add,
          stopId: '$group.add',
          busy: false,
          onPressed: () => unawaited(addRepository(context)),
        ),
    ];
  }

  // Its lines.

  /// Discover's cards stand beside each other where each is as wide as a phone, or
  /// wider for larger text. What says that the list isn't there has the whole width.
  @override
  int columnsFor(double width) {
    if (_tab != StremioTab.discover) return 1;
    // By the text's own size: a phone enlarges a large one less.
    final size = context.nf.typography.body.fontSize!;
    final larger = MediaQuery.textScalerOf(context).scale(size) / size;
    final least = (400 * larger).clamp(400.0, 640.0);
    final both = HubColumnsDelegate.widthOf(width, 2, context.nf.spacing.s16);
    return both >= least ? 2 : 1;
  }

  @override
  double Function(HubLine line, int index) ownHeights(
    BuildContext context,
    double width,
  ) => StremioHeights(
    context,
    width,
    directory: ref.read(_page).rows.directory,
    isSafeStart: _isSafeStart,
  ).of;

  // What the notes say.
  @override
  Object? get ownHeightsFor => (ref.read(_page).rows.directory, _isSafeStart);

  /// What a press on a row does: nothing while another is on its way to the
  /// focus ([isOnTheWay]).
  late final StremioRowActions _actions = (
    onOpen: (context, token) =>
        _from(context, token, () => _acts.open(context, token)),
    onOptions: (context, token, at) =>
        _from(context, token, () => _acts.menu(context, token, at: at)),
    onSwitch: (context, row, on) => _doing(() => _acts.switchTo(row, on: on)),
    onSetUp: (context, row) =>
        _from(context, row.token, () => _acts.setUp(context, row.token)),
    onAgain: (context, row) => _doing(() => _acts.addAgain(row)),
    onEntry: (context, entry) {
      if (entry.item.needsSetup) {
        _from(context, entry.item.token, () => _acts.entry(context, entry));
      } else {
        _doing(
          () => holdStill(
            stremioEntryKey(entry),
            () => _acts.entry(context, entry),
          ),
        );
      }
    },
    onTake: (row, token, event) => take(row, 'addon-$token', event),
  );

  void _doing(Future<void> Function() act) {
    if (isOnTheWay) return;
    touched();
    unawaited(act());
  }

  /// Opens something from the row of [token].
  void _from(BuildContext context, String token, Future<void> Function() open) {
    if (isOnTheWay) return;
    touched();
    final key = ref.read(_page).rows.addon(token)?.key ?? 'found-$token';
    unawaited(holdStill(key, () => openFrom(key, open)));
  }

  @override
  Widget ownLine(
    BuildContext context,
    HubLine line, {
    required String stop,
    required int order,
  }) {
    final l10n = AppLocalizations.of(context)!;
    switch (line.id) {
      case StremioLine.order:
        return _Note(l10n.extAddonsOrder);
      case StremioLine.noAddons:
        return _Note(stremioNoneOf(l10n, isSafeStart: _isSafeStart));
      case StremioLine.failed:
        // Merged: the note is a node of its own, and a live one without words
        // says nothing.
        return MergeSemantics(
          child: Semantics(
            liveRegion: true,
            child: _Note(
              stremioEndOf(StremioTexts(l10n), ref.read(_page).rows.directory),
            ),
          ),
        );
      case StremioLine.addFirst:
        return _BareRow(
          name: l10n.addAddon,
          icon: NfIcons.add,
          place: line.place,
          onTap: () => _doing(() => addRepository(context)),
          stopId: stop,
          order: order,
        );
      case StremioLine.toDiscover:
        return _BareRow(
          name: l10n.extDiscoverTitle,
          icon: NfIcons.explore,
          place: line.place,
          onTap: () {
            _toTab(StremioTab.discover);
            if (focusShows) _intoTab();
          },
          stopId: stop,
          order: order,
        );
      case StremioLine.retry when _isBehindSignIn(ref.read(_page)):
        return _BareRow(
          name: l10n.wifiSignInOpen,
          icon: NfIcons.wifi,
          place: line.place,
          onTap: () => unawaited(openWifiSignIn(context, ref)),
          stopId: stop,
          order: order,
        );
      case StremioLine.retry:
        return _BareRow(
          name: l10n.retry,
          icon: NfIcons.refresh,
          place: line.place,
          onTap: _askAgain,
          stopId: stop,
          order: order,
        );
    }
    if (_entryAt(line) case final entry?) {
      return StremioEntryView(
        entry: entry,
        place: line.place,
        stopId: stop,
        order: order,
        actions: _actions,
      );
    }
    return StremioAddonView(
      token: _tokenOf(line.id),
      shapeOf: () => rowsNow.shapeOf(line.id),
      place: line.place,
      stopId: stop,
      order: order,
      goes: _hasGrips
          ? (isTaken: inHand?.id == line.id, slide: slideOf(line.id))
          : null,
      actions: _actions,
    );
  }

  /// The one of Discover's whose row [line] is; null for an add-on's.
  StremioCommunityAddon? _entryAt(HubLine line) {
    final shown = ref.read(_page).rows.shownEntries;
    final at = shown.elementAtOrNull(line.index);
    if (at != null && stremioEntryKey(at) == line.id) return at;
    if (!line.id.startsWith('found-')) return null;
    for (final one in shown) {
      if (stremioEntryKey(one) == line.id) return one;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    // The rows and Discover's end say it, by the page's controller.
    isSignInWanted(
      hasFailed:
          ref.watch(_hub.select((hub) => hub.mayWantSignIn)) ||
          ref.watch(
            _page.select(
              (page) => switch (page.rows.directory) {
                StremioDirectoryFailed(:final fault) => mayWantSignIn(fault),
                _ => false,
              },
            ),
          ),
      onSignedIn: _check,
    );
    return TakesAddressInHand(
      system: hub.system,
      onAddress: (context, address) {
        if (_isSafeStart) return;
        unawaited(addRepository(context, address: address));
      },
      child: withHand(pageWith(_content)),
    );
  }

  /// The tabs' group, whose stops end in a tab's name.
  static const String _tabs = 'settings-stremio-tabs';

  /// The group round them.
  static const String _tabsLine = '$_tabs.line';

  Widget _tabsOf(int order) => _Tabs(
    id: _tabs,
    line: _tabsLine,
    order: order,
    onTv: onTv,
    isSearched: _isSearched,
    onSelected: _toTab,
    onEnter: _intoTab,
  );

  /// Whether Discover stays away because the Wi-Fi wants a sign-in.
  static bool _isBehindSignIn(StremioPageState page) =>
      switch (page.rows.directory) {
        StremioDirectoryFailed(:final fault) => fault == signInFault,
        _ => false,
      };

  Widget _content(BuildContext context, double width) {
    final (:hasFailed, :isSafeStart) = ref.watch(
      _hub.select(
        (hub) => (hasFailed: hub.hasFailed, isSafeStart: hub.isSafeStart),
      ),
    );
    // The list is laid anew by itself; this is for what stands round it.
    ref.watch(
      _page.select(
        (page) => (page.tab, page.rows.isLong, page.rows.kinds.isNotEmpty),
      ),
    );
    final hasNothing =
        ref.watch(_page.select((page) => page.rows.foundNothingIn(page.tab))) &&
        canSearch;
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final column = HubListPage.columnOf(context, width);
    _foot = column.bottom;
    final sides = ShellInsets.sidesOf(context);
    _areKindsBeside = !onTv && column.width >= 900;
    final list = listSlivers(context, column, foundNothing: hasNothing);
    // The engine takes off by itself what is pinned to the page's top.
    return RevealInsets(
      bottom: column.bottom,
      child: scrollWith(
        [
          SliverPadding(
            padding: column.insets,
            sliver: SliverToBoxAdapter(
              key: const ValueKey<String>('status'),
              child: KeyedSubtree(
                key: pageHeader,
                child: hasFailed
                    ? const SizedBox(width: double.infinity)
                    : HubStatusLine(
                        hub: hub,
                        stopId: '$group.check',
                        width: column.width,
                      ),
              ),
            ),
          ),
          if (!hasFailed && !isSafeStart && !onTv)
            SliverPadding(
              key: const ValueKey<String>('tabs'),
              padding: column.insets.add(EdgeInsets.only(bottom: spacing.s16)),
              sliver: SliverToBoxAdapter(child: _tabsOf(0)),
            ),
          if (hasFailed)
            FillRemainingSliver(
              key: const ValueKey<String>('alone'),
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  start: sides.start + spacing.gutter,
                  end: sides.end + spacing.gutter,
                  bottom: column.bottom + spacing.s24,
                ),
                child: Center(
                  child: HubGroupFailed(
                    group: group,
                    onRetry: controller.retry,
                  ),
                ),
              ),
            )
          else if (onTv)
            ...list
          else
            FocusGroup(
              key: const ValueKey<String>('list'),
              id: '$group.list',
              kind: FocusGroupKind.list,
              order: 1,
              child: SliverMainAxisGroup(slivers: list),
            ),
        ],
        onPull: hasFailed || isSafeStart ? null : _check,
        pullLabel: l10n.checkForUpdates,
      ),
    );
  }

  /// An add-on that somebody adds becomes the last row, and the toast that names it
  /// stands at the page's end: the row comes to stand over it ([goTo]). In large text
  /// that toast is as high as two lines of its title, two of what it says and the
  /// button under them. Off a phone it stands higher over the edge.
  @override
  double get endRoom {
    if (onTv || _tab != StremioTab.addons) return 0;
    final NfTokens(:device, :spacing, :typography) = context.nf;
    final scaler = MediaQuery.textScalerOf(context);
    final toast = typography.isLarge(scaler)
        ? 4 * scaledLineHeight(scaler, typography.label) +
              buttonHeightOf(context) +
              spacing.s24
        : spacing.s64;
    return device == DeviceClass.phone ? toast : toast + spacing.s16;
  }

  void _toTab(StremioTab tab) {
    touched();
    _addons.show(tab);
  }

  /// From a TV's tab to what stands under it, which the next frame has: the kinds'
  /// chips, or the first row. The focus stays where neither is there yet.
  void _intoTab() => afterFrameFocus(() {
    if (!mounted) return;
    if (onTv && _hasKinds) {
      FocusEngine.of(context).requestEntry(_kinds);
    } else if (entryStop case final stop?) {
      focusStop(stop);
    }
  }, requestFrame: true);
}

/// The two tabs, each with how many it has, which they read by themselves.
class _Tabs extends ConsumerWidget {
  const _Tabs({
    required this.id,
    required this.line,
    required this.order,
    required this.onTv,
    required this.isSearched,
    required this.onSelected,
    required this.onEnter,
  });

  final String id;

  /// The group round them, and its place in the page's.
  final String line;
  final int order;

  final bool onTv;
  final bool Function(StremioTab tab, StremioRows rows) isSearched;
  final ValueChanged<StremioTab> onSelected;
  final VoidCallback onEnter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    int? count(StremioTab tab) => ref.watch(
      stremioPageControllerProvider.select(
        (page) =>
            page.rows.countIn(tab, isSearched: isSearched(tab, page.rows)),
      ),
    );
    final tabs = NfTabs(
      id: id,
      scrolls: true,
      tabs: [
        for (final tab in StremioTab.values)
          NfTab(
            id: tab.name,
            label: switch (tab) {
              StremioTab.addons => l10n.extAddonsTitle,
              StremioTab.discover => l10n.extDiscoverTitle,
            },
            count: count(tab),
          ),
      ],
      selected: ref.watch(
        stremioPageControllerProvider.select((page) => page.tab.name),
      ),
      onSelected: (id) => onSelected(StremioTab.values.byName(id)),
      onEnter: onEnter,
    );
    return onTv
        ? HubTvLine(id: line, order: order, child: tabs)
        : FocusGroup(
            id: line,
            kind: FocusGroupKind.list,
            order: order,
            child: tabs,
          );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Align(alignment: AlignmentDirectional.topStart, child: NfInfoNote(text));
}

/// A row with a name and a sign: "Add add-on", "Discover", "Retry".
class _BareRow extends StatelessWidget {
  const _BareRow({
    required this.name,
    required this.icon,
    required this.place,
    required this.onTap,
    required this.stopId,
    required this.order,
  });

  final String name;
  final IconData icon;
  final NfRowPlace place;
  final VoidCallback onTap;
  final String stopId;
  final int order;

  @override
  Widget build(BuildContext context) => NfExtensionRow(
    name: name,
    picture: Icon(icon, size: context.nf.sizes.rowEndIcon),
    place: place,
    onTap: onTap,
    stopId: stopId,
    order: order,
  );
}
