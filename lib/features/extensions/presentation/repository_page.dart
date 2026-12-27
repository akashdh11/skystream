import 'dart:async' show scheduleMicrotask, unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/rendering.dart'
    show RenderSliverToBoxAdapter, SliverGeometry;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:nightfall/nightfall.dart';
import 'package:sky_extensions/sky_extensions.dart' show ShelfRepository;
import 'package:skystream/common/extensions/extension_shelves.dart';
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/settings/settings.dart' show SettingsBodyPlace;
import 'package:skystream/common/widgets/fill_remaining_sliver.dart';
import 'package:skystream/common/widgets/page_place.dart';
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/application/hub_state.dart';
import 'package:skystream/features/extensions/application/install_all.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart'
    show HubName;
import 'package:skystream/features/extensions/domain/hub_filter.dart'
    show HubFacets, HubFilter;
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/presentation/after_turn.dart';
import 'package:skystream/features/extensions/presentation/fault_text.dart'
    show githubProxyOn;
import 'package:skystream/features/extensions/presentation/hub_columns.dart';
import 'package:skystream/features/extensions/presentation/hub_filters.dart';
import 'package:skystream/features/extensions/presentation/hub_list.dart';
import 'package:skystream/features/extensions/presentation/hub_opens.dart';
import 'package:skystream/features/extensions/presentation/hub_place.dart';
import 'package:skystream/features/extensions/presentation/hub_row.dart'
    show monogramOf;
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/features/extensions/presentation/hub_tv.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The page of one repository, in Settings under its system's hub (plan 6C-8):
/// what it is, how its list stands, "Install all", and the extensions that it
/// lists. **With [RepositoryPage.installed] it is the page of all that is
/// installed,** wherever it is from: those extensions, with nothing over them.
///
/// Its place holds the repository's [token] and never its address
/// (`settings-skystream-<token>`). Settings gives it its name, its Back and its
/// group, as it does the hub. **It closes to the hub** when no repository has the
/// token, once the shelf knows all of them, when its repository goes, and when
/// nothing is installed.
///
/// A long list has a search, which the page's header opens, and chips that narrow
/// it ([HubFilters]).
///
/// **Beside the repositories** (`HubHalf.open`) the page is a card, with the
/// repository's name and its buttons at the top. There the search of the whole hub
/// takes the card's place, and it has none of its own.
///
/// While the shelf isn't read the page can't be scrolled, so that a place that
/// is restored finds its rows before its offset is asked for.
///
/// What is new here counts as seen once the person has the rows before them; the
/// marks stay until the page is left (`HubController.sawRepository`). "Install
/// all" is [InstallAll]'s, which goes on without the page and says here how far
/// it is; how it ended is a toast only if the page has gone by then (6C-R14).
class RepositoryPage extends ConsumerStatefulWidget {
  const RepositoryPage({super.key, required this.hub, required this.token});

  final HubSystem hub;
  final String token;

  /// The [token] of the page of all that is installed.
  static const String installed = HubRepositoryPage.installed;

  /// Whether [part], the last part of a place, can be a page's [token]: a
  /// repository's (`shelfTokenOf`), or [installed].
  static bool isPage(String part) => part == installed || _token.hasMatch(part);

  static final RegExp _token = RegExp(r'^[0-9a-f]{16}$');

  /// From how many extensions on the page has a search and its chips.
  static const int searchFrom = 13;

  @override
  ConsumerState<RepositoryPage> createState() => _RepositoryPageState();
}

/// What the page of the repository with the token [token] is called, in Settings'
/// header over it: what it calls itself, else where it is. Settings asks, and
/// [watch]es for it. All that is installed has the name of its row.
String repositoryTitle(
  AppLocalizations l10n,
  T Function<T>(ProviderListenable<T> provider) watch, {
  required HubSystem hub,
  required String token,
}) {
  if (token == RepositoryPage.installed) {
    return HubTexts.of(l10n, hub).installedTitle;
  }
  final name = watch(
    extensionShelfProvider(hub.system).select((shelf) {
      for (final one
          in shelf.value?.repositories ?? const <ShelfRepository>[]) {
        if (one.token == token) return HubName.of(one).shown;
      }
      return null;
    }),
  );
  return name == null
      ? l10n.repositoryGeneric
      : HubTexts.of(l10n, hub).named(name);
}

/// What the page builds itself from, beside its layout.
typedef _Frame = ({
  bool isKnown,
  bool hasFailed,
  bool canSearch,
  bool canNarrow,
  bool foundNothing,
  bool canCheck,
});

/// A page with a menu of its own, which stands in Settings' header where the page
/// is no card.
abstract interface class RepositoryOptions {
  /// Opens the menu under [button].
  Future<void> showOptions(BuildContext button);
}

class _RepositoryPageState extends ConsumerState<RepositoryPage>
    with
        RestorationMixin<RepositoryPage>,
        PagePlace<RepositoryPage>,
        HubTvWalk<RepositoryPage>,
        HubListPage<RepositoryPage>
    implements RepositoryOptions {
  /// What the page shows until the hub's state has it: Riverpod lets nobody
  /// write that while the page is being built.
  late HubRepositoryPage _page;

  late final TextEditingController _query = TextEditingController(
    text: typedBefore,
  );

  @override
  TextEditingController get query => _query;

  /// What is typed in the search, for one who comes back after the system ended
  /// the app.
  final RestorableString _typed = RestorableString('');

  @override
  String get restorationId => '$group.search';

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_typed, 'typed');
    if (_typed.value.isNotEmpty && _query.text.isEmpty) {
      _query.text = _typed.value;
      searchIsRestored();
      // Riverpod lets nobody write while the page is being built.
      scheduleMicrotask(() {
        if (mounted) look(_query.text);
      });
    } else {
      _typed.value = _query.text;
    }
    _query
      ..removeListener(_noteTyped)
      ..addListener(_noteTyped);
  }

  void _noteTyped() => _typed.value = _query.text;

  @override
  HubSystem get hub => widget.hub;

  @override
  String get group => 'settings-${hub.system.name}-${widget.token}';

  @override
  String get repository => widget.token;

  HubRepositoryPage _pageIn(HubState state) => switch (state.repository) {
    final page? when page.token == widget.token => page,
    _ => _page,
  };

  @override
  HubRows rowsIn(HubState state) => _pageIn(state).rows;

  @override
  String queryIn(HubState state) => _pageIn(state).query;

  @override
  int searchableIn(HubState state) => _pageIn(state).listed;

  @override
  String get typedBefore => controller.typedInRepository();

  @override
  void look(String typed) => controller.searchRepository(typed);

  /// After what stands over the list.
  @override
  int get searchOrder => _Head.stops;

  bool get _isInstalled => widget.token == RepositoryPage.installed;

  @override
  void scrolled({required bool atTop}) => controller.pageScrolled(atTop: atTop);

  /// "Install all" keeps the focus also when there is nothing left to install.
  @override
  String get handOnTo =>
      canSearch || _isInstalled ? searchStop : '$group.install-all';

  @override
  bool get asksForSearch => !onTv;

  @override
  bool get hasSearch => _isLong && !isCarded;

  /// With no row there is what can be done about that first. While its rows are
  /// only being read, as right after the repository was added, the focus waits on
  /// the page's first stop, and goes on to them.
  @override
  String? get entryStop =>
      super.entryStop ??
      (_isInstalled || _page.isComing
          ? null
          : _page.row?.control is HubWay
          ? '$group.way'
          : '$group.refresh');

  /// On a TV the arrows come from the rows to the chips, else to the search, else
  /// to the buttons.
  @override
  String get overRows => _hasChips
      ? HubFilters.idIn(group)
      : canSearch
      ? bandId
      : _isInstalled
      ? tvGroup
      : '$group.toolbar';

  bool _isLong = false;
  bool _hasChips = false;

  /// What stands over the rows, for as long as the page is open; null before the
  /// first of them.
  ({bool search, bool chips})? _over;

  @override
  void clearAll() {
    super.clearAll();
    controller.filterPage(HubFilter.none);
  }

  @override
  Widget? overRowsOf(BuildContext context, int order) => _hasChips
      ? HubFilters(
          hub: hub,
          pageIn: _pageIn,
          group: group,
          order: order,
          isCarded: isCarded,
        )
      : null;

  @override
  bool get canSearch => onTv ? _isLong : super.canSearch;

  @override
  int columnsFor(double width) => isCarded ? HubColumns.countIn(width) : 1;

  late final InstallAll _installAll = ref.read(
    installAllProvider(hub.system).notifier,
  );

  @override
  void initState() {
    super.initState();
    controller.opened();
    _page = controller.openRepository(widget.token);
    followRows();
    ref.listenManual(hubControllerProvider(hub).select(_pageIn), (_, page) {
      _page = page;
      _follow();
    });
  }

  /// What the page does by itself as things change: it closes when there is
  /// nothing left to show, and what is new counts as seen while it is shown.
  void _follow() {
    if (!mounted) return;
    if (_page.isGone || (_page.row?.isCollection ?? false)) return _close();
    if (_isChosen && _isShown && _isAskedFor && _page.listed > 0) {
      unawaited(controller.sawRepository());
    }
  }

  bool _isChosen = false;
  bool _isShown = false;

  /// Whether the person opened it, and it isn't there by itself.
  bool _isAskedFor = true;
  bool _isClosing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isChosen = SettingsBodyPlace.of(context).chosen;
    _isAskedFor = HubPlace.maybeOf(context)?.isAskedFor ?? true;
    if (_isChosen) controller.choose();
    final ticking = TickerMode.getValuesNotifier(context);
    if (!identical(ticking, _ticking)) {
      _ticking?.removeListener(_tellShown);
      _ticking = ticking..addListener(_tellShown);
    }
    _tellShown();
  }

  /// As the hub's page has it.
  ValueListenable<TickerModeData>? _ticking;

  void _tellShown() {
    _isShown = _ticking?.value.enabled ?? false;
    controller.shows(this, of: widget.token, isShown: _isShown);
    _installAll.shows(this, widget.token, isShown: _isShown);
    // Settings and the hub are being built too: neither can be told anything
    // now. The rows have been drawn by then.
    if (_isShown) scheduleMicrotask(_follow);
  }

  @override
  void dispose() {
    _ticking?.removeListener(_tellShown);
    final (hub, all, token) = (
      controller..goes(this),
      _installAll,
      widget.token,
    );
    afterTurn(() {
      all.shows(this, token, isShown: false);
      hub
        ..closeRepository(token)
        ..left(of: token);
    });
    _query.dispose();
    _typed.dispose();
    super.dispose();
  }

  /// Back to the hub, once.
  void _close({String? beside}) {
    if (_isClosing) return;
    _isClosing = true;
    pages?.close(widget.token, beside: beside);
  }

  // What the head asks for.

  void _refresh() => unawaited(
    controller.check(repository: _isInstalled ? null : widget.token),
  );

  /// Installs all, and says how that ended if nobody sees it here any more: the
  /// page may be gone by then, so nothing of it is asked after the wait.
  Future<void> _startAll() async {
    controller.touched();
    final url = controller.urlOf(widget.token);
    if (url == null) return;
    final toasts = NfToasts.of(context);
    final texts = HubTexts.of(AppLocalizations.of(context)!, hub);
    final all = _installAll, token = widget.token;
    final end = await all.start(
      repository: token,
      url: url,
      of: _page.toInstall,
      leftOut: _page.elsewhere,
    );
    if (end == null || all.isShown(token)) return;
    toasts.show(
      NfToast(
        texts.installAll(end),
        kind: end.failed > 0 ? NfToastKind.error : NfToastKind.success,
      ),
    );
  }

  /// Switches all its extensions on or off, and says how many that switched: the
  /// rows say it one by one, and most of them aren't in sight.
  Future<void> _switchAll(
    bool on, {
    required NfToasts toasts,
    required HubTexts texts,
  }) async {
    final done = await controller.setAllEnabled(widget.token, on);
    if (done == null) return;
    final (:count, :error) = done;
    toasts.show(
      error == null
          ? NfToast(
              texts.switchedAll(on: on, count: count),
              kind: NfToastKind.success,
            )
          : NfToast(texts.reason(error.fault), kind: NfToastKind.error),
    );
  }

  /// Asks for [row], this page's repository, to go. The page may have gone by the
  /// time that is chosen in its menu, from beside the list of a window that is too
  /// narrow for both now.
  Future<void> _remove(HubOpens opens, HubRepositoryRow row) async {
    controller.touched();
    if (mounted) letGoOfSearch();
    // The page closes as its repository goes, which can be before the answer.
    final beside = controller.rowBeside(widget.token);
    if (mounted && !isCarded) controller.returnTo(beside);
    final isGone = await opens.remove(row, saysGone: true);
    if (!mounted) return;
    if (isGone) return _close(beside: beside);
    if (!_isClosing && !isCarded) controller.returnTo(widget.token);
  }

  /// What else can be done with the whole repository, in a menu under [button].
  @override
  Future<void> showOptions(BuildContext button) async {
    final state = ref.read(hubControllerProvider(hub));
    final page = _pageIn(state), row = _page.row;
    if (row == null) return;
    controller.touched();
    final l10n = AppLocalizations.of(context)!;
    final texts = HubTexts.of(l10n, hub), toasts = NfToasts.of(context);
    final opens = HubOpens(context, ref, hub);
    final act = await showNfMenu<VoidCallback>(
      button,
      title: texts.named(texts.nameOf(row)),
      actions: [
        // It works always, as everything does that takes away.
        if (page.listed > 0 && !hub.installs && page.there > 0)
          NfMenuAction(
            label: l10n.extTurnAllOff,
            value: () =>
                unawaited(_switchAll(false, toasts: toasts, texts: texts)),
            icon: Icons.toggle_off_outlined,
          ),
        if (!state.isSafeStart && !state.isOff && row.control is! HubBusy)
          NfMenuAction(
            label: l10n.refreshRepository,
            value: _refresh,
            icon: NfIcons.refresh,
          ),
        NfMenuAction(
          label: l10n.cloudStreamRemove,
          value: () => unawaited(_remove(opens, row)),
          icon: NfIcons.trash,
          danger: true,
        ),
      ],
    );
    act?.call();
  }

  @override
  Widget build(BuildContext context) => pageWith(_view);

  _Frame _frameOf(HubState state) {
    final page = _pageIn(state);
    // What stands over the rows is there with the first of them or not at all:
    // later it would push them down under the finger.
    if (page.listed > 0) {
      final isLong = page.listed >= RepositoryPage.searchFrom;
      _over ??= (
        search: isLong,
        chips: isLong && (!_isInstalled || page.facets != const HubFacets()),
      );
    }
    final isNarrowed = !page.filter.isNone;
    return (
      isKnown: page.isKnown,
      hasFailed: state.hasFailed,
      canSearch:
          (_over?.search ?? false) || page.query.isNotEmpty || isNarrowed,
      canNarrow: (_over?.chips ?? false) || isNarrowed,
      foundNothing: page.rows.foundNothing,
      canCheck: !state.isSafeStart && !state.isOff,
    );
  }

  Widget _view(BuildContext context, double width) {
    final frame = ref.watch(hubControllerProvider(hub).select(_frameOf));
    _isLong = frame.canSearch;
    _hasChips = frame.canNarrow;
    final l10n = AppLocalizations.of(context)!;
    final column = columnIn(context, width);
    if (!frame.isKnown && frame.hasFailed) {
      // It scrolls: large letters need more than a phone on its side has.
      return scrollWith([
        FillRemainingSliver(
          key: const ValueKey<String>('failed'),
          child: Padding(
            padding: column.insets,
            child: Center(
              child: HubGroupFailed(group: group, onRetry: controller.retry),
            ),
          ),
        ),
      ]);
    }
    if (!frame.isKnown) {
      return Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: column.insets,
          child: ExcludeSemantics(
            child: SizedBox(width: column.width, child: const _StillHead()),
          ),
        ),
      );
    }
    // The engine takes off by itself what is pinned to the page's top.
    return RevealInsets(
      bottom: column.bottom,
      child: scrollWith(
        [
          SliverPadding(
            padding: column.insets,
            sliver: _KeptHead(
              key: const ValueKey<String>('head'),
              opened: _opened,
              child: KeyedSubtree(
                key: pageHeader,
                child: _isInstalled
                    ? _InstalledHead(hub: hub, isCard: isCarded)
                    : _Head(
                        hub: hub,
                        token: widget.token,
                        pageIn: _pageIn,
                        group: group,
                        width: column.width,
                        isCard: isCarded,
                        isOpen: _isOpen,
                        onMore: () => setState(() {
                          _isOpen = !_isOpen;
                          _opened++;
                        }),
                        onInstallAll: () => unawaited(_startAll()),
                        onStop: () => _installAll.stop(widget.token),
                        onSwitchAll: (on) => unawaited(
                          _switchAll(
                            on,
                            toasts: NfToasts.of(context),
                            texts: HubTexts.of(l10n, hub),
                          ),
                        ),
                        onRefresh: _refresh,
                        onRemove: (context) {
                          if (_page.row case final row?) {
                            unawaited(
                              _remove(HubOpens(context, ref, hub), row),
                            );
                          }
                        },
                        onOptions: (button) => unawaited(showOptions(button)),
                      ),
              ),
            ),
          ),
          ...listSlivers(context, column, foundNothing: frame.foundNothing),
        ],
        onPull: frame.canCheck && !isCarded ? _refresh : null,
        pullLabel: _isInstalled ? l10n.checkForUpdates : l10n.refreshRepository,
      ),
    );
  }

  /// Whether the whole description shows, and how often the person asked for
  /// more of it, or less.
  bool _isOpen = false;
  int _opened = 0;
}

/// What stands over the rows: what the repository says of itself, where it is,
/// how its list stands and why it couldn't be read, and what can be done with
/// all of it.
///
/// It reads all that by itself, so a step of a check or of "Install all" draws
/// this and one row.
class _Head extends ConsumerStatefulWidget {
  const _Head({
    required this.hub,
    required this.token,
    required this.pageIn,
    required this.group,
    required this.width,
    required this.isCard,
    required this.isOpen,
    required this.onMore,
    required this.onInstallAll,
    required this.onStop,
    required this.onSwitchAll,
    required this.onRefresh,
    required this.onRemove,
    required this.onOptions,
  });

  final HubSystem hub;
  final String token;
  final HubRepositoryPage Function(HubState state) pageIn;
  final String group;
  final double width;

  /// Whether it is the top of a card, which says the repository's name and has
  /// its menu. Over a page of its own both are in Settings' header.
  final bool isCard;
  final bool isOpen;
  final VoidCallback onMore;
  final VoidCallback onInstallAll;
  final VoidCallback onStop;

  /// "Turn all on" and "Turn all off", where nothing is installed one by one.
  final ValueChanged<bool> onSwitchAll;
  final VoidCallback onRefresh;
  final void Function(BuildContext context) onRemove;
  final void Function(BuildContext button) onOptions;

  /// How many places its stops have in the page's group.
  static const int stops = 6;

  @override
  ConsumerState<_Head> createState() => _HeadState();
}

class _HeadState extends ConsumerState<_Head> {
  HubSystem get hub => widget.hub;
  String get token => widget.token;
  HubRepositoryPage Function(HubState state) get pageIn => widget.pageIn;
  String get group => widget.group;
  double get width =>
      widget.isCard ? widget.width - 2 * _cardInset : widget.width;

  static const double _cardInset = HubFilters.cardInset;
  static const double _cardTile = 52;
  bool get isOpen => widget.isOpen;
  VoidCallback get onMore => widget.onMore;
  VoidCallback get onInstallAll => widget.onInstallAll;
  VoidCallback get onStop => widget.onStop;
  ValueChanged<bool> get onSwitchAll => widget.onSwitchAll;
  VoidCallback get onRefresh => widget.onRefresh;
  void Function(BuildContext context) get onRemove => widget.onRemove;

  /// The row as it was before anything was at work on it. Its button stays
  /// while that runs, and keeps the focus: "Try again" that went as it was
  /// pressed would leave the focus on "Remove" (plan 6C, §5).
  HubRepositoryRow? _calm;

  @override
  Widget build(BuildContext context) {
    final provider = hubControllerProvider(hub);
    final row = ref.watch(provider.select((state) => pageIn(state).row));
    if (row == null) return const SizedBox.shrink();
    final isReading = ref.watch(
      provider.select((state) => pageIn(state).rows.isReading),
    );
    final isSafeStart = ref.watch(
      provider.select((state) => state.isSafeStart),
    );
    final isOff = ref.watch(provider.select((state) => state.isOff));
    final all = ref.watch(
      installAllProvider(hub.system).select((state) => state[token]),
    );
    final elsewhere = ref.watch(
      provider.select((state) => pageIn(state).elsewhere),
    );
    final l10n = AppLocalizations.of(context)!;
    final texts = HubTexts.of(l10n, hub);
    final offersProxy = !ref.watch(githubProxyOn);
    final line = isReading
        ? l10n.extHubChecking
        // By its words, which most minutes don't change.
        : ref.watch(
            hubMinuteProvider.select(
              (now) => texts.repositoryLine(row, now, whole: true),
            ),
          );
    final tokens = context.nf;
    final NfTokens(:colors, :spacing, :typography) = tokens;
    final quiet = typography.caption.copyWith(color: colors.text2);
    final place = [
      if (row.name.place case final place? when place != row.name.shown)
        texts.named(place),
      if (row.addedBy case final by?) l10n.extAddedBy(texts.named(by)),
      if (row.from case final from?) l10n.extRepoFrom(texts.named(from)),
    ].join(' · ');
    final said = switch (all) {
      final count? => texts.installAll(count),
      null when elsewhere > 0 => l10n.extCountElsewhere(elsewhere),
      null => null,
    };
    final reason = texts.listFault(row, githubProxy: offersProxy);
    final isBusy = row.control is HubBusy;
    if (!isBusy) _calm = row;
    final way = switch (_calm) {
      final calm? when !isSafeStart => texts.control(calm),
      _ => null,
    };
    final isTv = tokens.device == DeviceClass.tv;
    // A TV's arrows go by the order of the lines, and take each as one.
    Widget inLine(String id, int order, Widget child) => isTv
        ? HubTvLine(
            key: ValueKey<String>(id),
            id: '$group.$id',
            order: order,
            child: child,
          )
        : child;
    final acts = _acts(
      context,
      l10n,
      row,
      all,
      isSafeStart: isSafeStart,
      isOff: isOff,
    );
    final isCard = widget.isCard;
    // With little room the buttons stand under the words.
    final isRoomy = isCard && width >= 560;
    final toolbar = isTv
        ? inLine('toolbar', 2, acts)
        // They stand side by side, so Left and Right walk them. A focus that
        // comes from above or below lands on the first, never on Remove.
        : FocusGroup(
            id: '$group.toolbar',
            kind: FocusGroupKind.row,
            entry: FocusEntry.first,
            order: 2,
            child: acts,
          );
    Widget words(double width) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isCard)
          Semantics(
            container: true,
            header: true,
            headingLevel: 2,
            child: Text(
              texts.named(texts.nameOf(row)),
              key: ValueKey<String>('$group.name'),
              style: typography.titleM.copyWith(color: colors.text1),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        if (row.description?.trim() case final text? when text.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(bottom: isCard ? 0 : spacing.s8),
            child: inLine(
              'more-line',
              0,
              _Description(
                text,
                width: width,
                isOpen: isOpen,
                // Opened here it could be longer than the screen, and a remote
                // has no way to what lies between two buttons.
                onMore: isTv
                    ? () => unawaited(
                        showHubTvText(
                          context,
                          title: texts.named(texts.nameOf(row)),
                          stopId: '$group.description',
                          text: text,
                        ),
                      )
                    : onMore,
                stopId: '$group.more',
                order: 0,
              ),
            ),
          ),
        if (place.isNotEmpty) Text(place, style: quiet),
        Semantics(
          container: true,
          liveRegion: isReading || isBusy,
          child: Text(line, style: quiet),
        ),
        if (said != null)
          Semantics(
            container: true,
            // How it goes on is heard as it begins and ends, not at each one.
            liveRegion: all != null,
            label: all == null || all.isOver ? null : l10n.extRowInstalling,
            excludeSemantics: all != null && !all.isOver,
            child: Text(
              said,
              key: ValueKey<String>('$group.install-all.status'),
              style: quiet.copyWith(
                color: all != null && !all.isOver ? colors.text1 : colors.text2,
              ),
            ),
          ),
      ],
    );
    return Padding(
      padding: isCard
          ? const EdgeInsets.fromLTRB(
              _cardInset,
              _cardInset + 4,
              _cardInset,
              _cardInset + 4,
            )
          : EdgeInsets.only(top: spacing.s8, bottom: spacing.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isCard)
            LayoutBuilder(
              builder: (context, constraints) => Row(
                crossAxisAlignment: isRoomy && row.description == null
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
                children: [
                  NfExtensionTile(
                    monogram: monogramOf(texts.nameOf(row)),
                    side: _cardTile,
                  ),
                  SizedBox(width: spacing.s16),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) =>
                          words(constraints.maxWidth),
                    ),
                  ),
                  if (isRoomy) ...[
                    SizedBox(width: spacing.s16),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth / 2,
                      ),
                      child: toolbar,
                    ),
                  ],
                ],
              ),
            )
          else
            words(width),
          if (isSafeStart) ...[
            SizedBox(height: spacing.s8),
            NfInfoNote(l10n.extensionsOffThisLaunch),
          ] else if (isOff) ...[
            SizedBox(height: spacing.s8),
            NfInfoNote(texts.systemIsOff),
          ],
          if (reason != null) ...[
            SizedBox(height: spacing.s8),
            // Merged: the note is a node of its own, and a live one without words
            // says nothing.
            MergeSemantics(
              child: Semantics(
                liveRegion: true,
                child: NfInfoNote(reason, icon: NfIcons.alert),
              ),
            ),
          ],
          if (way case (label: final label?, :final name)) ...[
            SizedBox(height: spacing.s8),
            inLine(
              'way-line',
              1,
              NfButton(
                label: label,
                semanticLabel: name,
                busy: isBusy,
                onPressed: isOff
                    ? null
                    : () => HubOpens(context, ref, hub).control(row),
                stopId: '$group.way',
                // Before the buttons: when it goes, the focus goes on to them,
                // and not back to "Remove".
                order: 1,
              ),
            ),
          ],
          if (!isRoomy) ...[SizedBox(height: spacing.s16), toolbar],
        ],
      ),
    );
  }

  /// "Install all" and what goes on while it runs, or "Turn all on". The rest is
  /// in a menu: beside it in a card, else in the page's header, which a TV
  /// hasn't. A TV has all of it in a line where that fits.
  Widget _acts(
    BuildContext context,
    AppLocalizations l10n,
    HubRepositoryRow row,
    InstallAllCount? all, {
    required bool isSafeStart,
    required bool isOff,
  }) {
    final spacing = context.nf.spacing;
    final (:toInstall, :installing, :on, :listed) = ref.watch(
      hubControllerProvider(hub).select((state) {
        final page = pageIn(state);
        return (
          toInstall: page.toInstall.length,
          installing: page.installing,
          on: page.there,
          listed: page.listed,
        );
      }),
    );
    final isBusy = row.control is HubBusy;
    final runs = all != null && !all.isOver && !all.isStopped;
    final (label, onPressed) = switch (null) {
      _ when !hub.installs => (
        l10n.extTurnAllOn,
        isOff || toInstall == 0 ? null : () => onSwitchAll(true),
      ),
      _ when runs => (l10n.extStop, onStop),
      _ when toInstall > 0 => (
        l10n.extInstallAll(toInstall),
        isOff ? null : onInstallAll,
      ),
      // What "Stop" let finish, and what the person installs one by one.
      _ when installing > 0 => (l10n.extInstallAll(installing), null),
      _ => (l10n.extAllInstalled, null),
    };
    final main = listed == 0 || isSafeStart
        ? null
        : NfButton(
            // It comes and goes before Refresh, which keeps its place, and the
            // focus with it.
            key: const ValueKey<String>('install-all'),
            label: label,
            // In a card the white is for "Add repository", over it.
            style: widget.isCard ? NfButtonStyle.tonal : NfButtonStyle.filled,
            icon: runs || onPressed == null || !hub.installs
                ? null
                : NfIcons.download,
            onPressed: onPressed,
            // It has the focus as the last one is installed, or switched on.
            focusableWhenOff: !isOff,
            stopId: '$group.install-all',
            order: 1,
          );
    final refresh = isSafeStart
        ? null
        : NfButton(
            key: const ValueKey<String>('refresh'),
            label: l10n.refreshRepository,
            icon: NfIcons.refresh,
            busy: isBusy,
            onPressed: isOff ? null : onRefresh,
            stopId: '$group.refresh',
            order: 3,
          );
    // It works always, as everything does that takes away.
    final turnsOff = listed > 0 && !hub.installs;
    final isTv = context.nf.device == DeviceClass.tv;
    final double needed = isTv
        ? [
            if (main != null) NfButton.widthOf(context, label, icon: true),
            if (turnsOff) NfButton.widthOf(context, l10n.extTurnAllOff),
            if (!isSafeStart)
              NfButton.widthOf(context, l10n.refreshRepository, icon: true),
            NfButton.widthOf(context, l10n.cloudStreamRemove, icon: true),
          ].fold(0, (sum, one) => sum + one + spacing.s12)
        : 0;
    if (isTv && needed <= width) {
      return Row(
        spacing: spacing.s12,
        children: [
          ?main,
          if (turnsOff)
            NfButton(
              key: const ValueKey('turn-all-off'),
              label: l10n.extTurnAllOff,
              onPressed: on == 0 ? null : () => onSwitchAll(false),
              focusableWhenOff: true,
              stopId: '$group.turn-all-off',
              order: 2,
            ),
          ?refresh,
          Builder(
            key: const ValueKey<String>('remove'),
            builder: (context) => NfButton(
              label: l10n.cloudStreamRemove,
              icon: NfIcons.trash,
              danger: true,
              onPressed: () => onRemove(context),
              stopId: '$group.remove',
              order: 4,
            ),
          ),
        ],
      );
    }
    if (!isTv && !widget.isCard) {
      return main == null
          ? const SizedBox.shrink()
          // A phone has it from side to side.
          : FormFactor.of(context).window == WindowClass.compact
          ? SizedBox(width: double.infinity, child: main)
          : main;
    }
    return Row(
      mainAxisSize: widget.isCard ? MainAxisSize.min : MainAxisSize.max,
      spacing: spacing.s12,
      children: [
        if (main != null) Flexible(child: main),
        Builder(
          builder: (button) => NfIconButton(
            icon: NfIcons.more,
            tooltip: l10n.moreOptions,
            style: isTv ? NfIconButtonStyle.ghost : NfIconButtonStyle.floating,
            onPressed: () => widget.onOptions(button),
            stopId: '$group.options',
            order: 4,
          ),
        ),
      ],
    );
  }
}

/// What stands over all that is installed: why nothing can be done with it, where
/// that is so.
class _InstalledHead extends ConsumerWidget {
  const _InstalledHead({required this.hub, required this.isCard});

  final HubSystem hub;

  /// Whether it is the top of a card, which says what is in it.
  final bool isCard;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final texts = HubTexts.of(AppLocalizations.of(context)!, hub);
    final (:isSafeStart, :isOff, :line) = ref.watch(
      hubControllerProvider(hub).select(
        (state) => (
          isSafeStart: state.isSafeStart,
          isOff: state.isOff,
          line: texts.installedLine(state.hub),
        ),
      ),
    );
    final NfTokens(:colors, :spacing, :typography) = context.nf;
    final note = isSafeStart
        ? texts.l10n.extensionsOffThisLaunch
        : isOff
        ? texts.systemIsOff
        : null;
    if (!isCard) {
      return note == null
          ? SizedBox(height: spacing.s8, width: double.infinity)
          : Padding(
              padding: EdgeInsets.only(top: spacing.s8, bottom: spacing.s16),
              child: NfInfoNote(note),
            );
    }
    const inset = _HeadState._cardInset;
    return Padding(
      padding: const EdgeInsets.fromLTRB(inset, inset + 4, inset, inset + 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              NfExtensionTile(
                picture: Icon(
                  NfIcons.layers,
                  size: context.nf.sizes.rowEndIcon,
                ),
                side: _HeadState._cardTile,
              ),
              SizedBox(width: spacing.s16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      container: true,
                      header: true,
                      headingLevel: 2,
                      child: Text(
                        texts.installedTitle,
                        style: typography.titleM.copyWith(color: colors.text1),
                      ),
                    ),
                    Text(
                      line,
                      style: typography.caption.copyWith(color: colors.text2),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (note != null) ...[SizedBox(height: spacing.s8), NfInfoNote(note)],
        ],
      ),
    );
  }
}

/// The repository's own words: three lines, and all of it at "Read more".
class _Description extends StatelessWidget {
  const _Description(
    this.text, {
    required this.width,
    required this.isOpen,
    required this.onMore,
    required this.stopId,
    required this.order,
  });

  static const int _lines = 3;

  final String text;
  final double width;
  final bool isOpen;
  final VoidCallback onMore;
  final String stopId;
  final int order;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final style = tokens.typography.body.copyWith(color: tokens.colors.text2);
    final said = inOwnDirection(context, text);
    final drawn = TextPainter(
      text: TextSpan(text: said, style: style),
      maxLines: _lines,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    )..layout(maxWidth: math.max(0, width));
    final isLong = drawn.didExceedMaxLines;
    drawn.dispose();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          said,
          style: style,
          maxLines: isOpen ? null : _lines,
          overflow: isOpen ? null : TextOverflow.ellipsis,
        ),
        if (isLong)
          NfButton(
            label: isOpen ? l10n.showLess : l10n.showMore,
            style: NfButtonStyle.text,
            size: NfButtonSize.s,
            onPressed: onMore,
            stopId: stopId,
            order: order,
          ),
      ],
    );
  }
}

/// Grey where the head will be, until the shelf is read.
class _StillHead extends StatelessWidget {
  const _StillHead();

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: context.nf.spacing.s12,
    children: const [
      NfSkeleton.text(width: 240),
      NfSkeleton.text(width: 180, caption: true),
    ],
  );
}

/// The head among the page's slivers. What is under it stays where it is on the
/// screen as it takes another height, once the page is scrolled: a list that
/// couldn't be read says so up there, or a window that is dragged wraps its words
/// in another way, and the rows a person reads don't move.
///
/// Not so when the person asked for more of it ([opened]).
class _KeptHead extends SingleChildRenderObjectWidget {
  const _KeptHead({super.key, required this.opened, required super.child});

  /// How often the person opened it, or closed it.
  final int opened;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderKeptHead(opened);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderKeptHead).opened = opened;
}

class _RenderKeptHead extends RenderSliverToBoxAdapter {
  _RenderKeptHead(this._opened);

  int _opened;
  bool _isAskedFor = false;

  /// The height it was last laid out with.
  double? _height;

  set opened(int value) {
    if (value == _opened) return;
    _opened = value;
    _isAskedFor = true;
  }

  @override
  void performLayout() {
    super.performLayout();
    final height = child!.size.height;
    final grown = height - (_height ?? height);
    final keeps = !_isAskedFor && constraints.scrollOffset > 0;
    _height = height;
    _isAskedFor = false;
    if (keeps && grown != 0) {
      geometry = SliverGeometry(
        scrollOffsetCorrection: math.max(grown, -constraints.scrollOffset),
      );
    }
  }
}
