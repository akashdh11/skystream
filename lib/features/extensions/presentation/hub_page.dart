import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:nightfall/nightfall.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/settings/settings.dart'
    show PrefValue, SettingsBodyPlace, SettingsBodyRow;
import 'package:skystream/common/widgets/fill_remaining_sliver.dart';
import 'package:skystream/common/widgets/focus_follow.dart';
import 'package:skystream/common/widgets/page_place.dart';
import 'package:skystream/features/extensions/application/address_in_hand.dart';
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/application/hub_state.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/presentation/hub_card.dart';
import 'package:skystream/features/extensions/presentation/hub_head.dart';
import 'package:skystream/features/extensions/presentation/hub_layout.dart';
import 'package:skystream/features/extensions/presentation/add_repository_form.dart'
    show TakesAddressInHand;
import 'package:skystream/features/extensions/presentation/after_turn.dart';
import 'package:skystream/features/extensions/presentation/hub_list.dart';
import 'package:skystream/features/extensions/presentation/hub_opens.dart';
import 'package:skystream/features/extensions/presentation/hub_place.dart';
import 'package:skystream/features/extensions/presentation/hub_status_line.dart';
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/features/extensions/presentation/hub_tv.dart';
import 'package:skystream/features/settings/settings.dart' show settingSaver;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// A system's extension hub, as the page Settings shows for it (plan 6C, §4): all
/// that is installed as one row, and the repositories: those that something is
/// installed from, then the others (owner, 26 December 2026).
///
/// Settings gives the page its name, its Back and its group (contract 1, "A page
/// that draws itself"), and its header has how the extensions stand, the search,
/// "Check for updates" and "Add repository" (`hubHead`). In a narrow window the
/// first and the third stand over the rows. A TV has no header: there all of that
/// stands over the rows. Everything the page knows and does is
/// [HubController]'s; what stands on it is [HubLayout]'s, whose rows each read
/// themselves (`HubRowView`); and how it moves, and its keys, are
/// [HubListPage]'s.
///
/// A system that has a switch has it beside its name; on a phone and a TV it is
/// the page's first row, also when there is nothing else on it yet (plan 6D, R13).
///
/// **Beside what is open** (`HubHalf.list`) the page is a card with the
/// repositories to choose from: "All installed" stays over them, and with many of
/// them a search of their names.
///
/// How much is installed stands in the first frame that knows it, and still rows
/// stand where the repositories will, until their lists are read.
///
/// A repository has a page of its own, in this one's place or beside it, and so
/// has all that is installed (`RepositoryPage`). Coming back from one in its place
/// the focus is on the row it was opened from, or beside it when that went.
class ExtensionHubPage extends ConsumerStatefulWidget {
  const ExtensionHubPage({super.key, required this.hub});

  /// The row Settings asks for ([SettingsBodyRow]) to open the page with the form
  /// that adds a repository.
  static const String addRow = 'add';

  /// From how many repositories on the list beside what is open has a search of
  /// its own (the program lead, 26 December 2026: "more than about ten").
  static const int searchFrom = 11;

  final HubSystem hub;

  @override
  ConsumerState<ExtensionHubPage> createState() => _ExtensionHubPageState();
}

/// What stands on the page in place of its list.
enum _Instead { nothing, firstRun, failed, noMatch }

/// What the page builds itself from, beside its layout.
typedef _Frame = ({
  _Instead instead,
  bool isSafeStart,
  bool isOff,
  bool hasInstalled,
});

class _ExtensionHubPageState extends ConsumerState<ExtensionHubPage>
    with
        PagePlace<ExtensionHubPage>,
        HubTvWalk<ExtensionHubPage>,
        HubListPage<ExtensionHubPage> {
  /// Made as the page begins: beside what is open nothing asks for it, and
  /// [dispose] is too late to.
  late final TextEditingController _query;

  /// What is typed in the search of the repositories' names, beside what is open.
  final TextEditingController _names = TextEditingController();

  bool get _isList => half == HubHalf.list;

  @override
  TextEditingController get query => _isList ? _names : _query;

  @override
  HubSystem get hub => widget.hub;

  @override
  String get group => 'settings-${hub.system.name}';

  @override
  HubRows rowsIn(HubState state) => _isList ? _named(state.hub) : state.rows;

  /// The repositories of [rows] whose names have what is typed, as they were
  /// worked out last: each row of the list asks for them.
  HubRows _named(HubRows rows) {
    final typed = _names.text.trim().toLowerCase();
    if (typed.isEmpty) return rows;
    final last = _lastNamed;
    if (last != null && identical(last.of, rows) && last.typed == typed) {
      return last.rows;
    }
    final named = rows.repositoriesNamed(typed);
    _lastNamed = (of: rows, typed: typed, rows: named);
    return named;
  }

  ({HubRows of, String typed, HubRows rows})? _lastNamed;

  @override
  String queryIn(HubState state) => _isList
      ? _names.text
      : state.isResult
      ? state.query
      : '';

  @override
  int searchableIn(HubState state) =>
      _isList ? state.hub.countedRepositories : state.searchable;

  /// What is typed over the list is the page's own, and the list is built anew
  /// with it ([look]).
  @override
  ProviderListenable<String> get queryNow => _isList
      ? hubControllerProvider(hub).select((_) => _names.text)
      : super.queryNow;

  @override
  bool get asksForSearch => !onTv && !_isList;

  @override
  bool get hasSearch =>
      _frameOf(ref.read(hubControllerProvider(hub))).instead !=
          _Instead.firstRun &&
      searchableIn(ref.read(hubControllerProvider(hub))) > 0;

  @override
  bool get canSearch =>
      _isList ? _hasMany || _names.text.isNotEmpty : super.canSearch;

  /// Whether the repositories are so many that their list has a search.
  bool _hasMany = false;

  @override
  String searchHint(AppLocalizations l10n, int count) => _isList
      ? l10n.extSearchRepositories(count)
      : super.searchHint(l10n, count);

  @override
  String noMatch(AppLocalizations l10n, String query) =>
      _isList ? l10n.searchNoResultsFor(query) : super.noMatch(l10n, query);

  /// Whether the page says how the extensions stand: a narrow header has no line
  /// for it, where the words would break and push the rows down as they come.
  bool get hasStatusLine => onTv || !hubHeadIsWide(context);

  /// Whether the system's switch is a row of the page, off a TV: a phone's header
  /// has no room for it.
  bool _hasSwitch = false;

  @override
  bool get goesOnOver =>
      _hasSwitch && ref.read(hubControllerProvider(hub)).hub.installed > 0;

  /// The switch, which goes on with "All installed" in one card.
  @override
  Widget? overRowsOf(BuildContext context, int order) =>
      _hasSwitch && query.text.trim().isEmpty
      ? _SystemSwitch(
          hub: hub,
          switched: hub.switched!,
          stopId: '$group.switch',
          order: order,
          place: goesOnOver ? NfRowPlace.first : NfRowPlace.only,
        )
      : null;

  /// The first row: what has the focus as another one goes that was the last.
  @override
  String get handOnTo =>
      onTv || canSearch ? searchStop : '$group.${HubLayout.installedLine}.open';

  @override
  List<HubTvButton> bandButtons(AppLocalizations l10n, WidgetRef ref) {
    final (:canCheck, :isChecking, :canAdd) = ref.watch(
      hubControllerProvider(hub).select(
        (state) => (
          canCheck: state.canCheck,
          isChecking: state.isChecking,
          canAdd: !state.isSafeStart,
        ),
      ),
    );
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
          label: l10n.extAddRepository,
          icon: NfIcons.add,
          stopId: '$group.add',
          busy: false,
          onPressed: () => unawaited(addRepository(context)),
        ),
    ];
  }

  @override
  String get typedBefore => ref.read(hubControllerProvider(hub)).query;

  @override
  void look(String typed) {
    if (!_isList) return controller.search(typed);
    _keepNames();
    relay();
    // It says what was looked for, also where that finds as little as before.
    setState(() {});
  }

  /// A search of the whole hub goes on and ends beside the list too
  /// (`HubResults`).
  @override
  void halfChanged() {
    if (half == HubHalf.whole && _query.text != typedBefore) {
      _query.text = typedBefore;
    }
  }

  /// Keeps what is typed over the list for as long as Settings keeps what the page
  /// is scrolled to: the page is another one after a window was too narrow for the
  /// list ([SettingsBodyPlace.isBeside]).
  void _keepNames() =>
      PageStorage.maybeOf(context)
          ?.writeState(context, _names.text, identifier: _namesKept);

  String get _namesKept => '$group.names';

  /// After the switch on a TV, and after "All installed" over the list.
  @override
  int get searchOrder => 1;

  /// A TV starts on the switch while the system is off, for nothing works until
  /// it is on. Else it doesn't, where the page has anything else to press: two
  /// presses of OK too many would switch the whole system off. It starts on the
  /// first row, and without one on what stands in their place, which is the
  /// page's first stop where there is no switch. An empty hub in a start without
  /// extensions has the switch alone.
  @override
  String? get entryStop {
    if (!onTv || hub.switched == null) return super.entryStop;
    final state = ref.read(hubControllerProvider(hub));
    if (state.isOff) return '$group.switch';
    return super.entryStop ?? _insteadStop(state);
  }

  /// The first stop of what stands in the rows' place.
  String? _insteadStop(HubState state) => switch (_frameOf(state).instead) {
    _Instead.failed => '$group.retry',
    // Nothing can be added then, and the switch is all there is.
    _Instead.firstRun => state.isSafeStart ? null : '$group.add',
    _Instead.noMatch || _Instead.nothing => searchStop,
  };

  @override
  void scrolled({required bool atTop}) => controller.scrolled(atTop: atTop);

  @override
  void initState() {
    super.initState();
    if (PageStorage.maybeOf(context)?.readState(context, identifier: _namesKept)
        case final String typed) {
      _names.text = typed;
    }
    _query = TextEditingController(text: typedBefore);
    controller.opened();
    followRows();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (SettingsBodyPlace.of(context).chosen) controller.choose();
    final hasSwitch =
        !onTv &&
        half == HubHalf.whole &&
        hub.switched != null &&
        !hubHeadIsWide(context);
    if (hasSwitch != _hasSwitch) {
      _hasSwitch = hasSwitch;
      relay();
    }
    if (SettingsBodyRow.of(context) == ExtensionHubPage.addRow) {
      // Taken here, so that no second form opens with it ([TakesAddressInHand]).
      final address = ref.read(addressInHandProvider).take(hub.system) ?? '';
      // A route can't be opened while the page is built.
      afterFrameFocus(() {
        if (mounted) unawaited(_addFirst(address));
      }, requestFrame: true);
    }
    final ticking = TickerMode.getValuesNotifier(context);
    if (!identical(ticking, _ticking)) {
      _ticking?.removeListener(_tellShown);
      _ticking = ticking..addListener(_tellShown);
    }
    _tellShown();
  }

  /// Says whether the page is on the screen: its tickers rest in a tab that
  /// isn't shown and under a page that covers it, and go on under a sheet.
  ValueListenable<TickerModeData>? _ticking;

  /// Whether it was, and null before the page was first asked.
  bool? _isShown;

  void _tellShown() {
    final isShown = _ticking?.value.enabled ?? false;
    controller.shows(this, isShown: isShown);
    if (!isShown) waitsNoMore();
    if (isShown && _isShown != true) _comeBack(wasCovered: _isShown != null);
    _isShown = isShown;
  }

  /// Leads the focus to the row that a repository's page was opened from, or to
  /// the one beside it when that has gone. Beside the list of the sections the
  /// page was closed in this one's place, and Settings brings the focus to what
  /// is remembered here; over this one, it goes there by itself.
  void _comeBack({required bool wasCovered}) {
    final key = controller.takeReturn();
    // What was open beside it is still there, and has the focus.
    if (key == null || _isList) return;
    final stop = stopOfRow(key);
    FocusMemory.of(context)
        .remember(FocusMemory.routeKeyOf(context), group, stop);
    leaveAt(key);
    if (!focusShows) return;
    if (!wasCovered) return followTo(key);
    afterFrameFocus(() {
      if (mounted) focusStop(stop);
    });
  }

  @override
  void dispose() {
    _ticking?.removeListener(_tellShown);
    final hub = controller..goes(this);
    afterTurn(hub.left);
    _query.dispose();
    _names.dispose();
    super.dispose();
  }

  void _check() => unawaited(controller.check());

  /// "Add repository", with [address] in its form. Then the page of the one that
  /// was added opens, or of the only one that a collection brought. Of more than
  /// one, the first one's row comes into sight and takes the focus, and the
  /// collection's own when it brought none.
  @override
  Future<bool> addRepository(
    BuildContext context, {
    String address = '',
  }) async {
    touched();
    letGoOfSearch();
    final added = await HubOpens(context, ref, hub).add(address: address);
    if (added == null || !mounted) return false;
    // Another's results may leave it out.
    closeSearch();
    if (_isList) pages?.endSearch();
    added.length == 1 ? goTo(added.single) : goToFirstOf(added);
    return true;
  }

  /// Opens the form by itself, with [address] in it, unless this is a start
  /// without extensions, which can add none. Whether something came of it, as
  /// [addRepository].
  Future<bool> _addWith(String address) async {
    if (ref.read(hubControllerProvider(hub)).isSafeStart) return false;
    return addRepository(context, address: address);
  }

  /// [_addWith] as the page opens. The form came before anything on the page had
  /// the focus, so none is there to give it back to, and a TV would start on the
  /// search.
  Future<void> _addFirst(String address) async {
    if (await _addWith(address) || !mounted || !onTv) return;
    final stop =
        entryStop ?? _insteadStop(ref.read(hubControllerProvider(hub)));
    if (stop != null) {
      afterFrameFocus(() {
        if (mounted) focusStop(stop);
      }, requestFrame: true);
    }
  }

  /// A repository has a page (6C-8); a collection has none.
  @override
  bool opensInstead(HubRow row) {
    if (row is! HubRepositoryRow || row.isCollection || row.isFaded) {
      return false;
    }
    openPage(row.key);
    // Beside it the row is brought into sight as well.
    return !_isList;
  }

  @override
  Widget build(BuildContext context) => TakesAddressInHand(
    system: hub.system,
    onAddress: (_, address) => unawaited(_addWith(address)),
    child: pageWith(_page),
  );

  static _Frame _frameOf(HubState hub) => (
    instead: hub.hasFailed
        ? _Instead.failed
        : hub.rows.isFirstRun
        ? _Instead.firstRun
        : hub.rows.foundNothing
        ? _Instead.noMatch
        : _Instead.nothing,
    isSafeStart: hub.isSafeStart,
    isOff: hub.isOff,
    hasInstalled: hub.hub.installed > 0,
  );

  Widget _page(BuildContext context, double width) {
    final frame = ref.watch(hubControllerProvider(hub).select(_frameOf));
    if (_isList) return _list(context, width, frame);
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.nf.spacing;
    final column = columnIn(context, width);
    // Whether what stands in the rows' place has the page to itself.
    final isAlone = switch (frame.instead) {
      _Instead.failed || _Instead.firstRun => true,
      _Instead.noMatch || _Instead.nothing => false,
    };
    final sides = ShellInsets.sidesOf(context);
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
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (hub.switched case final switched?
                        when onTv || isAlone && _hasSwitch)
                      Padding(
                        // The first card of a page stands clear of its header,
                        // as in the rest of Settings.
                        padding: EdgeInsets.only(
                          top: onTv ? 0 : spacing.s16,
                          bottom: spacing.s16,
                        ),
                        child: _SystemSwitch(
                          hub: hub,
                          switched: switched,
                          stopId: '$group.switch',
                          order: 0,
                        ),
                      ),
                    if (frame.isSafeStart || !isAlone && hasStatusLine)
                      HubStatusLine(
                        hub: hub,
                        stopId: '$group.check',
                        order: 0,
                        width: column.width,
                        onCheck: onTv ? null : _check,
                      ),
                    // Clear of the line under the page's name.
                    if (!isAlone && !hasStatusLine)
                      SizedBox(height: spacing.s12),
                  ],
                ),
              ),
            ),
          ),
          if (isAlone)
            FillRemainingSliver(
              key: const ValueKey<String>('alone'),
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  start: sides.start + spacing.gutter,
                  end: sides.end + spacing.gutter,
                  bottom: column.bottom + spacing.s24,
                ),
                child: Center(child: _alone(l10n, frame)),
              ),
            )
          else
            ...listSlivers(
              context,
              column,
              foundNothing: frame.instead == _Instead.noMatch,
            ),
        ],
        onPull: isAlone || frame.isSafeStart || frame.isOff ? null : _check,
        pullLabel: l10n.checkForUpdates,
      ),
    );
  }

  /// The repositories to choose from, in a card as high as they need: "All
  /// installed" and the search stay over them.
  Widget _list(BuildContext context, double width, _Frame frame) {
    final column = columnIn(context, width);
    final many = ref.watch(
      hubControllerProvider(hub).select((state) => state.hub.repositories),
    );
    _hasMany = many >= ExtensionHubPage.searchFrom;
    final tokens = context.nf;
    final rim = tokens.sizes.hairline + tokens.sizes.groupPadding;
    final foundNothing = rowsIn(ref.read(hubControllerProvider(hub)))
        .foundNothing;
    _overList = rim + _overHeight(context, frame);
    final list = foundNothing
        ? double.infinity
        : linesHeight(context, column.width);
    return LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: AlignmentDirectional.topStart,
        child: SizedBox(
          width: width,
          height: math.min(
            constraints.maxHeight,
            coverOf(context) + list + rim,
          ),
          child: HubCard(
            child: RevealInsets(
              child: scrollWith([
                pageStart,
                if (frame.hasInstalled)
                  PinnedHeaderSliver(
                    key: const ValueKey<String>('installed'),
                    child: ColoredBox(
                      color: tokens.colors.surface1,
                      child: Padding(
                        padding: column.insets.add(
                          EdgeInsets.only(top: rim, bottom: _underInstalled),
                        ),
                        child: HubInstalledRow(
                          hub: hub,
                          stopId: '$group.${HubLayout.installedLine}.open',
                          order: 0,
                          onTap: openInstalled,
                          isBeside: true,
                        ),
                      ),
                    ),
                  )
                else
                  SliverToBoxAdapter(child: SizedBox(height: rim)),
                ...listSlivers(context, column, foundNothing: foundNothing),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  /// How much of the list's top what stays over the search covers, and where it
  /// is not there, the card's edge.
  double _overList = 0;

  @override
  double coverOf(BuildContext context) =>
      super.coverOf(context) + (_isList ? _overList : 0);

  /// How high what stays over the search is.
  double _overHeight(BuildContext context, _Frame frame) => frame.hasInstalled
      ? HubInstalledRow.shape.extentIn(
              context.nf,
              MediaQuery.textScalerOf(context),
              FormFactor.of(context).window,
              NfRowPlace.only,
              frame: NfRowFrame.none,
            ) +
            _underInstalled
      : 0;

  /// Between "All installed", which is lit while it is open, and the first
  /// caption: the search stands there where there is one.
  double get _underInstalled => canSearch ? 0 : context.nf.spacing.s12;

  Widget _alone(AppLocalizations l10n, _Frame frame) => switch (frame.instead) {
    _Instead.failed => HubGroupFailed(group: group, onRetry: controller.retry),
    _ => Builder(
      builder: (context) => NfEmptyState(
        claimFocus: false,
        icon: NfIcons.puzzle,
        title: HubTexts.of(l10n, hub).firstRun.title,
        body: HubTexts.of(l10n, hub).firstRun.body,
        primary: frame.isSafeStart
            ? null
            : NfAction(
                label: l10n.extAddRepository,
                icon: NfIcons.add,
                onPressed: () => unawaited(addRepository(context)),
                stopId: '$group.add',
              ),
      ),
    ),
  };
}

/// The row that switches the whole system on and off. It shows what was pressed
/// at once, and says so when that can't be kept, as every row of Settings does.
class _SystemSwitch extends ConsumerWidget {
  const _SystemSwitch({
    required this.hub,
    required this.switched,
    required this.stopId,
    required this.order,
    this.place = NfRowPlace.only,
  });

  final HubSystem hub;
  final PrefValue<bool> switched;
  final String stopId;
  final int order;
  final NfRowPlace place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOn = ref.watch(switched.shown);
    final (:title, :line) = HubTexts.of(
      AppLocalizations.of(context)!,
      hub,
    ).systemSwitch(isOn: isOn);
    return NfRow.toggle(
      title: title,
      line: line,
      value: isOn,
      onChanged: settingSaver(
        context,
        switched,
        rowId: '${hub.system.name}.switch',
      ),
      place: place,
      stopId: stopId,
      order: order,
    );
  }
}
